# Oficina de peças

Peças da feira, da praia e dos barcos feitas no Blender 5.2 sem janela, só no processador. É obra própria do projeto (MIT): nada foi baixado e nenhuma malha privada entra aqui.

O app não precisa do Blender. O resultado fica em `ios/Dados/oficina/` (`pecas.bin` e a lista `pecas.json`, com o SHA-256). `ios/tools/cenario/feira.mjs` lê esses arquivos durante `node ios/tools/assar-cenario.mjs`.

## Refazer

```bash
bash ios/tools/oficina/oficina.sh PASTA            # tudo
bash ios/tools/oficina/oficina.sh PASTA pedras     # só uma parte; as outras precisam já estar em PASTA
```

`PASTA` guarda as partes intermediárias (`*.npz`). Para olhar uma parte, com as texturas do app em PNG na pasta `TEX`:

```bash
blender -b --factory-startup -P ios/tools/oficina/folha.py -- PASTA/pedras.npz folha.png TEX "muro|rocha" 4
```

## Arquivos

| Arquivo | O que faz |
|---|---|
| `base.py` | malha, simulação de tecido, redução de vértices, sombra de contato |
| `toldos.py` | três toldos, franzidos nas cordas dos cantos, com o próprio peso |
| `sacos.py` | sacos cheios por pressão e amarrados; a pilha cai um saco de cada vez |
| `redes.py` | monte de rede e rede na borda do barco |
| `pedras.py` | rochas, afloramentos e muros de pedra seca |
| `madeiras.py` | lenha, feixe, gaiola, remos, prensa, tenda e as pontas dos barcos |
| `exportar.py` | junta tudo no formato compacto e recusa peça acima do limite de vértices |
| `folha.py` | folha de contato em Cycles |

## Medidas

Metros, x para a direita, y para cima, frente em +z. As sementes são fixas.

- **Toldo:** cantos em x ±1,75 e z ±1,375, a 2,72 m atrás e 2,24 m na frente. São os mesmos cantos de `Feira / estacas`.
- **Muro:** exatamente 2,0 m de um eixo de junta ao outro (x −1 a 1), com 0,3 m enterrado. Os três se encaixam em qualquer ordem. `muro ponta` liga em x −1 e cai para +x.
- **Rede no barco:** borda a 1,02 m em z 0, casco para −z.
- **Prensa:** `Feira / prensa` (pedra) e `Feira / viga da prensa` (madeira) vão no mesmo lugar.
- **Monte de rede:** `monte de rede`, `malha do monte` e `boias do monte` vão no mesmo lugar.
- **`… longe`:** a mesma peça com até 15% dos vértices.

A sombra de contato e o desgaste estão na cor dos vértices, que o formato do cenário aceita. Essa cor multiplica a textura, então passa de 1 nas madeiras e na palha.
