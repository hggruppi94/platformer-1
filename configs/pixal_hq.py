# Pixal3D multi-view at higher quality than trellis.py's default (12 steps, 1024): more sampling steps per stage and
# the 1536 cascade, still in low-VRAM mode so each stage loads to the 12 GB card on its own.
#   <pixal venv python> pixal_hq.py <views_dir with transforms.json> <out.glb> <seed> [steps 25] [resolution 1536]
import sys
sys.path.insert(0, ".")
import inference_mv as m

views, out, seed = sys.argv[1], sys.argv[2], int(sys.argv[3])
steps = int(sys.argv[4]) if len(sys.argv) > 4 else 25
res = int(sys.argv[5]) if len(sys.argv) > 5 else 1536
m.run_inference(views_dir=views, output_path=out, seed=seed, ss_sampling_steps=steps,
                shape_slat_sampling_steps=steps, tex_slat_sampling_steps=steps, low_vram=True, resolution=res)
