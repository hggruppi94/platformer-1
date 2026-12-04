# Qwen-Image-Edit pictures on Kaggle's free GPUs (Dec 2 2026: Hayden, "Are there no free ways to utilize many gpus to
# get it done faster?", then "Both"). Runs as a Kaggle script kernel with GPU on (two T4s, 16 GB each). It sets up
# ComfyUI and ComfyUI-GGUF, pulls the same model files the PC uses from Hugging Face, starts one ComfyUI per GPU, and
# runs every job in the attached dataset's jobs.json, half on each GPU. The pictures land in /kaggle/working/out, where
# `kaggle kernels output` fetches them back to the PC (tools/trellis_stages/kaggle/kaggle_run.py).
#
# A job is {"out": "prop_x/front_s1.png", "prompt": "...", "images": ["prop_x/canvas.png"], "seed": 1, "denoise": 1.0};
# image paths are inside the dataset. Same graph as tools/trellis_stages/qwen_edit.py.
# Licences: Qwen-Image-Edit-2511 and its Lightning LoRA are Apache-2.0; ComfyUI is GPL-3.0 (we only call it).
import json, os, shutil, subprocess, sys, threading, time, urllib.request, uuid
from pathlib import Path

# Kaggle has mounted attached datasets at different depths over time (/kaggle/input/<slug>/ and, since late 2026,
# /kaggle/input/datasets/<user>/<slug>/), so look for jobs.json at any depth rather than one level down.
DATA = next(Path("/kaggle/input").rglob("jobs.json")).parent
OUT = Path("/kaggle/working/out")
OUT.mkdir(parents=True, exist_ok=True)
ROOT = Path("/kaggle/temp")
COMFY = ROOT / "ComfyUI"

# (folder, file name the graph uses, Hugging Face repos to look in, in order)
MODELS = [
    ("unet", "qwen-image-edit-2511-Q4_K_M.gguf", ["unsloth/Qwen-Image-Edit-2511-GGUF", "QuantStack/Qwen-Image-Edit-2511-GGUF"]),
    ("loras", "Qwen-Image-Edit-2511-Lightning-4steps-V1.0-bf16.safetensors", ["lightx2v/Qwen-Image-Edit-2511-Lightning", "lightx2v/Qwen-Image-Lightning"]),
    ("text_encoders", "qwen_2.5_vl_7b_fp8_scaled.safetensors", ["Comfy-Org/Qwen-Image_ComfyUI"]),
    ("vae", "qwen_image_vae.safetensors", ["Comfy-Org/Qwen-Image_ComfyUI"]),
]


def sh(cmd, cwd=None):
    print("$", cmd, flush=True)
    subprocess.run(cmd, shell=True, check=True, cwd=cwd)


def setup():
    ROOT.mkdir(parents=True, exist_ok=True)
    if not COMFY.exists():
        sh(f"git clone --depth 1 https://github.com/comfyanonymous/ComfyUI {COMFY}")
        sh(f"git clone --depth 1 https://github.com/city96/ComfyUI-GGUF {COMFY}/custom_nodes/ComfyUI-GGUF")
        sh(f"{sys.executable} -m pip install -q -r requirements.txt", cwd=COMFY)
        sh(f"{sys.executable} -m pip install -q -r custom_nodes/ComfyUI-GGUF/requirements.txt huggingface_hub", cwd=COMFY)
    from huggingface_hub import HfApi, hf_hub_download
    api = HfApi()
    for folder, name, repos in MODELS:
        dest = COMFY / "models" / folder / name
        if dest.exists():
            continue
        for repo in repos:
            try:
                path = next((f for f in api.list_repo_files(repo) if f.endswith("/" + name) or f == name), None)
            except Exception as e:
                print("can't list", repo, e)
                continue
            if path:
                got = hf_hub_download(repo, path, local_dir=ROOT / "hf")
                dest.parent.mkdir(parents=True, exist_ok=True)
                shutil.move(got, dest)
                print("got", name, "from", repo)
                break
        else:
            sys.exit("MISSING model " + name)


def start(gpu, port):
    env = dict(os.environ, CUDA_VISIBLE_DEVICES=str(gpu))
    p = subprocess.Popen([sys.executable, "main.py", "--port", str(port), "--disable-auto-launch"], cwd=COMFY, env=env,
                         stdout=open(ROOT / f"comfy{gpu}.log", "w"), stderr=subprocess.STDOUT)
    for _ in range(180):
        try:
            urllib.request.urlopen(f"http://127.0.0.1:{port}/", timeout=2)
            return p
        except Exception:
            time.sleep(2)
    sys.exit(f"ComfyUI on GPU {gpu} didn't start")


def graph(job, names):
    g = {
        "unet": {"class_type": "UnetLoaderGGUF", "inputs": {"unet_name": MODELS[0][1]}},
        "lora": {"class_type": "LoraLoaderModelOnly", "inputs": {"model": ["unet", 0], "lora_name": MODELS[1][1],
                                                                 "strength_model": 1.0}},
        "shift": {"class_type": "ModelSamplingAuraFlow", "inputs": {"model": ["lora", 0], "shift": 3.1}},
        "clip": {"class_type": "CLIPLoader", "inputs": {"clip_name": MODELS[2][1], "type": "qwen_image"}},
        "vae": {"class_type": "VAELoader", "inputs": {"vae_name": MODELS[3][1]}},
    }
    size = int(job.get("size", 1024))
    for i, n in enumerate(names):
        g[f"load{i}"] = {"class_type": "LoadImage", "inputs": {"image": n}}
        g[f"img{i}"] = {"class_type": "ImageScaleToTotalPixels", "inputs": {"image": [f"load{i}", 0],
                        "upscale_method": "lanczos", "megapixels": size * size / 1048576, "resolution_steps": 16}}
    pos = {"clip": ["clip", 0], "prompt": job["prompt"], "vae": ["vae", 0]}
    neg = {"clip": ["clip", 0], "prompt": "", "vae": ["vae", 0]}
    for i in range(len(names)):
        pos[f"image{i + 1}"] = [f"img{i}", 0]
        neg[f"image{i + 1}"] = [f"img{i}", 0]
    g["pos"] = {"class_type": "TextEncodeQwenImageEditPlus", "inputs": pos}
    g["neg"] = {"class_type": "TextEncodeQwenImageEditPlus", "inputs": neg}
    g["latent"] = {"class_type": "VAEEncode", "inputs": {"pixels": ["img0", 0], "vae": ["vae", 0]}}
    g["sample"] = {"class_type": "KSampler", "inputs": {
        "model": ["shift", 0], "positive": ["pos", 0], "negative": ["neg", 0], "latent_image": ["latent", 0],
        "seed": int(job.get("seed", 1)), "steps": int(job.get("steps", 4)), "cfg": 1.0, "sampler_name": "euler",
        "scheduler": "simple", "denoise": float(job.get("denoise", 1.0))}}
    g["decode"] = {"class_type": "VAEDecode", "inputs": {"samples": ["sample", 0], "vae": ["vae", 0]}}
    g["save"] = {"class_type": "SaveImage", "inputs": {"images": ["decode", 0], "filename_prefix": "kq"}}
    return g


def run(job, port):
    names = []
    for p in job["images"]:
        n = "kq_" + uuid.uuid4().hex[:8] + Path(p).suffix
        shutil.copy(DATA / p, COMFY / "input" / n)
        names.append(n)
    req = urllib.request.Request(f"http://127.0.0.1:{port}/prompt", data=json.dumps({"prompt": graph(job, names)}).encode(),
                                 headers={"Content-Type": "application/json"})
    pid = json.loads(urllib.request.urlopen(req).read())["prompt_id"]
    while True:
        h = json.loads(urllib.request.urlopen(f"http://127.0.0.1:{port}/history/{pid}").read())
        if pid in h:
            break
        time.sleep(1)
    img = next(iter(h[pid]["outputs"].values()))["images"][0]
    dest = OUT / job["out"]
    dest.parent.mkdir(parents=True, exist_ok=True)
    shutil.move(COMFY / "output" / img.get("subfolder", "") / img["filename"], dest)


def worker(jobs, port, tag):
    for k, job in enumerate(jobs):
        if (OUT / job["out"]).exists():
            continue
        t = time.time()
        try:
            run(job, port)
            print(f"{tag} {k + 1}/{len(jobs)} {job['out']} {time.time() - t:.1f} s", flush=True)
        except Exception as e:
            print(f"{tag} FAILED {job['out']}: {e}", flush=True)


if __name__ == "__main__":
    t0 = time.time()
    setup()
    jobs = json.load(open(DATA / "jobs.json"))
    import torch
    gpus = max(1, torch.cuda.device_count())
    procs = [start(i, 8188 + i) for i in range(gpus)]
    threads = [threading.Thread(target=worker, args=(jobs[i::gpus], 8188 + i, f"gpu{i}")) for i in range(gpus)]
    for th in threads:
        th.start()
    for th in threads:
        th.join()
    for p in procs:
        p.terminate()
    print(f"KAGGLE DONE {len(jobs)} jobs on {gpus} GPUs in {(time.time() - t0) / 60:.1f} min")
