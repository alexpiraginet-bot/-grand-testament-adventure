# Grand Testament Adventure para iPhone

Versão nativa em Swift e Metal. O primeiro episódio e a Galileia aberta já estão no código. Decisões e etapas em
[`PLANO.md`](PLANO.md); destino de cada módulo da web em [`MAPA-MODULOS.md`](MAPA-MODULOS.md).

## Situação em 27/12/2026

| Item | Estado |
| --- | --- |
| Lógica em Swift | 871 testes aprovados e 1 reprovado por 0,02% (volta da saia), em 157 classes, e 9 que só rodam a pedido ou no macOS (28/12/2026, com a luz e os gestos) no WSL, em código otimizado e com as malhas privadas. No macOS, a última execução registrada no diário é a do commit `b5df048`: 558 aprovados, 53 pulados por falta das malhas, nenhuma falha |
| Porte comparado com o TypeScript | vila, corpo, poço, telhados, animais, barcos, Templo e região conferem com os números do original |
| Abertura | um filme de 55,7 s conta Lucas, Mateus e Marcos do nascimento ao lago, com versículos da Bíblia Livre; a câmera desce das nuvens até as costas de Jesus. Vista no simulador, sem quadro preto. O filme é privado e não está no Git |
| Primeiro episódio | descer à praia, chamar Simão e André, chamar Tiago e João; os quatro seguem Jesus |
| Missões | dezoito na lista: a jornada original, dezesseis de Marcos e o Templo. As de Marcos começam no mesmo mundo aberto, cada uma na sua hora; dormir no meio não as perde; os curados voltam para casa à noite. Jogadas por teste do começo ao fim; ninguém as jogou inteiras com o dedo |
| Mundo | Cafarnaum, Magdala, Tiberíades, Corazim, Betsaida e Genesaré com casas de pedra, praças, feira, praia, estradas, gente e relva de primavera |
| Física | andar com peso e equilíbrio, objetos soltos no Jolt, vasos que quebram, tecido das roupas, panos, toldos, redes e barcos |
| Casa e dia | casa de Jesus em Cafarnaum com cama, mesa, bacia e ferramentas; o dia corre de manhã a noite, as bancas fecham, as ruas esvaziam, ele dorme e a vila recomeça. Visto só em fotos da prévia do PC |
| Tempo | bom, vento, nublado, chuva e temporal; um só vento move plantas, panos, lago, velas, objetos leves e som |
| Imagem nova | casas, relva, praças, poço, Templo, mapa e as cores novas das roupas e o cais de Magdala e a cor de filme **vistos no Metal do simulador** (commit `a4efc25`); a noite com lua, os seixos até a água e a luz que o chão devolve aos rostos, por enquanto, só em fotos da prévia do PC |
| Herói e discípulos no app | vistos no simulador, no Mac de Alex, com os 79 modelos e o filme conferidos. **Nunca executados** num iPhone |
| Ainda fora do app | mergulho livre, diário, modo foto, controle e as viagens regionais |
| App para iPhone (arm64, sem assinatura) | compilou no Mac de Alex com o Xcode 27.3, sem erros, no commit `0deb91e`. O arquivo da versão de testadores, com os modelos, tem 250 MB |
| MetalFX e memória de tile | **não executados**: compilam, mas o simulador não usa esse caminho |
| FPS, calor, memória e bateria | **sem medição**: exigem um iPhone físico. O número de FPS do simulador não vale |
| Assinatura, instalação e TestFlight | identificador `app.grandtestament.adventure` registrado e ficha criada no App Store Connect. Ícone, manifesto de privacidade, resposta sobre criptografia, contato e créditos prontos. **Assinar e enviar ainda não foi feito.** Há uma versão para testadores e outra para a revisão da loja: [`TESTFLIGHT.md`](TESTFLIGHT.md) |

Também nesta pasta: [`ARQUITETURA.md`](ARQUITETURA.md), [`REFERENCIAS.md`](REFERENCIAS.md) e o plano do filme,
[`LANCAMENTO.md`](LANCAMENTO.md).

## Abrir no Xcode

1. Num Mac com Xcode 26, clone o repositório.
2. Ponha em `ios/PrivateAssets` as malhas privadas listadas em `ios/Dados/corpos.json`, `discipulos.json`, `animais.json` e `pessoas.json`.
   Só elas: a pasta entra inteira no app, e `gerar-projeto.mjs` recusa qualquer outra. Sem o herói o app abre, mostra o erro e
   oferece "Tentar novamente".
3. Gere a vila, a região e o Templo a partir dos módulos originais, com o Node 24: `npm ci`, e depois `assar-cenario.mjs`,
   `assar-galileia.mjs` e `assar-templo.mjs`, de `ios/tools`.
4. Abra `ios/GrandTestament.xcodeproj` e escolha um simulador. Rode com ⌘R.
5. Para um iPhone de verdade, crie `ios/Equipe.xcconfig` com `DEVELOPMENT_TEAM = código da sua equipe`. O Git ignora esse
   arquivo; não escolha a equipe em *Signing & Capabilities*, que a gravaria no projeto público. Um Apple ID comum serve. Se o
   identificador já estiver em uso, troque `app.grandtestament.adventure` pelo seu.

Se o Xcode avisar que falta o Metal Toolchain, aceite o download ou rode `xcodebuild -downloadComponent MetalToolchain`.

*Product › Archive* usa a configuração `Loja`: a Release sem os argumentos de diagnóstico.

O esquema roda em Release, porque em Debug a lógica fica lenta demais para julgar a imagem. Para depurar passo a
passo, troque em *Product › Scheme › Edit Scheme*.

## Controles

O polegar esquerdo anda; levar o analógico até a borda corre. O lado direito da tela olha em volta. Os botões
mostram o que a situação permite: Pular, Nadar ou Subir, e Chamar, Abrir porta ou Fechar porta.

## Testes

A lógica não depende da Apple e roda em qualquer lugar com Swift:

```sh
swift test --package-path ios/GTACore
```

Neste PC, com o Swift 6.4.4 oficial numa distribuição WSL própria no D: (`swift-gta`):

```powershell
wsl -d swift-gta -u root -- bash /mnt/d/BentoLabs/00-Ferramentas/swift-wsl/testar.sh /mnt/d/CAMINHO/ios/GTACore
```

| Comando | Para quê |
| --- | --- |
| `node ios/tools/gerar-referencias.mjs` | regrava os números do TypeScript original, usados nos testes |
| `node ios/tools/assar-cenario.mjs` | monta a vila com os módulos originais e grava `ios/Assets/cenario.bin`, fora do Git |
| `node ios/tools/gerar-objetos.mjs` | regrava onde ficam os objetos soltos e como o motor original os move |
| `node ios/tools/mundo/gerar-mundo.mjs` | regrava povoados e estradas além dos 30 km ([`tools/mundo`](tools/mundo/LEIA-ME.md)) |
| `node ios/tools/gerar-projeto.mjs` | regrava o projeto do Xcode depois de mudar recursos ou ajustes de compilação |
| `node ios/tools/mapear-modulos.mjs` | regrava o mapa e aponta módulo novo sem destino |
| `node ios/tools/importar-corpo.mjs` | copia o corpo novo de Jesus, privado, com bytes e SHA-256 conferidos |
| `node ios/tools/importar-discipulos.mjs`, `importar-pessoas.mjs`, `importar-animais.mjs` | idem para os quatro discípulos, os moradores novos e os animais |
| `bash ios/tools/previa/previa.sh` | desenha o app neste PC, sem Mac: [`tools/previa`](tools/previa/LEIA-ME.md) |
| `bash ios/tools/oficina/oficina.sh` | refaz peças, redes e tecidos no Blender: [`tools/oficina`](tools/oficina/LEIA-ME.md) |

O motor de física vem de terceiros: [`TERCEIROS.md`](TERCEIROS.md).

Arquivos novos em `App/` e `UITests/` entram sozinhos no projeto.

O app é compilado no Mac de Alex, com o Xcode. O workflow [`ios.yml`](../.github/workflows/ios.yml) só roda quando alguém o aciona à mão:
testa a lógica, compila para iPhone sem assinatura, compila para o simulador, toca no analógico e fotografa a tela. O herói não está lá,
então as fotos levam o aviso "Diagnóstico".

## Argumentos de diagnóstico

| Argumento | Efeito |
| --- | --- |
| `-medir` | mostra FPS, tempo de GPU, resolução interna, nível, memória ainda livre para o jogo e calor do aparelho |
| `-qualidade 0…3` | força essencial, alto, ultra ou máximo |
| `-diagnostico-sem-heroi` | abre só o cenário, com aviso na tela e sem gravar progresso |
| `-diagnostico-rota` | anda sozinho pela trilha, junto do argumento anterior |
| `-diagnostico-em x,z,rumo` | começa nesse ponto do mapa, para comparar a mesma imagem entre versões |
