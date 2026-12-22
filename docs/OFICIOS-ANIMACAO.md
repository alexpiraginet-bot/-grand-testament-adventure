# Gestos de trabalho nas casas

## Como ver a moagem

Entre numa casa que tenha moinho e leve um pouco de grão na bolsa. Fique de frente para a pedra a cerca de um metro do centro, pare e escolha **Moer grãos** com **E** ou pelo botão da mão. O personagem se inclina, acompanha o cabo de madeira com uma das mãos, dá uma volta na pedra e solta o cabo. A mão escolhida depende do lado da aproximação.

O gesto completo corresponde a 1,9 segundo de preparo. O primeiro e o último trecho, com cerca de um terço de segundo cada, servem para pegar e soltar. Ao voltar a andar ou virar o corpo, o personagem solta o cabo. O preparo continua segundo as regras da bolsa. A pausa interrompe a animação junto com o preparo.

O encaixe exige uma distância horizontal de 0,645 a 1,215 metro do centro e um desvio frontal inferior a 0,72 radiano, cerca de 41 graus. A ação do jogo tem alcance maior. Se a mão não alcança o cabo com segurança, o personagem pode fazer um gesto breve ou apenas olhar. A interação não reposiciona o jogador.

## O que se move

- O encaixe na pedra percorre uma circunferência de 21,4 cm de raio. O cabo de 1,055 m articula nesse encaixe. Cada aproximação define uma altura de pega, que permanece fixa durante a volta. O cabo comprido é uma adaptação para jogar em pé. A forma e as medidas não foram validadas como réplica arqueológica.
- A coluna, o pescoço e a cabeça orientam o corpo para o trabalho. O cálculo dos cotovelos usa as distâncias reais entre ombro, cotovelo e punho. A camada altera somente rotações da parte superior do esqueleto. Raiz, pernas, pés e comprimentos dos ossos permanecem sob controle do jogo.
- Cada mão tem uma calibração própria de palma, polegar e falanges. O cabo ocupa mais uma malha instanciada por conjunto de casas. A animação do corpo roda apenas para o protagonista que está interagindo.
- Na porta, a mão acompanha a face escolhida no início da abertura ou do fechamento. No jarro, cesto, forno e lamparina, o braço aponta para a região de uso e o olhar acompanha o movimento. Na esteira, há uma inclinação do olhar. Esses gestos não prendem o objeto à mão. Só o moinho tem a pega sincronizada com a ferramenta.
- A coleta, o preparo e os itens continuam a cargo de `Household`. A camada não altera os arquivos GLB, as animações originais ou o estado salvo. O contato é calculado por cinemática inversa. Os dedos não simulam forças, atrito ou compressão.

## Integração

O ciclo chama `DomesticPose.restore()` antes de atualizar a animação do personagem. Uma interação aceita inicia `start(id)`. Depois da atualização dos ofícios, `update(dt, velocidade, bloqueio)` aplica o gesto sobre a pose atual. Diálogos, embarque, carga, pesca e gestos com animais têm prioridade. `contents.update(pos, tempo, domesticPose.lever)` desenha a alavanca na orientação usada pelo braço. A pedra e a mão consultam o mesmo progresso de moagem. Um esqueleto incompatível desativa a camada.

Em uma sessão de desenvolvimento com `?debug=1`, consulte `window.__gta.domesticPose()`. O campo `engaged` identifica o período de pega plena. `contactError` mede em metros a distância da referência calibrada da palma até o centro do cabo durante essa fase. O número não mede a distância entre todos os triângulos das duas malhas.

## Verificação

```sh
npm run typecheck
node --test test/domestic-pose.test.ts
```

O teste geométrico roda sem navegador. Para os demais, prepare o modelo licenciado do protagonista com `npm run assets` se ainda estiver ausente. Sem o GLB, o executor sinaliza os testes de esqueleto como ignorados.

A suíte mede o ponto de pega contra a matriz efetivamente usada pela instância do cabo e verifica os pés e a escala dos ossos. Também acompanha os vértices deformados da palma e de cada dedo. Em cada grupo de vértices, o mais próximo do eixo deve ficar a até 1,5 mm do raio nominal de 19 mm na região da pega. É uma amostra da superfície. O teste não descarta toda interseção possível entre triângulos.

Outros cenários cobrem pausa, liberação ao caminhar, giro contra obstáculo, troca de ação, saída da casa e aproximações junto à ponta da porta em movimento.

### Varredura regional

O teste regional usa duas distâncias e três direções em cada moinho. Por padrão ele mede a meia-volta. Para reproduzir a amostragem com sete instantes por giro, use o comando abaixo em um terminal compatível com Bash.

```sh
GTA_MILL_SWEEP=1 node --test test/domestic-pose.test.ts
```

Na malha regional de 1.679 casas, o ensaio encontrou 840 moinhos e avaliou 5.040 aproximações. As 35.280 poses mantiveram os ossos dos pés no lugar. A maior diferença entre o centro da pega e o eixo do cabo, incluindo a conversão da matriz para 32 bits, foi de aproximadamente 0,501 mm. O ensaio mede o esqueleto e as instâncias em CPU. A circulação de moradores, os obstáculos externos e a velocidade da placa gráfica ficam fora dessa medição.
