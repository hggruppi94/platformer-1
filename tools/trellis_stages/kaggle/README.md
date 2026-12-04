# Qwen pictures on Kaggle's free GPUs

`kaggle_run.py` sends a list of Qwen-Image-Edit picture jobs to Kaggle, and `qwen_jobs.py` runs them there on two T4
GPUs and brings the pictures back. Usage is in the top comment of `kaggle_run.py`.

## When to use it

**Only as overflow for large overnight batches** (or while the PC's GPU is busy with something else). It is much
slower than the PC per picture, and Kaggle can make the job wait for a free GPU first.

First test, 4 Stars Hollow bakery tries on 4 Dec 2026, with the same words and seeds as on the PC:

| | Kaggle (2 x T4) | Hayden's PC |
|---|---|---|
| Wait for a GPU | about 25 min in the queue | none |
| Setup (ComfyUI + model download) | about 2.5 min | none |
| One picture | 310 to 356 s | about 35 s |
| 4 pictures, start to finish | about 42 min | about 2.5 min |
| Model | Q4_K_M | Q3_K_M |

Quality matched the PC's pictures, if anything slightly richer (Q4 against Q3). The free quota is about 30 GPU hours a
week, which is roughly 600 pictures across both T4s.

## Sign-in

The kaggle CLI signs in with Hayden's own `KAGGLE_API_TOKEN` user environment variable (he set it with `setx`; open a
new shell to see it). Nothing here reads, prints or stores it. Never write a token or `kaggle.json` into this folder or
into any job file. Kaggle CLI 2.2.5 also needs the `six` package.

## Things learned in the first runs

- Kaggle mounts an attached dataset deeper than `/kaggle/input/<slug>/` now, so `qwen_jobs.py` finds `jobs.json` at
  any depth.
- `kaggle kernels status` prints `KernelWorkerStatus.ERROR` in capitals: compare in lower case, or a failed run looks
  like it's still going.
- `kaggle datasets status` can answer 403 for the account's own dataset, so `kaggle_run.py` adds a new version and
  falls back to creating the dataset the first time.
- If the PC session ends mid-run, the Kaggle job keeps going: fetch it later with
  `kaggle kernels output <user>/pf1-qwen-pictures -p <folder>`.
