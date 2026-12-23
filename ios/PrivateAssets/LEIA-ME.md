# Malhas privadas

As malhas do Tripo pertencem a Alex e têm licença separada do código. Elas nunca entram no Git.
Esta pasta existe para que o Xcode sempre encontre o caminho, mesmo sem a malha.

Traga o herói para cá com `node ios/tools/importar-heroi.mjs`, os animais com `node ios/tools/importar-animais.mjs` e os quatro
discípulos com `node ios/tools/importar-discipulos.mjs`. Quem não estiver aqui fica ausente do jogo, sem substituto. O script confere bytes e SHA-256 com
`src/data/tripo-assets.json` antes de copiar. Sem o arquivo, o app mostra o erro e "Tentar novamente".
