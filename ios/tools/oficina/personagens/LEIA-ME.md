# Oficina de personagens

Scripts de Blender 5.2 (só CPU, sem rede, sem serviços) que dão esqueleto, pesos, pano, rosto e níveis de detalhe aos personagens.
As malhas são **privadas**: entradas e saídas ficam em `ios/PrivateAssets/` (ignorado pelo Git). Nenhum script contém dados de malha.

## Um corpo esculpido em pose A → herói pronto

```bash
bash ios/tools/oficina/personagens/novo-heroi.sh ios/PrivateAssets/novo/higgs/jesus-rodin.glb rodin
# malha, nome de trabalho, [pasta de saída], [nome da figura], [primeira etapa: preparar niveis assar montar]
```

Nada é ajustado à mão: cinto, barra, gola, juntas, olhos e boca são achados na própria malha. Pede uma pessoa em pé, pose A, de frente para +z,
de túnica com cinto, com um material de cor, normal e aspereza. Cerca de 40 minutos em dez núcleos.

| Etapa | Script | O que faz |
|---|---|---|
| preparar | `preparar.py`, `corpo.py` | mede o corpo, 1,78 m, pés em y = 0; fecha a perna sob a túnica; separa mangas do tronco; põe globos oculares e pálpebras |
| níveis | `niveis.py`, `reduzir.py` | perto (~45 mil triângulos), médio (~15 mil), longe (~4 mil), com mais malha em rosto, mãos e cabelo |
| assar | `assar_nivel.py` | cor sem luz pintada, normal e aspereza a partir da escultura; 4096, 2048 e 1024 |
| montar | `esqueleto.py`, `pesos.py`, `passos.py`, `andar.py`, `montar.py` | 65 juntas do `heroi.glb` nas proporções novas, postura lida de `HeroPosture.swift`, correntes de pano, rosto, clipes, medidas |

Saem `heroi-4096.glb`, `heroi.glb`, `heroi-medio.glb`, `heroi-longe.glb` e, em `ios/PrivateAssets/novo/oficina/`, `NOME-medidas.json` e `NOME-poses.glb`.

## Uma malha antiga, já com esqueleto → a mesma pessoa, melhor

`armar.py` com `elenco.py` (quem é quem): alisa a silhueta, dá relevo às pregas pintadas, refaz mapas e pesos e acrescenta as juntas de pano, rosto e dedos.

## Ver e medir

`mostrar.py antes-depois|poses|filme` desenha com Cycles; `medir.py` mede tronco, cabeça e joelho; `ver.py` mostra um GLB em qualquer pose.

## Juntas novas

`cloth_tunic_CC_L` (8 correntes × 3, a partir da frente esquerda), `cloth_mantle_front_L`, `cloth_mantle_back_L`, `cloth_sleeve_L/R`, `hair_back/L/R`,
`face_jaw`, `face_lid_L/R`, `face_eye_L/R`, `face_brow_L/R`, `face_mouth_L/R`. Movem-se em `Hero/ClothChains.swift` e `Hero/Face.swift`.
