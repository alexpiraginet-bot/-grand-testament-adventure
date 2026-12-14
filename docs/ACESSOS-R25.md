# O barco de Zebedeu e os bancos da praça

## Encontre o barco

1. Escolha o episódio do chamado dos pescadores. Siga o caminho da praça até a praia, converse com Simão e vá até a margem de Zebedeu. Conclua o episódio e aguarde o fim da cena. O elenco e o barco continuam no lugar durante a história.
2. No mesmo perfil, abra outra vez o jogo e escolha **Explorar a Galileia**. O leme extra fica disponível nessa visita independente. O passeio que continua a cena final ainda faz parte do episódio.
3. Abra o mapa com **M** ou pelo radar. Procure **Zebedeu**. Para ir por terra, marque **Margem · Zebedeu**. Para achar a embarcação na água, escolha **Barco de Zebedeu · a remo**. A primeira marca fica na praia. A segunda acompanha o casco livre.
4. Da praia, nade cerca de 26 metros na direção do barco. Vire-se para a lateral, junto ao banco de trás. Quando aparecer **Subir**, toque no botão ou aperte **Espaço**. Para remar, use o analógico ou **WASD**.
5. Em águas abertas, pule em linha reta e pouse no convés. Para sair, aponte para o lado e pule quando aparecer **Nadar**. O barco fica à sua espera. Posicione-se junto à lateral para voltar ao leme.

O barco usa o modelo da história. Antes de concluir o episódio, há [23 barcos pilotáveis](LEME-R22.md), incluindo os de trabalho e os que exigem ajuda ou permissão. Com a visita liberada, são 24. A posição das embarcações vale pela sessão. O progresso da história precisa ter sido gravado no perfil. O procedimento não depende de reiniciar ou apagar uma jornada.

## Descanse na praça

Procure um banco com almofada dobrada perto da padaria. Em exploração livre, aproxime-se de mãos livres, olhe para o assento e selecione **Descansar**. Confirme com **E** ou no botão de ação. Para alternar com outras opções, use **Q** ou **Trocar ação**.

O tempo avança um período. O personagem se aproxima, gira e senta. Você pode interromper o caminho com **Parar**. Use **Levantar**, ande ou peça um salto para sair. Basta pedir o salto uma vez. Ele acontece quando o personagem termina de se erguer. Se o caminho estiver ocupado, se estiver com carga ou conduzindo um animal, ainda é possível passar o período de pé. O salvamento não guarda uma pose presa ao banco.

## Volte do lago

- Para sair da água pelo cais, vire-se para uma borda livre e use **Subir**. Há espaço reservado para as mãos e os braços entre as estacas. Se estiver de frente para um poste, desloque-se um pouco para o lado.
- No encontro com o pescador do **Junco**, puxe [o cesto](CESTO-R19.md) até o barco. Com a câmera automática e a tela estreita, a câmera se afasta e acompanha a alça sem mudar a direção do nado. A opção de movimento reduzido mantém o enquadramento original.
- Para usar os três barcos presos ao primeiro cais, siga as [instruções de manobra](PRIMEIRO-CAIS-R20.md). Para sair de um lugar sem passagem, use **Menu → Jornada → Voltar a lugar seguro**.

## Como reproduzir

Sirva o diretório do jogo em HTTP local. Defina a variável PLAYWRIGHT_PATH se o Playwright estiver fora do projeto e indique o WebKit instalado com PLAYWRIGHT_WEBKIT_EXECUTABLE_PATH quando necessário.

```sh
node tools/check_visit_boat.mjs --url=http://127.0.0.1:4173 --shots=ensaio/historia
node tools/check_street_passage.mjs --url=http://127.0.0.1:4173 --webkit --bench --shots=ensaio/salto
node tools/check_street_passage.mjs --url=http://127.0.0.1:4173 --webkit --bench --stand --shots=ensaio/levantar
node tools/check_street_passage.mjs --url=http://127.0.0.1:4173 --webkit --pier-edge --shots=ensaio/cais
```

O primeiro teste abre um perfil temporário. Usa o caminho da história, o analógico simulado, a orientação da câmera e os botões na tela. Na nova visita posiciona o personagem uma vez na margem e continua pelos controles. A opção `--short` também prepara a posição dos três objetivos do episódio. Os demais testes preparam o ponto inicial de cada cena. O tempo de simulação é controlado, com intervalos de até 250 ms na caminhada longa. Esses ensaios não estimam o FPS nem substituem um teste em iPhone físico.
