# O mundo além do levantamento

O relevo medido do jogo (`public/world/galilee-r17.bin`) cobre um quadrado de 30,72 km em volta de Cafarnaum, com um ponto a
cada 24 m. Estas ferramentas fazem a terra em volta dele: 61,44 km de lado, um ponto a cada 48 m.

| Arquivo | O que faz |
| --- | --- |
| `lugares.mjs` | coordenadas, alturas conhecidas, água, povoados e nomes |
| `relevo.mjs` | escreve `ios/Dados/mundo.bin` (`--conferir` compara) |
| `terreno.mjs` | o chão do jogo para os planejadores, igual a `WiderField.swift` |
| `estradas.mjs` | acha caminhos que contornam as encostas |
| `vilas.mjs` | casas e vielas, com o planejador de casas original |
| `gerar-mundo.mjs` | escreve `ios/Dados/mundo.json` (`--conferir` compara) |
| `ver.mjs` | desenha o relevo: `node ios/tools/mundo/ver.mjs saida.png [x z lado pixels]` |
| `raios.mjs` | desenha o mapa dos caminhos percorridos por `OpenWorldTests.testSurvey` |

Ordem: `relevo.mjs` primeiro, `gerar-mundo.mjs` depois.

## O que é medido e o que é modelado

- **Dentro de ±15,36 km** nada mudou: é o levantamento da versão web.
- **Fora disso o relevo é modelado.** Os dados de elevação que deram origem ao levantamento só existem no repositório para o
  quadrado menor. O modelo passa por cerca de duzentas alturas aproximadas (cumes, vales, planícies e povoados), escritas a
  partir da geografia geral, e ganha as formas das colinas do próprio levantamento. Serve para caminhar e reconhecer a região:
  o Tabor sozinho na planície, o vale de Jezreel, o Jordão saindo do lago, o planalto de Gadara. **Não serve como mapa.**
- O Jordão do jogo é mais largo que o real e tem o nível do lago até o fim do mapa, porque a água do jogo é um plano só.
- Depois de ±30,72 km a terra continua como espelho dela mesma, sem parede e sem fim.

## Povoados

`place` em `mundo.json` é o lugar documentado e `square` é a praça do jogo, no chão mais suave por perto (até 330 m).
Casas, vielas e estradas são desenho do jogo, não reconstrução arqueológica.

| Povoado | Lugar usado | Certeza |
| --- | --- | --- |
| Nazaré | cidade antiga de Nazaré | alta |
| Caná | Khirbet Qana, ao norte do vale de Bete-Netofa | discutida: a tradição aponta também Kafr Kanna |
| Naim | Nein, na encosta da colina de Moré | alta |
| Daberate | Daburiyya, ao pé do Tabor (Josué 19:12) | alta; o nome não aparece nos Evangelhos |
| Gadara | Umm Qais | alta para a cidade; o lugar do episódio dos endemoniados é discutido |
| Gergesa | Kursi, na margem leste | tradição antiga; os manuscritos trazem gadarenos, gerasenos e gergesenos |

## Para trocar o modelo por dados reais

As telhas públicas de elevação (AWS Terrain Tiles, formato terrarium, as mesmas de `tools/build_galilee.py`) cobrem toda a área.
Baixá-las depende de autorização do Alex. Com elas em disco, `heights()` de `relevo.mjs` passa a ler as telhas em vez das alturas
aproximadas, e `gerar-mundo.mjs` refaz estradas e casas sobre o chão novo.
