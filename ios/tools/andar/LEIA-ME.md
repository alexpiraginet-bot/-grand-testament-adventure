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

- Devagar, até 0,92 m/s: `largo` (Heavyset_FW, 69,7 s) e `firme` (Proud_FW, 56,2 s), da 100STYLE.
- `passeio`, de 0,92 a 1,56 m/s: 33 gravações curtas da Carnegie Mellon University, de duas pessoas que só andam (35_01 a 16, 35_28 a 34, 16_11 a 16, 16_31, 16_32, 16_47, 16_58).
- `ligeiro`, acima disso: sete gravações de passo vivo da mesma base (16_21 a 26, 16_30).
- O lado espelhado é feito no jogo.

O que muda em relação à gravação, tudo no começo de `gravar.py`:

- Em todas: o pé que apoia fica parado no chão. O balanço da cabeça e o tamanho do movimento de braços e tronco têm outra medida em cada jeito (`TAKES`).
- Só na 100STYLE: o caminho perde a inclinação das curvas da sala; do que faz um passo pisar em outro lugar que o seguinte ficam 35 por cento (`EVEN`); e a primeira onda da passada
  média do tronco e dos braços é refeita (`WALKERS`), porque o ator andava devagar e representava.
- Só na Carnegie Mellon: um filtro tira o tremor e os saltos de marcador perdido (`clean`), o chão torto da sala é endireitado (`level`), o quadril passa a ser o meio das duas
  coxas (o osso `Hips` fica 10 cm acima) e a postura média de tronco e braços é a mesma entre as pessoas (`alike`).

Fonte das gravações curtas: CMU Graphics Lab Motion Capture Database, http://mocap.cs.cmu.edu, na conversão para BVH de Bruce Hahne. *The data used in this project was obtained from
mocap.cs.cmu.edu. The database was created with funding from NSF EIA-0196217.* A pasta pode ser trocada pela variável `CMU_BVH`. **Nenhum BVH entra no repositório.**
