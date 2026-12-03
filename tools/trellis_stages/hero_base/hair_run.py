# The one runner for the hairstyles (Dec 3 2026). It replaces hair_batch.sh, whose bash loops outlived the session
# that started them and kept starting Pixal3D twice over. That took the graphics card from the other threads all night.
#   python hair_run.py fronts <style>...          Qwen fronts, seeds 1 and 2 (starts ComfyUI if it's stopped)
#   python hair_run.py views <style>:<seed>[:<views seed>]...   the picked front, its side and back, mirrored side
#   python hair_run.py pixal <style>...           stops ComfyUI, then Pixal3D multi-view on each
#   python hair_run.py fit <style>...             hb_hair.py: the hair cut out, fitted, skinned, into hero_base_hair.blend
#   python hair_run.py stop                       stops ComfyUI if this runner started it (end of a batch)
# Its rules:
#   - Only one runner at a time. hair_run.lock holds the runner's PID and the PID of the job it's running now, so anyone
#     can see what's running and stop exactly that. A second runner refuses to start while that PID is alive.
#   - It runs in the foreground, one job at a time, and waits for each job to end. There are no background loops.
#   - It waits before every graphics card step until nobody else is on the card (see card_free).
#   - A file named hair_run.stop next to this script makes it stop cleanly before its next step.
#   - Stopping it (Ctrl+C, or Stop-Process on the runner's PID) stops the job it's running too: the job is started in
#     its own process group and killed in the finally block.
import json, os, subprocess, sys, time
from pathlib import Path

HB = Path(__file__).resolve().parent
W = HB.parents[2]
HH = W / "previews/hero_rework/hair"
T = W / "previews/rebuild_all/trellis/hero_base_qwen"
BL = r"C:\Program Files\Blender Foundation\Blender 5.3\blender.exe"
COMFY = Path(r"C:\Users\hggru\Game_dev\ai3d\comfyui\ComfyUI_windows_portable")
LOCK, STOP = HB / "hair_run.lock", HB / "hair_run.stop"
NAME = {s: "Hair " + s.replace("_", " ").title() for s in (
    "afro", "afro_puffs", "curly_top", "big_curls", "twin_tails", "space_buns", "long_straight", "long_braid",
    "bob_bangs", "pixie", "side_ponytail", "swoop_fringe", "middle_part", "messy_mop", "quiff", "faux_hawk",
    "top_knot", "buzz_cut", "ponytail", "spikes")}
CHAIN = {"twin_tails": "hair_twin_L+hair_twin_R", "long_straight": "hair_back", "long_braid": "hair_tail",
         "side_ponytail": "hair_twin_L+hair_twin_R", "ponytail": "hair_tail", "big_curls": "hair_back",
         "bob_bangs": "hair_back"}
# hb_hair.py's later arguments per style: trim boxes, voxel, smoothing, sheet thickness ("" keeps the default)
# (the four curly styles: the smooth rebuild they were made with, 9 mm voxels and 20 rounds of smoothing)
FIT = {"afro": ["", "0.009", "20"], "curly_top": ["", "0.009", "20"], "big_curls": ["", "0.009", "20"],
       "afro_puffs": ["", "0.009", "20"], "long_straight": ["", "", "", "0.008"],
       # the braid: finer voxels and less smoothing keep its plaits; the pilot ponytail's front had temple wisps
       "long_braid": ["", "0.003", "2"], "ponytail": ["absx>0.07,y<0.05,z<0.92"],
       # the bob and the pixie hang free in thin grooved sheets too, like long straight hair
       "bob_bangs": ["", "", "", "0.008"], "pixie": ["", "", "", "0.008"],
       # a buzz cut is all scalp cap (its hair is too short and patchy to cut out of Pixal3D's model)
       "buzz_cut": ["", "", "", "", "", "all"]}
# the card counts as busy above these: idle it sits at about 0% and 600 MB (the desktop and browsers)
BUSY_UTIL, BUSY_MB = 25, 2500


def alive(pid):
    if not pid:
        return False
    r = subprocess.run(["tasklist", "/FI", f"PID eq {pid}", "/NH", "/FO", "CSV"], capture_output=True, text=True)
    return f'"{pid}"' in r.stdout


def lock_write(**kw):
    d = json.loads(LOCK.read_text()) if LOCK.exists() else {}
    d.update(kw)
    LOCK.write_text(json.dumps(d, indent=1))


def card():
    # (nvidia-smi now and then answers with nothing: that crashed the batch before buzz cut on Dec 3. Ask again, and
    # if it still won't say, count the card as busy so the runner waits rather than guessing)
    for _ in range(5):
        r = subprocess.run(["nvidia-smi", "--query-gpu=utilization.gpu,memory.used", "--format=csv,noheader,nounits"],
                           capture_output=True, text=True)
        lines = r.stdout.strip().splitlines()
        try:
            u, m = (int(x) for x in lines[0].split(","))
            return u, m
        except (IndexError, ValueError):
            time.sleep(2)
    return 100, 99999


def comfy_pid():
    r = subprocess.run(["powershell", "-NoProfile", "-Command",
                        "(Get-NetTCPConnection -LocalPort 8188 -State Listen -ErrorAction SilentlyContinue).OwningProcess"],
                       capture_output=True, text=True)
    s = r.stdout.strip().splitlines()
    return int(s[0]) if s and s[0].isdigit() else 0


def card_free(why):
    """wait until nobody else is on the card. ComfyUI started by this runner is ours, and it's allowed to be up for
    the Qwen steps. Any other load over the thresholds (Pixal3D, a song, a game, someone else's ComfyUI) means wait."""
    ours = json.loads(LOCK.read_text()).get("comfy", 0)
    waited = 0
    while True:
        check_stop()
        u, m = card()
        cp = comfy_pid()
        theirs_comfy = bool(cp) and cp != ours
        if cp and cp == ours:
            # our own ComfyUI holds ~10 GB when its models are loaded, so memory can't tell us apart: it sits idle
            # between our own steps (one job at a time), so any work on the card then is someone else's
            busy = u > BUSY_UTIL
        else:
            busy = theirs_comfy or u > BUSY_UTIL or m > BUSY_MB
        if not busy:
            if waited:
                print(f"  card free after {waited} s", flush=True)
            return
        if waited % 300 == 0:
            print(f"  waiting for the card before {why}: {u}% {m} MB" + (" (someone else's ComfyUI)" if theirs_comfy else ""),
                  flush=True)
        time.sleep(30); waited += 30


def check_stop():
    if STOP.exists():
        print("hair_run.stop found: stopping before the next step", flush=True)
        sys.exit(3)


def run(cmd, cwd=None, gpu=None):
    """one job in the foreground; its PID goes in the lock while it runs"""
    check_stop()
    if gpu:
        card_free(gpu)
    p = subprocess.Popen(cmd, cwd=cwd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
                         creationflags=subprocess.CREATE_NEW_PROCESS_GROUP)
    lock_write(job=p.pid, job_what=gpu or "cpu: " + Path(cmd[1] if len(cmd) > 1 else cmd[0]).name, since=time.ctime())
    try:
        out = p.communicate()[0]
    finally:
        if p.poll() is None:
            subprocess.run(["taskkill", "/T", "/F", "/PID", str(p.pid)], capture_output=True)
        lock_write(job=0, job_what="")
    return out


def comfy_up():
    if comfy_pid():
        return
    card_free("starting ComfyUI")
    subprocess.Popen([str(COMFY / "python_embeded/python.exe"), "-s", "ComfyUI/main.py", "--windows-standalone-build",
                      "--disable-auto-launch"], cwd=COMFY, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                     creationflags=subprocess.CREATE_NEW_PROCESS_GROUP | subprocess.CREATE_NO_WINDOW)
    for _ in range(60):
        time.sleep(5)
        pid = comfy_pid()
        if pid:
            lock_write(comfy=pid)
            print("comfy up", pid, flush=True)
            return
    sys.exit("ComfyUI didn't start")


def comfy_down():
    pid = comfy_pid()
    if pid and pid == json.loads(LOCK.read_text()).get("comfy"):
        subprocess.run(["taskkill", "/T", "/F", "/PID", str(pid)], capture_output=True)
        lock_write(comfy=0)
        print("stopped comfy", pid, flush=True)
    elif pid:
        print("ComfyUI is up but isn't ours: left running", pid, flush=True)


def main():
    stage, styles = sys.argv[1], sys.argv[2:]
    py = sys.executable
    if stage == "fronts":
        comfy_up()
        for s in styles:
            print(run([py, str(HB / "hair_pictures.py"), str(HH), s, "front", "1,2"], gpu=f"Qwen front {s}").strip())
    elif stage == "views":
        comfy_up()
        for ss in styles:
            # <style>:<front seed>[:<views seed>] (a second views seed when the first side or back didn't match)
            s, sd, vs = (ss.split(":") + ["1"])[:3]
            b = HH / s
            (b / "front.png").write_bytes((b / f"front_s{sd}.png").read_bytes())
            print(run([py, str(HB / "hair_pictures.py"), str(HH), s, "views", vs], gpu=f"Qwen views {s}").strip())
            from PIL import Image, ImageOps
            for src, dst in ((f"side_s{vs}", "side"), (f"back_s{vs}", "back"), (f"side_s{vs}", "side_persp"),
                             (f"back_s{vs}", "back_persp")):
                (b / f"{dst}.png").write_bytes((b / f"{src}.png").read_bytes())
            ImageOps.mirror(Image.open(b / "side.png")).save(b / "side2.png")
    elif stage == "pixal":
        comfy_down()
        for s in styles:
            t1 = time.time()
            out = run([py, "trellis.py", str(HH / s / "front.png"), str(HH / s), "pixal3d-multi"], cwd=HB.parent,
                      gpu=f"Pixal3D {s}")
            print(f"PIXAL {s} {time.time() - t1:.0f} s:", (out.strip().splitlines() or ["(no output)"])[-1], flush=True)
    elif stage == "fit":
        for s in styles:
            out = run([BL, "-b", str(T / "hero_base_hair.blend"), "--python", str(HB / "hb_hair.py"), "--", str(HH / s),
                       NAME[s], str(T / "hero_base_hair.blend"), "6000", CHAIN.get(s, "-"), *FIT.get(s, [])])
            print("\n".join(l for l in out.splitlines() if l.startswith(("HAIR solid", "HAIR fitted", "HAIR swing",
                                                                      "HAIR tie", "HAIR scalp", "HAIR done", "Traceback", "Error"))),
                  flush=True)
    elif stage == "stop":
        comfy_down()
    else:
        sys.exit(f"unknown stage {stage}")


if __name__ == "__main__":
    if LOCK.exists():
        d = json.loads(LOCK.read_text())
        if alive(d.get("runner")):
            sys.exit(f"another hair_run.py is running (PID {d['runner']}, job {d.get('job')} {d.get('job_what')}): "
                     "not starting a second one")
        keep = {"comfy": d.get("comfy", 0)}          # a ComfyUI an earlier runner started is still ours to stop
    else:
        keep = {}
    LOCK.write_text(json.dumps({"runner": os.getpid(), "job": 0, "started": time.ctime(), **keep}, indent=1))
    try:
        main()
    finally:
        d = json.loads(LOCK.read_text())
        if d.get("runner") == os.getpid():
            if d.get("comfy") and alive(d["comfy"]):
                d.update(runner=0, job=0)               # ComfyUI left up for the next batch: remembered as ours
                LOCK.write_text(json.dumps(d, indent=1))
            else:
                LOCK.unlink()
