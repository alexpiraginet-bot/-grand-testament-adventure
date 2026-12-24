# Passos gravados de uma pessoa real

`assar.py` lê 23 gravações da base 100STYLE e escreve `ios/Dados/andares.json`: 16 jeitos de andar e 7 de ficar parado. Use o Python do Blender, que tem numpy.

- `python assar.py` grava; `python assar.py --conferir` compara com o arquivo do repositório.
- `python ver.py saida.png firme pressa@1.8` desenha doze instantes de cada passo, de lado e de frente.
- As gravações (62 MB) ficam fora do repositório. O caminho está em `bvh.py` e pode ser trocado pela variável `CEM_ESTILOS`.

Fonte: The 100STYLE Dataset, de Ian Mason, Sebastian Starke e Taku Komura, licença CC BY 4.0, https://zenodo.org/records/8127870. Mudanças: cada passada foi
descrita por harmônicos, com todas as passadas de cada gravação, e o efeito da curva e da velocidade foi separado.
