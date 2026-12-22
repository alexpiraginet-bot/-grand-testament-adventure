# O cesto de junco

Encontro opcional da exploração livre de Cafarnaum. O pescador precisa de ajuda para recuperar um cesto que caiu do barco. A história e as falas são ficcionais. O episódio bíblico mantém seus próprios objetivos, diálogos e embarcação.

## Como encontrar o pescador

1. Escolha **Lago**. Quando os moradores terminarem de carregar, abra o mapa com **M** ou o radar. Em **Barcos**, marque **Encontre o pescador** e feche o mapa. A marca fica a oeste do primeiro cais, à direita de quem olha para o lago a partir da vila.
2. Corra para a ponta, pule e nade até a popa do veleiro de vela recolhida. Também dá para chegar pilotando outro barco. O homem acena. Na água você pode cumprimentá-lo ou escolher **Ajudar o pescador**.
3. Acompanhe a indicação do cesto ao sul. Siga a nado ou suba pela lateral do Barlavento, que está próximo. A água faz o cesto derivar e uma proa rápida o afasta. Aproxime-se devagar e use **Recolher cesto** quando o botão aparecer.
4. Ao nadar, uma corda puxa o cesto ao seu lado. Ele vai para as costas em terra e para o convés a bordo. Você pode trocar de meio de transporte durante a busca. Volte ao pescador, use **Devolver cesto** e confira o objeto na popa após a resposta.

| Comando | Teclado | Toque | Controle Xbox |
| --- | --- | --- | --- |
| Escolher outra ação | Q | Trocar ação | X |
| Confirmar o texto atual | E | Botão da ação | A |
| Pular, tomar impulso ou subir | Espaço | Botão contextual de movimento | B |

O pedido preserva o destino pessoal do mapa. Uma marca explícita no pedido acompanha a troca de objetivo. Para chegar por conta própria, solte a marca. Um indicador de rumo sobre a água não inicia caminhada nem viagem automática. A aba Barcos tem oito barcos livres e um atalho para os portos. O nono barco jogável, o de pesca, parte do segundo cais. Veja a [lista da frota](TRAVESSIA-R18.md#frota).

## O que mudou

- O cesto flutua na superfície animada. Uma amarra limita o alcance a 11 m do centro da rede. A física calcula afastamento, giro e deslizamento pelo casco. O som da cortiça acompanha a direção do objeto. O mapa e o texto continuam úteis sem áudio.
- A ação de recolher considera a lateral do convés e é revalidada a cada quadro. Durante um segundo após a ação desaparecer, o mesmo botão não dispara por engano um mergulho ou retorno. A troca deliberada de ação e o botão separado de salto continuam disponíveis.
- O registro local de cada partida conserva o pedido, a recuperação e a entrega. A posição transitória da física e a velocidade do barco não são salvas. Se o armazenamento falhar, a interface informa que o progresso vale só na visita. O pescador precisa estar carregado e visível para aceitar ou concluir o pedido.
- A subida da água usa a altura da viga, a inclinação do tronco, o apoio dos braços e a flexão dos joelhos. Em terra, a câmera procura passagem por cima ou pelo ombro quando uma quina bloqueia a visão. Uma correção no comprimento do passo evita cancelar a rota guiada perto de algumas portas.
- Quando falta espaço no mercado, o morador pode recuar um passo, inclinar os ombros e responder enquanto volta à rotina. Escolher uma conversa interrompe a fala de passagem e conserva a recuperação do corpo. Falar preserva os figos. Cada presente exige escolher a oferta novamente.
- O leitor de texturas de modelos locais usa diretamente os dados de imagem incorporados em GLB quando disponíveis. O caminho para imagens externas continua disponível.

## Validação repetível

Com Node 24 e as dependências do projeto, rode `npm run build`. Sirva a pasta `dist` em uma porta local. As verificações de navegador usam Playwright em perfil isolado. Se necessário, indique o pacote por `PLAYWRIGHT_PATH` e os binários por `PLAYWRIGHT_EXECUTABLE_PATH` ou `PLAYWRIGHT_WEBKIT_EXECUTABLE_PATH`.

```sh
python3 -m http.server 4173 --bind 127.0.0.1 --directory dist
# Em outro terminal
node tools/check_traversal_controls.mjs
node tools/check_traversal_controls.mjs --webkit
node tools/check_fishing_trip.mjs --url=http://127.0.0.1:4173 --shots=/tmp/galileia-teclado
node tools/check_fishing_trip.mjs --url=http://127.0.0.1:4173 --webkit --chart --shots=/tmp/galileia-toque
```

O roteiro percorre cais, água, pescador, Barlavento, cesto e entrega sem reposicionar o personagem. Verifica a posição do cesto no barco do proprietário e reabre a visita no mesmo perfil. A câmera recebe o rumo calculado a partir do diagnóstico local. O deslocamento usa eventos de teclado ou analógico sintético e os botões usam teclado ou toque do navegador. O limite de 120 ms por quadro facilita o teste com renderização por software. A execução em WebKit no Linux com dimensões de celular não mede temperatura, consumo, desempenho ou gestos físicos de um iPhone.

Para testar manualmente a liberdade de circulação, tente o trajeto completo a nado, repita a volta com o cesto em outro barco e salte para a água outra vez. Entre na vila, atravesse o beco ao lado da padaria, fale com alguém durante o pedido de desculpas e confira a contagem de figos antes e depois de uma oferta. Se o caminho estiver ocupado use **Pausa → Jornada → Voltar a lugar seguro**. O terreno tem limites, paredes, portas, degraus altos e zonas rasas que os cascos não atravessam.
