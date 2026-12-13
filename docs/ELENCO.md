# Pescadores na edição instalada

André, Tiago e João usam três personagens distintos do acervo Tripo do projeto. Cada um conserva sua malha, 65 articulações, pesos, matrizes de ligação e clipes originais. Simão continua com seu próprio arquivo e sua própria animação. As estaturas são escolhas de direção de arte para o jogo.

| Personagem | Altura de referência | Triângulos | GLB com mapas de 2.048 px | GLB com mapas de 512 px |
|---|---:|---:|---:|---:|
| André | 1,76 m | 11.476 | 2.446.936 bytes | 1.369.040 bytes |
| Tiago | 1,81 m | 11.446 | 2.382.256 bytes | 1.359.768 bytes |
| João | 1,71 m | 11.856 | 2.647.756 bytes | 1.413.640 bytes |
| **Total** | | **34.778** | **7.476.948 bytes** | **4.142.448 bytes** |

As três texturas por personagem são cor, normais e rugosidade com canal metálico. Os JPEG originais de 2.048 × 2.048 ficam intactos no perfil desktop. O perfil móvel preserva toda a geometria e usa WebP de 512 × 512. Depois da redução, a cor usa qualidade 92 e os dois mapas de dados usam codificação sem perdas. Em RGBA8 com mipmaps, as nove texturas juntas ocupariam aproximadamente 192 MiB no desktop e 12 MiB no perfil móvel. Essa conta exclui outros recursos da cena e a memória do processo.

## Preparação privada

O código e os hashes podem ser compartilhados. A licença MIT do repositório não cobre as malhas, animações e texturas da conta Tripo. Mantenha os GLBs, as capturas e os pacotes gerados na área privada. Uma cópia pública do projeto funciona sem esses personagens.

O preparador recebe a pasta com `andre-r16-idle-walk-source.glb`, `tiago-r16-idle-walk-source.glb` e `joao-r16-idle-walk-source.glb`. Com as dependências do projeto instaladas e os três arquivos disponíveis localmente, rode na raiz do repositório com Node 24.

```sh
node tools/npc/prepare_fishermen.mjs assets-src/cast-sources
node --test test/cast-assets.test.ts test/cast-actor.test.ts
```

O processo é local. Ele confere o SHA-256 dos originais, aplica uma única transformação ao ancestral comum do esqueleto e da malha, orienta o personagem para −Z e posiciona a sola inicial em Y = 0. O preparador compara os dados de geometria e animação byte a byte com a origem. Também mede 12 poses de cada clipe por derivado, verifica dimensões dos mapas e roda o validador glTF do Khronos.

Os seis arquivos ficam em `assets-src/installed/models/elenco-r16/`, fora da pasta que o Vite publica e da árvore versionada. A lista de tamanhos, caminhos e hashes fica em `src/data/fishermen-r16.json`. Para preparar a cópia particular, copie primeiro a saída web para `jogo/dist/` no diretório da instalação. Depois copie apenas a subpasta `models/elenco-r16/` de `assets-src/installed/` para `jogo/dist/models/elenco-r16/`. O módulo confere o hash antes de interpretar cada modelo. Mantenha a pasta da instalação fora das compilações web.

O validador não registrou erros nos seis arquivos. Há dois avisos por arquivo. `MESH_PRIMITIVE_GENERATED_TANGENT_SPACE` sinaliza a geração da base tangente no renderizador. `NODE_SKINNED_MESH_NON_ROOT` indica que a malha com esqueleto está sob outro nó. A escala e a rotação ficam no ancestral comum para preservar a relação original entre os ossos e a superfície.

## Execução e inspeção

O carregamento exige a página principal da edição instalada no WebView2 ou uma sessão local de teste. Em desenvolvimento, use `?debug&cast` na raiz do servidor HTTP local. A opção é restrita a `localhost`, `127.0.0.1` e `[::1]`. No site público, mesmo com esses parâmetros na URL, o carregador não solicita os GLBs.

Cada arquivo passa por verificação de tamanho, formato, ausência de referências externas e SHA-256. O ator só aparece após validação do material, dos clipes, do esqueleto e do primeiro posicionamento. Uma falha elimina apenas aquele candidato da cena e do conjunto de colisões. Um identificador narrativo por si só não desenha um rosto nem cria um corpo físico.

- **Movimento.** O repouso dura 15,33 s e a caminhada dura 2,33 s. Cada personagem entra em uma fase diferente. A mistura responde à velocidade real. O apoio usa amostras das sandálias deformadas pelo esqueleto, ajusta a altura da pelve e flexiona joelho, tornozelo e dedos. Na pausa, o relógio de animação fica parado.
- **Encontro.** Uma camada temporária gira ombro, antebraço e cabeça sobre a pose de repouso. O aceno começa uma vez por encontro e retorna à animação original. Não há captura facial ou sincronização labial.
- **Material.** A pele e a roupa têm metalicidade zero. O material limita a rugosidade mínima a 0,49 para reduzir brilhos pontuais como o observado no rosto de Tiago. O mapa de normais permanece ativo. A filtragem anisotrópica pede 4× no desktop e 2× no perfil móvel.
- **Diagnóstico.** `root.userData.character` informa a identidade, a função e o hash do GLB efetivo. `diagnostics()` inclui perfil, bytes, tempo dos clipes, peso da caminhada, intensidade do gesto, deslocamento da pelve, amostras e folga de cada pé em metros. A folga se refere à superfície local, que pode estar acima ou abaixo de Y = 0.

## Como interpretar os testes

Os cinco testes portáteis cobrem autorização local, catálogo, falhas de estrutura e ausência de substitutos. Cada GLB presente acrescenta um teste. Com o conjunto completo, os onze testes também verificam os seis arquivos, poses iniciais, exclusividade do esqueleto, pausa, gesto, caminhada, parada, descarte e apoio a 1,7 m/s em rampa de 18% com inclinação transversal de 7%.

Uma medição adicional percorreu todos os vértices deformados dos três GLBs de desktop em 864 poses, a 30 quadros por segundo simulados. O percurso incluiu 144 poses por personagem em cada superfície, com repouso, marcha a 1,7 m/s e parada. No plano e na rampa acima, a menor distância vertical por quadro variou de −2,8 mm a +5,7 mm. Um número negativo indica que parte da sola atravessou o piso. A verificação automatizada repete a leitura integral da malha em cinco poses de cada perfil na rampa, com tolerância de 12 mm.

Os testes Node leem dimensões das imagens e animam o esqueleto real em CPU. O ensaio visual de estúdio carregou as texturas no Chromium com WebGL 2 em Linux. Foram conferidas frente, costas, perfil, rosto, aceno, caminhada, apoio em rampa e retorno ao repouso. Os dois perfis de textura foram inspecionados sob a mesma câmera e luz. O ensaio de estúdio não mede desempenho em iPhone ou RTX nem demonstra processamento DLSS.
