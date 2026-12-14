# Porto de Cafarnaum

## Onde jogar

O primeiro cais começa à esquerda de quem chega à praia olhando para o lago. Siga a rampa até a ponta, perto do cesto, e olhe para a água. O mapa marca **Pesca no cais** em `x = −3,65` e `z = 359,2`. O alvo de pesca funciona pelo mesmo botão contextual das outras atividades, inclusive na tela sensível ao toque.

1. Deixe qualquer carga no chão e escolha **Lançar a rede**.
2. Aguarde os peixes movimentarem a água. Quando aparecer **Puxar a rede**, uma captura vale uma moeda.
3. Se esperar o aviso **Puxar agora!**, há 1,1 segundo para recolher três peixes e receber duas moedas.
4. Se perder a janela, a rede volta vazia. Espere **Tentar de novo**. Afastar-se da ponta cancela a tentativa.

A captura usa o relógio da simulação. Apertar repetidamente durante a recolha não duplica o prêmio. O jogo registra as moedas pela economia da casa. A quantidade de peixes da sessão serve ao diagnóstico.

## Referências e escolhas

- [Mendel Nun, *Ports of Galilee*](https://library.biblicalarchaeology.org/article/ports-of-galilee/) descreve vestígios portuários do lago e peças de amarração e de pesca. As rampas, os postes, os pesos da rede e o equipamento de cais usam essas referências.
- [John Dominic Crossan e Jonathan Reed, *The First-Century Galilee Boat*](https://www.bibleodyssey.org/articles/the-first-century-galilee-boat/) descrevem o casco encontrado em 1986 e a construção com tábuas, cavilhas e betume. [See the Holy Land](https://www.seetheholyland.net/jesus-boat/) informa dimensões preservadas de 8,3 m de comprimento, 2,3 m de boca e 1,3 m de altura. O casco-base do jogo adota o comprimento e a boca da referência, com pequenas variações de escala na frota.
- [Alicia J. Batten, *Fishing Economy in the Sea of Galilee*](https://www.bibleodyssey.org/articles/fishing-economy-in-the-sea-of-galilee/) oferece contexto sobre o trabalho dos pescadores.

A quantidade e posição dos cais, os mastros, as velas e a disposição de objetos são escolhas para esta cena. A escavação preservou parte do casco. Uma planta completa do porto antigo continua incerta. O relevo e o traçado das missões permanecem os do jogo.

## Simulação e imagem

A malha do lago usa 46.986 triângulos em desktop e 12.222 no perfil leve. Os vértices recebem duas ondas com amplitude combinada máxima de 4,5 cm. O movimento de cada barco usa quatro pontos de apoio na mesma triangulação da água, levando em conta a escala, o balanço lateral e a inclinação entre proa e popa. As amarras ligam os postes fixos às bordas móveis dos cascos.

As ondulações superficiais, a espuma, o clareamento no raso e as ondas dos passos são aproximações visuais. O movimento dos barcos segue trajetórias e o estado do lago. Na visita livre, o barco do segundo cais permite [remar na enseada e voltar ao porto](NAVEGACAO.md). A simulação mantém o cais intacto e aproxima a superfície da água sem resolver o movimento do volume inteiro do lago. A regra de profundidade para caminhar na água continua valendo fora dos deques.

As três rampas têm piso, proteção lateral e barreiras nos extremos. As rochas grandes, os cestos e a estrutura de secagem entram na colisão. Os seixos, as folhas, os cordões e a madeira miúda são decorativos. A iluminação local das lamparinas combina chamas, brilho suave e luz sobre as tábuas.

O desktop usa uma passada de reflexão planar sem recursão a 45% da dimensão da imagem. O efeito se desvanece até 144 m. A câmera distante da costa pode dispensar essa passada. O perfil leve usa a iluminação do ambiente e marcas de contato sob os cascos. A frota distante reutiliza geometrias por instâncias. A geometria detalhada dos barcos é criada por proximidade.

Os 19 barcos de ambientação são adicionais. O barco de Zebedeu e a rede da história conservam a lógica original. A tarrafa animada do primeiro cais pertence à atividade opcional.

## Fontes dos materiais

O código gera cascos, mastros, cordas, velas, tarrafa, peixes da captura, cestos, pedras e estruturas. A madeira, a pedra e o trançado reutilizam as texturas CC0 documentadas em `src/data/facade-materials-r13.json` e `src/data/dwelling-materials.json`.

Os panoramas CC0 da Poly Haven foram reunidos em um atlas WebP com o hemisfério superior de cada imagem, em ordem de manhã, entardecer e noite. Cada linha ocupa um terço do atlas. O perfil de desktop usa 4096 × 3072 pixels. O leve usa 2048 × 1536 pixels. Autores, URLs e hashes dos arquivos originais e das duas versões estão em [public/harbor/sky/LICENSE.json](../public/harbor/sky/LICENSE.json). O ambiente de iluminação reaproveita o mapa de 1024 pixels do cenário, com rotação e intensidade por horário. São fotografias de referência, sem pretensão de reproduzir o céu observado numa data histórica.

## Verificação

Use `node --test test/harbor.test.ts test/harbor-sky.test.ts test/lake-surface.test.ts` e `npx tsc --noEmit`. Os testes passam pela caminhada de ida e volta, pela separação dos trajetos das missões, pela profundidade sob as quilhas durante um ciclo de deriva, pelo controle das recompensas e pela correspondência entre iluminação, céu e superfície da água.

Para repetir enquadramentos de revisão com a câmera da cena, use campo de visão vertical de 52° e a proporção 16:9.

| Cena | Câmera XYZ | Alvo XYZ | Horário |
| --- | --- | --- | --- |
| Chegada à praia | −19.79, 2.47, 325.69 | −17, 1.83, 329 | Manhã |
| Junto ao casco | −5, 2.4, 353 | −7, 0.94, 358 | Manhã |
| Tarrafa | −3.65, 3.18, 354.86 | −3.65, 2.08, 359.22 | Manhã |
| Sobre o lago | −5, 2.47, 335.69 | −9.1, 2.42, 337.14 | Entardecer |
| Luar | −19.79, 2.47, 325.69 | −17, 1.83, 329 | Noite |
