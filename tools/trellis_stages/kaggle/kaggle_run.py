# Send a batch of Qwen picture jobs to Kaggle, run them there and bring the pictures back (Dec 2 2026; the Kaggle side is
# qwen_jobs.py). Needs the kaggle CLI (pip install kaggle six) and Hayden's own Kaggle sign-in, which since Dec 4 2026 is
# his KAGGLE_API_TOKEN user environment variable (he set it; this never reads or prints it, the CLI does). Usage:
#   python kaggle_run.py <jobs.json> <base dir the jobs' paths are relative to> [--user NAME]
# 1. copies jobs.json and every input image into a temporary dataset folder and uploads it as a new version of the
#    dataset <user>/pf1-qwen-jobs (made the first time);
# 2. pushes the kernel <user>/pf1-qwen-pictures (qwen_jobs.py, GPU on, internet on, that dataset attached);
# 3. waits for it to finish and downloads its output, putting each picture at <base dir>/<out>.
import json, shutil, subprocess, sys, tempfile, time
from pathlib import Path

HERE = Path(__file__).parent
args = [a for a in sys.argv[1:] if not a.startswith("--")]
JOBS, BASE = Path(args[0]), Path(args[1])
user = sys.argv[sys.argv.index("--user") + 1] if "--user" in sys.argv else None


def kaggle(*a, check=True):
    print("kaggle", *a, flush=True)
    r = subprocess.run([sys.executable, "-m", "kaggle", *a], capture_output=True, text=True)
    print(r.stdout[-2000:], r.stderr[-2000:], flush=True)
    if check and r.returncode:
        sys.exit("kaggle failed")
    return r.stdout


if user is None:
    # the account's own name, from the CLI's config (never from the key file)
    out = kaggle("config", "view")
    user = next(l.split(":", 1)[1].strip() for l in out.splitlines() if l.strip().startswith("- username"))

jobs = json.load(open(JOBS))
work = Path(tempfile.mkdtemp(prefix="pf1_kaggle_"))
ds = work / "dataset"
ds.mkdir()
for j in jobs:
    for p in j["images"]:
        (ds / p).parent.mkdir(parents=True, exist_ok=True)
        shutil.copy(BASE / p, ds / p)
json.dump(jobs, open(ds / "jobs.json", "w"))
json.dump({"title": "pf1-qwen-jobs", "id": f"{user}/pf1-qwen-jobs", "licenses": [{"name": "other"}]},
          open(ds / "dataset-metadata.json", "w"))
# The status call can answer 403 even for the account's own dataset (Dec 4 2026, token sign-in), so rather than ask
# whether it exists, add a new version and fall back to creating it the first time.
r = subprocess.run([sys.executable, "-m", "kaggle", "datasets", "version", "-p", str(ds), "-m", "jobs", "--dir-mode", "zip"],
                   capture_output=True, text=True)
print(r.stdout[-2000:], r.stderr[-2000:], flush=True)
if r.returncode or "error" in (r.stdout + r.stderr).lower():
    kaggle("datasets", "create", "-p", str(ds), "--dir-mode", "zip")
# A kernel pushed before the new files are processed doesn't see them, so give the dataset time to be ready.
time.sleep(120)

kd = work / "kernel"
kd.mkdir()
shutil.copy(HERE / "qwen_jobs.py", kd / "qwen_jobs.py")
json.dump({"id": f"{user}/pf1-qwen-pictures", "title": "pf1-qwen-pictures", "code_file": "qwen_jobs.py",
           "language": "python", "kernel_type": "script", "is_private": True, "enable_gpu": True,
           "enable_internet": True, "dataset_sources": [f"{user}/pf1-qwen-jobs"], "competition_sources": [],
           "kernel_sources": []}, open(kd / "kernel-metadata.json", "w"))
kaggle("kernels", "push", "-p", str(kd))
while True:
    time.sleep(60)
    # The CLI prints statuses like "KernelWorkerStatus.ERROR", so compare in lower case or a failed run waits forever.
    s = kaggle("kernels", "status", f"{user}/pf1-qwen-pictures", check=False).lower()
    if "complete" in s or "error" in s or "cancel" in s:
        break
od = work / "output"
kaggle("kernels", "output", f"{user}/pf1-qwen-pictures", "-p", str(od))
n = 0
for j in jobs:
    f = od / "out" / j["out"]
    if f.exists():
        (BASE / j["out"]).parent.mkdir(parents=True, exist_ok=True)
        shutil.copy(f, BASE / j["out"])
        n += 1
print(f"KAGGLE BACK {n} of {len(jobs)} pictures")
