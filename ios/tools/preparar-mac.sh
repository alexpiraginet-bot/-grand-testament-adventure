#!/bin/bash
# Deixa o projeto pronto para abrir no Xcode e jogar no próprio iPhone, sem conta paga. Passo a passo em ios/TESTE-NO-IPHONE.md.
#   bash ios/tools/preparar-mac.sh               prepara e abre o Xcode
#   bash ios/tools/preparar-mac.sh --atualizar   antes disso, busca a versão nova
set -euo pipefail
cd "$(dirname "$0")/../.."
falta() { echo "Falta: $1" >&2; exit 1; }
projeto=ios/GrandTestament.xcodeproj equipe=ios/Equipe.xcconfig
# O Xcode grava a equipe escolhida dentro do projeto, e então o Git recusa a versão nova. A equipe passa para o arquivo que o Git ignora.
guardar_equipe() {
  local codigo
  mkdir -p ios/build
  cp "$projeto/project.pbxproj" ios/build/projeto-do-xcode.pbxproj
  codigo=$(grep -m1 -oE 'DEVELOPMENT_TEAM = "?[A-Z0-9]{10}' "$projeto/project.pbxproj" | grep -oE '[A-Z0-9]{10}$' || true)
  [ -n "$codigo" ] || return 0
  { sed '/^ *DEVELOPMENT_TEAM *=/d' "$equipe"; echo "DEVELOPMENT_TEAM = $codigo"; } > "$equipe.novo"
  mv "$equipe.novo" "$equipe"
}
[ "$(uname)" = Darwin ] || falta "um Mac. O Xcode só existe para Mac."
[ -f "$equipe" ] || echo 'SUFIXO = .teste' > "$equipe"
if [ "${1:-}" = --atualizar ]; then
  git diff --quiet -- "$projeto" || guardar_equipe
  git checkout -q -- "$projeto" ios/PrivateAssets
  git pull --ff-only || falta "resolver o que o Git disse acima. Nada foi perdido: mande essa mensagem ao Claude."
  exec bash ios/tools/preparar-mac.sh
fi
# O macOS tem sempre um xcodebuild de enfeite, mesmo sem o Xcode, e o primeiro uso do git pode deixar escolhidas só as ferramentas de linha de comando.
if ! resposta=$(xcodebuild -version 2>&1); then
  echo "$resposta" >&2
  xcode=$(ls -d /Applications/Xcode*.app 2> /dev/null | head -1 || true)
  [ -n "$xcode" ] || falta "o Xcode 26 ou mais novo, da App Store. Instale, abra uma vez, aceite os termos e rode este comando de novo."
  case "$(xcode-select -p 2> /dev/null || true)" in
    *.app/*) falta "abrir o Xcode uma vez e aceitar os termos dele. Se já fez isso, a mensagem acima diz o que ele quer." ;;
    *) falta "dizer ao Mac que use o Xcode. Cole esta linha, dê a senha do Mac e rode este comando de novo: sudo xcode-select -s '$xcode'" ;;
  esac
fi
command -v node > /dev/null || falta "o Node 24, de nodejs.org"
echo "== Modelos privados"
node ios/tools/gerar-projeto.mjs --modelos || falta "a pasta ios/PrivateAssets certa. Copie de novo a pasta inteira do PC de Alex, no lugar desta (o guia diz qual é). Sem ela o jogo não abre, ou abre sem gente."
xcrun metal --version > /dev/null 2>&1 || xcodebuild -downloadComponent MetalToolchain
# O Xcode baixa a plataforma do iPhone à parte. Sem ela o botão de tocar não compila, e só a lista de destinos conta isso: o SDK aparece mesmo assim.
destinos=$(xcodebuild -project "$projeto" -scheme GrandTestament -showdestinations 2>&1 || true)
case "$destinos" in *"is not installed"*)
  echo "== Plataforma iOS do Xcode (vários GB, só na primeira vez)"
  xcodebuild -downloadPlatform iOS || falta "a plataforma iOS. No Xcode: Settings, Components, iOS, Get." ;;
esac
echo "== Cenários (alguns minutos na primeira vez)"
[ -d node_modules ] || npm ci --ignore-scripts --no-audit --no-fund
for a in cenario galileia templo; do [ -s "ios/Assets/$a.bin" ] || node "ios/tools/assar-$a.mjs"; done
echo "== Conferência do projeto"
node ios/tools/gerar-projeto.mjs --conferir > /dev/null 2>&1 || { guardar_equipe; node ios/tools/gerar-projeto.mjs; }
if grep -q '^ *DEVELOPMENT_TEAM *= *[A-Z0-9]' "$equipe"; then echo "Tudo pronto. No Xcode, escolha o iPhone e aperte o botão de tocar."
else echo "Tudo pronto. No Xcode, escolha a equipe, escolha o iPhone e aperte o botão de tocar."; fi
open ios/GrandTestament.xcodeproj
