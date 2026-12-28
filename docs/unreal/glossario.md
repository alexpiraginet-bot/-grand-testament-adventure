[← Planta para Unreal](README.md)

# Glossário

A planta mistura três línguas: a do Unreal, a do jogo e a das medidas. Aqui estão as palavras que mais aparecem, em ordem alfabética, com uma ou duas frases cada uma. Ninguém precisa ler de ponta a ponta: volte quando tropeçar numa palavra. O que o texto chama de "sugestão" continua sendo ideia que ninguém testou.

> **Isto acompanha um plano.** Nenhuma etapa da planta foi cumprida no Unreal ainda.

**Conteúdo**

[A](#a) · [B](#b) · [C](#c) · [D](#d) · [E](#e) · [F](#f) · [G](#g) · [I](#i) · [L](#l) · [M](#m) · [N](#n) · [P](#p) · [Q](#q) · [R](#r) · [S](#s) · [T](#t) · [U](#u) · [V](#v) · [W](#w) · [Y](#y) · [Se você tem pressa](#se-você-tem-pressa)

---

## A

**Área segura.** A parte da tela que não fica atrás do recorte da câmera nem dos cantos redondos do aparelho. Botões e textos ficam dentro dela.

**Assar.** Calcular uma vez, antes do jogo, algo que não muda, e guardar o resultado num arquivo. Assim o aparelho só lê, em vez de refazer a conta a cada quadro.

**Ator (*Actor*).** Qualquer coisa que se põe num mapa do Unreal: uma pessoa, uma porta, uma lamparina, uma câmera.

## B

**Bíblia Livre.** A tradução em português usada em todas as citações, com licença CC BY 4.0 BR. O texto entra literal e aparece com a etiqueta "Bíblia Livre · referência".

**Blueprint.** O modo do Unreal de montar comportamento ligando caixas na tela, sem escrever código. Nos nomes da planta, `BP_` marca um arquivo desse tipo. Em inglês a palavra também quer dizer planta de construção.

## C

**Cápsula.** A forma simples, como um comprimido em pé, que representa o corpo de uma pessoa nas contas de bater e encostar. O corpo desenhado vai por cima dela.

![Desenho técnico visto de lado. Jesus em pé, ereto, dentro de um contorno de 1,78 m de altura e 0,30 m de raio. A câmera fica 2,45 m atrás dele, a 2,25 m do chão, inclinada 16 graus para baixo, com campo de visão de 52 graus.](imagens/pranchas/tec-heroi-camera.png)

*O corpo dele e a câmera, com as medidas do jogo de hoje. A silhueta serve só para dar a escala. A cápsula é o contorno tracejado em volta dele.*

**Cena (`cena`).** Um tipo de passo que o roteiro sozinho não explica. O que acontece ali está escrito em código, e a parte 04 traz notas sobre essas cenas.

**Chaos.** O sistema de física do Unreal: queda, peso, choque e atrito dos objetos.

**Chaos Cloth.** A parte do Chaos que move tecido em tempo real. A planta a trata como caminho para a roupa, com provas a fazer.

**Colisão.** A conta que impede um corpo de atravessar uma parede ou outra pessoa. Só existe onde há algo visível: barreira invisível é proibida.

**Control Rig.** Ferramenta do Unreal que ajusta os ossos depois da animação, por exemplo para pôr o pé no degrau ou a mão no ombro de alguém.

**Cópia ou instância (*ISM*, *HISM*).** A mesma forma desenhada muitas vezes numa só ordem para a placa gráfica. É o que torna possível ter milhares de pedras e folhas.

## D

**DataTable (`DT_`).** Uma tabela guardada dentro do Unreal, com uma linha por item. As missões, as falas, as portas e os moradores vão para tabelas assim.

## E

**Eixos.** No jogo, x aponta para o leste, y para cima e z para o sul. No Unreal, X é leste, Y é sul e Z é altura.

**Elenco.** As pessoas de uma missão: nome na tela, figura, roupa, altura e onde cada uma está.

**Esqueleto e osso (ou junta).** As peças invisíveis que movem uma malha. O herói tem 627 ossos, e a maior parte move a roupa.

**Etiqueta.** A linha pequena embaixo de cada texto do jogo. Só há duas: "Bíblia Livre · referência" e "Narrativa do jogo".

**Exposição.** Quanto a imagem clareia ou escurece, como o olho que se acostuma ao sair de uma sala para o sol.

## F

**Fato.** Uma lembrança pequena que uma missão guarda, como a escolha feita num passo.

**Figura.** A chave que diz qual corpo uma pessoa usa, como `anciao` ou `pescador`. Sem a figura certa, a pessoa não aparece.

**`FText`.** O tipo de texto do Unreal feito para ser mostrado e, se for o caso, traduzido.

## G

**Gancho.** Um ponto em que a máquina das missões para e pergunta ao código da cena se ele quer fazer algo: ao começar, ao tocar, ao terminar.

**Gesto livre.** O que o jogador pode fazer por vontade própria, sem que uma missão peça: orar, abençoar, ensinar, repartir o pão, chamar. Sentar-se saiu do leque até a túnica fechar bem.

**GLB.** Um formato de arquivo 3D que junta malha, material, imagens e animação. As figuras do jogo são privadas, e os GLB delas não estão neste repositório.

**`GTACore`.** A pasta com as regras do jogo em Swift, sem tela. É de lá que vem quase todo número da planta.

## I

**IK (cinemática inversa).** A conta que parte do lugar da mão ou do pé e descobre como dobrar o braço ou a perna para chegar lá.

**Interchange.** O importador do Unreal que recebe arquivos 3D e troca metros e eixos pelos do motor.

## L

**LOD (nível de detalhe).** Versões mais simples da mesma forma, usadas quando ela está longe.

**Lumen.** O sistema do Unreal que calcula a luz que bate numa parede e clareia o resto da sala, e também os reflexos.

## M

**Malha.** A superfície de uma coisa em 3D, feita de triângulos.

**Marca.** No roteiro, a linha que diz onde uma pessoa está e o que faz a partir de um passo. No mapa, é o ponto que o jogador escolhe como destino.

**Material.** A receita que diz como uma superfície responde à luz: cor, aspereza, relevo, brilho de molhado.

**Metro e centímetro.** O jogo mede em metros; o Unreal, em centímetros. Todo lugar e toda distância são multiplicados por 100 na passagem.

**Morador.** Uma pessoa da cidade com casa, trabalho, rota e horário. Ela vive o dia mesmo sem missão.

**Motion Matching.** Técnica do Unreal que escolhe, a cada instante, o pedaço de movimento gravado que melhor combina com o que o corpo está fazendo. Precisa de muitas gravações para funcionar bem.

## N

**Nanite.** O sistema do Unreal que desenha só os triângulos que a tela consegue mostrar, mesmo em formas muito detalhadas.

**Narrativa do jogo.** Todo texto criado pelo projeto: falas de moradores, dicas de cena, resumos. Nunca se mistura com a citação bíblica.

**Navegação (*NavMesh*).** O mapa do chão onde uma pessoa pode pisar. Com ele, ela acha caminho até a porta ou até o poço.

**Niagara.** O sistema de partículas do Unreal: poeira, chuva, respingos, faíscas.

## P

**Passo.** Uma etapa de missão: ir, escutar, cuidar, levar, conduzir. Cada passo tem um objetivo na tela e uma regra que o encerra.

**Permanece.** O que uma missão deixa no mundo quando acaba: pessoas curadas que o reconhecem, um telhado remendado, um barco na praia.

**Ponte.** A ligação planejada entre as regras em Swift e o Unreal. `GTABridge` é a biblioteca, e `GTAExport` é a ferramenta que escreve os dados; as duas fazem parte do projeto Unreal, ainda não publicado.

**Ponto (de tela).** A unidade das medidas de interface no iPhone. Um ponto pode ocupar mais de um pixel.

## Q

**Quadro.** Cada imagem desenhada na tela. A 60 quadros por segundo, todo o trabalho de um quadro cabe em 16,6 milésimos de segundo.

**Quatérnio (*quaternion*).** Quatro números que guardam um giro em qualquer direção. Na passagem, (x, y, z, w) do jogo vira (−x, −z, −y, w) no Unreal.

## R

**Radiano.** Outra medida de ângulo, comum em código. Um radiano tem cerca de 57,3 graus.

**Raio.** A distância que basta para algo valer: chegar a um lugar, ouvir alguém, apertar um botão.

**Relevo, mapa de (*normal map*).** Uma imagem que finge pequenas saliências na superfície, como juntas de pedra, sem acrescentar triângulos.

**Roteiro.** O arquivo de uma missão, em `ios/Dados/missoes`: lugares, pessoas, passos, falas e fim.

**Rumo.** Para onde alguém olha, em graus. Zero é o norte, e o número cresce no sentido do relógio: 90 é leste.

## S

**Save.** O registro do progresso guardado no aparelho. Uma missão deixada no meio guarda o passo, não a posição de cada pessoa.

**Soquete (*socket*).** Um ponto preso a um osso, onde se encaixa um objeto. É assim que o pão fica na mão.

**Subsistema.** Um objeto do Unreal que existe uma vez só e cuida de um assunto do jogo inteiro, como as missões ou a hora do dia.

## T

**Traço (*trace*).** Uma linha invisível que o jogo lança para saber o que há adiante ou embaixo. Serve para achar a altura do chão.

## U

**UMG.** O sistema do Unreal para montar telas, botões e textos. Cada tela é um *widget*, e a planta usa o prefixo `WBP_`.

**Unreal Engine 5.9.** O motor de jogos escolhido como destino da planta. Ele traz prontos a luz, a física, a animação e as ferramentas de montagem.

## V

**Virtual Shadow Maps.** As sombras detalhadas do Unreal, feitas para trabalhar com o Nanite.

## W

**World Partition.** O sistema do Unreal que corta um mapa grande em pedaços e carrega só os que estão perto.

**World Position Offset.** Um ajuste do material que desloca a superfície na hora de desenhar. É como o vento pode mexer folhas e panos leves.

## Y

**Yaw e pitch.** Os giros do Unreal: *yaw* vira para os lados, *pitch* inclina para cima e para baixo. Para uma malha cuja frente é −Y, o yaw é igual ao rumo; para um personagem cuja frente é +X, é rumo menos 90.

---

## Se você tem pressa

| Do jogo | No Unreal |
|---|---|
| lugar (x, y, z), em metros | X = x × 100, Y = z × 100, Z = y × 100, em centímetros |
| rumo, em graus | yaw = rumo para uma malha com frente em −Y; yaw = rumo − 90 para frente em +X |
| velocidade, em m/s | × 100, em cm/s |

A conta completa, com as fontes, está na [parte 04](planta/04-missoes.md#12-conversão-de-lugares-e-ângulos).
