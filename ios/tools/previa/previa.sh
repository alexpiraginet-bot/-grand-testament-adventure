#!/bin/bash
# Linux: builds the app with the software card and takes one picture.   previa.sh montar | previa.sh foto PEDIDO.json PASTA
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
  cd $at/pkg && swift build -c release 2>&1 | grep -E "error|Compiling|Complete" | sed "s#$at/pkg/Sources/##" | tail -${LINHAS:-30}
  # The folder of the app: the same files, in the same places, as gerar-projeto.mjs puts in it.
  bin=$at/pkg/.build/release; app=$at/app; mkdir -p $app; cp -f $bin/Previa $app/ 2>/dev/null; cp -rf $bin/*.bundle $bin/*.resources $app/ 2>/dev/null
  grep -oE "\['[^']+', '(folder|file|text|text.json|image.png|audio.wav)'\]" $ios/tools/gerar-projeto.mjs | cut -d"'" -f2 | while read -r f; do ln -sfn "$(realpath $ios/$f)" $app/$(basename $f); done
  exit 0
fi
cd $at/app && ./Previa -imagens $at/imagens -foto "$2" -saida "$3"
