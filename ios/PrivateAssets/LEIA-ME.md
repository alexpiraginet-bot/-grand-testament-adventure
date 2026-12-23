# Malhas privadas

As malhas do Tripo pertencem a Alex e têm licença separada do código. Elas nunca entram no Git.
Esta pasta existe para que o Xcode sempre encontre o caminho, mesmo sem a malha.

A pasta entra inteira no aplicativo: só podem estar aqui os arquivos listados em `corpos.json`, `discipulos.json` e `animais.json`, de `ios/Dados`.
`gerar-projeto.mjs` para se achar outro. O material de trabalho fica em `ios/oficina-privada`, também fora do Git.

Traga o herói para cá com `node ios/tools/importar-corpo.mjs`, os animais com `node ios/tools/importar-animais.mjs` e os quatro
discípulos com `node ios/tools/importar-discipulos.mjs`. Quem não estiver aqui fica ausente do jogo, sem substituto. Cada script confere bytes e SHA-256
com a sua lista pública antes de copiar. Sem o arquivo, o app mostra o erro e "Tentar novamente".
