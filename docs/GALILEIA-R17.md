# Galileia R17

Em **Explorar a Galileia**, a feira de Cafarnaum é um ponto de partida para seis localidades no mesmo terreno. Caminhe pela estrada de Corazim, desça até Betsaida ou atravesse o lago entre os cinco portos. O mapa tem limites. O deslocamento entre povoados acontece sem trocar de fase ou passar por uma tela de carregamento. Os setores ao redor ganham e perdem detalhe à medida que o jogador avança.

## Começar

1. No navegador, abra **Ajustes → Área de exploração → Galileia** e escolha **Salvar e reabrir**. Também é possível abrir o jogo com `?region=galilee`. Para um aparelho com pouca memória, use `?region=galilee&q=low&gl=1&fx=off`. Uma instalação nova no [Windows](../tools/windows/README.md) começa com a região inteira.
2. Na tela inicial, escolha **Explorar a Galileia**. O episódio **Pescadores de gente** continua disponível em **Iniciar jornada**. Os encontros bíblicos e os pedidos comerciais têm progressos independentes.
3. Abra a pausa e, em **Jornada**, selecione **Começar rota**. Vá à mesa do pão. A ação usa uma unidade da bolsa ou oferece comprar a encomenda. Troque a ação indicada com **Q** ou pelo seletor da tela. Confirme com **E** ou o botão da mão.
4. Siga o destino marcado para a banca de grãos em Corazim. **Seguir** ativa a caminhada guiada. **T**, **4×** ou **L3** com o analógico solto alternam o ritmo. Um passo manual devolve o controle. Se a opção **Seguir** estiver indisponível, leia a indicação abaixo do destino. Quando estiver com um jarro do oleiro, abra **Arredores → Jarro em trânsito**, vá até a banca e use **Entregar jarro**. A trajetória desacelera perto do destino e desvia de pessoas. Se faltar passagem segura, o jogador recebe um aviso.
5. Entregue o pão e recolha a água em Corazim para levar até a oficina do oleiro em Betsaida. A terceira encomenda leva figos a Genesaré. A [sequência da jornada](JORNADA.md) inclui seis entregas na primeira volta e varia as paradas seguintes. É possível interromper a rota para explorar.
6. Para retomar, escolha **Retomar exploração**. O marcador, a etapa, o saldo e a encomenda ficam no aparelho. O comando da praça permite voltar a Cafarnaum. Desembarque antes de encerrar a partida, pois o trajeto de barco é temporário.

## Escala da versão

| Medida do jogo | Resultado | Como conferir |
| --- | ---: | --- |
| Lado da região | 30,72 km | 30.720 m de terreno |
| Área incluindo o lago | 943,72 km² | 30,72² = 943,7184 km² |
| Área local anterior | 9,44 km² | 3,072² = 9,437184 km² |
| Caminhos guiados | 163,56 km | 33 estradas e 2 acessos, somados antes do arredondamento |
| Portos | 5 | 20 pares com origem e destino diferentes |
| Casas e portas externas | 1.679 | Uma entrada por moradia |
| Cômodos e janelas | 2.109 e 3.872 | Geometria das plantas |
| Pessoas cadastradas | 5.824 | 3.483 moradores e 2.341 viajantes |
| Pessoas em simulação próxima | Até 240 | Depende do local e do perfil |

Cada lado ficou dez vezes maior, o que corresponde a cem vezes a área. A área abrange o lago e as encostas. A extensão das vias guiadas é a soma dos trajetos, independente da distância em linha reta entre dois pontos. O percurso da feira de Cafarnaum até a entrega em Corazim tem cerca de 3,71 km. O destino fica a cerca de 3,5 km em linha reta. Os cartões de destino distinguem as medidas.

| Localidade | Moradias |
| --- | ---: |
| Cafarnaum | 434 |
| Tibérias | 378 |
| Magdala | 252 |
| Betsaida | 221 |
| Corazim | 214 |
| Genesaré | 180 |

O Guia do mapa calcula as quantidades a partir do terreno e do elenco gerado. Os 5.824 registros representam pessoas com percursos e ocupações. Modelos, esqueletos e animações podem se repetir. A simulação escolhe as pessoas ativas ao redor do jogador e o enquadramento da câmera determina quantas aparecem. O perfil móvel limita esse grupo a 40, o navegador em Ultra chega a 156 e **Máxima** no Windows permite 240. A praça de Tibérias atingiu o máximo no ensaio da RTX.

## Imagens da compilação web

| Tela | 390 × 844 | 1280 × 800 |
| --- | --- | --- |
| Mapa e números | [Guia no celular](evidence/r17/guia-390x844.jpg) | [Guia no computador](evidence/r17/guia-1280x800.jpg) |
| Bolsa e rotas | [Inventário no celular](evidence/r17/bolsa-390x844.jpg) | [Inventário no computador](evidence/r17/bolsa-1280x800.jpg) |
| Viagem acelerada | [Toque](evidence/r17/estrada-390x844.jpg) | [Teclado e mouse](evidence/r17/estrada-1280x800.jpg) |

Essas imagens usam a qualidade leve em Chromium com SwiftShader. O [ensaio gráfico no Windows](DLSS5-STATUS.md) é separado. A opção de processamento neural depende de um módulo privado compatível e da confirmação por quadro. O site não baixa esse módulo.

## Reconstrução e testes

A região é uma interpretação para exploração. O [relevo](TERRENO-REGIONAL.md) vem de dados modernos. O traçado das [estradas](ESTRADAS.md), a população, os cultivos, os cais e a distribuição das [plantas](POVOADOS.md) são escolhas artísticas. As fontes e licenças estão em [dados](../LICENSE-DATA.md), [atribuições](../ATTRIBUTION.md) e [recursos](../ASSETS.md).

- [Cafarnaum e os ofícios](CAFARNAUM-VIVA-R16.md) explica o que se pode mover, usar e quebrar. As estruturas das casas permanecem fixas.
- [Animação das mãos](OFICIOS-ANIMACAO.md), [paisagem](PAISAGEM-GALILEIA.md) e [água](AGUA-GALILEIA.md) detalham o trabalho de cena.
- [Portas da Galileia](PORTAS-DA-GALILEIA.md) registra 23.506 ciclos de entrada e saída com a física, sem pedestres. A prova parte do pé de cada escada.
- [Marcha na estrada](VIAGEM-ACELERADA.md) cobre o percurso completo com população em movimento. O teste de lógica não mede velocidade da GPU.
- [Navegador](VALIDACAO-REGIAO.md) cobre a primeira compra, a aceleração, a retomada manual e a leitura do progresso após recarregar.
