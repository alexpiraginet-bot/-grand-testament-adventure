# Malhas privadas

As malhas do Tripo pertencem a Alex e têm licença separada do código. Elas nunca entram no Git.
Esta pasta existe para que o Xcode sempre encontre o caminho, mesmo sem a malha.

Traga o herói para cá com `node ios/tools/importar-heroi.mjs`. O script confere bytes e SHA-256 com
`src/data/tripo-assets.json` antes de copiar. Sem o arquivo, o app mostra o erro e "Tentar novamente".
