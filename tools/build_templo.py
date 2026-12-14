#!/usr/bin/env python3
"""The Temple episode's text: Matthew 21:12-13 and its parallels, copied whole from the BLIVRE file.

    python3 -I tools/build_templo.py [path-to-biblia-conectada] [--check]

Reads fontes/blivre/porbr2018_vpl.zip of the biblia-conectada checkout (default: ../biblia-conectada), checked
against fontes/SHA256SUMS before it is read, and writes src/data/templo.json.

What is typed here is the game's own: the mission objectives, the action labels and how many tables and seats the
level has (the passage says "mesas" and "cadeiras" in the plural and gives no number). What is on screen as
Scripture is never typed: every line a mission shows is a fragment that must occur, character by character, inside
its verse as the BLIVRE writes it, or this script stops.

--check regenerates in memory and fails if the committed file differs.
"""
import hashlib, json, re, sys, zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
args = [a for a in sys.argv[1:] if not a.startswith("--")]
BIBLIA = Path(args[0] if args else ROOT.parent / "biblia-conectada").resolve()
BLIVRE = BIBLIA / "fontes/blivre/porbr2018_vpl.zip"
OUT = ROOT / "src/data/templo.json"

BOOKS = {"MAT": ("Matt", "Mateus"), "MAR": ("Mark", "Marcos"), "LUK": ("Luke", "Lucas"), "JOH": ("John", "João")}
# the episode follows Matthew; the other three accounts are kept whole for the game's Bible panel
PASSAGES = [("MAT", 21, 12, 13), ("MAR", 11, 15, 17), ("LUK", 19, 45, 46), ("JOH", 2, 13, 17)]

# (id, objective, action label, fragment shown when the mission is done, verse of the fragment)
MISSIONS = [
    ("entrar", "Entre no Templo", None, "Jesus entrou no Templo de Deus", ("MAT", 21, 12)),
    ("mesas", "Vire as mesas dos cambistas", "Virar a mesa", "virou as mesas dos cambistas", ("MAT", 21, 12)),
    ("cadeiras", "Vire as cadeiras dos que vendiam pombas", "Virar a cadeira", "e as cadeiras dos que vendiam pombas.", ("MAT", 21, 12)),
    ("palavra", "Diga o que está escrito", "Falar",
     "Está escrito: “Minha casa será chamada casa de oração”; mas vós a tornastes em covil de ladrões!", ("MAT", 21, 13)),
]
LEVEL = dict(
    mesas=5, cadeiras=4, moedas_por_mesa=40,
    nota="O texto diz “mesas” e “cadeiras” no plural, sem número. As quantidades e as moedas sobre as mesas são do "
         "jogo; que o dinheiro se espalha vem de João 2:15.",
)


def sha256(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def build():
    if not BLIVRE.exists():
        sys.exit(f"missing {BLIVRE}: pass the path of the biblia-conectada checkout")
    sums = {}
    for line in (BIBLIA / "fontes/SHA256SUMS").read_text(encoding="utf-8").splitlines():
        parts = line.split(maxsplit=1)
        if len(parts) == 2:
            sums[parts[1].strip()] = parts[0]
    digest = sha256(BLIVRE)
    if sums.get("blivre/porbr2018_vpl.zip") != digest:
        sys.exit(f"BLIVRE hash {digest} is not the one in fontes/SHA256SUMS")
    verses = {}
    for line in zipfile.ZipFile(BLIVRE).read("porbr2018_vpl.txt").decode("utf-8").splitlines():
        m = re.match(r"^(\w+) (\d+):(\d+) (.*)$", line)
        if m:
            verses[(m[1], int(m[2]), int(m[3]))] = m[4].rstrip("\r")

    key = lambda b, c, v: f"{BOOKS[b][0]}.{c}.{v}"
    pt = lambda b, c, v: f"{BOOKS[b][1]} {c}:{v}"
    text = {}
    for book, chapter, a, z in PASSAGES:
        for v in range(a, z + 1):
            if not verses.get((book, chapter, v)):
                sys.exit(f"BLIVRE has no text for {pt(book, chapter, v)}")
            text[key(book, chapter, v)] = verses[(book, chapter, v)]

    missions = []
    for mid, objective, action, fragment, at in MISSIONS:
        if fragment not in verses[at]:
            sys.exit(f"mission {mid}: the line is not a literal fragment of {pt(*at)}")
        missions.append(dict(id=mid, objetivo=objective, acao=action, fala=dict(texto=fragment, ref=pt(*at), versiculo=key(*at))))

    main = PASSAGES[0]
    return dict(
        id="mt-templo",
        titulo="Casa de oração",
        ref=f"{BOOKS[main[0]][0]}.{main[1]}.{main[2]}-{main[3]}",
        ref_pt=f"{BOOKS[main[0]][1]} {main[1]}:{main[2]}–{main[3]}",
        lugar="Templo de Deus",
        lugar_ref="Mt 21:12",
        missoes=missions,
        nivel=LEVEL,
        paralelos=[f"{BOOKS[b][1]} {c}:{a}–{z}" for b, c, a, z in PASSAGES[1:]],
        versiculos=text,
        fonte_texto="Bíblia Livre (BLIVRE), CC BY 4.0 BR",
        origem=dict(texto="biblia-conectada, fontes/blivre/porbr2018_vpl.zip", texto_sha256=digest, gerador="tools/build_templo.py"),
    )


def main():
    data = json.dumps(build(), ensure_ascii=False, indent=1) + "\n"
    if "--check" in sys.argv:
        if not OUT.exists() or OUT.read_text(encoding="utf-8") != data:
            sys.exit(f"{OUT.relative_to(ROOT)} differs from what the sources give: run tools/build_templo.py and review the diff")
        print(f"{OUT.relative_to(ROOT)} matches the sources")
        return
    OUT.write_text(data, encoding="utf-8", newline="\n")
    d = json.loads(data)
    print(f"{OUT.relative_to(ROOT)}: {len(d['missoes'])} missões, {len(d['versiculos'])} versículos; BLIVRE {d['origem']['texto_sha256'][:12]}")


if __name__ == "__main__":
    main()
