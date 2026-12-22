# Água na borda do poço

Em **Explorar a Galileia**, abra **Mapa → Arredores** e procure **poço**. Se preferir ir acompanhado, procure **guia** e siga [o passeio com um morador](#passeio-com-um-morador). A atividade fica disponível nas seis localidades, nos mesmos 46 poços do mapa.

## Tirar água

1. Pare perto do aro de pedra com as mãos livres. Use **Q** ou **Trocar ação** para selecionar **Tirar água** e confirme por **E** ou pelo botão de ação.
2. O personagem caminha até uma das duas faces livres. Ele pode contornar o poste. Se a passagem estiver ocupada, espere um pouco ou aproxime-se por outro lado.
3. Aguarde as duas puxadas. Para acelerar a subida do balde, use **Puxar com força** uma vez. A coleta também termina sem esse comando, sem precisar segurar um botão ou acertar um tempo.
4. Veja o balde virar e o cantil encher. Quando a última gota chega, a bolsa passa a ter seis medidas de água. O balde volta ao poço.
5. Para soltar antes, mova-se, pule ou use **Cancelar**. Até o fim do jato, a quantidade anterior fica intacta. Depois da confirmação, **Soltar a corda** preserva a água recebida.

O enquadramento automático cede ao controle manual. A câmera próxima respeita as opções de câmera automática, tremor e redução de movimento. Abrir a pausa interrompe a coleta e o áudio. Ao voltar, o gesto continua do mesmo ponto. Em uma história fora da exploração livre, continuam valendo os controles existentes.

## Passeio com um morador

Procure **guia** em **Mapa → Arredores**, escolha **Pedir o caminho do poço** e depois **Seguir**. Faça a pergunta quando chegar perto. Caminhe junto ou assuma a direção com o analógico ou as teclas. Se parou de acompanhar, aproxime-se e escolha **Acompanhar**. Perto do poço, use **Tirar água**. O guia espera o fim da coleta. Volte ao alcance da conversa e use **Agradecer**.

Se alguém ocupar o ponto onde o guia pretendia parar, ele pode encurtar o passo final e apontar de um trecho livre, mantendo espaço para a pessoa chegar ao balde. Uma passagem completamente bloqueada ainda pode encerrar a caminhada. Pedir ajuda não remove moradores, paredes ou animais do percurso.

### Do poço ao pátio

Procure **montaria** em **Mapa → Arredores**, marque **Montar jumento** e use **Seguir**. Se uma galinha ou um jumento fechar a rua, o personagem verifica os dois lados do animal. Ele pode aguardar se não houver espaço. No pátio, escolha **Dar água ao jumento**. Cada oferta usa uma medida do cantil.

## Como a simulação funciona

- `WellDraw` reúne a aproximação, as poses e a entrega. `wellEdge` testa os dois lados, as quinas e os apoios. A caminhada usa a colisão, a aceleração e a altura do piso do passeio. A entrada manual sempre tem prioridade.
- O movimento no poço dura 6,4 s após o alinhamento. A força extra altera somente o trecho de subida. A simulação calcula a rotação do tambor, o comprimento da corda, o arco da alça e a inclinação do recipiente. A água leva 180 ms para chegar à boca do cantil. A entrega ocorre uma vez aos 4,64 s do gesto. O jato e o nível usam a mesma curva de vazão e a integral dessa curva.
- A saída antecipada solta as mãos e devolve o balde. A altura real do salto orienta o afastamento do cantil da coxa e a rotação de ombro respeita o tempo de abrir os dedos. A velocidade horizontal e o impulso do salto ficam com o controlador normal.
- O áudio é gerado localmente. Quatro trechos acompanham as etapas da animação, com um impacto separado na interrupção. Em quadros longos, o som não reinicia a cada atualização.
- Só o poço próximo ao personagem recebe o conjunto detalhado de peças articuladas. Nos demais, o cenário usa malhas compartilhadas. Os lotes de casas, ruas, árvores, pedras e espuma limitam as atualizações de atributos da GPU às instâncias que podem aparecer. A capacidade foi calculada a partir das áreas visíveis, preservando a população.

## Verificação

Rode a partir da raiz do repositório com as dependências instaladas. Para os ensaios no navegador, sirva uma compilação de teste em HTTP e use o endereço correspondente.

```sh
npm run typecheck
node --test test/well-*.test.ts test/guiding-neighbour.test.ts test/gpu-*.test.ts test/visible-crowd.test.ts test/nearby-capacity.test.ts
node tools/check_well_region.ts
node tools/check_well_region.ts --hz=30 --pull
node tools/check_well_walk.mjs --url=http://127.0.0.1:4270 --webkit --map --yard --pull --voiced --clear --dt=.144
node tools/check_well_draw.mjs --url=http://127.0.0.1:4270 --webkit --pause --jump --dt=.124
node tools/check_well_draw.mjs --url=http://127.0.0.1:4270 --webkit --desktop --from=back --id=64 --boost
node tools/check_well_draw.mjs --url=http://127.0.0.1:4270 --webkit --desktop --pad --jump --from=east --dt=.123
node tools/check_well_draw.mjs --url=http://127.0.0.1:4270 --webkit --from=west --id=64 --boost --late --walk --dt=.123
```

O ensaio regional percorre um caminho por poço desde a pergunta até a volta do guia, com a multidão em movimento. Só o ponto inicial ao lado do morador é preparado. Usa o inventário e a travessia do jogo, sem renderização e sem animais. O ensaio por mapa começa no menu e inclui a fauna. Com `--yard` também acompanha a viagem de volta e verifica o consumo de uma única medida de água pelo jumento. O ensaio da borda posiciona o personagem perto do poço e aciona os controles normais. A opção `--pad` injeta um controle virtual no navegador para confirmar a ação e o salto. WebKit em Linux permite verificar toque e interface em tela estreita. Para aferir o Safari e o desempenho em iOS, ainda é necessário um aparelho físico.
