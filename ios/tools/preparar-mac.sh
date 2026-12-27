#!/bin/bash
# Deixa o projeto pronto para abrir no Xcode e jogar no próprio iPhone, sem conta paga. Passo a passo em ios/TESTE-NO-IPHONE.md.
set -euo pipefail
cd "$(dirname "$0")/../.."
falta() { echo "Falta: $1" >&2; exit 1; }
[ "$(uname)" = Darwin ] || falta "um Mac. O Xcode só existe para Mac."
command -v xcodebuild > /dev/null || falta "o Xcode 26, da App Store"
xcodebuild -version > /dev/null 2>&1 || falta "abrir o Xcode uma vez e aceitar os termos dele"
command -v node > /dev/null || falta "o Node 24, de nodejs.org"
echo "== Modelos privados"
node ios/tools/gerar-projeto.mjs --modelos || falta "a pasta ios/PrivateAssets certa. Copie de novo a pasta inteira do PC de Alex, no lugar desta (o guia diz qual é). Sem ela o jogo não abre, ou abre sem gente."
xcrun metal --version > /dev/null 2>&1 || xcodebuild -downloadComponent MetalToolchain
echo "== Cenários (alguns minutos na primeira vez)"
[ -d node_modules ] || npm ci --ignore-scripts --no-audit --no-fund
for a in cenario galileia templo; do [ -s "ios/Assets/$a.bin" ] || node "ios/tools/assar-$a.mjs"; done
echo "== Conferência do projeto"
node ios/tools/gerar-projeto.mjs --conferir
echo "Tudo pronto. No Xcode, escolha a equipe, escolha o iPhone e aperte o botão de tocar."
open ios/GrandTestament.xcodeproj
