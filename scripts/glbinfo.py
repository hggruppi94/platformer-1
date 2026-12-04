# Material names and triangle counts per material in a glb.
import json, struct, sys
for p in sys.argv[1:]:
    b = open(p, "rb").read(); n = struct.unpack("<I", b[12:16])[0]; js = json.loads(b[20:20 + n])
    mats = [m.get("name") for m in js.get("materials", [])]; cnt = {}
    for me in js["meshes"]:
        for pr in me["primitives"]:
            t = js["accessors"][pr["indices"]]["count"] // 3 if "indices" in pr else 0
            k = mats[pr["material"]] if "material" in pr else None; cnt[k] = cnt.get(k, 0) + t
    print(p.split("\\")[-1].split("/")[-1], "tris", sum(cnt.values()), cnt, "anims", [a.get("name") for a in js.get("animations", [])])
