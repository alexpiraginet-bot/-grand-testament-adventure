#!/bin/bash
# A finished hero from ONE sculpted body in A-pose: skeleton, weights, eyes, cloth, clips and three levels. No setting by hand: the script finds belt, hem, joints and face itself.
# novo-heroi.sh MESH.glb NAME [FOLDER FOR THE GLB] [FIGURE] [first step: preparar niveis assar montar]
# About 40 minutes on ten threads, CPU only. Everything it makes is private and stays below ios/PrivateAssets (ignored by Git).
set -e
cd "$(dirname "$0")/../../../.."
B="${BLENDER:-/c/Program Files/Blender Foundation/Blender 5.2/blender.exe}"; here="$PWD"; command -v cygpath > /dev/null && here="$(cygpath -m "$PWD")"
mesh="$1"; name="$2"; out="${3:-$here/ios/PrivateAssets/novo}"; who="${4:-heroi}"; first="${5:-preparar}"; work="$here/ios/PrivateAssets/novo/oficina"; mkdir -p "$work/tmp" "$out"
export TMP="$work/tmp" TEMP="$work/tmp" TMPDIR="$work/tmp"   # Blender writes large tiles there
run() { echo "== $1 ${*:4}"; "$B" -b --factory-startup -t 10 --python-exit-code 1 -P "ios/tools/oficina/personagens/$1.py" -- "${@:2}" > "$work/$name-$1.log" 2>&1 || { tail -20 "$work/$name-$1.log"; exit 1; }; grep -aE "^[A-ZÍÃÕÇÉ]{4,}" "$work/$name-$1.log" | grep -avE "^(PASSO|TEMPO)" || true; }
go=0; for step in preparar niveis assar montar; do
  [ "$step" = "$first" ] && go=1; [ $go = 1 ] || continue
  case $step in
    preparar) run preparar "$mesh" "$work" "$name" 1.78;;
    niveis) run niveis "$work" "$name";;
    assar) for level in longe medio perto; do run assar_nivel "$work" "$name" $level; done;;
    montar) run montar "$work" "$name" "$out" "$who";;
  esac
done
