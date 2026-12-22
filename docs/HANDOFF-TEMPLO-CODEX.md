# Fase do Templo — passagem para o Codex

Escrito pelo Claude em 14/12/2026, a pedido de Alex: "joga pasta para codex fazer
e terminar". Este arquivo é a única coisa que o Codex precisa ler para assumir.

## Onde está

- Repositório: `alexpiraginet-bot/-grand-testament-adventure`
- Ramo: `claude/templo` (já no GitHub), feito sobre `ab67fef` (R34) do ramo
  `codex/cafarnaum-vila-viva-r16`.
- Ainda **não existe PR**: neste PC o `gh` não está autenticado e Alex não conseguiu
  abrir pelo navegador. Abrir o PR é a primeira tarefa.

```
git fetch origin claude/templo
git log --oneline ab67fef..origin/claude/templo
```

## O que já existe (não refazer)

Página própria `templo.html` com Mateus 21:12–13 em quatro missões: entrar no
pátio, virar 5 mesas dos cambistas, virar 4 cadeiras dos que vendiam pombas, dizer
o que está escrito. Termina num cartão com os dois versículos.

| Arquivo | Papel |
|---|---|
| `tools/build_templo.py` → `src/data/templo.json` | versículos literais da Bíblia Livre, gerados por script |
| `src/templo/layout.ts` | medidas do pátio, mesas, cadeiras, gaiolas, pessoas |
| `src/templo/missions.ts` | as quatro missões e os textos da interface |
| `src/templo/game.ts` | regras do episódio, sem tela (testável) |
| `src/templo/physics.ts` | Rapier 0.21.0, passo fixo 1/120, mesas, caixas, moedas |
| `src/templo/people.ts` | cambistas, vendedores, compradores e peregrinos |
| `src/templo/scene.ts`, `hero.ts`, `sound.ts`, `main.ts`, `templo.css` | página jogável |
| `test/templo-game.test.ts` | 5 testes, um joga o episódio inteiro sem tela |
| `vite.templo.config.ts` | terceira entrada de build (`dist/templo.html`) |

Fora de `src/templo` só mudaram: `package.json` (dependência
`@dimforge/rapier3d-compat` 0.21.0 e uma etapa no script `build`),
`package-lock.json`, `ATTRIBUTION.md`, `public/AVISOS.txt` e o diário.

Para rodar: `npm ci`, `npm run dev`, abrir `/templo.html`. Depuração no console:
`__templo.info()`, `__templo.teleport(x, z)`, `__templo.act()`,
`__templo.step(segundos)`, `__templo.bench(quadros)`.

## O que foi verificado pelo Claude

- `npx tsc --noEmit` passa; `node --test test/templo-game.test.ts` → 5 passam.
- Suíte completa no Windows: 1397 passam, 1 falha, 28 puladas. A falha é
  `test/galilee-field.test.ts` (linha de checksum termina em `\r`, checkout CRLF).
  Não foi verificado se já falhava antes deste ramo.
- `vite build` das três páginas passa. A etapa de baixar assets do
  `npm run build` foi pulada.
- Episódio jogado até o cartão final no navegador (WebGPU, RTX 5060 Ti), 1280×800;
  viewport 390×844 e 375×812 com clique real no botão de ação.
- 1,62–1,71 ms por quadro em 1280×800 (240 quadros seguidos). FPS em tela não medido.

## O que falta, em ordem

1. **Abrir o PR em rascunho** `claude/templo` → `codex/cafarnaum-vila-viva-r16`
   (não para `main`: arrastaria 29 commits). Título e texto prontos no fim deste
   arquivo.
2. **Juntar com `e4b6ee3`.** Esse commit do ramo base mexe em
   `src/animated-actor.ts`, que `src/templo/hero.ts` e `people.ts` usam. Depois de
   juntar: `tsc`, testes, build e jogar `templo.html` até o fim. Isto não foi testado.
3. **Entrada pelo jogo.** Hoje nada no jogo principal aponta para `templo.html`;
   só se chega digitando o endereço. Decidir com Alex onde fica a entrada.
4. **Peso.** `templo-*.js` tem 5,31 MB (1,95 MB gzip), quase tudo é o Rapier
   `-compat` com WASM embutido. Carregar sob demanda ou trocar pelo pacote com
   `.wasm` separado.
5. **Queda das mesas.** As cinco terminam de pernas para o ar (inclinação 173–180°).
   Variar força e direção para caírem de lado também.
6. **Cenário.** A pedra é a da vila clareada por cor, não pedra de Jerusalém; fora
   do portão só há piso até o horizonte.
7. **Teste em celular físico** e com o modo neural/DLSS: não feitos.
8. **Fora desta versão**, só com pedido de Alex: açoite de cordas e animais
   (João 2:14–16).

## Regras que esta fase segue

- Toda fala na tela é literal da Bíblia Livre, com "Bíblia Livre · referência".
  O texto sai de `tools/build_templo.py`; não editar `templo.json` à mão.
- Só adultos. Sem sangue, ferimento ou arma. Ninguém cai nem se fere: móveis e
  moedas nunca atingem pessoas (o teste mede isso a cada passo).
- Cambistas e vendedores são gente comum, sem caricatura e sem vilão.
- Nenhum símbolo ou prédio de outra religião.
- Herói com o rig real e só o clipe `walk`; o gesto de virar a mesa é uma camada
  de juntas aplicada depois do `AnimationMixer`. Não separar a malha do esqueleto.
- Modelos do Tripo (`public/models`, `*.glb`) ficam fora do Git.
- Registrar o que mudar em `docs/DIARIO-DESENVOLVIMENTO.md`.

## Texto do PR

Título: `Fase do Templo: Mateus 21:12–13 jogável (templo.html)`

```
## O que é
Primeira versão jogável da fase do Templo, pedida por Alex: página própria
`templo.html` com Mateus 21:12–13 em quatro missões (entrar, virar 5 mesas, virar
4 cadeiras dos que vendiam pombas, dizer o que está escrito).

Base: `ab67fef` (R34) do ramo `codex/cafarnaum-vila-viva-r16`. Só arquivos novos,
mais uma dependência (`@dimforge/rapier3d-compat` 0.21.0, Apache-2.0) e uma linha
no script de build. Nenhum arquivo do jogo da Galileia foi alterado.

## Como foi verificado
- `tsc --noEmit` passa; 5 testes novos passam (`test/templo-game.test.ts`),
  incluindo o episódio inteiro sem tela.
- Suíte completa no Windows: 1397 passam, 1 falha (`galilee-field`, quebra de
  linha CRLF do checkout; não investigado se já falhava antes).
- Jogado do início ao cartão final no navegador (WebGPU, RTX 5060 Ti) em 1280×800;
  viewport 390×844 com toque por clique real.
- Custo por quadro: 1,62–1,71 ms em 1280×800. FPS em tela não medido.

## Limites conhecidos
Ver `docs/HANDOFF-TEMPLO-CODEX.md`, seção "O que falta".

🤖 Generated with [Claude Code](https://claude.com/claude-code)
```
