# Grand Testament Adventure para iPhone

Versão nativa em Swift e Metal. Cafarnaum já se joga; o resto do jogo está sendo portado por partes. Decisões e etapas em
[`PLANO.md`](PLANO.md); destino de cada módulo da web em [`MAPA-MODULOS.md`](MAPA-MODULOS.md).

## Situação em 22/12/2026

| Item | Estado |
| --- | --- |
| Lógica em Swift | 188 testes passaram no WSL, com o herói real. No macOS, a última execução concluída (`0d99702`) passou nos 178 de então e pulou o do herói |
| Porte comparado com o TypeScript | casas, rotas, colisões e caminhadas conferem com os números do original |
| Cafarnaum no app | vila completa, moradores, objetos soltos, ofícios, feira, rede, lamparinas, manhã, pôr do sol e noite, sons, menu com mapa e Bíblia |
| Barco de pesca, bancos, pedrinhas e espuma do nado | testados e vistos em Metal nas fotos do simulador (`0d99702`) |
| Pescadores, cesto perdido e os outros barcos do lago | testados no WSL e vistos num desenho de CPU; **ainda não vistos** em Metal |
| Corpo do herói, poço, telhados e Templo | portados e testados em ramos próprios; **ainda não ligados** ao app |
| Ainda fora do app | animais, companheiros, barco de Zebedeu e redes da história (malhas privadas), Galileia aberta, mergulho livre, modo foto e controle |
| App para iPhone (arm64, sem assinatura) | compila com o Xcode 26.6 |
| App no simulador | compila, abre, desenha a vila e a praia; o analógico anda e a falta do herói mostra o erro |
| Herói dentro do app | **não executado**: a malha é privada e o runner é público; conferido só em desenho de CPU |
| MetalFX e memória de tile | **não executados**: compilam, mas o simulador não usa esse caminho |
| FPS, calor, memória e bateria | **sem medição**: exigem um iPhone físico. O número de FPS do simulador não vale |
| Assinatura, instalação e TestFlight | **não feitos** |

## Abrir no Xcode

1. Num Mac com Xcode 26, clone o repositório.
2. Traga o herói privado: `node ios/tools/importar-heroi.mjs --de CAMINHO/heroi-2fe504810710.glb`. Sem ele o app
   abre, mostra o erro e oferece "Tentar novamente".
3. Gere a vila a partir dos módulos originais: `npm ci && node ios/tools/assar-cenario.mjs`. Precisa do Node 24.
4. Abra `ios/GrandTestament.xcodeproj` e escolha um simulador. Rode com ⌘R.
5. Para um iPhone de verdade, escolha sua equipe em *Signing & Capabilities*. Um Apple ID comum serve. Se o
   identificador já estiver em uso, troque `app.grandtestament.adventure` pelo seu.

Se o Xcode avisar que falta o Metal Toolchain, aceite o download ou rode `xcodebuild -downloadComponent MetalToolchain`.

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
| `node ios/tools/gerar-projeto.mjs` | regrava o projeto do Xcode depois de mudar recursos ou ajustes de compilação |
| `node ios/tools/mapear-modulos.mjs` | regrava o mapa e aponta módulo novo sem destino |
| `node ios/tools/importar-heroi.mjs` | copia o herói privado, com bytes e SHA-256 conferidos |

O motor de física vem de terceiros: [`TERCEIROS.md`](TERCEIROS.md).

Arquivos novos em `App/` e `UITests/` entram sozinhos no projeto.

O workflow [`ios.yml`](../.github/workflows/ios.yml) roda a cada envio que mexe nesta pasta: testa a lógica, compila
para iPhone sem assinatura, compila para o simulador, toca no analógico e fotografa a tela. O repositório público
usa o runner padrão, sem cobrança. O herói não está lá, então as fotos levam o aviso "Diagnóstico".

## Argumentos de diagnóstico

| Argumento | Efeito |
| --- | --- |
| `-medir` | mostra FPS, tempo de GPU, resolução interna e nível |
| `-qualidade 0…3` | força essencial, alto, ultra ou máximo |
| `-diagnostico-sem-heroi` | abre só o cenário, com aviso na tela e sem gravar progresso |
| `-diagnostico-rota` | anda sozinho pela trilha, junto do argumento anterior |
| `-diagnostico-em x,z,rumo` | começa nesse ponto do mapa, para comparar a mesma imagem entre versões |
