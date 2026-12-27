# Terceiros no app para iPhone

## Código

| Projeto | Versão | Licença | Onde |
| --- | --- | --- | --- |
| [Jolt Physics](https://github.com/jrouwe/JoltPhysics) | v5.7.0, commit `cf16769bb0ede9c45d57d06068ff0689e9702f5c` | MIT | `GTACore/Sources/CJolt/Jolt`, sem alteração |

O texto da licença do Jolt, em [`GTACore/Sources/CJolt/LICENSE`](GTACore/Sources/CJolt/LICENSE), precisa acompanhar o
app distribuído. A tela de créditos do app o mostra por inteiro, em Ajustes > Créditos e licenças.

## Sons

| Sons | Origem | Licença | Onde |
| --- | --- | --- | --- |
| Passos, água, rua, pássaros e animais | gravações escolhidas na versão web, com autor e endereço em [`SOURCES.json`](../public/audio) | CC0, por arquivo | `public/audio` |
| Efeitos calculados do jogo original | código do próprio projeto | a do projeto | `Dados/efeitos.wav` |
| 76 tomadas novas: relva, barro, linho, corda, casco, mergulho e outras | calculadas pelo [Earshot](https://github.com/Leonxlnx/earshot) `613c867` a partir de um pedido e de uma semente; nada foi gravado | o programa é MIT; os sons são nossos | `Dados/oficina/sons.wav`, refeito por `tools/oficina/sons/sons.py` |

## Movimento

| Movimento | Origem | Licença | Onde |
| --- | --- | --- | --- |
| 16 jeitos de andar e 7 de esperar | [The 100STYLE Dataset](https://zenodo.org/records/8127870), de Ian Mason, Sebastian Starke e Taku Komura | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) | `Dados/andares.json` |
| Duas gravações contínuas de caminhada devagar, cortadas, espelhadas e adaptadas (`tools/andar/LEIA-ME.md` diz o que mudou) | [The 100STYLE Dataset](https://zenodo.org/records/8127870), de Ian Mason, Sebastian Starke e Taku Komura | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) | `Dados/movimento.bin` |
| Oitenta e uma gravações curtas de pessoas que andam, correm, partem e param, com o mesmo tratamento | [CMU Graphics Lab Motion Capture Database](http://mocap.cs.cmu.edu), sujeitos listados em `tools/andar/gravar.py`; conversão para BVH de Bruce Hahne ([cgspeed.com](http://www.cgspeed.com)) | livre para pesquisa e para produtos, com o agradecimento abaixo | `Dados/movimento.bin` |

Mudanças: as gravações foram descritas por harmônicos, separadas do efeito da curva e da velocidade, e adaptadas aos corpos do jogo. O crédito acompanha o app.

Agradecimento pedido pela Carnegie Mellon University, também na tela de créditos do jogo: *The data used in this project was obtained from mocap.cs.cmu.edu. The database was created with
funding from NSF EIA-0196217.* Os arquivos BVH ficam fora do repositório.

## Imagens de matéria

As doze matérias de [`Materiais/`](Materiais) partem de imagens geradas no Higgsfield com a conta de Alex. O pedido, o hash de
cada imagem e a conversão estão em [`REFERENCIAS.md`](REFERENCIAS.md) e [`tools/materiais/fontes.json`](tools/materiais/fontes.json).

## Clipe de abertura

As seis cenas foram geradas no Muse Video 2.0, pelo Higgsfield, com a conta de Alex. A música foi sintetizada por [`tools/abertura/trilha.py`](tools/abertura/trilha.py).
As passagens são da Bíblia Livre (BLIVRE), CC BY 4.0 BR. O clipe fica fora do repositório.

## Só na produção, fora do app

O filme de lançamento segue regras de montagem do Lemo-Opuscar e usa instrumentos do Earshot. Nenhum dos dois acompanha o app.
