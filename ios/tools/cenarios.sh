#!/bin/bash
# Faz os cenários que o Git não guarda (ios/Assets), e de novo sempre que a fonte deles muda. Quem chama é preparar-mac.sh ou testflight.sh.
set -euo pipefail
cd "$(dirname "$0")/../.."
fontes=(src public ios/tools/cenario ios/tools/assar-cenario.mjs ios/tools/assar-galileia.mjs ios/tools/assar-templo.mjs ios/tools/gerar-galileia.mjs
  ios/tools/gerar-ruas.mjs ios/Dados/galileia.json ios/Dados/ruas.json ios/Dados/oficina ios/GTACore/Sources/GTACore/Resources/objetos.json package-lock.json)
# O que o Git guarda e o que ainda não foi gravado nele. A marca só é escrita no fim: um trabalho interrompido recomeça.
soma() { { git ls-files -s -- "$@"; git diff -- "$@"; } | shasum -a 256 | cut -c1-64; }
tem() { [ "$(cat "$1" 2> /dev/null || true)" = "$2" ]; }

agora=$(soma package-lock.json)
tem node_modules/.fontes "$agora" || { npm ci --ignore-scripts --no-audit --no-fund; echo "$agora" > node_modules/.fontes; }

node ios/tools/cenario/fontes.mjs "${fontes[@]}" > /dev/null
agora=$(soma "${fontes[@]}")
if tem ios/Assets/.fontes "$agora" && [ -s ios/Assets/cenario.bin ] && [ -s ios/Assets/galileia.bin ] && [ -s ios/Assets/templo.bin ]; then exit 0; fi
rm -f ios/Assets/.fontes
for a in cenario galileia templo; do node "ios/tools/assar-$a.mjs"; done
# O primeiro gerador também grava a referência dos testes. Com a fonte igual à do Git, só muda o arredondamento do processador, e isso faria o Git recusar a próxima versão.
if git diff --quiet HEAD -- "${fontes[@]}"; then git checkout -q -- ios/GTACore/Tests/GTACoreTests/Fixtures/cover.json; fi
echo "$agora" > ios/Assets/.fontes
