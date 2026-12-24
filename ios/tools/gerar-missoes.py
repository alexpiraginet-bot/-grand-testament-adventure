#!/usr/bin/env python3
"""The passages of the sixteen missions, and of the healings in the streets, copied whole from the Bíblia Livre.

    python -I ios/tools/gerar-missoes.py [path-to-biblia-conectada] [--conferir]

Reads fontes/blivre/porbr2018_vpl.zip of a biblia-conectada checkout (default: the first ../biblia-conectada-* that has it)
and writes ios/Dados/missoes/textos/<mission>.json. Nothing is typed here, and nobody edits those files by hand: a mission
quotes them by key, and GTACore refuses a quotation that is not in them (Episodes/Passage.swift).

Two declared alterations, both without touching a letter: the square brackets of the BLIVRE (words added by its translators)
go and the words stay, as in tools/build_teaching.py; and the spaces beside the punctuation are set right ("a Jesus ." and
"Segue-me.Então" in the source). Every other slip of the source stays, as "temautoridade" in Mark 1:22: quote around it.

--conferir generates in memory and fails when a file differs.
"""
import hashlib, json, re, sys, zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
OUT = ROOT / "ios/Dados/missoes/textos"
SOURCE = "fontes/blivre/porbr2018_vpl.zip"
SHA256 = "99b62593c3cc6387bbd4aa6aff11103a5c3f5bda87d6257155bdb6576e3e1231"
BOOKS = {"Mark": ("MAR", "marcos"), "Matt": ("MAT", "mateus")}
# Mission, book, chapter, first and last verse.
MISSIONS = [
    ("mc-sinagoga", "Mark", 1, 21, 28), ("mc-sogra", "Mark", 1, 29, 34), ("mc-deserto", "Mark", 1, 35, 39),
    ("mc-leproso", "Mark", 1, 40, 45), ("mc-telhado", "Mark", 2, 1, 12),
    ("mc-levi", "Mark", 2, 13, 17), ("mc-mao", "Mark", 3, 1, 6), ("mc-monte", "Mark", 3, 13, 19),
    ("mc-semeador", "Mark", 4, 1, 20),
    ("mc-tempestade", "Mark", 4, 35, 41), ("mc-sepulcros", "Mark", 5, 1, 20),
    ("mc-manto", "Mark", 5, 24, 34), ("mc-paes", "Mark", 6, 30, 44), ("mc-sobre-o-mar", "Mark", 6, 45, 52),
    ("mc-decapolis", "Mark", 7, 31, 37), ("mc-betsaida", "Mark", 8, 22, 26),
]
# What the people of the streets rest on (Healing/): not a mission, but verses of several places in one file.
STREETS = ("ruas", [("Matt", 4, 23, 24), ("Matt", 8, 16, 17), ("Matt", 11, 5, 5), ("Mark", 1, 32, 34), ("Mark", 6, 56, 56)])


def find(args):
    places = [Path(args[0])] if args else sorted(p for up in list(ROOT.parents)[:5] for p in up.glob("biblia-conectada*"))
    for p in places:
        if (p / SOURCE).exists():
            return p / SOURCE
    sys.exit(f"{SOURCE} not found: pass the path of a biblia-conectada checkout")


def tidy(text):
    """Without the brackets, and with the spaces beside the punctuation right. No letter changes."""
    out = text.replace("[", "").replace("]", "")
    out = re.sub(r"\s+([,.;:?!])", r"\1", out)
    out = re.sub(r"([,.;:?!])(?=[^\W\d_]|\()", r"\1 ", out)
    out = re.sub(r"\s+", " ", out).strip()
    bare = lambda s: re.sub(r"[\s\[\]]", "", s)
    if bare(out) != bare(text):
        sys.exit("A letter changed in: " + text)
    return out


def build(source):
    raw = source.read_bytes()
    if hashlib.sha256(raw).hexdigest() != SHA256:
        sys.exit(f"{source} is not the file that this script knows")
    text, verses = zipfile.ZipFile(source).read("porbr2018_vpl.txt").decode("utf-8"), {}
    for line in text.splitlines():
        m = re.match(r"^(\w+) (\d+):(\d+) (.*)$", line)
        if m:
            verses[m[1], int(m[2]), int(m[3])] = m[4].rstrip("\r")
    gospels = json.loads((ROOT / "src/data/biblia-cronologica.json").read_text(encoding="utf-8"))["evangelhos"]
    names, files = {g["id"]: g["nome"] for g in gospels}, {}
    for mission, places in [(m[0], [m[1:]]) for m in MISSIONS] + [STREETS]:
        texts, refs = {}, []
        for book, chapter, first, last in places:
            code, gospel = BOOKS[book]
            for n in range(first, last + 1):
                if not verses.get((code, chapter, n)):
                    sys.exit(f"The BLIVRE has no text for {code} {chapter}:{n}")
                texts[f"{book}.{chapter}.{n}"] = tidy(verses[code, chapter, n])
            refs.append(f"{names[gospel]} {chapter}:{first}" + (f"–{last}" if last > first else ""))
        files[mission + ".json"] = json.dumps(dict(
            id=mission, ref_pt="; ".join(refs), versiculos=texts,
            fonte_texto="Bíblia Livre (BLIVRE), CC BY 4.0 BR", texto_sha256=SHA256,
            alteracao="colchetes da BLIVRE retirados e espaços junto à pontuação acertados; as palavras ficam",
        ), ensure_ascii=False, indent=1) + "\n"
    return files


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    files = build(find([a for a in sys.argv[1:] if not a.startswith("--")]))
    if "--conferir" in sys.argv:
        there = {p.name: p.read_text(encoding="utf-8") for p in OUT.glob("*.json")}
        wrong = sorted(n for n in files.keys() | there.keys() if files.get(n) != there.get(n))
        if wrong:
            sys.exit("Differ from the source: " + ", ".join(wrong))
        print(f"{len(files)} passagens iguais à fonte")
        return
    OUT.mkdir(parents=True, exist_ok=True)
    for name, data in files.items():
        (OUT / name).write_text(data, encoding="utf-8", newline="\n")
    print(f"{len(files)} passagens escritas")


if __name__ == "__main__":
    main()
