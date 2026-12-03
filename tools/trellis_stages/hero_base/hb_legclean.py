# After the crotch smoothing (hb_build.py), each leg below the crotch had picked up a little of the other leg and the
# hips (about 2% and 3% at the knees). Below the shorts' hem a leg follows only its own thigh and shin: the other
# leg's, the hips' and the spine's weights go, and the rest are scaled back up to 1. Run on any hero_base blend, or import
# clean() from hb_build.py.   blender -b <blend> --python hb_legclean.py -- <out.blend>
import bpy, sys


HEM = 0.26        # below the shorts' hem: the knees and shins. Above it the crotch needs its blended weights (cleaning
                  # up to 0.36 m took the big step's shorts from 1.41 to 1.58)


def clean(ob):
    vg = {g.name: g for g in ob.vertex_groups}
    n = 0
    for v in ob.data.vertices:
        x, z = v.co.x, v.co.z
        if abs(x) < 0.03 or z > HEM:
            continue
        other = "R" if x > 0 else "L"
        drop = [f"thigh.{other}", f"shin.{other}", f"foot.{other}", "hips", "spine", "root"]
        ws = {ob.vertex_groups[g.group].name: g.weight for g in v.groups}
        keep = {k: w for k, w in ws.items() if k not in drop and w > 0}
        tot = sum(keep.values())
        if tot <= 0 or len(keep) == len(ws):
            continue
        for k in ws:
            if k in drop:
                vg[k].remove([v.index])
        for k, w in keep.items():
            vg[k].add([v.index], w / tot, "REPLACE")
        n += 1
    print("LEGCLEAN", n, "points")


if __name__ == "__main__":
    clean(bpy.data.objects["hero_base"])
    bpy.ops.wm.save_as_mainfile(filepath=sys.argv[sys.argv.index("--") + 1])
