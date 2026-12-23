#!/bin/bash
# Makes every soft piece again (CPU only, 10 threads). moveis.sh [folder for the parts] [part …]
set -e
cd "$(dirname "$0")/../../../.."
B="${BLENDER:-/c/Program Files/Blender Foundation/Blender 5.2/blender.exe}"; T="${1:-${TMPDIR:-/tmp}/moveis}"; shift || true
mkdir -p "$T"; command -v cygpath > /dev/null && T="$(cygpath -m "$T")"
run() { "$B" -b --factory-startup -t 10 --python-exit-code 1 -P "ios/tools/oficina/moveis/$1.py" -- "${@:2}" > "$T/$1.log" 2>&1 || { grep -v '^Blender\|^$' "$T/$1.log" | tail -20; exit 1; }; }
for part in ${@:-rede toldo saco corda}; do run "$part" "$T"; grep 'AJUSTE\|CORDA' "$T/$part.log"; done
run exportar_moveis "$T" "${DADOS:-ios/Dados/oficina}"; grep ' v \|TOTAL' "$T/exportar_moveis.log"
