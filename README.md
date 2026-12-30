# Grand Testament Adventure

![Jesus na rua de Cafarnaum, entre moradores e bancas, com o lago ao fundo](docs/imagens/iphone/vila-deitado.jpg)

*Versão para iPhone, no simulador, em 27/12/2026.*

Jogo em terceira pessoa para navegador e Windows, com uma versão para iPhone em desenvolvimento. A série de Reels do Bíblia Conectada deu origem ao episódio. A paisagem combina dados modernos de elevação com uma interpretação artística de Cafarnaum no século I.

**Pescadores de gente · Marcos 1:16–20** é o primeiro episódio. Desça à praia, chame Simão e André, depois Tiago e João. As falas marcadas como Escritura seguem a Bíblia Livre. Também é possível escolher **Explorar Cafarnaum** para visitar a feira, entrar nas casas, cuidar dos animais, transportar objetos e remar no lago.

## Versão para iPhone · em desenvolvimento

O jogo está sendo refeito em Swift e Metal como aplicativo próprio. Já tem a abertura que desce do céu até Jesus, a vila
habitada, o lago, 18 missões e o mundo aberto da Galileia. Compila no Xcode e roda no simulador. **Ainda não está na App
Store e nunca rodou num iPhone de verdade.**

| Do céu | até a rua | a vila | o lago |
| --- | --- | --- | --- |
| <img src="docs/imagens/iphone/descida-2.jpg" width="200" alt="Cafarnaum vista de cima, com o lago ao fundo"> | <img src="docs/imagens/iphone/descida-4.jpg" width="200" alt="Jesus de costas no começo da rua, com moradores à frente"> | <img src="docs/imagens/iphone/vila-2.jpg" width="200" alt="Uma pastora fala com Jesus na rua"> | <img src="docs/imagens/iphone/lago-2.jpg" width="200" alt="Jesus na praia de seixos, com um barco no lago"> |

*Fotos do simulador, versão `0deb91e`.*

[Mais fotos, lista das missões, o que já foi verificado e o que falta](docs/IPHONE.md) ·
[Código da versão para iPhone](https://github.com/alexpiraginet-bot/-grand-testament-adventure/tree/claude/ios-nativo-swift-250a68/ios)

As seções abaixo tratam das versões para navegador e Windows.

## Física de Cafarnaum · R36

Em **Lago**, procure um cesto no cais. Use **E** para pegar. Com ele nas mãos, toque em **E** para pousar ou segure até aparecer **Solte para lançar** e solte. No celular, use o botão de ação. **Q** alterna entre as opções ao alcance. Experimente também as pedras perto da ponta do cais.

Ao assumir o leme em águas livres, selecione **Andar no convés**. Use **A** e **D** para sentir a inclinação do barco. Escolha **Voltar ao leme** para manobrar. Para mergulhar, mantenha a direção de um bordo livre e pressione **Espaço**.

[Interações, limites e como testar a física](docs/FISICA-R36.md)

## Casa de oração · Mateus 21:12–13 · prévia R35T

Abra **Episódios → Casa de oração** para começar no Templo. Em uma partida da Galileia, use **Mapa → Guia → Viajar a Jerusalém**. Na jornada, também é possível abrir a Bíblia com **B**, procurar **Casa de oração** em **A história em ordem** e escolher **Jogar episódio**.

Jerusalém e Cafarnaum ficam em regiões distintas. O passeio junto ao Templo termina no parapeito sul. Aproxime-se e use **Ver Jerusalém** para olhar a cidade. Os terraços ao fundo fazem parte da paisagem. Siga a seta até o pátio. **F** orienta a câmera e **E** interage. No celular, toque na seta e no botão de ação.

Para voltar, procure o **portão leste** ou pressione **Esc**. **Voltar à Galileia** retoma a jornada ou a exploração no último ponto seguro quando você viaja dentro da partida, na mesma aba e com o mesmo perfil. Pela lista inicial, a volta leva ao menu. A conclusão do Templo fica salva separadamente. Se sair antes de concluir, a próxima visita recomeça na entrada do Templo.

## Travessia de Cafarnaum · prévia R18

Escolha **Lago** para começar no primeiro cais. Ande até a ponta, pule e nade até um veleiro. Aproxime-se do meio da lateral e use **Subir**. O mapa em **Barcos** mostra as oito embarcações livres. O barco de pesca do segundo cais dá acesso às viagens entre portos.

**Espaço** pula em terra, dá impulso a nado e permite subir pelas bordas. Use **E** para interagir, **Q** para alternar e **Pausa → Jornada → Voltar a lugar seguro** para sair de um aperto.

[Controles, roteiro jogável e inventário dos barcos](docs/TRAVESSIA-R18.md) · [Perfis separados no Windows](tools/windows/README.md)

## Galileia R17

Em **Ajustes → Área de exploração**, escolha **Galileia** e use **Salvar e reabrir**. Na tela inicial, selecione **Explorar a Galileia**. No Windows, uma instalação nova já escolhe a região inteira. Em **Mapa → Guia**, confira as dimensões e o número de pessoas ativas perto do jogador.

O cenário mede **30,72 × 30,72 km**, com **943,72 km² incluindo o lago**. Seis localidades e cinco portos ficam no mesmo mapa. São 1.679 moradias, 2.109 cômodos e 163,56 km de caminhos guiados. O elenco regional reúne 3.483 moradores e 2.341 viajantes. O perfil móvel simula até 40 pessoas próximas e a configuração máxima no Windows chega a 240. Esses números descrevem o jogo.

Abra **Jornada → Começar rota** para buscar o pão na feira e fazer a entrega em Corazim. O mapa oferece **Seguir**. Use **T**, **L3** ou o botão **4×** para acelerar na estrada. Mover o personagem devolve o controle manual.

[Guia da Galileia R17](docs/GALILEIA-R17.md) · [Guia da vila R16](docs/CAFARNAUM-VIVA-R16.md) · [Windows](tools/windows/README.md) · [Ensaio da RTX](docs/DLSS5-STATUS.md)

**Código aberto, feito em conjunto.** Qualquer pessoa pode rodar, propor mudanças e abrir PR: veja
[CONTRIBUTING.md](CONTRIBUTING.md). O código é MIT. Os dados e recursos visuais têm condições próprias. As malhas do Tripo ficam fora do Git.

**[Jogar a Galileia](https://grand-testament-adventure-lexprojects.vercel.app/?region=galilee)** · [Abrir no celular em modo leve](https://grand-testament-adventure-lexprojects.vercel.app/?region=galilee&q=low&gl=1&fx=off) · [Início e ajustes automáticos](https://grand-testament-adventure-lexprojects.vercel.app/)

A [publicação R17 na Vercel](docs/PUBLICACAO.md) usa o domínio do projeto.
A integração com a branch `main` continua configurada. A edição instalada
tem recursos de renderização específicos do PC.

Diário do processo e material para os Reels: [DIARIO-DESENVOLVIMENTO](docs/DIARIO-DESENVOLVIMENTO.md).
A distinção entre citações e narrativa autoral está em [NARRATIVA](docs/NARRATIVA.md).
Comparação documental de motores, ainda sem benchmark de migração: [MOTORES-GRAFICOS](docs/MOTORES-GRAFICOS.md).

## Rodar

Precisa de Node 24 (e Python 3 com numpy, scipy, opencv, scikit-image e Pillow só para refazer o mundo).

```bash
npm ci
npm run assets       # baixa e verifica os recursos externos do cenário, da fauna e de Simão
npm run dev          # http://localhost:5173
npm test             # lógica das missões + dados (node --test)
npm run typecheck
npm run build        # confere/baixa assets + typecheck + testes + vite build -> dist/
npm run world        # refaz public/world/ e src/data/ a partir das fontes (precisa do biblia-conectada ao lado, em ../gta-src, ou o caminho como argumento)
npm run bench:all    # mesma cena medida (6 planos, PC e viewport de celular emulado, fx=off e fx=alto), com `npx vite preview` rodando;
                     # no PC da RTX: PLAYWRIGHT_CHANNEL=chrome. Relatórios trazem commit, GPU, navegador e memória estimada
node tools/compare_bench.mjs a/bench.json b/bench.json   # compara dois relatórios plano a plano; recusa máquina/tela/commit diferentes
node tools/check_session.mjs   # prova o diário de sessão: recarga limpa x queda do renderizador (base do teste de 10 min no celular)
node tools/check_roam.mjs      # depois do episódio: "Continuar explorando", epílogo de Marcos 1:21, lugares e limite da região
node tools/check_bible.mjs     # a Bíblia do jogo: linha da missão selada até a leitura, versículos literais, ordem da leitura, pausa
node tools/check_temple_travel.mjs http://localhost:4173/ shots/visita --webkit --touch  # lista, fontes, mirante, portão e regresso
node tools/check_temple_roundtrip.mjs http://localhost:4173/ shots/mapa   # ida e volta pela exploração
node tools/check_temple_roundtrip.mjs http://localhost:4173/ shots/biblia --bible   # ida e volta pela Bíblia na jornada
node tools/check_temple_walk.mjs --chromium  # percurso a pé, nove interações e conclusão salva
python3 -I tools/build_bible.py ../biblia-conectada           # refaz src/data/biblia-cronologica.json (roteiro + BLIVRE, hash conferido)
python3 -I tools/build_bible.py ../biblia-conectada --check   # confere se o arquivo versionado ainda bate com as fontes
node tools/check_painel.mjs    # painel de devs (painel.html) com respostas gravadas do GitHub; --live consulta o GitHub de verdade
VA_SCRIPT=script.js node tools/check_analytics.mjs <url-build-local> <url-build-VERCEL_ENV=production>   # contagem de visitas: o que é pedido e enviado
```

`?q=low|high|ultra` seleciona a qualidade. `?gl=1` força WebGL 2 e `?fps` mostra a taxa de quadros.
O navegador admite também `?fx=alto|master` (pós-processamento), `?atmo=1` (névoa por altura e distância),
`?tm=aces|agx|neutral|off` e `?exp=` (curva tonal e exposição), `?shadow=csm` (sombras do sol em três cascatas até 600 m),
ver `src/look.ts` e [docs/GRAFICO-MASTER.md](docs/GRAFICO-MASTER.md);
`?debug` liga os ganchos de teste (`window.__gta`; `&dtmax=0.25` deixa o tempo do jogo andar no renderizador por software). 
`tools/shots.mjs` joga o episódio com o Playwright e tira os prints em 1280×800 e 390×844 (precisa do `vite preview`
rodando e do Playwright instalado à parte: `npm i -g playwright && npx playwright install chromium`).

O herói usa seu esqueleto nativo de 65 ossos. Simão tem seu próprio modelo. A versão instalada pode receber três pescadores adicionais [do acervo local](docs/ELENCO.md). Os moradores usam outro processo, com dez aparências adultas, quatro níveis de detalhe, gestos, rotinas de circulação e troca de mercadorias. Veja [Moradores](docs/MORADORES-R16.md).

Os GLBs licenciados ficam fora do Git. `npm run assets` baixa somente arquivos com hashes fixados no catálogo; o build faz a
mesma conferência antes de publicar. Se uma malha de cenário falhar no navegador, a forma simples preserva a partida; o herói não tem substituto: sem
ele a abertura mostra o erro e "Tentar novamente".

## Painel do projeto (área de devs)

`painel.html` (link "Painel do projeto" no rodapé do Colabore) mostra quem contribuiu e quanto: commits da branch
principal por autoria, coautoria (`Co-Authored-By`) e conta do GitHub, commits por dia no horário de São Paulo, pull
requests, issues e as contas de fora que participaram. Tudo é lido da API pública do GitHub pelo navegador de quem
abre a página, sem login e sem servidor do jogo; a contagem está em `src/project-stats.ts` e é testada com respostas
gravadas deste repositório (`test/fixtures/github/`, sem endereços de e-mail). A página não carrega o jogo.

**Acessos:** desde 13/11/2026 o build de produção conta visitas com o Web Analytics da Vercel (`@vercel/analytics`,
`src/analytics.ts`; ligado no projeto e pedido por Alex). Só o build que a Vercel faz para produção carrega o script
(`VERCEL_ENV=production`); build local, prévia e testes não carregam nem enviam nada. Do endereço da página vai só o
caminho, sem os parâmetros; o script não grava cookies e não conta navegador automatizado
(`tools/check_analytics.mjs`). O painel de devs não é contado e ainda não mostra números: eles ficam no painel da
Vercel até um resumo datado ser publicado junto (registro em `ACCESS`, `src/project-stats.ts`).

## Progresso salvo

O jogo salva sozinho no aparelho (`src/save.ts`): a cada missão concluída, a cada 15 s andando e quando a página sai da
tela. O save tem versão e é conferido toda vez que é lido; um save quebrado fica guardado à parte e volta a cópia
anterior. A cópia na nuvem, sem cadastro, usa um código de recuperação para continuar em outro aparelho
(`src/cloud.ts`, `supabase/migrations/`). Ela está **desligada** em `src/data/nuvem.json` até a migração ser aplicada.

## Alto nível (PC com RTX)

A edição instalada foi testada em uma RTX 5060 Ti com uma integração local experimental de DLSS 5 Generic em 720p, 1080p e 1440p. O jogo de navegador continua independente desse componente. Veja [validação, medições e limites](docs/DLSS5-STATUS.md). O repositório contém o código da janela e do transporte. Os binários do módulo neural são externos e de uso local.

## Controles

**Construa conosco:** no início, durante a partida e na conclusão, o botão abre um
formulário de ideias, opiniões e problemas. O jogo fica pausado enquanto você escreve.
O texto abre preenchido no GitHub, onde você revisa e confirma a publicação com sua
conta. As propostas passam por análise; alterações no jogo dependem de aprovação.
Detalhes em [docs/CONSTRUA-CONOSCO.md](docs/CONSTRUA-CONOSCO.md).

- **Bíblia:** a cada passo a linha da missão pede "Abra a Bíblia" e mostra a referência. Lendo o versículo, o
  objetivo, a distância e o marcador do radar aparecem. A Bíblia traz a passagem versículo a versículo (vivido, agora,
  a seguir) no lugar dela na leitura cronológica do Bíblia Conectada. Abre com **B** ou tocando na linha da missão.
- No PC, ande com WASD ou as setas, corra com Shift e arraste o mouse para olhar. Duplo clique captura o cursor. **E** executa a ação e **Q** troca de alvo ou ação.
- **Esc** abre a pausa. **I** abre o inventário, **M** o mapa, **R** a roda de atalhos e **P** o modo foto. O menu Controles mostra também os comandos do controle.
- Na edição instalada, **F8** alterna o processamento neural, **F9** compara as duas imagens do mesmo quadro e **F11** alterna a tela cheia.
- Celular: joystick sempre visível no canto inferior esquerdo (tocar longe dele, ainda no lado esquerdo, traz a base
  para baixo do dedo durante o gesto); arraste no lado direito para olhar; o botão redondo com a mão aparece quando
  há uma ação. Conferência de navegador: `node tools/check_touch.mjs` (viewport emulado, não celular físico).

## Como é feito

- **three.js 0.186.1** com o `WebGPURenderer`: WebGPU quando o navegador tem um adaptador de verdade, WebGL 2 nos
  outros. Se o dispositivo WebGPU ou o contexto WebGL cair, o jogo mostra um erro com "Tentar novamente" e
  "Abrir modo compatível", sem recarregar sozinho. **Vite 8.3.5**, **TypeScript 7.0.2**.
  Versões travadas no `package-lock.json`.
- **Física local** em `src/physics/`, `src/village-physics.ts`, `src/handwork-physics.ts`, `src/handwork-fracture.ts` e `src/harbor-ride*.ts`. Há colisão de portas, reações de objetos, fragmentação da cerâmica, apoio dos pés, quedas, nado e nove barcos com comando direto na exploração livre. [Ofícios](docs/OFICIOS.md) e [Navegação](docs/NAVEGACAO.md) explicam os limites de cada sistema.
- O [terreno regional](docs/TERRENO-REGIONAL.md) usa 72 mosaicos de elevação verificados por SHA-256. A configuração local usa apenas Cafarnaum e seu horizonte.
- `tools/build_world.py` prepara os dados de Cafarnaum e do episódio.
  - relevo de 3 km × 3 km em volta do ponto de Cafarnaum (AWS Terrain Tiles z14, ~8 m por pixel; a fonte é o SRTM
    de 30 m) e o horizonte de 30 km × 30 km (z11), com os SHA-256 dos ladrilhos em `data/terrain-tiles.sha256`;
  - a linha d'água, os pontos das missões e o mapa do radar;
  - `src/data/mc-pescadores.json`: missões, falas e contador vindos do `data/passagens.json` do biblia-conectada
    (conferido lá pelo `tools/check.py`), mais os versículos inteiros de Marcos 1:16–21 da BLIVRE, para o teste
    conferir que cada fala é trecho literal;
  - `src/data/attribution.json`: o aviso da BLIVRE copiado do `ATTRIBUTION.md` do biblia-conectada.
- Número na tela vem de dado ou código: distância até o objetivo (calculada), contador (quantidade de nomes na prova
  do versículo), coordenadas do lugar (OpenBible).

## O que é escolha do jogo (e não do texto)

Onde Simão e André estão na praia (260 m a oeste do ponto da praia), quanto é "um pouco mais adiante" (520 m),
quantos empregados estão no barco (2; Marcos 1:20 não diz), o ponto de partida (300 m terra adentro) e o fundo do lago
(os dados só têm a superfície). Tudo isso está em `public/world/cafarnaum.json` → `level_design`.

Depois do episódio também são escolhas do jogo, com as constantes no código: a volta à vila termina a 25 m do ponto
onde a caminhada começou (`src/freeroam.ts`); um lugar conta como encontrado a 60 m (lugar com fonte), 25 m (redes,
barco, margem) ou 30 m (mirante); o mirante é o ponto mais alto do relevo a até 400 m de Cafarnaum; o aviso do limite
da região aparece a 40 m dele (`src/places.ts`). Ver [docs/NARRATIVA.md](docs/NARRATIVA.md).

## Malhas

Recebidas, métricas e quem cuida de quê: [ASSETS.md](ASSETS.md). Para pôr uma malha nova:
`node tools/optimize_model.mjs <original.glb> <nome>` (orçamento em `src/data/modelos.json`), depois `npx vite` e
`node tools/check_model.mjs /models/<nome>.glb <altura> shots/modelo/<nome>` (fotos dos 4 lados). Originais ficam em
`assets-src/`, fora do git.

Ficha das 24 malhas para o Tripo em [TRIPO.md](TRIPO.md) (prompt, orçamento, rig, checklist).

## Licenças

- **Código** (`src/`, `tools/`, `test/`, configuração): MIT, [LICENSE](LICENSE).
- **Dados** (`public/world/`, `src/data/`, `data/`): derivados de fontes abertas, que pedem crédito. Ficam sob as
  licenças delas: [LICENSE-DATA.md](LICENSE-DATA.md) e [ATTRIBUTION.md](ATTRIBUTION.md). A MIT não se aplica a eles.
- **Fontes tipográficas** (`public/fonts/`): SIL Open Font License 1.1, com as licenças ao lado.
- **Modelos e arte** têm registros separados em [ASSETS.md](ASSETS.md). Nenhum GLB do Tripo está no Git. Os residentes compactados, imagens de interface e materiais têm origem documentada em [ATTRIBUTION.md](ATTRIBUTION.md).
- **Dependências**: no jogo publicado só entra o three.js (MIT). As ferramentas de build trazem pacotes MIT, ISC,
  Apache-2.0, BSD, BlueOak, MPL-2.0 (lightningcss, do Vite) e LGPL-3.0 (libvips, via sharp, do gltf-transform); elas
  rodam só na máquina de quem constrói e não vão para o `dist/`.
