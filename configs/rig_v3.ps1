param([string[]]$names)
# Rig, turn to face front, smooth and remesh. Raw Pixal3D models painted by project_views come in facing +Y, so whatever
# the rig's eye search turned them by, they get turned on to 180 in all (turn.py keeps bones, weights and actions right).
$L="C:\Users\hggru\Game_dev\ai3d_out\faction_leaders"; $ts="C:\Users\hggru\Game_dev\Platformer 1\tools\trellis_stages"
$B53="C:\Program Files\Blender Foundation\Blender 5.3\blender.exe"
foreach($n in $names){ $d="$L\$($n)_v3"; $b="$d\build"
& $B53 -b --python "$ts\rig.py" -- "$b\trellis.glb" "$d\$n.json" $b *> "$b\rig.log"
Select-String -Path "$b\rig.log" -Pattern "Traceback|Error:|PARTS|FACING|RIG done" | % { "$n $($_.Line)" }
$m = Select-String -Path "$b\rig.log" -Pattern "-> turning (-?[\d.]+)" | Select -First 1
$yaw = if($m){ [double]$m.Matches[0].Groups[1].Value } else { 0 }
$turn = 180 - $yaw; while($turn -gt 180){$turn-=360}; while($turn -le -180){$turn+=360}
& $B53 -b "$b\rigged.blend" --python "$ts\turn.py" -- "$b\rigged.blend" $turn *> "$b\turn.log"
Select-String -Path "$b\turn.log" -Pattern "Traceback|TURNED" | % { "$n $($_.Line)" }
& $B53 -b "$b\rigged.blend" --python "$ts\smooth.py" -- $b 1 *> "$b\smooth.log"
Select-String -Path "$b\smooth.log" -Pattern "Traceback|Error:|SMOOTHED" | % { "$n $($_.Line)" }
& $B53 -b "$b\rigged.blend" --python "$L\remesh_nobake.py" -- $d "$($n)_ai" "$L\recipes_none.json" *> "$b\remesh.log"
Select-String -Path "$b\remesh.log" -Pattern "Traceback|Error:|DONE" | % { "$n $($_.Line)" }
}
"ALL DONE"
