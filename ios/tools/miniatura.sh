#!/bin/bash
# Prints a small JPEG of a screenshot as public annotations of the run, because artifacts need a login.
# The full size goes to the step summary, which holds up to 1 MiB per step.
# Uso: miniatura.sh ARQUIVO.png NOME
[ -f "$1" ] || exit 0
for size in 960 840 720 620 520 440; do
  sips -s format jpeg -s formatOptions 42 -Z "$size" "$1" --out mini.jpg > /dev/null
  [ "$(stat -f %z mini.jpg)" -le 26000 ] && break
done
base64 -i mini.jpg | tr -d '\n' | fold -w 3900 | head -9 | awk -v name="$2" '{ printf "::notice title=foto-%s-%02d::%s\n", name, NR, $0 }'
[ -n "$GITHUB_STEP_SUMMARY" ] || exit 0
for quality in 88 80 70 60 50; do
  sips -s format jpeg -s formatOptions "$quality" "$1" --out inteira.jpg > /dev/null
  [ "$(stat -f %z inteira.jpg)" -le 740000 ] && break
done
{
  printf '<details><summary>%s, %s</summary>\n\n```\ninteira-%s:' "$2" "$(sips -g pixelWidth -g pixelHeight "$1" | awk '/pixel/{printf "%s ", $2}')" "$2"
  base64 -i inteira.jpg | tr -d '\n'
  printf ':fim\n```\n\n</details>\n'
} >> "$GITHUB_STEP_SUMMARY"
