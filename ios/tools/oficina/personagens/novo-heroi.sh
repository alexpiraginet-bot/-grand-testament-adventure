#!/bin/bash
# A finished figure from ONE sculpted body in A-pose: skeleton, weights, eyes, cloth, clips and three levels. The script finds belt, hem, veil, mantle, joints and face itself;
# it works for short, tall, stout and bald people, for a dress to the ankle and a tunic to the knee, with and without a mantle.
#   novo-heroi.sh MESH.glb NAME [--altura 1.62] [--figura simao] [--saida FOLDER] [--desde preparar|niveis|assar|montar] [--fios 10] [--rua]
# --altura   height of the person in metres (1.78 when left out)
# --figura   name of the files that come out (NAME when left out); keeps the 65 joints of the hero, so it also makes the disciples
# --rua      makes a resident of the street instead: 31 joints and the .mesh format, in ios/oficina-privada/pessoas/FIGURE
# --desde    begins at a later step, with what is already in the workshop folder
# CPU only. Everything it makes is private and stays below ios/oficina-privada (ignored by Git, never part of the app).
set -e
cd "$(dirname "$0")/../../../.."
B="${BLENDER:-/c/Program Files/Blender Foundation/Blender 5.2/blender.exe}"; here="$PWD"; command -v cygpath > /dev/null && here="$(cygpath -m "$PWD")"
[ $# -ge 2 ] || { sed -n '2,10p' "$0"; exit 2; }
mesh="$1"; name="$2"; shift 2; height=1.78; who="$name"; out=""; first=preparar; threads=10; steps="preparar niveis assar montar"; private="$here/ios/oficina-privada"; work="$private/novo/oficina"
while [ $# -gt 0 ]; do case "$1" in
  --altura) height="$2"; shift 2;; --figura) who="$2"; shift 2;; --saida) out="$2"; shift 2;; --desde) first="$2"; shift 2;; --fios) threads="$2"; shift 2;; --oficina) work="$2"; shift 2;;
  --rua) steps="preparar rua"; shift;; *) echo "Não conheço a opção $1"; exit 2;; esac; done
[ -f "$mesh" ] || { echo "Não encontrei $mesh"; exit 1; }
[[ " $steps " == *" $first "* ]] || { echo "Não há etapa $first; há: $steps"; exit 2; }
if [[ $steps == *rua ]]; then out="${out:-$private/pessoas}"; else out="${out:-$private/novo}"; fi
mkdir -p "$work/tmp" "$out"; export TMP="$work/tmp" TEMP="$work/tmp" TMPDIR="$work/tmp"   # Blender writes large tiles there
run() { local log="$work/$name-$1${tag:+-$tag}.log"; echo "== $name $1 $tag"; "$B" -b --factory-startup -t "$threads" --python-exit-code 1 -P "ios/tools/oficina/personagens/$1.py" -- "${@:2}" > "$log" 2>&1 || { tail -20 "$log"; exit 1; }; grep -aE "^[A-ZÍÃÕÇÉ]{4,}" "$log" | grep -avE "^(PASSO|TEMPO)" || true; }
go=0; for step in $steps; do
  [ "$step" = "$first" ] && go=1; [ $go = 1 ] || continue; tag=
  case $step in
    preparar) run preparar "$mesh" "$work" "$name" "$height";;
    niveis) run niveis "$work" "$name";;
    assar) for tag in longe medio perto; do run assar_nivel "$work" "$name" $tag; done;;
    montar) run montar "$work" "$name" "$out" "$who";;
    rua) run rua "$work" "$name" "$out" "$who";;
  esac
done
