# Passos gravados de uma pessoa real

`assar.py` lê 23 gravações da base 100STYLE e escreve `ios/Dados/andares.json`: 16 jeitos de andar e 7 de ficar parado. Use o Python do Blender, que tem numpy.

- `python assar.py` grava; `python assar.py --conferir` compara com o arquivo do repositório.
- `python ver.py saida.png firme pressa@1.8` desenha doze instantes de cada passo, de lado e de frente.
- As gravações (62 MB) ficam fora do repositório. O caminho está em `bvh.py` e pode ser trocado pela variável `CEM_ESTILOS`.

Fonte: The 100STYLE Dataset, de Ian Mason, Sebastian Starke e Taku Komura, licença CC BY 4.0, https://zenodo.org/records/8127870. Mudanças: cada passada foi
descrita por harmônicos, com todas as passadas de cada gravação, e o efeito da curva e da velocidade foi separado.

## Gravações contínuas

`gravar.py` escreve `ios/Dados/movimento.bin`: trechos inteiros das gravações, 60 quadros por segundo, que o jogo toca de volta (`Walk/MotionLibrary.swift` lê, `Walk/MotionWalk.swift` escolhe).
Aqui nenhum passo é uma média. `python gravar.py --conferir` compara com o arquivo do repositório.

- Hoje: `largo` (Heavyset_FW, 69,7 s), `firme` (Proud_FW, 56,2 s) e `pressa` (Rushed_FW, 17,2 s, o único acima de 1,3 m/s). O lado espelhado é feito no jogo.
- O que muda em relação à gravação, tudo no começo de `gravar.py`: o caminho perde a inclinação das curvas da sala; o pé que apoia fica parado; do que faz um passo pisar em outro
  lugar que o seguinte ficam 35 por cento (`EVEN`); a cabeça balança a metade (`HEAD`); braços e tronco têm outro tamanho em cada jeito (`TAKES`).
- **A primeira onda da passada média do tronco e dos braços é refeita** (`WALKERS`). O ator andava devagar e representava: os ombros iam junto com o quadril, ou um braço vinha atrasado.
  Quem anda a 1,4 m/s gira as costelas contra o quadril. Tudo o que faz um passo diferente do outro continua como foi gravado.
- Falta uma gravação de passo vivo, de 1,3 a 1,7 m/s. Até lá `pressa` toca ali a cerca de 0,77 da velocidade, mais do que os 15 por cento desejados.
- O esqueleto dos BVH da Carnegie Mellon University (conversão de Bruce Hahne) já está previsto, mas ainda não foi testado com um arquivo real. A pasta pode ser trocada pela variável `CMU_BVH`.
