# Jogar no seu iPhone, com um Mac e sem conta paga

Serve para testar no próprio aparelho. Para mandar a outras pessoas, use o [TestFlight](TESTFLIGHT.md).
**Ninguém fez este caminho ainda:** o jogo compila para iPhone no Mac do GitHub, mas nunca foi aberto num aparelho.

## O que é preciso

- iPhone com iOS 17 ou mais novo (XR, XS ou posterior) e o cabo.
- Mac com o Xcode 26 (App Store) e o Node 24 (nodejs.org), e uns 30 GB livres.
- Um Apple ID comum. A Apple deixa [testar no próprio aparelho sem pagar](https://developer.apple.com/support/compare-memberships); o app deixa de abrir depois de
  7 dias, e basta instalar de novo.
- A pasta dos modelos privados, levada do PC de Alex por pendrive ou nuvem particular. Ela não está no GitHub e não deve ir para lá.
  O PC tem várias cópias dela, e quase todas são antigas. A certa é só esta:
  `D:\BentoLabs\01-Projetos\grand-testament-adventure\.claude\worktrees\ios-nativo-swift-250a68\ios\PrivateAssets`

## No Mac

```sh
git clone https://github.com/alexpiraginet-bot/-grand-testament-adventure.git grand-testament
cd grand-testament
git checkout claude/ios-nativo-swift-250a68
# agora copie a pasta PrivateAssets para dentro de ios/, no lugar da que está lá
bash ios/tools/preparar-mac.sh
```

O último comando confere os 79 modelos, um por um. Se ele parar e listar arquivos, a cópia veio incompleta ou da pasta errada: copie de novo a pasta inteira e
repita o comando. Vale a pena esperar por "Tudo pronto": cada tipo de iPhone usa outro arquivo, e um modelo errado só apareceria com o jogo já no aparelho.

O projeto abre no Xcode. Então:

1. *Xcode › Settings › Accounts*: entre com o seu Apple ID.
2. Clique em *GrandTestament* no alto da lista da esquerda, no alvo *GrandTestament*, aba *Signing & Capabilities*. Em *Team*, escolha o seu nome (*Personal Team*).
   Em *Bundle Identifier*, acrescente `.teste` no fim: assim o nome definitivo fica livre para a loja.
3. Ligue o iPhone no cabo e aceite *Confiar neste computador*.
4. No iPhone, *Ajustes › Privacidade e Segurança › Modo do Desenvolvedor*: ligue. Ele reinicia.
5. No alto do Xcode, escolha o seu iPhone e aperte ▶. A primeira vez demora.
6. Se o iPhone disser que o desenvolvedor não é confiável: *Ajustes › Geral › VPN e Gerenciamento de Dispositivo*, toque no seu Apple ID e em *Confiar*. Aperte ▶ de novo.

Depois da instalação o cabo não é mais preciso.

## O que mais ajuda contar

- Modelo do iPhone e versão do iOS.
- Abriu? Quanto tempo levou até o jogo aparecer?
- Está fluido andando na rua cheia de Cafarnaum, correndo e na chuva? Esquentou? Quanto da bateria foi em dez minutos?
- O direcional e os botões respondem bem ao dedo? Algum está pequeno ou longe?
- O som sai, e está no volume certo?
- Onde travou, fechou sozinho ou não deixou seguir a missão. Uma gravação de tela vale mais que qualquer descrição.
