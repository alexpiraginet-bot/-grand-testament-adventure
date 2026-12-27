# Do repositório ao TestFlight

O projeto está preparado, o identificador `app.grandtestament.adventure` está registrado e a ficha do app existe no App Store Connect. Em
27/12/2026 o Mac de Alex, com o Xcode 27.3, montou o arquivo da versão Loja sem assinatura, com os 79 modelos conferidos. **Assinar e enviar
ainda não foi feito.**

## Duas versões, e qual vai para onde

| Versão | Comando | Para onde | Diferença |
| --- | --- | --- | --- |
| TestFlight | `testflight.sh` | testadores | Ajustes traz "Mostrar medidas" |
| Loja | `testflight.sh --loja`, ou Product > Archive no Xcode | revisão da App Store | sem "Mostrar medidas", nem o texto dentro do app |

As duas chegam à mesma lista no App Store Connect. **Só um número enviado com `--loja` pode ser escolhido para a revisão da App Store**, porque a
regra 2.1 não aceita recurso de teste. Por isso a separação é feita na compilação: a revisão da Apple roda num ambiente parecido com o do
TestFlight, e uma checagem ao abrir o jogo não saberia distinguir os dois.

O jogo custará R$ 9,90 para baixar, com tudo incluído, por decisão de Alex. Não há compra dentro do app nem código para isso. O preço é
escolhido na ficha do App Store Connect e exige o contrato de apps pagos aceito pelo dono da conta.

## O que Alex precisa ter

1. **Conta no Apple Developer Program, paga e ativa.** Criar, pagar e aceitar os contratos é com o dono da conta.
2. **A ficha do app no App Store Connect** (Apps > + > Novo app): plataforma iOS, nome, idioma português do Brasil, identificador
   `app.grandtestament.adventure` e um SKU qualquer.
3. **Um Mac** com o Xcode 26 aberto uma vez com essa conta (Xcode > Ajustes > Contas) e com o Node 24.
4. **A pasta `ios/PrivateAssets`** deste PC, levada por pendrive ou nuvem particular. São os corpos de Jesus, dos discípulos, do povo e dos animais:
   15 arquivos `.glb` na raiz (54 MB) e 8 pastas em `pessoas/`, com 64 arquivos (22 MB). Copie a pasta inteira.
   Eles não vão para o GitHub. O projeto confere o SHA-256 de cada um e recusa a compilação se algum faltar ou sobrar.

## No Mac

```sh
git clone https://github.com/alexpiraginet-bot/-grand-testament-adventure.git grand-testament
cd grand-testament
git checkout claude/ios-nativo-swift-250a68
# copiar PrivateAssets para ios/PrivateAssets
echo "DEVELOPMENT_TEAM = SEUCODIGO1" > ios/Equipe.xcconfig
bash ios/tools/testflight.sh            # monta e assina, sem enviar
bash ios/tools/testflight.sh --enviar   # envia ao App Store Connect
```

O código da equipe tem dez letras e números e está em developer.apple.com > Membership. `Equipe.xcconfig` fica fora do Git.

## Depois do envio

- **Testadores internos** (pessoas da equipe no App Store Connect) recebem o app assim que a Apple termina de processar, sem revisão.
- **Testadores externos** só depois de uma revisão da Apple para o TestFlight. Ela pede uma descrição do teste e um contato.
- A política de privacidade está em <https://wellproapp.com/privacidade/jogo>, com link em Ajustes. O endereço fica em `Support.privacyPolicy`, em
  [`App/Credits.swift`](App/Credits.swift). A mesma página vai no campo de privacidade da ficha, e a de ajuda, <https://wellproapp.com/suporte/jogo>, no de suporte.
- O contato de suporte em Ajustes é contato@wellproapp.com, na mesma parte do código.

## O que ninguém mediu ainda

O app nunca rodou num iPhone. Velocidade, calor, memória, toque na mão e som precisam do aparelho. No Mac do GitHub ele roda no simulador, sem
os corpos privados.

## Texto para "O que testar"

> Caminhe com Jesus por Cafarnaum e pela margem do lago da Galileia. Chame os pescadores, converse com o povo, cure quem sofre pelo caminho,
> jogue as missões do Evangelho de Marcos na ordem que quiser e volte para dormir em casa. Conte se alguma missão não termina, se o
> jogo travou, esquentou o aparelho ou ficou lento, em que lugar, e qual é o seu iPhone. Citações da Bíblia Livre aparecem com a referência;
> falas criadas para o jogo aparecem como "Narrativa do jogo".
