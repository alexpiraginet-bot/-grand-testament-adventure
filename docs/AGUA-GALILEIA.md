# Água do lago da Galileia

O lago usa as alturas do terreno do jogo para calcular a profundidade, a espuma da margem e a transparência. As ondas pequenas são uma aproximação visual para um lago em condição calma. Não há medição histórica de correntes, ventos ou ondas.

## Profundidade e reflexos

O mapa regional contém um ponto de altura a cada 24 m. A faixa de Cafarnaum usa 12 m. Uma única textura de dois canais guarda os dois recortes. O recorte fino inclui os primeiros 24 m do terreno vizinho, que fazem a transição entre as grades. A profundidade varia até 9 m para o efeito visual. O cálculo de navegação continua usando o terreno completo.

Na versão anterior, qualquer água fora do quadrado de Cafarnaum aparecia com a cor de 9 m de profundidade. Agora entram no cálculo os fundos rasos dos quatro portos. A transparência agora considera o caminho da luz sob a água em função do ângulo da câmera. O índice de refração é de aproximadamente 1,33 e o ajuste artístico reduz pela metade a contribuição do fundo a cada 50 cm de percurso.

A câmera em terra também consulta o relevo do lago para identificar água próxima. Acima de 144,045 m em relação ao lago, o horizonte já substitui inteiramente o reflexo. O perfil Leve continua sem renderização adicional de reflexos.

## Movimento e custo

Uma área detalhada de 384 × 384 m acompanha o jogador. A grade avança em múltiplos de 24 m, preservando os mesmos pontos e diagonais sob o casco. Uma margem de 6 m evita reenviar os vértices a cada mudança de direção perto de uma divisão. O jogo usa a mesma posição da grade para interpolar a altura na proa, popa e laterais. A amplitude máxima permanece em 4,5 cm.

| Medida da água regional | Versão anterior | Versão atual |
| --- | ---: | ---: |
| Triângulos no perfil alto | 46.986 | 33.800 |
| Triângulos no perfil Leve | 12.222 | 8.712 |
| Texturas de base em bytes, sem mipmaps ou reflexos | 526.340 | 1.230.392 |
| Passagens para reflexo no alto | Até 1 | Até 1 |
| Passagens para reflexo no Leve | 0 | 0 |

A nova textura de profundidade tem 508 × 953 pixels. Ela é calculada na inicialização. A posição dos vértices ocupa 205.932 bytes no alto e 53.868 bytes no Leve, enviados apenas ao trocar de área. A expansão do reflexo aos novos cais pode elevar o custo onde a imagem refletida antes faltava.

## Verificação

Execute `node --test test/lake-ripple.test.ts` para validar a profundidade ao longo dos quatro cais e nas duas transições de resolução, a flutuação nos dois triângulos da malha, o reposicionamento da grade e os limites de ativação do reflexo.

Para inspecionar visualmente, olhe de cada entrada de cais para a margem, caminhe até o barco e vire a câmera para a vila. A água deve deixar o fundo progressivamente menos visível a caminho do lago. Com a câmera baixa, a faixa de espuma deve acompanhar as irregularidades da linha da água. Repita a travessia no perfil Leve e observe a linha d'água do casco durante o deslocamento.
