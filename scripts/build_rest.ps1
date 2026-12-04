# Rig, remesh (no baked detail) and render one faction character after its Pixal3D build.
param([string]$n, [string]$title)
$L="C:\Users\hggru\Game_dev\ai3d_out\faction_leaders"; $b="$L\$n\build"; $ts="C:\Users\hggru\Game_dev\Platformer 1\tools\trellis_stages"
$B53="C:\Program Files\Blender Foundation\Blender 5.3\blender.exe"; $B45="C:\Program Files\Blender 4.5\blender.exe"
& $B53 -b --python "$ts\rig.py" -- "$b\trellis.glb" "$L\$n\$n.json" $b *> "$b\rig.log"
Select-String -Path "$b\rig.log" -Pattern "Traceback|Error:|PARTS|FACING|RIG done" | % Line
& $B53 -b "$b\rigged.blend" --python "$L\remesh_nobake.py" -- "$L\$n" "$($n)_ai" "$L\recipes_none.json" *> "$b\remesh.log"
Select-String -Path "$b\remesh.log" -Pattern "Traceback|Error:|DONE" | % Line
New-Item -ItemType Directory -Force "$L\$n\render" | Out-Null
& $B45 -b --python "$L\render_model.py" -- "$L\$n\$($n)_ai.glb" "$L\$n\render\v" 2>&1 | Select-String "RENDER|Traceback|Error:" | % Line
python "$L\render_sheet.py" $n $title
