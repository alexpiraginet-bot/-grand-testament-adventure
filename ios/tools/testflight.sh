#!/bin/bash
# Monta no Mac o app assinado para o TestFlight. Sem "--enviar" nada sai deste computador: o resultado é um .ipa em ios/build.
#   bash ios/tools/testflight.sh            confere, compila, assina e exporta
#   bash ios/tools/testflight.sh --enviar   o mesmo, e envia ao App Store Connect da conta que está no Xcode
#   junto de --loja                         monta a versão para a revisão da App Store, sem "Mostrar medidas"
# Precisa de: Xcode com a conta paga da Apple, Node 24, ios/Equipe.xcconfig e a pasta ios/PrivateAssets, que não estão no repositório.
set -euo pipefail
cd "$(dirname "$0")/../.."
falta() { echo "Falta: $1" >&2; exit 1; }
enviar=export versao=TestFlight
for a in "$@"; do
  case "$a" in
    --enviar) enviar=upload ;;
    --loja) versao=Loja ;;
    *) falta "uma opção conhecida: --enviar ou --loja, não $a" ;;
  esac
done

[ "$(uname)" = Darwin ] || falta "um Mac. A Apple só assina apps pelo Xcode."
command -v xcodebuild > /dev/null || falta "o Xcode"
command -v node > /dev/null || falta "o Node 24"
equipe=$(sed -n 's/^ *DEVELOPMENT_TEAM *= *\([A-Z0-9]\{10\}\).*/\1/p' ios/Equipe.xcconfig 2> /dev/null || true)
[ -n "$equipe" ] || falta "ios/Equipe.xcconfig com a linha DEVELOPMENT_TEAM = código de dez letras e números da sua equipe"
[ -z "$(git status --porcelain --untracked-files=no)" ] || falta "gravar as mudanças: o app enviado tem de ser o de um commit"

echo "== Cenários"
[ -d node_modules ] || npm ci --ignore-scripts --no-audit --no-fund
for a in cenario galileia templo; do [ -s "ios/Assets/$a.bin" ] || node "ios/tools/assar-$a.mjs"; done
node ios/tools/gerar-projeto.mjs --conferir

# Cada envio pede um número maior que o anterior: dia e minuto do dia, em UTC.
numero=$(date -u +%Y%m%d).$((10#$(date -u +%H) * 60 + 10#$(date -u +%M))) saida="ios/build/$(git rev-parse --short HEAD)-$versao"
# Um app de uma tentativa anterior nunca passa pelo desta.
rm -rf "$saida"
mkdir -p "$saida"
echo "== App assinado, versão $versao, número $numero"
xcodebuild archive -project ios/GrandTestament.xcodeproj -scheme GrandTestament -configuration "$versao" -destination 'generic/platform=iOS' \
  -archivePath "$saida/GrandTestament.xcarchive" -allowProvisioningUpdates CURRENT_PROJECT_VERSION="$numero" | tee "$saida/archive.log" | grep -E "error:|warning: .*(sign|provision)|ARCHIVE" || true
app="$saida/GrandTestament.xcarchive/Products/Applications/GrandTestament.app"
[ -d "$app" ] || { echo "Não compilou. Veja $saida/archive.log" >&2; exit 1; }

echo "== Conferência do app"
codesign --verify --deep --strict "$app"
[ -s "$app/PrivacyInfo.xcprivacy" ] || falta "o manifesto de privacidade dentro do app"
[ "$(plutil -extract ITSAppUsesNonExemptEncryption raw "$app/Info.plist")" = false ] || falta "a resposta sobre criptografia dentro do app"
# O botão das medidas é só para testes: a versão da loja não pode conter nem o texto dele. A outra tem de conter, senão a busca não provaria nada.
programa="$app/$(plutil -extract CFBundleExecutable raw "$app/Info.plist")" medidas=nao
[ -s "$programa" ] || falta "o programa dentro do app"
grep -qa "quadros por segundo, tempo da placa" "$programa" && medidas=sim
case "$versao-$medidas" in
  Loja-sim) falta "tirar as medidas da versão da loja" ;;
  TestFlight-nao) falta "as medidas na versão do TestFlight" ;;
esac
du -sh "$app"

cat > "$saida/opcoes.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>$enviar</string>
  <key>teamID</key><string>$equipe</string>
  <key>signingStyle</key><string>automatic</string>
  <key>uploadSymbols</key><true/>
</dict></plist>
P
xcodebuild -exportArchive -archivePath "$saida/GrandTestament.xcarchive" -exportOptionsPlist "$saida/opcoes.plist" -exportPath "$saida" -allowProvisioningUpdates | tee "$saida/export.log" | tail -3
if [ "$enviar" = upload ]; then
  echo "Enviado: versão $versao. O número $numero aparece em App Store Connect > TestFlight depois do processamento da Apple."
else
  ls -lh "$saida"/*.ipa
  echo "Pronto e assinado; nada foi enviado. Para enviar: bash ios/tools/testflight.sh --enviar$([ "$versao" = Loja ] && echo " --loja")"
fi
