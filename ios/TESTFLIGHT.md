# Do repositório ao TestFlight

O projeto está preparado, o identificador `app.grandtestament.adventure` está registrado e a ficha do app existe no App Store Connect. Em
27/12/2026 o Mac de Alex, com o Xcode 27.3, montou o arquivo da versão Loja sem assinatura, com os 79 modelos conferidos. **Assinar e enviar
ainda não foi feito.** O commit `0deb91e` não pode ser enviado: fecha ao reabrir um jogo salvo no cais.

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

## Provas que nenhuma versão pula

Cada linha nasceu de uma falha real de 27/12/2026. Uma versão só recebe assinatura quando todas passam no mesmo commit.

| Falha que aconteceu | Prova | Onde |
| --- | --- | --- |
| Jogo salvo no cais fechava ao abrir, para sempre | `FirstFrameTests`: abre gravações em 14 lugares e pede a imagem antes do primeiro passo | testes do pacote |
| O mesmo, no app de verdade | chegar ao lago, fechar o app e abrir de novo; repetir com `-diagnostico-espera -diagnostico-em 32.9,320,2.4 -diagnostico-missao 1` | Mac |
| Tela preta em paredes vistas de quina e pontos sem número nas pessoas | `previa.sh pontos`: a descida e os lugares de `orcamento.json`, sem imagem escura nem ponto sem número | PC |
| A nuvem entre o filme e o jogo escurecia por 0,8 s | brilho médio da gravação: do fim do filme à nuvem do jogo, queda de no máximo 10 pontos em 255 | Mac |
| Cumprimentar um vizinho fechava o jogo; ele ficava preso em cantos | jogadores automáticos: as 18 missões até o fim, com interrupções, e `testSomebodyPressesWhateverIsThere` | testes e Mac |
| Uns 23 km de caminhada sem tocar em nada fechavam o jogo | `testBodiesComeAndGoWithoutAStep` | testes do pacote |
| Fechar o app logo depois da última pessoa de uma etapa deixava a missão sem fim; o jarro de uma encomenda travava etapas | `SavedAnywhereTests` | testes do pacote |
| Coisas arremessadas atravessavam o chão | `testThrownThingsStayAboveTheGround` | testes do pacote |
| Um teste "passou" sem o app ler a gravação | toda reabertura é provada com foto ou posição lida, na pasta do próprio app | Mac |
| Botões sobrepostos, letras cortadas, textos sem contraste, elementos sem nome | `AuditoriaTests`, nas letras normal e gigante, em pé e deitado. O contraste é medido na foto: abaixo de 4,5 para 1 reprova | Mac |
| Memória e triângulos que crescem sem ninguém notar | `previa.sh orcamento`, sem aumentar os limites para caber | PC |

Nenhuma delas substitui jogar num iPhone de verdade. Isso ainda não aconteceu.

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
