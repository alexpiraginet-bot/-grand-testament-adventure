# Jogar no seu iPhone, com um Mac e sem conta paga

Serve para testar no próprio aparelho. Para mandar a outras pessoas, use o [TestFlight](TESTFLIGHT.md).
**Ninguém fez este caminho ainda:** o jogo compila para iPhone no Mac do GitHub, mas nunca foi aberto num aparelho.

## O que é preciso

- iPhone com iOS 17 ou mais novo (XR, XS ou posterior) e o cabo.
- Mac com o Xcode 26 ou mais novo (App Store) e o Node 24 (nodejs.org), e uns 30 GB livres.
- Um Apple ID comum. A Apple deixa [testar no próprio aparelho sem pagar](https://developer.apple.com/support/compare-memberships); o app deixa de abrir depois de
  7 dias, e basta instalar de novo.
- A pasta dos modelos privados, levada do PC de Alex por pendrive ou nuvem particular. Ela não está no GitHub e não deve ir para lá.
  O PC tem várias cópias dela, e quase todas são antigas. A certa é só esta:
  `D:\BentoLabs\01-Projetos\grand-testament-adventure\.claude\worktrees\ios-nativo-swift-250a68\ios\PrivateAssets`

## No Mac

Primeiro instale o Xcode, **abra uma vez** e aceite os termos dele. Se ele perguntar o que baixar, marque *iOS*: são vários GB. (Mais tarde isso fica em
*Xcode › Settings › Components › iOS*.) O Xcode precisa ser tão novo quanto o iOS do aparelho: se o iPhone estiver mais novo, atualize o Xcode antes.

Só depois abra o Terminal e cole, linha por linha:

```sh
git clone https://github.com/alexpiraginet-bot/-grand-testament-adventure.git grand-testament
cd grand-testament
git checkout claude/ios-nativo-swift-250a68
# agora copie a pasta PrivateAssets para dentro de ios/, no lugar da que está lá
bash ios/tools/preparar-mac.sh
```

Se o último comando parar, ele diz o que falta. Resolva e repita só essa linha. Se ele listar arquivos, a cópia dos modelos veio incompleta ou da pasta
errada: copie de novo a pasta inteira. Espere pelo "Tudo pronto": cada tipo de iPhone usa outro arquivo, e um modelo errado só apareceria com o jogo já no
aparelho.

O projeto abre no Xcode. Então:

1. *Xcode › Settings › Accounts*: entre com o seu Apple ID.
2. Clique em *GrandTestament* no alto da lista da esquerda, no alvo *GrandTestament*, aba *Signing & Capabilities*. Em *Team*, escolha o seu nome (*Personal Team*).
   O *Bundle Identifier* já termina em `.teste`, para o nome definitivo ficar livre para a loja. Não mexa nele. Se o Xcode disser que esse nome não está
   disponível, troque `.teste` por outra palavra (por exemplo `.teste2`) no arquivo `ios/Equipe.xcconfig`.
3. Ligue o iPhone no cabo e aceite *Confiar neste computador*.
4. No iPhone, *Ajustes › Privacidade e Segurança › Modo do Desenvolvedor*: ligue. Ele reinicia.
5. No alto do Xcode, escolha o seu iPhone e aperte ▶. A primeira vez demora.
6. Se o iPhone disser que o desenvolvedor não é confiável: *Ajustes › Geral › VPN e Gerenciamento de Dispositivo*, toque no seu Apple ID e em *Confiar*. Aperte ▶ de novo.

Depois da instalação o cabo não é mais preciso.

## Atualizar ou instalar de novo

Quando houver versão nova, na pasta `grand-testament`:

```sh
bash ios/tools/preparar-mac.sh --atualizar
```

Use esse comando no lugar de `git pull`: o Xcode grava a sua equipe dentro do projeto, e o `git pull` sozinho pode recusar a versão nova por causa disso. O comando
guarda a equipe em `ios/Equipe.xcconfig`, que nunca vai para o GitHub, busca a versão nova e confere tudo outra vez. Depois, aperte ▶. Se ele listar modelos, copie de novo
a pasta `PrivateAssets` do PC.

Quando os 7 dias da conta gratuita acabarem, basta ligar o cabo, abrir o projeto e apertar ▶. **Não apague o app do iPhone antes:** apagar leva o progresso junto; instalar por
cima, não.

## Ver os números na tela

Ajuda muito na primeira vez. No Xcode: *Product › Scheme › Edit Scheme…*, à esquerda *Run*, aba *Arguments*, marque `-medir`, feche e aperte ▶.
Embaixo, na tela do jogo, aparecem duas linhas pequenas: quadros por segundo e tempo da placa; e quantos MB ainda estão livres para o jogo, com o calor do
aparelho (frio, morno, quente, crítico). Tire uma foto da tela logo ao abrir e outra depois de dez minutos passeando por mais de uma cidade.
Se os MB livres caírem para perto de zero, o iOS fecha o jogo sem aviso: é isso que ainda não sabemos.

Sem o Xcode, e também na versão do TestFlight: no jogo, abra *Ajustes* e ligue *Mostrar medidas*. São as mesmas duas linhas.

## O que mais ajuda contar

- Modelo do iPhone e versão do iOS.
- Abriu? Quanto tempo levou até o jogo aparecer?
- Está fluido andando na rua cheia de Cafarnaum, correndo e na chuva? Esquentou? Quanto da bateria foi em dez minutos?
- O direcional e os botões respondem bem ao dedo? Algum está pequeno ou longe?
- O som sai, e está no volume certo?
- Onde travou, fechou sozinho ou não deixou seguir a missão. Uma gravação de tela vale mais que qualquer descrição.
