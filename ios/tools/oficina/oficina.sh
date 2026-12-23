#!/bin/bash
# Makes every piece again (about five minutes, CPU only). oficina.sh [folder for the parts and sheets] [part …]
set -e
cd "$(dirname "$0")/../../.."
B="${BLENDER:-/c/Program Files/Blender Foundation/Blender 5.2/blender.exe}"; T="${1:-${TMPDIR:-/tmp}/oficina}"; shift || true
mkdir -p "$T"; command -v cygpath > /dev/null && T="$(cygpath -m "$T")"
run() { "$B" -b --factory-startup --python-exit-code 1 -P "ios/tools/oficina/$1.py" -- "${@:2}"; }
for part in ${@:-toldos sacos redes pedras madeiras}; do run "$part" "$T" | grep PECA; done
run exportar "$T" ios/Dados/oficina | grep -v '^Blender\|^$'
