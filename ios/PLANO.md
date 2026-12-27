# Grand Testament Adventure no iPhone, em Swift

Plano da versão nativa. A web e o Windows continuam em `src/`, sem mudança. Fontes oficiais consultadas em
dezembro de 2026, com links no fim. O que já foi executado e o que não foi está em [`README.md`](README.md).

## Decisões

| Tema | Escolha | Motivo curto |
| --- | --- | --- |
| Imagem | **Metal direto**, com MetalFX | controle do terreno, da água, da pele do herói e da memória, em todos os iPhones com iOS 17 |
| Física do herói | **porte da nossa** (`Traversal` e `VillagePhysics`) | o herói é cinemático e já tem comportamento testado; um motor genérico mudaria o jogo |
| Física dos objetos | **Jolt Physics 5.7.0**, em C++ dentro do pacote | na web é o Rapier; o Jolt é MIT, compila só com o `Package.swift` e repete o mesmo resultado a cada execução |
| Interface | SwiftUI por cima da vista de Metal | texto do sistema, Dynamic Type e VoiceOver nos botões |
| Lógica | pacote `GTACore`, sem framework da Apple | compila e testa também no Linux e no Windows com WSL |
| Mínimo | iOS 17, iPhone com A12 ou mais novo | é o que o iOS 17 já exige |

### Por que não RealityKit

O RealityKit tem `CharacterControllerComponent`, materiais próprios e `LowLevelMesh`. É um bom motor. Aqui ele
cobraria duas coisas. O controlador dele traz outra resposta a degraus, paredes e portas, e não aceita corpo
físico ou colisor na mesma entidade. A água, o terreno com mistura de materiais e o reparo da túnica precisariam
de código Metal de qualquer forma. O SceneKit está descontinuado desde o iOS 26.

### Por que não começar pelo Metal 4

A API nova (`MTL4CommandQueue`) existe do iOS 26 em diante, em GPUs Apple7 ou mais novas. Começar por ela
deixaria A12 e A13 de fora ou pediria dois renderizadores já na primeira fatia. A fatia usa a codificação comum,
que serve a todos. O caminho Metal 4 entra na etapa 8, se a medição em iPhone real mostrar ganho.

| Recurso | Requisito oficial | Uso previsto |
| --- | --- | --- |
| MetalFX espacial | Apple3+ | **já escrito**, consultado com `supportsDevice` |
| MetalFX temporal | Apple7+; versão Metal 4 no iOS 26 | etapa 8; precisa de vetores de movimento |
| Interpolação de quadros | Apple5+, iOS 26 | etapa 8; só com base estável acima de 30 FPS |
| Traçado de raios | Apple6+; aceleração em hardware a partir da Apple9 | etapa 8: sombra de contato e reflexo do lago |
| Redução de ruído com ampliação | Apple9+, iOS 18 | etapa 8, junto do traçado de raios |

A tabela da Apple não basta para ligar um recurso. O app pergunta ao aparelho em cada caso.

## Níveis por iPhone

Definidos em `GTACore/Quality.swift`. São **pontos de partida, sem medição**. Só um iPhone físico confirma.

| Nível | Chip (GPU) | iPhones | Resolução interna | Sombra | Texturas | Alvo |
| --- | --- | --- | --- | --- | --- | --- |
| essencial | A12, A13 (Apple5–6) | XS, XR, 11, SE 2 | 60%, até 1,1 MP | 1024, 4 amostras | 512 | 30 FPS |
| alto | A14, A15, A16 (Apple7–8) | 12, 13, 14, 15, SE 3 | 67%, até 1,6 MP | 2048, 9 | 1024 | 60 FPS |
| ultra | A17 Pro, A18 (Apple9) | 15 Pro, 16 | 77%, até 2,3 MP | 3072, 9 | 1024 | 60 FPS |
| máximo | A19 (Apple10) | 17 em diante | 85%, até 3,0 MP | 4096, 16 | 1024 | 60 FPS |

Com o aparelho quente (`serious`), a resolução desce um nível. Em `critical`, o alvo cai para 30 FPS.
O `-qualidade 0…3` força um nível e o `-medir` mostra FPS, tempo de GPU, resolução, memória livre e calor.

## Arquitetura

```
src/ e public/  ──(somente leitura)──┐
                                     ▼
ios/GTACore      lógica pura: relevo, vila, colisão, movimento, missões, save, malhas e leitor do GLB
ios/App          Metal, texturas, toque, interface e ciclo de vida
ios/UITests      toque no app real, no simulador
ios/tools        referências, herói privado, projeto do Xcode e mapa de módulos
```

- O app lê os mesmos JSON e texturas CC0 da web, por caminho relativo. Não há cópias para manter iguais.
- As malhas do Tripo são privadas. O herói entra em `ios/PrivateAssets/`, ignorada pelo Git, com bytes e SHA-256
  conferidos no script **e** no app. Sem o arquivo aparece o erro com "Tentar novamente", nunca outro corpo.
- Um quadro: entrada → `GameSimulation.update` (passos fixos de 1/120 s) → câmera → sombra em 2 cascatas →
  cena em HDR com MSAA 4× → tons ACES → MetalFX → tela.
- Coordenadas da web: x leste, z sul, y para cima, metros, y = 0 na superfície do lago, rumo 0 ao norte.

### Como o porte é comparado

`ios/tools/gerar-referencias.mjs` executa os módulos originais no Node 24 e grava 434 casas, 8 trechos de rota,
400 colisões e 1.050 amostras de caminhadas roteirizadas. Os testes em Swift repetem as mesmas entradas e comparam
os números. No workflow, `--conferir` falha se o TypeScript mudar e a referência não acompanhar.

`ios/tools/gerar-objetos.mjs` posiciona os 1.138 objetos soltos com o código original e grava como o Rapier move cada
tipo. Outro motor não repete esses números; os testes em Swift conferem o comportamento e a distância aproximada.

O destino de **cada módulo** está em [`MAPA-MODULOS.md`](MAPA-MODULOS.md), também gerado e conferido por script.

## Etapas

Estado em 24/12/2026. "Escrito" quer dizer: código no repositório, com testes neste PC. Nada foi medido num iPhone.

| # | Entrega | Estado | O que falta |
| --- | --- | --- | --- |
| 1 | **Cafarnaum a pé**: relevo, casas, portas, herói, câmera, toque, colisão, sol, água, missões e save | escrito; roda no simulador do GitHub | herói no simulador: a malha é privada |
| 2 | Base: apoio do pé, nado, salto com apoio, som, reflexo na água | escrito | FPS, memória e calor num iPhone; controle |
| 3 | Pessoas, encontros, Bíblia e mapa | escrito | diário; discípulos no simulador, pelo mesmo motivo do herói |
| 4 | Telhados, feira, ofícios, poço e objetos soltos | escrito | escadas externas das casas |
| 5 | Animais, montaria, barcos e cais | escrito | mergulho livre; cordas do barco de carga |
| 6 | Galileia aberta: seis lugares, estradas e campos | escrito | memória num iPhone; viagens regionais da web |
| 6b | Mundo sem borda: 61 km de lado, Nazaré, Caná, Naim, Daberate, Gadara e Gergesa, e a terra continua depois disso | escrito | relevo medido fora dos 30 km ([`tools/mundo`](tools/mundo/LEIA-ME.md)); ovelhas e cabras; memória e tempo de abertura num iPhone |
| 7 | Templo | escrito | decisões de narrativa que são de Alex |
| 7b | **Dezesseis missões novas de Marcos**, no mapa de hoje, com começo, meio jogável, virada e mudança que fica no mundo ([`MISSOES.md`](MISSOES.md)) | escrito; com a jornada original, são 17 | jogar cada uma com o dedo; discípulos sentados; cenas de noite e de temporal ainda escuras |
| 7c | **Curas e libertações no dia a dia**, em qualquer rua ou estrada | escrito | jogar com o dedo; mais variedade de falas |
| 7d | **Casa de Jesus**, dia que passa, cama e um novo dia; as missões guardam a sua hora e esperam por quem dorme | escrito | jogar com o dedo |
| 7e | **Mundo maior e sem barreira invisível** | escrito, na linha 6b | relevo medido além dos 30 km depende de um arquivo que Alex autorize baixar |
| 8 | Imagem máxima: Metal 4, MetalFX temporal, traçado de raios | não começou | um iPhone com A17 Pro ou mais novo para medir o ganho |
| 9 | Distribuição: ícone, privacidade, acessibilidade, TestFlight | não começou | conta paga do Apple Developer, decisão de Alex |

A reconstrução do mundo sobre a base da web (casas de pedra, preenchimento, tecido, relva, corpo do herói) segue
[`ARQUITETURA.md`](ARQUITETURA.md).

### Limites conhecidos

- Texturas sem transparência viram ASTC 4 × 4 ao abrir o jogo, um quarto da memória. As que guardam dados na transparência e o céu continuam em RGBA8.
- MetalFX compila, mas o simulador não usa esse caminho.
- As malhas do herói e dos discípulos não estão no repositório. Sem elas o app abre e oferece "Tentar novamente".

## O que exige Mac ou iPhone

| Tarefa | Onde |
| --- | --- |
| Lógica e testes do pacote | este PC, pelo WSL, ou qualquer Linux |
| Compilar o app, os shaders e testar o toque no simulador | Mac ou runner macOS do GitHub |
| Instalar num iPhone próprio | Mac com Xcode e um Apple ID comum; a assinatura gratuita vale 7 dias |
| FPS, calor, memória e MetalFX reais | iPhone físico; o simulador usa a GPU do Mac |
| TestFlight e App Store | conta paga do Apple Developer Program |

### Xcode por MCP

Nenhum MCP faz o Windows compilar para iOS: os dois conversam com um Xcode instalado no mesmo Mac. Num Mac, o
da própria Apple é ligado assim, com o Xcode aberto:

```sh
claude mcp add --transport stdio xcode -- xcrun mcpbridge
```

O XcodeBuildMCP é a alternativa aberta e pede macOS 14.5 e Xcode 16 ou mais novos. No PC usamos o compilador
oficial do Swift no WSL para a lógica e o runner macOS para o restante.

## Fontes

- [Metal Feature Set Tables](https://developer.apple.com/metal/Metal-Feature-Set-Tables.pdf)
- [Metal 4 core API](https://developer.apple.com/documentation/metal/understanding-the-metal-4-core-api)
- [MetalFX](https://developer.apple.com/documentation/metalfx) e [Go further with Metal 4 games](https://developer.apple.com/videos/play/wwdc2025/211)
- [RealityKit: CharacterControllerComponent](https://developer.apple.com/documentation/realitykit/charactercontrollercomponent) e [low-level rendering](https://developer.apple.com/documentation/realitykit/low-level-rendering)
- [SceneKit](https://developer.apple.com/documentation/scenekit)
- [Cobrança do GitHub Actions](https://docs.github.com/en/billing/concepts/product-billing/github-actions) e [imagem macos-26](https://github.com/actions/runner-images/blob/main/images/macos/macos-26-arm64-Readme.md)
