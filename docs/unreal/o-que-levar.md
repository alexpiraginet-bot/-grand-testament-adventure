[← Planta para Unreal](README.md)

# O que levar do jogo para o Unreal

O jogo de hoje é um app de iPhone escrito em Swift. Este guia curto responde a uma pergunta: o que dele vai para o Unreal como dado, o que serve só de régua e o que é melhor não copiar. A regra que organiza tudo é simples: no Unreal, tecido, corpo, gestos e objetos são feitos pelo próprio motor. Leia este guia antes de importar o primeiro arquivo; o plano completo começa em [planta/00-planta.md](planta/00-planta.md), e as palavras que você não conhecer estão no [glossário](glossario.md).

> **Isto é um plano.** Nenhuma etapa dele foi cumprida no Unreal, e as tabelas daqui nunca entraram no motor como Data Tables. O jogo em Swift existe e roda no simulador; ainda não rodou num iPhone físico.

**Base:** o jogo no commit público `b6f3773`, de 28/12/2026, do ramo `claude/ios-nativo-swift-250a68`. Quando algo mudou até o commit `5d18535`, do mesmo ramo, o texto avisa.

**Conteúdo**

- [O que foi conferido rodando](#o-que-foi-conferido-rodando)
- [1. O que levar como dado](#1-o-que-levar-como-dado)
  - [Tabelas](#tabelas)
  - [Gestos](#gestos)
  - [Malhas](#malhas)
- [2. O que serve só de referência](#2-o-que-serve-só-de-referência)
- [3. O que não copiar](#3-o-que-não-copiar)
- [4. O que fazer primeiro](#4-o-que-fazer-primeiro)
- [Créditos que continuam valendo](#créditos-que-continuam-valendo)

---

## O que foi conferido rodando

Estas provas rodaram do lado do jogo: no código em Swift e na ferramenta que exporta os dados dele. A ferramenta se chama `GTAExport` e faz parte da ponte do projeto Unreal, ainda não publicado.

| O quê | Resultado |
|---|---|
| Ponte (`GTAExport`) compilada em Linux com o jogo de `b6f3773` | compila |
| As sete partes: conta, figuras, movimento, chão, casas, cenário, região | todas terminam sem erro |
| Movimentos | 51 passam, nenhum reprovado |
| Seis gestos gravados do jogo | erro máximo de osso 0,03 mm ao reabrir o arquivo |
| Conversão de eixos e giros das tabelas | diferença zero contra a conta do jogo, em 8.012 peças e 20.000 caixas |

**Não foi conferido.** `importar-tabelas.py` nunca rodou no editor: nenhuma das 23 tabelas entrou no Unreal como Data Table. A montagem da ponte no Windows falhou porque o `swift` não foi achado, e a causa não foi investigada.

## 1. O que levar como dado

### Tabelas

`tools/unreal/tabelas.mjs` escreve um arquivo JSON para cada tabela de dados do Unreal e o cabeçalho `Tabelas.h`, com as estruturas das linhas. Ele recusa qualquer campo que não conheça, qualquer trecho bíblico que não seja literal e qualquer nome repetido.

```
node tools/unreal/tabelas.mjs --ios PASTA_IOS --saida PASTA --jogo PASTA_GRAVADA --cabecalho Tabelas.h
```

`PASTA_IOS` é a pasta `ios/` do ramo `claude/ios-nativo-swift-250a68`, onde ficam os dados do jogo.

- **Missões e textos:** Missoes, Passos, Falas, Elenco, Lugares, Opcoes, Alvos, Permanece, Versiculos, Abertura.
- **Mundo:** Vilas, Marcos, Trilhas, Pessoas.
- **Jogo rodando:** Obstaculos, Copas, Portas, Objetos, PecasSoltas, Toldos, Bancas, Moradores, Gestos.

O último grupo é o que a ponte não leva. Ele vem de dois gravadores que rodam o próprio jogo, `WorldForUnrealTests` (`MUNDO=PASTA`) e `GesturesForUnrealTests` (`GESTOS=PASTA`), nos testes de `ios/GTACore`. Os dois estão no commit `5d18535`; em `b6f3773` eles ainda não existiam.

Regras de leitura:

- Lugares já estão em centímetros nos eixos do Unreal: X = leste, Y = sul, Z = altura.
- `Rumo` conta em graus a partir do norte, no sentido do relógio. É o Yaw de uma malha com `frente` 0. Para um ator que aponta para +X, use `Rumo - 90`.
- `Yaw` de caixas, portas e objetos já está convertido.
- Onde só o chão sabe a altura, Z é 0: faça um traço até o terreno.
- `PecasSoltas.Trecho` é a chave de `pecas` no `vila.json` da ponte, que dá o número da forma.

O que as tabelas não têm: a primeira jornada e o Templo, que não são feitos como as outras missões. A [parte 04](planta/04-missoes.md) descreve os dois.

### Gestos

São seis arquivos GLB com os ossos do herói a 30 quadros por segundo, nos mesmos nomes e na mesma ordem do arquivo do corpo dele, `figuras/heroi.glb`. Com eles vem `gestos.json`: tempos, falas e o que cada pessoa da rua fez a cada 0,2 s. As poses não levam o tecido. Os arquivos GLB nascem de uma malha privada e por isso não estão neste repositório.

| Gesto | Braços entram | Ficam | Saem |
|---|---|---|---|
| Orar | 1,3 s | até ele fazer outra coisa | 0,9 s |
| Abençoar | 0,75 s | 2,9 s | 0,9 s |
| Sentar-se | desce em 1,5 s | até levantar | sobe em 1,2 s |
| Ensinar | 0,85 s | até o fim da lição | 0,9 s |
| Repartir o pão | 0,85 s | até todos receberem | 0,9 s |
| Chamar | 0,7 s | 1,9 s | 0,8 s |

No commit `5d18535` o jogo já não oferece **Sentar-se** no leque de gestos, porque a túnica abre buracos sobre as canelas. Ali o jogador encontra cinco gestos, e a legenda fica sempre acima do leque aberto.

O modo como a rua responde está na [parte 03](planta/03-gente.md): quem pode vir, a que distância, quantos, onde cada um para, quem senta, quem acompanha e o que lembram depois.

### Malhas

As malhas das figuras são privadas. Elas não estão neste repositório e não seguem a licença do código. Para quem trabalha com elas:

- **Corpo do herói:** a superfície é a mesma de antes. Só a ordem dos triângulos mudou: sempre visíveis, depois pés, depois canelas. Ela serve para esconder pés e canelas quando ele se senta no chão, mas veja o aviso da [seção 3](#3-o-que-não-copiar) antes de usar isso.
- **Cabelo novo:** existe em arquivos privados. São cartões com recorte por transparência. O importador de hoje os desenharia como folhas opacas. A direção do projeto ainda não o viu no jogo.
- **Roupa costurada:** ainda não. Duas revisões de imagem concluíram que no conjunto ela não ficou melhor: a perna atravessa o pano ao sentar, deitar, montar e pular da corrida. Serve pelos números e pelos erros já conhecidos, não pela malha.

## 2. O que serve só de referência

Os números abaixo dizem como o jogo deve se sentir. Servem para aceitar ou recusar o que o motor do Unreal fizer.

![Gráfico da velocidade em metros por segundo. Ele sai do lugar, anda a 1,45, passa a 1,9, corre a 4,6 e para. Embaixo, quanto tempo e quantos metros cada arranque e cada parada levam.](imagens/pranchas/tec-andar-correr.png)

*Sair, andar, correr e parar. As curvas foram calculadas com as forças do jogo, em chão plano.*

| Medida | Valor |
|---|---|
| Andar, correr | 1,45 e 4,6 m/s |
| Arranque | 4,4 m/s² andando e 6,2 correndo, só a partir de parado; cai com a velocidade |
| Giro | no máximo 4,4 rad/s |
| Cotovelo ao andar | 10 a 25° de dobra |
| Passos por minuto ao andar | 100 a 125 |
| Pé apoiado | desliza no máximo 1,5 cm andando e 2,5 cm correndo |
| Tronco | ereto em tudo, também nos gestos e no salto |

A referência de imagem para andar e correr é um filme de 22 segundos guardado pela direção do projeto. Ele não é público.

## 3. O que não copiar

- **Queda do quadril na corrida.** Conferido em `b6f3773` e em `5d18535`: a linha `pelvis = min(required, pelvis)` continua em [`Hero/FootPlacement.swift:746`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Hero/FootPlacement.swift#L746). Uma medição deu 5 cm de queda e ainda não foi repetida. O conserto no jogo em Swift já foi pedido. O movimento gravado `heroi_correr` leva esse defeito.
- **Esconder pés e canelas de quem está sentado.** Uma revisão de imagem reprovou o resultado em `b6f3773`: nas qualidades 1 a 3 a túnica parece rasgada e o chão aparece pelo buraco. Só faz sentido com uma túnica fechada na pose sentada.
- **Descer e subir de `heroi_sentar`.** A mesma revisão viu que ele desliza como num elevador, sem mão nem joelho no chão. Use a pose sentada do clipe e faça a passagem no Unreal.
- **Pão com deslocamento fixo.** O pedaço cabe na mão do ancião e flutua ao lado da mão da mulher. Prenda-o a um soquete da mão de cada figura.
- **Oito falhas nas regras dos gestos.** Outra revisão as achou em `b6f3773`. As duas primeiras são as piores.
  1. O versículo de um gesto some quando uma fala de missão entra na tela, e a lição segue como se ele tivesse sido lido.
  2. A lição conta como dada ao começar. Se ela é interrompida, a próxima abre pela explicação da parábola, sem a parábola.
  3. Num cais, quem veio ouvir é mandado embora depois de 14 s, com ele ainda ensinando. Quem o segue também se vai, sem despedida, 14 s depois que ele monta o jumento.
  4. Pessoas falam de um gesto como coisa antiga enquanto ele ainda acontece.
  5. Fechar o aplicativo no meio de um gesto apaga a lembrança dele.
  6. Com o aparelho em pé, um segundo toque rápido no leque abre o mapa.
  7. Com o analógico fora do centro, mesmo pouco, o gesto escolhido não acontece e nada explica por quê.
  8. A legenda entra por baixo do leque aberto. Em `5d18535` ela já acaba acima dele.
- **Braço de câmera com mola comum.** Numa experiência, foi o que fez o herói sumir da imagem. A regra atual está na [parte 01](planta/01-heroi.md), na seção da câmera.
- **Túnica movida por juntas.** A direção do projeto a reprovou em 27/12/2026.

## 4. O que fazer primeiro

1. Importar `Obstaculos` e `Portas`: andar, câmera e objetos dependem deles.
2. Pôr `PecasSoltas` como corpos do Chaos, com massa, atrito e quique de `Objetos`.
3. Pôr dez `Moradores` de uma rua com rota e horário.
4. Importar os gestos e compará-los de lado: ele fica ereto.

## Créditos que continuam valendo

O Unreal herda os créditos que o jogo já deve: 100STYLE (CC BY 4.0), Carnegie Mellon e Bíblia Livre (CC BY 4.0 BR).
