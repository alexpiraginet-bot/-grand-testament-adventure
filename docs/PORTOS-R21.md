# Cinco portos na mesma viagem

Comece em **Lago** ou **Explorar a Galileia**. O episódio bíblico tem seu próprio roteiro. As quatro barcas de carga de **Genesaré, Magdala, Tibérias e Betsaida** agora podem sair do cais. Junto das [doze embarcações acessíveis em Cafarnaum](PRIMEIRO-CAIS-R20.md), são **16 barcos pilotáveis** nesta versão regional.

## Cafarnaum → Betsaida → Cafarnaum

1. Abra **Mapa → Barcos**. Busque **barco de pesca**, marque o resultado e aguarde o cálculo de **Seguir**. A lista mostra a distância em linha reta. A faixa da rota mostra o caminho que cabe ao personagem. Entre os dois cais, parte dele passa pela praia.
2. Embarque no segundo cais. Espere o fim da saída. Use **Trocar ação** ou **Q** até encontrar **Navegar para Betsaida**. Confirme com o botão da ação ou **E**. A vela se abre em água funda e a travessia pode chegar a 4×. Sempre é possível assumir o leme em viagem livre.
3. Depois de descer em Betsaida, abra **Mapa → Barcos** e busque **embarque betsaida**. Selecione a barca de carga e siga o caminho na madeira. A passarela fica antes da ponta, no lado oposto ao barco de pesca. Libere as mãos e pare de conduzir animais antes de embarcar.
4. Use **Embarcar**. Espere o personagem atravessar a prancha. Segure a direção indicada ou escolha **Concluir saída**. O varejão afasta a lateral do cais e a barca contorna os postes. Inverta o sentido para voltar. Se preferir parar, solte o direcional ou use **Parar manobra**.
5. Ao sair do canal, navegue, pule no convés ou salte para uma lateral livre. Aproxime-se da lateral nadando e escolha **Subir**. No mapa, procure **canal betsaida**. A marca é o ponto de aproximação. Vá até ela, pare e confirme **Atracar no cais**. Siga a indicação ou use **Concluir atracação** para retornar à passarela.
6. O barco de pesca continua no outro lado. Vá à ponta ou ao acesso em terra e embarque novamente. Ao fim da manobra, escolha **Voltar a Cafarnaum**. Depois de atracar, use **Desembarcar**. Experimente os outros três portos.

A busca aceita termos em qualquer ordem, com ou sem acento. No teclado, **/** na aba de barcos leva ao campo. **Enter** leva ao primeiro resultado e outra confirmação marca o destino. O direcional do controle também percorre a lista. O mapa informa quando a aproximação é a pé, a nado ou através de um canal.

## Escala, acesso e limites

- As barcas de carga são menores, com vela recolhida. Cada uma tem uma origem fixa. O equipamento de navegação, as cordas, o apoio dos pés, o salto, o nado e a câmera consultam o mesmo casco. Ele continua aparecendo ao se afastar da cidade. Um casco deixado no lago continua na visita até a volta do jogador. As posições transitórias das embarcações não persistem após recarregar.
- A travessia da prancha é guiada. Uma pessoa no caminho pode interromper o avanço e a passagem de outro barco pode exigir esperar ou inverter. A entrada de cada canal aceita até dois metros de erro com o barco quase parado. O menu **Pausa → Jornada → Voltar a lugar seguro** recupera um apoio seco livre.
- As ligações guiadas entre portos pertencem ao barco de pesca do segundo cais. A barca de carga tem leme livre e assistência apenas na manobra. Não é preciso comprar uma viagem.
- Sete embarcações ainda têm tripulação. Há cumprimento e o [pedido do cesto](CESTO-R19.md) junto ao pescador de Cafarnaum. O empréstimo do leme por um pescador exige preservar seu lugar a bordo. O barco de Zebedeu continua reservado ao episódio.
- O posicionamento dos cais, as casas e a população são uma interpretação de jogo. Consulte [o levantamento regional](GALILEIA-R17.md) para as medidas do terreno e a distinção entre personagens registrados e a população simulada ao redor do jogador.

## Verificação

Com Node 24, dependências instaladas e Playwright disponível para a prova local, rode a compilação e sirva a pasta `dist`.

```sh
npm run build
python3 -m http.server 4173 --bind 127.0.0.1 --directory dist
# Em outro terminal
node tools/check_port_passage.mjs --webkit --url=http://127.0.0.1:4173 --shots=/tmp/betsaida --return
node tools/check_fishing_trip.mjs --webkit --chart --pier --url=http://127.0.0.1:4173 --shots=/tmp/cafarnaum
```

O primeiro teste começa no primeiro cais, usa o mapa e a caminhada guiada, navega com o barco de pesca e troca para a barca de carga. A opção `--return` inclui o percurso de volta. Escolha `--boat=41`, `42`, `43` ou `44` para Genesaré, Magdala, Tibérias ou Betsaida. Em renderização por software o limite de tempo por quadro do primeiro roteiro é de 500 ms. Os comandos são os da interface. Não é preciso injetar uma partida, editar o inventário ou reposicionar o personagem.

As suítes de física e geometria em `test/regional-boat.test.ts`, `test/regional-pier-access.test.ts`, `test/lake-quay.test.ts` e `test/foot-placement.test.ts` usam o relevo, os controladores e as malhas do projeto. A simulação de física a 14, 30 ou 60 Hz não é uma medição de FPS. WebKit em Linux não substitui um iPhone físico.
