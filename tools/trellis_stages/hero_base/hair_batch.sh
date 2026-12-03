#!/usr/bin/env bash
# The hairstyles in batches (Dec 3 2026), one stage at a time so the fronts can be looked at and picked:
#   bash hair_batch.sh fronts <style>...          Qwen fronts, seeds 1 and 2 (starts ComfyUI if it's stopped)
#   bash hair_batch.sh views <style>:<seed>...    the picked front, then its side and back (seed 1), mirrored side
#   bash hair_batch.sh pixal <style>...           stops ComfyUI, then Pixal3D multi-view on each
#   bash hair_batch.sh fit <style>...             hb_hair.py: the hair cut out, fitted, skinned, into hero_base_hair.blend
# Each style's swing chain and name are in the table below. Hair pictures live in previews/hero_rework/hair/<style>.
set -u
W=/c/Users/hggru/Game_dev/pf1-ai-rebuild
HB=$W/tools/trellis_stages/hero_base
HH=$W/previews/hero_rework/hair
T=$W/previews/rebuild_all/trellis/hero_base_qwen
BL="/c/Program Files/Blender Foundation/Blender 5.3/blender.exe"
COMFY=/c/Users/hggru/Game_dev/ai3d/comfyui/ComfyUI_windows_portable
declare -A NAME=( [afro]="Hair Afro" [afro_puffs]="Hair Afro Puffs" [curly_top]="Hair Curly Top" [big_curls]="Hair Big Curls"
  [twin_tails]="Hair Twin Tails" [space_buns]="Hair Space Buns" [long_straight]="Hair Long Straight" [long_braid]="Hair Long Braid"
  [bob_bangs]="Hair Bob Bangs" [pixie]="Hair Pixie" [side_ponytail]="Hair Side Ponytail" [swoop_fringe]="Hair Swoop Fringe"
  [middle_part]="Hair Middle Part" [messy_mop]="Hair Messy Mop" [quiff]="Hair Quiff" [faux_hawk]="Hair Faux Hawk"
  [top_knot]="Hair Top Knot" [buzz_cut]="Hair Buzz Cut" [ponytail]="Hair Ponytail" [spikes]="Hair Spikes" )
declare -A CHAIN=( [twin_tails]="hair_twin_L+hair_twin_R" [long_straight]="hair_back" [long_braid]="hair_tail"
  [side_ponytail]="hair_twin_L+hair_twin_R" [ponytail]="hair_tail" [big_curls]="hair_back" [bob_bangs]="hair_back" )
stage=$1; shift
comfy_up() {
  curl -s -m 3 http://127.0.0.1:8188/ >/dev/null && return
  powershell -NoProfile -Command "Start-Process -FilePath '$(cygpath -w $COMFY)\python_embeded\python.exe' -ArgumentList '-s','ComfyUI\main.py','--windows-standalone-build','--disable-auto-launch' -WorkingDirectory '$(cygpath -w $COMFY)' -WindowStyle Minimized"
  for i in $(seq 60); do curl -s -m 2 http://127.0.0.1:8188/ >/dev/null && { echo "comfy up"; return; }; sleep 5; done
}
comfy_down() {
  powershell -NoProfile -Command '$c=Get-NetTCPConnection -LocalPort 8188 -State Listen -ErrorAction SilentlyContinue; if ($c) { Stop-Process -Id $c.OwningProcess -Force; "stopped comfy" }'
}
case $stage in
  fronts) comfy_up; for s in "$@"; do python $HB/hair_pictures.py "$(cygpath -w $HH)" $s front 1,2; done ;;
  views) comfy_up
    for ss in "$@"; do s=${ss%%:*}; sd=${ss##*:}; b=$HH/$s
      cp $b/front_s$sd.png $b/front.png
      python $HB/hair_pictures.py "$(cygpath -w $HH)" $s views 1
      cp $b/side_s1.png $b/side.png; cp $b/back_s1.png $b/back.png
      python -c "from PIL import Image,ImageOps; ImageOps.mirror(Image.open(r'$(cygpath -w $b)\side.png')).save(r'$(cygpath -w $b)\side2.png')"
      cp $b/side.png $b/side_persp.png; cp $b/back.png $b/back_persp.png
    done ;;
  pixal) comfy_down; sleep 3
    for s in "$@"; do t1=$(date +%s)
      (cd $W/tools/trellis_stages && python trellis.py "$(cygpath -w $HH/$s/front.png)" "$(cygpath -w $HH/$s)" pixal3d-multi 2>&1 | tail -1)
      echo "PIXAL $s $(( $(date +%s)-t1 )) s"; done ;;
  fit) for s in "$@"; do
      "$BL" -b $T/hero_base_hair.blend --python $HB/hb_hair.py -- "$(cygpath -w $HH/$s)" "${NAME[$s]}" "$(cygpath -w $T)\\hero_base_hair.blend" 6000 "${CHAIN[$s]:--}" 2>&1 | grep -E "^HAIR (solid|fitted|swing|tie|done)|Traceback|Error"
    done ;;
esac
