# Clipe de abertura

O clipe não entra no Git: fica em `ios/PrivateAssets/abertura.mp4`, com tamanho e SHA-256 em `ios/Dados/abertura.json`. Aqui está o que o refaz.

| Arquivo | O que faz |
| --- | --- |
| `roteiro.json` | As seis cenas, onde cada uma termina e as nove passagens com os seus segundos |
| `trilha.py PASTA` | Sintetiza a música, sem gravação de ninguém |
| `montar.py PASTA FFMPEG FFMPEG_X264` | Junta as cenas de `PASTA/cenas`, a música e, na versão para mostrar, as passagens |
| `conferir.mjs PASTA BLIVRE.zip` | Compara cada passagem, palavra por palavra, com o texto da Bíblia Livre |
| `dados.mjs` | Grava `ios/Dados/abertura.json` a partir do roteiro e do clipe |

No jogo o clipe vai sem letras: as passagens são texto do app, para o VoiceOver e o tamanho de letra do aparelho.
