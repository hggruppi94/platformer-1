# Pixal3D multi-view builds for the faction leaders, the friends' way: front, right side, left side and back lined up
# with align_views.py, Pixal3D from front/side/back, then the colours projected back from all four pictures.
param([string[]]$names)
$ts="C:\Users\hggru\Game_dev\Platformer 1\tools\trellis_stages"; $L="C:\Users\hggru\Game_dev\ai3d_out\faction_leaders"
$B45="C:\Program Files\Blender 4.5\blender.exe"
foreach($n in $names){
  $b="$L\$n\build"; New-Item -ItemType Directory -Force $b | Out-Null
  if (-not (Test-Path "$b\trellis_raw.glb")) {
    Copy-Item "$L\$n\front.png" "$b\front.png" -Force; Copy-Item "$L\$n\right.png" "$b\side.png" -Force
    Copy-Item "$L\$n\left.png" "$b\side2.png" -Force; Copy-Item "$L\$n\back.png" "$b\back.png" -Force
    python "$ts\align_views.py" $b | Select-String "ALIGN"
    Copy-Item "$b\side.png" "$b\side_persp.png" -Force; Copy-Item "$b\back.png" "$b\back_persp.png" -Force
    $t=Get-Date; Push-Location $ts; python trellis.py "$b\front.png" "$b" pixal3d-multi 2>&1 | Select-Object -Last 2; Pop-Location
    "PIXAL $n $([int]((Get-Date)-$t).TotalSeconds)s"
    Move-Item "$b\trellis.glb" "$b\trellis_raw.glb" -Force
  }
  if (-not (Test-Path "$b\trellis.glb")) {
    & $B45 -b --python "$ts\project_views.py" -- "$b\trellis_raw.glb" $b "$b\trellis.glb" 2>&1 | Select-String "Traceback|Error:|DONE|done|painted" | Select -Last 3
  }
  "BUILT $n $(Test-Path "$b\trellis.glb")"
}
