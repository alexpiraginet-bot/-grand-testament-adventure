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
O `-qualidade 0…3` força um nível e o `-medir` mostra FPS, tempo de GPU e resolução.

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

| # | Entrega | Pronto quando | Precisa de |
| --- | --- | --- | --- |
| 1 | **Cafarnaum a pé**: relevo, casas, portas, herói, câmera, toque, colisão, sol, água, missões e save | testes verdes e app compilado | runner macOS |
| 2 | Base medida: apoio do pé, nado, salto com apoio, som, controle, texturas ASTC, oclusão | FPS, memória e calor anotados por aparelho | Mac e iPhone |
| 3 | Pessoas e encontros com malhas revisadas, Bíblia, diário e mapa | Simão anda e responde no aparelho | Mac, iPhone e malhas privadas |
| 4 | Interiores, telhados, feira, ofícios, poço e objetos soltos | paridade com a web nos testes de cada módulo | Mac |
| 5 | Animais, montaria, barcos, cais e mergulho | idem | Mac e iPhone |
| 6 | Galileia aberta, carregada por partes | sem passar do limite de memória | iPhone |
| 7 | Templo | depende do escopo aprovado na web | Mac |
| 8 | Imagem máxima: Metal 4, MetalFX temporal, traçado de raios | ganho medido contra a etapa 2 | iPhone com A17 Pro ou mais novo |
| 9 | Distribuição: ícone, privacidade, acessibilidade, TestFlight | decisão de Alex sobre a conta paga | conta Apple Developer |

### Limites conhecidos da primeira fatia

- Sem pose de nado, apoio do pé nos degraus, salto com apoio, mergulho, barcos, feira, muros, vegetação e pessoas.
- Sem oclusão de ambiente nem reflexo do cenário na água. O céu reflete pelo gradiente.
- Texturas em RGBA8, sem ASTC: cerca de 150 MB nos níveis altos, por conta de tamanho e não por medição.
- A cena dos encontros mostra "Cena em desenvolvimento · personagens em preparação.", como na web.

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
