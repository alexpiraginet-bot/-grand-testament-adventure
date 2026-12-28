#!/bin/bash
# Linux: builds the app with the software card and takes one picture.   previa.sh montar | previa.sh foto PEDIDO.json PASTA | previa.sh orcamento [LUGAR...] | previa.sh pontos [LUGAR...]
export PATH=/opt/swift/usr/bin:/usr/bin:/bin LANG=C.UTF-8
here=$(cd "$(dirname "$0")" && pwd); ios=$(cd "$here/../.." && pwd); root=$(cd "$ios/.." && pwd); at=${PREVIA:-/root/build/previa}; export GTACORE=$ios/GTACore
if [ "$1" = montar ]; then
  mkdir -p $at/pkg/Sources/{SoftCard/include,Metal,SwiftUI,Previa} $at/imagens
  put() { cmp -s "$1" "$2" || cp "$1" "$2"; }   # keeps the date of what did not change, so that only the rest is compiled
  put $here/Package.swift $at/pkg/Package.swift; put $here/raster.cpp $at/pkg/Sources/SoftCard/raster.cpp; put $here/metal.hpp $at/pkg/Sources/SoftCard/metal.hpp; put $here/raster.h $at/pkg/Sources/SoftCard/include/raster.h
  put ${FUNCOES:-$at}/functions.h $at/pkg/Sources/SoftCard/functions.h; put $here/Metal.swift $at/pkg/Sources/Metal/Metal.swift; put $here/SwiftUI.swift $at/pkg/Sources/SwiftUI/SwiftUI.swift; put $here/Principal.swift $at/pkg/Sources/Previa/Principal.swift; put $here/Contagem.swift $at/pkg/Sources/Previa/Contagem.swift
  for f in $ios/App/*.swift; do n=$(basename $f); [ $n = GameView.swift ] && continue
    sed -E 's/^import (MetalKit|Accelerate|CoreGraphics|CryptoKit|ImageIO)$/import Metal/; s/^import (UIKit|AVFoundation|Observation)$/import SwiftUI/; s/^@main$//; s/@objc //; s/#selector\([a-zA-Z]*\)/Selector_/; s/NotificationCenter.default.addObserver\(self.*/_ = 0/
      s/static let isActive = withoutHero/static let isActive = true/; s/= withoutHero \? /= true ? /; s/withoutHero \&\& //' $f > $at/arranjado.swift; put $at/arranjado.swift $at/pkg/Sources/Previa/$n; done
  echo 'import Metal
import SwiftUI
struct WorldView: View { init(device: MTLDevice, label: String, thumbs: any Thumbs, renderer: @escaping @MainActor (MTKView) throws -> AnyObject, failed: @escaping (String) -> Void) {}; var body: some View { Spacer() } }' > /tmp/cola.swift; put /tmp/cola.swift $at/pkg/Sources/Previa/Cola.swift
  cd $at/pkg && swift build -c release -Xswiftc -enable-testing 2>&1 | grep -E "error|Compiling|Complete" | sed "s#$at/pkg/Sources/##" | tail -${LINHAS:-30}
  # The folder of the app: the same files, in the same places, as gerar-projeto.mjs puts in it.
  bin=$at/pkg/.build/release; app=$at/app; mkdir -p $app; cp -f $bin/Previa $app/ 2>/dev/null; cp -rf $bin/*.bundle $bin/*.resources $app/ 2>/dev/null
  grep -oE "\['[^']+', '(folder|file|text|text.json|image.png|audio.wav)'\]" $ios/tools/gerar-projeto.mjs | cut -d"'" -f2 | while read -r f; do ln -sfn "$(realpath $ios/$f)" $app/$(basename $f); done
  exit 0
fi
if [ "$1" = orcamento ]; then
  # Counts what each place of orcamento.json costs, and fails if one costs more than it may. VEZES places at a time.
  shift; o=$at/orcamento; rm -rf $o; mkdir -p $o
  python3 - $here/orcamento.json $o "$@" > $o/lista <<'P' || exit 1
import json, shlex, sys
places = json.load(open(sys.argv[1], encoding='utf8'))
unknown = set(sys.argv[3:]) - {p['nome'] for p in places}
if unknown: sys.exit('lugar desconhecido: ' + ', '.join(sorted(unknown)))
for p in places:
    if sys.argv[3:] and p['nome'] not in sys.argv[3:]: continue
    json.dump({**p['pedido'], 'nome': p['nome'], 'limites': p['limites'], 'contar': True}, open(f"{sys.argv[2]}/{p['nome']}.json", 'w'))
    open(f"{sys.argv[2]}/{p['nome']}.args", 'w', encoding='utf8').write(''.join(a + '\n' for a in shlex.split(p['argumentos'])))
    print(p['nome'])
P
  cd $at/app || exit 1
  while read -r n; do
    while [ $(jobs -rp | wc -l) -ge ${VEZES:-3} ]; do wait -n; done
    mapfile -t args < $o/$n.args
    (./Previa -imagens $at/imagens -foto $o/$n.json -saida $o "${args[@]}" > $o/$n.log 2>&1 < /dev/null; echo $? > $o/$n.fim) &
  done < $o/lista; wait
  bad=0
  while read -r n; do
    grep -q 'orçamento.* cabe' $o/$n.log && echo "$n $(grep -ho 'orçamento.*' $o/$n.log)"
    [ "$(cat $o/$n.fim)" = 0 ] && grep -q 'orçamento.* cabe' $o/$n.log || { echo "$n REPROVADO, saída $(cat $o/$n.fim): $(tail -1 $o/$n.log)"; bad=1; }
  done < $o/lista
  exit $bad
fi
if [ "$1" = pontos ]; then
  # No version goes out without this: the camera comes down from the clouds and stands at each place of orcamento.json, and no pixel may be without a number
  # and no picture black. Both happened on 27/12/2026 at walls seen edge-on.
  shift; o=$at/pontos; rm -rf $o; mkdir -p $o
  python3 - $here/orcamento.json $o "$@" > $o/lista <<'P' || exit 1
import json, shlex, sys
shots = [('descida', '-qualidade 2', {'segundos': 0, 'largura': 360, 'altura': 640, 'passo': 0.0208333, 'intervalo': 0.2708333, 'quadros': 43, 'zero': True, 'abertura': True})]
shots += [(p['nome'], '-diagnostico-sem-abertura ' + p['argumentos'], p['pedido']) for p in json.load(open(sys.argv[1], encoding='utf8')) if 'volta' not in p['pedido']]
unknown = set(sys.argv[3:]) - {s[0] for s in shots}
if unknown: sys.exit('lugar desconhecido: ' + ', '.join(sorted(unknown)))
for name, args, shot in shots:
    if sys.argv[3:] and name not in sys.argv[3:]: continue
    json.dump({**shot, 'nome': name}, open(f'{sys.argv[2]}/{name}.json', 'w'))
    open(f'{sys.argv[2]}/{name}.args', 'w', encoding='utf8').write(''.join(a + '\n' for a in shlex.split(args)))
    print(name)
P
  cd $at/app || exit 1
  while read -r n; do
    while [ $(jobs -rp | wc -l) -ge ${VEZES:-3} ]; do wait -n; done
    mapfile -t args < $o/$n.args; mkdir -p $o/$n
    (PREVIA_DEFEITOS=1 ./Previa -imagens $at/imagens -foto $o/$n.json -saida $o/$n "${args[@]}" > $o/$n.log 2>&1 < /dev/null; echo $? > $o/$n.fim) &
  done < $o/lista; wait
  python3 - $o <<'P'
import glob, sys
bad = 0
for name in open(sys.argv[1] + '/lista').read().split():
    log, end = open(f'{sys.argv[1]}/{name}.log', errors='replace').read(), open(f'{sys.argv[1]}/{name}.fim').read().strip()
    pictures = glob.glob(f'{sys.argv[1]}/{name}/*.bgra')
    # A night measures 9 and more of 255; a black picture 0.
    dark = [p for p in pictures if (lambda b: sum(b[1::4]) / max(1, len(b) // 4) < 2)(open(p, 'rb').read())]
    spoilt = log.count('defeito:')
    fine = end == '0' and pictures and not dark and not spoilt
    bad += not fine
    print(f"{name}: {len(pictures)} imagens, {spoilt} pontos sem número, {len(dark)} escuras" + ('' if fine else f' REPROVADO, saída {end}'))
sys.exit(1 if bad else 0)
P
  exit $?
fi
cd $at/app && ./Previa -imagens $at/imagens -foto "$2" -saida "$3"
