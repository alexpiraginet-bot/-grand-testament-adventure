#!/bin/bash
# Prints a small JPEG of a screenshot as public annotations of the run, because artifacts need a login.
# Uso: miniatura.sh ARQUIVO.png NOME
[ -f "$1" ] || exit 0
for size in 960 840 720 620 520 440; do
  sips -s format jpeg -s formatOptions 42 -Z "$size" "$1" --out mini.jpg > /dev/null
  [ "$(stat -f %z mini.jpg)" -le 26000 ] && break
done
base64 -i mini.jpg | tr -d '\n' | fold -w 3900 | head -9 | awk -v name="$2" '{ printf "::notice title=foto-%s-%02d::%s\n", name, NR, $0 }'
