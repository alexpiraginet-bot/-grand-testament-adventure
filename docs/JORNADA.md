# Jornada da Galileia

Em **Explorar a Galileia**, abra **Jornada** e escolha **Começar rota**.
Na primeira parada, leve pão da banca ao lado da praça de Cafarnaum até
os trabalhadores de Corazim. O mapa indica onde ficar diante de cada banca.
Use **E** ou o botão da mão para executar a ação indicada. **Q** ou um toque
no rótulo alterna entre a encomenda e as ações comuns do comerciante.

Cada entrega paga a viagem e já indica onde retirar a próxima encomenda.
É possível explorar as casas, trocar mercadorias ou navegar no intervalo.
**Pausar rota** guarda a etapa e a carga. **Retomar rota** volta a mostrar o
objetivo. A campanha bíblica tem sua própria progressão. Os pedidos da feira
são textos autorais, identificados como **Narrativa do jogo**.

## Primeira volta

| Etapa | Retirada | Entrega | Pagamento |
| --- | --- | --- | ---: |
| A primeira fornada | Pão em Cafarnaum | Banca de grãos de Corazim | 3 moedas |
| Água para o barro | Água em Corazim | Oficina de cerâmica de Betsaida | 3 moedas |
| A volta dos barcos | Figos em Betsaida | Mesa de pescados de Genesaré | 5 moedas |
| O trigo do vale | Grãos em Genesaré | Mesa do pão de Magdala | 2 moedas |
| Do forno ao lago | Pão em Magdala | Banca de grãos de Tibérias | 4 moedas |
| De volta à mesa | Figos em Tibérias | Mesa do pão de Cafarnaum | 5 moedas |

Em Magdala, a banca que recebe os grãos entrega o pão da etapa seguinte.
Use a nova ação sem sair da mesa. Ao retornar a Cafarnaum começa outra
volta, com destinos e produtos diferentes. O jogo percorre as 120 ordens
possíveis dos cinco outros povoados antes de repetir a sequência. Depois
das seis histórias iniciais, doze histórias curtas variam com a encomenda.

### Provisões e moedas

A banca pode separar uma porção da bolsa, inclusive pão assado em casa.
Sem estoque, pão ou figos custam uma moeda por encomenda. O poço enche o
cantil e a banca de grãos fornece dois punhados. Uma porção segue na
encomenda e o restante fica disponível para uso pessoal. A carga reservada
permanece guardada se você descansar, oferecer figos ou cuidar de um animal.

Se faltar dinheiro, siga a marca até os grãos e depois até a mesa de
pescados. A troca de dois punhados rende a moeda da compra. Quem já tem
grãos suficientes pode ir direto à mesa de pescados. A troca preserva
qualquer jarro encomendado na oficina de cerâmica.

O pagamento soma duas moedas, o preço de referência da mercadoria e uma
moeda por cinco quilômetros completos em linha reta entre as duas bancas.
Isso permite escolher o trajeto sem perder a recompensa. Com a bolsa inicial,
uma moeda e sem gastos extras, a primeira volta termina com 19 moedas.

## Dois itinerários testados

**Por terra.** No mapa, use **Seguir** para percorrer o caminho indicado a pé.
Mova o personagem para assumir o controle a qualquer momento. No ensaio
contínuo desde a praça até a última entrega foram **54,65 km** pelas ruas
e estradas. O controlador percorreu os trechos em sequência, com colisões
das casas, bancas, oficinas, porto e vegetação.

**Pelos cinco portos.** Após a entrega de pão em Corazim, retire a água
no poço e volte a pé ao cais de Cafarnaum, onde o barco está amarrado.
Embarque para Betsaida. Em cada parada caminhe do porto até a feira,
entregue a encomenda, retire a próxima e volte ao mesmo barco. Passe por
Genesaré, Magdala e Tibérias, depois retorne a Cafarnaum. Se o marcador
estiver no cais, **Ver rota** recupera o próximo ponto da feira.

Nesse segundo ensaio as rotas terrestres somaram **21,84 km** e o medidor
do barco registrou **41,61 km**. Os dois ensaios usaram os controladores
reais em simulação na CPU, sem reposicionar o personagem entre trechos.
A simulação confere deslocamento e interações. Pedestres móveis, câmera,
renderização, FPS e comandos físicos ficam para a validação no jogo.

## Verificação e persistência

```bash
node --test test/galilee-journey.test.ts
npm run typecheck
```

Os dez testes incluem os dois itinerários, a disputa de ações na banca,
o uso de provisões próprias e a restauração em diferentes pontos de uma
troca. Um ensaio separado dos deslocamentos contínuos resolve as conexões
com o guia e testa as transações nas posições indicadas. Foram 240 voltas,
uma série com a bolsa vazia e outra com moeda suficiente, totalizando
1.440 entregas em 36 pontos de serviço e 180 conexões distintas.

O módulo `src/galilee-journey.ts` seleciona bancas existentes e verifica o
alcance da mão em cada ponto. Em Cafarnaum, a borda do poço mais próximo
obstruía a interação. O guia usa o próximo poço acessível. Em Tibérias,
uma mesa de pescados entre bancas deixava o guia sem caminho de volta.
A rota passa pela mesa da rua vizinha. O mapa pequeno mantém as atividades
locais e só oferece a jornada regional se houver todos os pontos necessários.

O registro local `gta.journey.r17.<id>` guarda o número de entregas, a
indicação de carga e o estado ativo ou pausado. A banca, o preço e o próximo
objetivo são calculados a partir da etapa e da bolsa. Durante uma retirada ou
um pagamento, uma anotação temporária permite reconhecer se a bolsa já foi
gravada quando a página se fecha. A recuperação consulta o saldo real e
preserva registros de formato desconhecido. Sem armazenamento disponível,
a viagem dura apenas na sessão. A chave é independente do salvamento da
campanha e da cópia em nuvem.
