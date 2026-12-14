# Ofícios de Cafarnaum

## Levar e soltar objetos

Procure **Mesa de artesanato** no mapa. Há 72 mesas com três posições cada. Ao começar a partida, cada uma tem duas peças e um espaço para receber outra. A mesa mais próxima fica a poucos passos do início do percurso.

1. Chegue perto e olhe para o jarro, o cesto, a tigela ou o novelo.
2. Aperte **E** ou toque no botão com a mão. A ação exibida no botão é a que será executada.
3. Leve a peça até uma mesa com espaço ou vire-se para um trecho de chão livre.
4. Escolha **Pôr na mesa** ou **Pôr no chão** para apoiar a peça. Para mudar de ação, use **Q** ou toque em **Trocar ação**. **Soltar** faz a peça cair das mãos. **Lançar** faz um gesto de baixo para cima e exige espaço livre adiante.
5. Para recuperar uma peça inteira, espere que pare de se mover, aproxime-se e use a mão novamente.

Ao soltar correndo, a peça leva parte do impulso do personagem. Um novelo rola mais que uma tigela. É possível empurrar peças do chão ao caminhar. As mesas são fixas.

## Cerâmica e cacos

Um jarro ou uma tigela pode se partir em uma queda forte. Em terreno plano, a queda da altura das mãos costuma preservar o objeto. **Lançar · frágil** aumenta a altura da trajetória e o risco de quebra. Quando um morador ou animal ocupa o trecho, aparece **Espere a passagem**. Se alguém entra na frente durante o movimento, a peça perde velocidade horizontal.

Ao quebrar, o jarro se separa em 32 partes, incluindo as duas alças. A tigela se divide em 21. Depois que os cacos se assentarem, chegue perto e escolha **Recolher cacos**. A olaria repõe a peça em até dois segundos de jogo. Se você deixar os cacos, eles somem em 14 segundos e a reposição ocorre 24 segundos depois do impacto. A peça volta a um espaço livre da mesa de origem ou, se estiver lotada, de outra mesa próxima. Essa reposição não altera a bolsa, o saldo nem os objetivos do jogador.

## O jarro da olaria

A encomenda usa um jarro próprio, exibido nas mãos até a entrega na banca indicada. Apoie primeiro o que estiver carregando. Só o sistema de comércio escolhe o destino, conclui o pedido e paga a recompensa. A pesca também requer as mãos livres.

## Dentro das casas

Nos aposentos cobertos, o piso de terra batida começa depois da soleira. Os tecidos deixam livres as janelas, os batentes e as passagens. As tábuas sob as janelas recebem cerâmicas e cestos. No pátio, prateleiras e varais acompanham o trabalho da casa. Uma bandeja de fibras trançadas e um feixe de cordas aparecem perto de alguns fornos.

A lamparina, o cesto de grãos, o forno, o moinho, a água e a esteira conservam suas ações domésticas. O conteúdo das prateleiras faz parte da ambientação. As peças transportáveis ficam nas mesas de artesanato.

## Implementação e limites

- As formas e decorações são interpretações visuais para o jogo. Os locais das mesas seguem a circulação dos moradores e as rotas das missões. O posicionamento não atribui achados arqueológicos às casas.
- A cerâmica tem perfis internos e externos, engobe e alças. A trama dos cestos alterna os fios em torno das hastes. De perto, aparecem também as voltas do novelo e as juntas das tábuas. A madeira reutiliza os materiais PBR já creditados no catálogo do projeto.
- Os detalhes dos interiores são compartilhados por instâncias. A seleção prioriza a casa atual e entradas próximas, com até duas casas detalhadas simultaneamente no celular ou quatro no computador. O restante mantém as formas básicas dos móveis.
- A simulação avança em intervalos de 10 ms. Usa gravidade, atrito, massa, restituição e colisões por aproximações de volume. Em uma colisão oblíqua, a superfície desvia a peça preservando o movimento tangencial. Um lançamento pode passar sobre outra peça no chão. Se a tocar na descida, as duas trocam impulso. Não há empilhamento estável. Painéis, mesas e móveis continuam a reservar sua área no chão durante a trajetória, assim como a varredura das portas e os degraus.
- A quebra depende da componente vertical da energia cinética no contato. O limite de 32,2 J para o jarro de 2,7 kg e o de 12,6 J para a tigela de 1 kg são ajustes de jogabilidade. A velocidade, o desnível e a massa determinam o resultado. As indicações sonoras de contato acompanham a simulação.
- Os cortes da parede da peça aproveitam o perfil da cerâmica e o engobe. Cada caco tem espessura, face interna e borda de argila exposta. A trajetória considera o piso e os obstáculos do cenário. No PC instalado, **Pausa → Ajustes → Física avançada da cerâmica** ativa dois subpassos de 5 ms para os cacos, a 200 Hz. Após os primeiros 40 ms, os cacos da mesma quebra também trocam impulsos entre si. O breve intervalo permite a separação inicial das bordas. A opção vem ligada no aplicativo. No navegador e com a opção desligada, a integração dos cacos usa 100 Hz e omite os contatos entre eles. Nos dois casos, os moradores e os animais podem passar pelos fragmentos. Um único lote dinâmico desenha as duas quebras mais recentes no passe de cor, com sombras projetadas só no computador. Os vértices deixam de ser atualizados quando os fragmentos param. A remoção dos mais antigos preserva o prazo de reposição.
- O personagem conserva a animação original. Uma camada de cinemática inversa ajusta ombros, cotovelos, punhos e abertura dos polegares às dimensões de cada objeto. A camada também acompanha o lançamento e a pesca, aceita alvos independentes para os dois pulsos nos remos e é retirada antes da atualização do clipe seguinte.
- A chave local `gta.workshop.r16.<id da partida>` guarda unicamente as alterações das peças. Ao retomar uma queda, a peça repousa sobre a superfície de apoio. Se esta estiver ocupada por outra peça no instante do salvamento, a retomada usa um espaço livre de mesa. A partida registra o tempo restante de reposição no último salvamento das peças. Os cacos visuais expiram ao mudar de partida. Altura, movimento e inventário são recalculados ou vêm dos sistemas próprios. Dados incompatíveis não são aplicados nem sobrescritos.

## Verificação

Execute `node --test test/interiores*.test.ts test/handwork*.test.ts test/animated-actor.test.ts test/hero-posture.test.ts`. Os testes usam a topografia e o traçado de Cafarnaum, exercitam as 144 peças em quedas e lançamentos, verificam os limites da geometria e, com o modelo licenciado disponível, conferem o alcance dos braços durante repouso e caminhada. O teste de fragmentação compara trajetórias com passos de 10 ms e lotes de até 160 ms. Verifica também a ocupação das mesas, a reposição, as retomadas e a passagem de pessoas ou animais. A verificação dos interiores usa as caixas das malhas renderizadas e testa 17 posições de cada folha de porta.

### Ensaio lado a lado

No teste `side-by-side demo` de `test/handwork-fracture.test.ts`, o personagem está parado e o mesmo modelo de jarro parte da mesma altura em duas simulações independentes, sobre um piso plano. As colunas medem o primeiro contato. O valor de energia considera só a componente vertical da velocidade.

| Ação | Instante | Velocidade vertical | Energia vertical | Resultado |
| --- | ---: | ---: | ---: | --- |
| Soltar | 0,42 s | 4,24 m/s | 24,27 J | Inteiro |
| Lançar | 0,85 s | 5,20 m/s | 36,45 J | 32 cacos |

O vídeo do ensaio apresenta 100 passos de simulação por segundo em um arquivo de 30 quadros por segundo, em câmera lenta a 0,30×. As imagens vêm de uma cena isolada em WebGL 2, com a câmera acompanhando cada peça. O teste automatizado usa o mesmo simulador e dispensa o renderizador. O ritmo de reprodução não mede o desempenho do jogo.

### Desnível das ruas

Duas capturas da vila registram **Lançar** com o mesmo jarro de 2,7 kg, o personagem parado e a trajetória livre. O desnível compara o piso sob o personagem com a superfície do primeiro impacto. O cenário foi executado no Chromium em WebGL 2, com renderização por software, perfil leve e enquadramento de teste.

| Desnível | Velocidade vertical | Energia vertical | Resultado |
| --- | ---: | ---: | --- |
| Subida de 20,2 cm | 4,80 m/s | 31,16 J | Inteiro |
| Descida de 14,8 cm | 5,49 m/s | 40,70 J | 32 cacos |

Na descida, **Recolher cacos** retirou os fragmentos e o jarro voltou ao primeiro espaço da mesa de origem. Os resultados dependem do local de lançamento e da passagem de moradores ou animais. O teste `the same release survives a rising street and fractures downhill` isola o efeito da inclinação em duas rampas de 9%.
