# Da soleira à margem

## Três maneiras de experimentar

**Corrida em Cafarnaum.** Procure uma mureta baixa de pedra com chão livre dos dois lados. Deixe as mãos livres, pegue embalo em linha reta e aperte **Espaço** ou **Pular** a cerca de um metro dela. Quando precisa de apoio, o personagem firma uma das mãos na pedra e traz as pernas pelo lado. Continue segurando a direção para sair correndo. Se a trajetória normal já passa, ele salta. Para subir devagar, aproxime-se, pare de frente e use **Subir**.

**Casa 67.** Abra a porta pelo centro. Entre, dê um passo para a direita e feche. Vá até o canto à esquerda da entrada e abra de novo. Para sair pelo espaço estreito, vire para a folha de madeira, selecione **Fechar porta** e use **E** ou o botão de ação. Afaste-se do giro, abra de novo pelo centro e volte à rua. O puxador interno também funciona nas outras casas. Se houver duas ações ao alcance, **Q** ou **Trocar ação** escolhe uma delas.

**Pedras e rampas.** Em **Lago**, saia pela lateral de uma rampa em Cafarnaum. Os pés procuram a pedra, a madeira ou o fundo, conforme a altura. Se for fundo, pare para boiar. Aproxime-se de frente para voltar. Ande pela borda baixa, pule se precisar ou escolha **Subir** com o apoio ao alcance. Experimente pedir [o leme a um pescador](LEME-R22.md).

## Como funciona

- O impulso da corrida exige pelo menos 3,85 m/s, aproximação de até 15° em relação à perpendicular, distância de 0,755 a 1,24 m e um obstáculo de 0,51 a 0,825 m acima do apoio. O gesto só usa muretas registradas, em terra firme, com espaço para a perna estendida. O caminho é revisto durante a travessia. Se alguém entrar nele, o corpo desce com gravidade a partir do último ponto seguro. Não há dano nem derrubada.
- Antes da queda, o personagem prepara os joelhos conforme a distância do chão e a velocidade. No contato, quadril, tronco e tornozelos amortecem o peso. A câmera acompanha o tronco durante a passagem rápida. A colisão continua a partir da altura dos pés.
- A margem usa as faces superiores dos afloramentos de basalto, agrupadas em células de 25 cm. Os degraus e a prancha também têm consulta de apoio visual por pé. O ajuste visual não move o corpo lógico. Ainda pode haver contato imperfeito na troca rápida entre duas pedras de alturas diferentes.
- Ao fechar o mapa, **Espaço** continua a acionar o botão em foco até você retomar o movimento com **WASD** ou as setas. Depois disso volta a ser o comando do personagem. A dica do pescador recebe espaço adicional quando o cartão está aberto em tela pequena.

## Cobertura e limites

Na simulação da vila, o apoio correndo foi concluído 609 vezes em 39 das 50 muretas. Uma passagem foi interrompida em segurança. A subida parada continua disponível quando a aproximação e o topo estão livres. A passagem rápida depende de altura, largura e espaço para pousar.

Na margem, 274 saídas laterais de rampas permitiram retorno andando, saltando ou subindo nas malhas de PC e celular. Antes, 24 permitiam o percurso. São medições de simulação sobre a geometria do cenário. No ensaio de portas, as casas 36, 49, 59, 67 e 93 tinham vãos menores que o corpo com a folha aberta. O puxador permitiu sair nos 25 percursos testados, a 15, 30, 60, 90 e 120 Hz.

### Reprodução em navegador

Use a compilação local em HTTP e uma instalação de Playwright com os navegadores correspondentes. Ajuste a URL se necessário.

```sh
node tools/check_traversal_controls.mjs
node tools/check_traversal_controls.mjs --webkit
node tools/check_village_mobility.mjs --webkit --url=http://127.0.0.1:4173
node tools/check_fishing_trip.mjs --chart --loan --url=http://127.0.0.1:4173
node tools/check_fishing_trip.mjs --webkit --chart --pier --loan --url=http://127.0.0.1:4173
```

O ensaio de mobilidade posiciona o personagem uma vez no início de cada local e controla a aproximação por comandos de jogo. O do pescador começa no cais e usa os comandos de jogo durante todo o percurso, com a câmera orientada para os destinos. Os testes de interface usam uma página isolada. Toque automatizado no WebKit de Linux não reproduz a GPU, os gestos de sistema ou a pressão de memória de um iPhone físico.
