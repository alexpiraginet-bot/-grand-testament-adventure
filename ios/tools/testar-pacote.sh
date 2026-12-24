#!/bin/bash
# testar-pacote.sh [side by side] [scratch folder]: every test of the package, from an optimised build. The app goes to the iPhone optimised, and the compiler
# makes mistakes there that a debug build never shows. Each class is a process of its own.
set -o pipefail
cd "$(dirname "$0")/../GTACore" || exit 1
p=${1:-4}; out=$(mktemp -d); export out
build=(swift build -c release --scratch-path "${2:-.build}")
"${build[@]}" --build-tests -Xswiftc -enable-testing > "$out/build.txt" 2>&1 || {
  grep -E "error:" "$out/build.txt" | sort -u | head -9 | cut -c1-900 | sed 's/^/::error::/'; tail -20 "$out/build.txt"; exit 1; }
tail -1 "$out/build.txt"
bin=$("${build[@]}" --show-bin-path)
if [ -x "$bin/GTACoreTests-test-runner" ]; then run="$bin/GTACoreTests-test-runner --testing-library xctest GTACoreTests."; last=""
else bundle=$(ls -d "$bin"/*.xctest | head -1); [ -e "$bundle" ] || { echo "::error::sem pacote de testes em $bin"; ls "$bin"; exit 1; }; run="xcrun xctest -XCTest GTACoreTests."; last="$bundle"; fi
export run last
one() { s=$(date +%s); $run$1 $last > "$out/$1.log" 2>&1; r=$?
  echo "$1 $(grep -acE '^Test Case.*passed' "$out/$1.log") $(grep -acE '^Test Case.*failed' "$out/$1.log") $(grep -acE '^Test Case.*skipped' "$out/$1.log") $r $(($(date +%s) - s))" >> "$out/soma.txt"
  [ $r = 0 ] || { echo "== $1"; grep -aE "error:|Fatal|crash" "$out/$1.log" | sort -u | head -9 | cut -c1-600 | sed 's/^/::error::/'; [ -s "$out/$1.log" ] && tail -3 "$out/$1.log"; }; }
export -f one
grep -hoE "^final class [A-Za-z0-9]+: XCTestCase" Tests/GTACoreTests/*.swift | awk '{print $3}' | tr -d : | sort -u | xargs -P "$p" -I{} bash -c 'one {}'
sort -k6 -nr "$out/soma.txt" | head -6 | awk '{printf "%s %ss · ", $1, $6}'; echo
awk '{n++; a+=$2; b+=$3; c+=$4; if ($5) r++} END {printf "::notice title=Testes do pacote::%d classes, %d testes passaram, %d falharam, %d pulados, %d classes com erro (código otimizado)\n", n, a, b, c, r; exit r > 0 || a == 0}' "$out/soma.txt"
