# Pedir passagem na Galileia

## Experimente na viela da padaria

Em **Explorar a Galileia**, aproxime-se de alguém que esteja parado no seu caminho. Fique de frente, a um ou dois passos de distância. A primeira opção é conversar. Se a pessoa tiver espaço para sair de lado, procure **Passagem** embaixo de **Trocar ação**.

1. Use **Q** ou **Trocar ação** até ver **Pedir passagem**. Se estiver com figos, a oferta do presente continua separada. No controle Xbox, use **X** para escolher.
2. Confirme com **E**, com o botão de ação ou com **A** no controle Xbox. O personagem pergunta “Com licença, posso passar?”. Espere a resposta. A pessoa dá um passo para o lado, deixa espaço e depois retoma a rotina.
3. Siga em frente. Se esbarrar antes que o caminho esteja livre, os ombros cedem e o personagem pode se desculpar. A pessoa permanece em pé. Há um intervalo entre as falas para não repetir a conversa a cada passo.

Os textos aparecem em português na tela. Em **Pausa → Controles**, o jogo mostra os botões do controle conectado. No teclado, **Q** e **E** devolvem o foco à partida mesmo sem andar depois de fechar o mapa. Enquanto se navega pelos botões com **Tab**, o **Espaço** ainda os aciona.

Quando você para diante de alguém, a câmera procura uma pequena abertura à esquerda ou à direita para que a pessoa fique à vista. O ajuste exige espaço livre e respeita a rotação manual, a configuração de câmera automática e a preferência de movimento reduzido.

### Quando a opção aparece

O pedido é para o primeiro pedestre no caminho, a até 1,92 m de distância. A verificação considera a largura de ambos, uma faixa livre após o encontro e espaço para se afastar e voltar. A opção é recalculada no momento da confirmação. Pode sumir quando alguém atravessa a rua, a pessoa se vira para outra atividade ou a passagem fica ocupada.

Vendedores em serviço, carregadores, caravanas e pessoas ocupadas mantêm suas atividades. Não há pedido durante o episódio, em uma entrega, ao conduzir um animal ou em um percurso automático. No cais e no lago há [outras interações](LEME-R22.md). Troque de ação perto do pescador para pedir o leme.

## Da água à areia

Saia de uma praia pelo raso e caminhe pela areia. Olhe para trás ou use **Modo foto**. As sandálias deixam marcas de água que secam em cerca de três segundos. Os dois pés alternam, e a frente e o calcanhar de cada sandália se molham separadamente conforme a onda e a altura do pé. Em telas leves, o jogo só desenha as marcas molhadas enquanto aparecem. Em gráficos mais altos, a depressão seca permanece por mais alguns instantes.

A camada de umidade não cria objetos físicos nem modifica o inventário. Não há marca em pleno voo, durante o nado, no convés, dentro de uma casa ou onde o contato da sola com o terreno é incerto.

## Reprodução

Execute os comandos em um servidor local com a compilação do jogo, Playwright e WebKit. Omitir `--webkit` usa Chromium com teclado.

```sh
node tools/check_street_passage.mjs --webkit --url=http://127.0.0.1:4173
node tools/check_street_passage.mjs --webkit --bump --url=http://127.0.0.1:4173
node tools/check_street_passage.mjs --webkit --shore --url=http://127.0.0.1:4173
node tools/check_traversal_controls.mjs --webkit
```

Cada execução cria uma visita local, posiciona uma vez o personagem e avança o relógio da cena em intervalos controlados. O percurso usa os comandos do jogo. Não edita moradores, progresso ou inventário. A opção `--shots=PASTA` registra telas e medições. A câmera de inspeção da areia usa o modo foto com o personagem oculto.

## Medidas de simulação

Houve 24 comparações em CPU, em três ruas, com 40 e 240 pessoas próximas, a 14, 30, 60 e 120 atualizações por segundo. Nas rotas dirigidas ao pedestre, o pedido seguido de uma espera evitou os 24 contatos reproduzidos sem aviso. Isso depende da posição e do tempo de reação de cada pessoa.

A simulação também evita calcular a visibilidade até o pátio de ensino quando a missão não oferece uma ação ali. Para os obstáculos, o primeiro filtro do raio elimina volumes fora do alcance antes do cálculo exato. Nos ensaios isolados dessas duas alterações, a mediana do trecho de simulação na praça de Cafarnaum passou de 1,691 para 1,040 ms, com atividade máxima. Em Magdala, de 1,723 para 0,962 ms. Os 2.700 pares de atualizações deram o mesmo estado de movimento e visibilidade. Esses tempos medem uma parte do processamento em CPU, sem renderização, e não permitem deduzir o FPS da placa de vídeo.
