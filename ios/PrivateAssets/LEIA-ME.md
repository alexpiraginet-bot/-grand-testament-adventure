# Malhas privadas

As malhas do Tripo e do Rodin pertencem a Alex e têm licença separada do código. Elas nunca entram no Git.
Esta pasta existe para que o Xcode sempre encontre o caminho, mesmo sem a malha.

A pasta entra inteira no aplicativo: só podem estar aqui os arquivos listados em `corpos.json`, `discipulos.json`, `animais.json`,
`pessoas.json` e `abertura.json`, de `ios/Dados`.
`gerar-projeto.mjs` para se achar outro. O material de trabalho fica em `ios/oficina-privada`, também fora do Git.

Traga o herói para cá com `node ios/tools/importar-corpo.mjs`, os animais com `importar-animais.mjs`, os quatro discípulos com
`importar-discipulos.mjs` e os moradores novos com `importar-pessoas.mjs`. Quem não estiver aqui fica ausente do jogo, sem substituto. Cada script confere bytes e SHA-256
com a sua lista pública antes de copiar. `node ios/tools/gerar-projeto.mjs --modelos` diz o que falta, sobra ou é de outra versão. Sem o herói, o app não abre e diz qual arquivo faltou.

O clipe da abertura é `abertura.mp4`. `node ios/tools/abertura/dados.mjs` grava em `ios/Dados/abertura.json` o tamanho, o SHA-256 e as passagens com os seus
segundos. Sem o clipe, a história nova começa direto na descida da câmera.
