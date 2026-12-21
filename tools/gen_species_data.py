#!/usr/bin/env python3
"""Builds game/scripts/species_data.gd from the WeAreHack monster data and
NetHack 3.6.7's own monster size classes.

Sources:
  nethack-monster/monster_namen.txt   English NetHack monster name -> model
  hack-monster/monster_namen.txt      Hack-only creatures (demon, mimic) -> HK_*.glb
  hack-monster/3d, nethack-monster/3d, rogue-godot/modelle/monster3d
  rogue-godot/grafik/monster.gd       GROESSE_PETER, MONSTER_GROESSE, KIPPEN
  rogue-godot/grafik/aufstellung.txt  hand-tuned rotations
  NetHack-3.6.7/src/monst.c           SIZ(weight, nutrition, sound, MZ_xxx):
                                      the size class of every monster (path in
                                      $NH_MONST_C, default /tmp/nhsrc/...)
  game/scripts/species_data.gd        the previous output: its tuned hops,
                                      floater/jelly flags and KIPPEN angles are
                                      kept 1:1; heights are recomputed from the
                                      NetHack size class

Every NetHack 3.6.7 monster name gets a 3D model: HK_<key>.glb (Hack set),
NH_<key>.glb (NetHack set) or RG_<key>.glb (Rogue set, faces -Z already).
Heights follow WeAreHack's own curated monster sizes (grafik/monster.gd):
GROESSE_PETER wins, Rogue-set models use NH_ROGUE_GROESSE / MONSTER_GROESSE,
and every other model uses its monster_namen.txt size capped at 3.0 m and
raised to the 0.8 m minimum (MINDESTGROESSE). The NetHack size class is still
stored in "size" for reference and gameplay. Writes SPECIES (NetHack + Hack
species) and WERECREATURE_HUMAN (the humanoid NH_At_Wer*.glb models for
NetHack's human-form werecreatures, map letter '@', kept at 1.80 m).
"""
import os, re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WAH = "/tmp/wah"
NAMEN = os.path.join(WAH, "nethack-monster/monster_namen.txt")
MONSTER_GD = os.path.join(WAH, "rogue-godot/grafik/monster.gd")
AUFSTELLUNG = os.path.join(WAH, "rogue-godot/grafik/aufstellung.txt")
MONST_C = os.environ.get("NH_MONST_C", "/tmp/nhsrc/NetHack-3.6.7/src/monst.c")
OUT = os.path.join(ROOT, "game/scripts/species_data.gd")
OLD_SCRIPT = os.path.join(ROOT, "game/scripts/species_data.gd")   # previous output: keeps the tuned hops / flags / tilts

# NetHack size class (monst.c SIZ(..., MZ_xxx)) -> model height in metres.
# MZ_MEDIUM and MZ_HUMAN are the same class (include/monflag.h).
SIZE_HEIGHT = {
    "tiny": 0.45,       # MZ_TINY:     < 2 ft
    "small": 0.95,      # MZ_SMALL:    2-4 ft
    "medium": 1.80,     # MZ_MEDIUM / MZ_HUMAN: 4-7 ft (the hero is 1.8 m)
    "large": 2.70,      # MZ_LARGE:    7-12 ft
    "huge": 3.25,       # MZ_HUGE:     12-25 ft, capped under the 3.6 m ceiling
    "gigantic": 3.45,   # MZ_GIGANTIC: off the scale, capped under the ceiling
}
MZ_SIZE = {
    "MZ_TINY": "tiny", "MZ_SMALL": "small", "MZ_MEDIUM": "medium", "MZ_HUMAN": "medium",
    "MZ_LARGE": "large", "MZ_HUGE": "huge", "MZ_GIGANTIC": "gigantic",
}
# SpeciesData keys that are not a MON() of monst.c: the NetHack species they
# stand for decides the size class.
ALIAS_SIZE = {
    "centaur": "large",            # plains / forest / mountain centaur are MZ_LARGE
    "demon": "large",              # Hack-only creature: a major demon (balrog / juiblex are MZ_LARGE)
    "dragon": "gigantic",          # the adult dragons are MZ_GIGANTIC
    "long worm tail": "gigantic",  # a segment of the MZ_GIGANTIC long worm
    "mimic": "medium",             # small mimic is MZ_MEDIUM
    "nymph": "medium",             # wood / water / mountain nymph are MZ_HUMAN
    "piercer": "small",            # rock piercer is MZ_SMALL
    "unicorn": "large",            # white / gray / black unicorn are MZ_LARGE
    "violet fungi": "small",       # violet fungus is MZ_SMALL
    "zombie": "medium",            # human zombie is MZ_HUMAN
}
OLD_KEYS = ["little dog", "dog", "large dog", "kitten", "housecat", "pony", "fox", "coyote",
            "sewer rat", "giant rat", "giant bat", "jackal", "gnome", "goblin", "hobgoblin",
            "hill orc", "minotaur", "imp", "homunculus", "manes", "floating eye",
            "gelatinous cube", "acid blob", "gas spore", "lichen", "newt", "gecko", "grid bug",
            "giant ant", "soldier ant", "fire ant", "killer bee", "scorpion", "giant spider",
            "cave spider", "water moccasin", "garter snake"]


def parse_monst_sizes(path):
    """MON("name", ... SIZ(wt, nut, snd, MZ_xxx) ...) -> {name.lower(): size}."""
    src = open(path, encoding="latin-1").read()
    src = re.sub(r"/\*.*?\*/", "", src, flags=re.S)
    out = {}
    for m in re.finditer(r'MON\(\s*"([^"]+)"\s*,', src):
        start = m.end()
        nxt = src.find("MON(", start)
        chunk = src[start:nxt if nxt >= 0 else len(src)]
        sm = re.search(r"SIZ\(([^)]*)\)", chunk)
        if not sm:
            continue
        mm = re.search(r"(MZ_\w+)\s*$", sm.group(1).strip())
        if mm:   # "long worm tail" has SIZ(0, 0, 0, 0): it uses ALIAS_SIZE
            out[m.group(1).lower()] = MZ_SIZE[mm.group(1)]
    return out


def parse_old():
    src = open(OLD_SCRIPT, encoding="utf-8").read()
    block = src[src.index("const SPECIES := {"):src.index("\n}\n", src.index("const SPECIES := {"))]
    out = {}
    for m in re.finditer(r'"([^"]+)": \{"file": "([^"]+)",(?: "size": "[^"]+",)? "height": ([\d.]+), "hop": ([\d.]+)([^}]*)\}', block):
        out[m.group(1)] = {"file": m.group(2), "height": float(m.group(3)), "hop": float(m.group(4)),
                           "rest": m.group(5)}
    return out


def vector_dict(src, name):
    i = src.index("const %s := {" % name)
    j = src.index("\n}", i)
    block = src[i:j]
    out = {}
    for m in re.finditer(r'"([^"]+)": Vector3\(([^)]+)\)', block):
        out[m.group(1)] = [float(x) for x in m.group(2).split(",")]
    return out


def scalar_dict(src, name):
    i = src.index("const %s := {" % name)
    j = src.index("}", i)
    block = src[i:j]
    out = {}
    for m in re.finditer(r'"([^"]+)": ([\d.]+)', block):
        out[m.group(1)] = float(m.group(2))
    return out


def has_word(low, words):
    """True when one of `words` is a whole word of `low` (bee != beetle)."""
    return any(re.search(r"(^|[^a-z])" + re.escape(w) + r"($|[^a-z])", low) for w in words)


def main():
    sizes = parse_monst_sizes(MONST_C)
    mgd = open(MONSTER_GD, encoding="utf-8").read()
    peter = scalar_dict(mgd, "GROESSE_PETER")
    kippen = vector_dict(mgd, "KIPPEN")
    kippen.pop("hk:b_Riesenkaefer", None)   # aufstellung.txt wins
    monster_groesse = scalar_dict(mgd, "MONSTER_GROESSE")
    nh_rogue = scalar_dict(mgd, "NH_ROGUE_GROESSE")
    if os.path.exists(AUFSTELLUNG):
        for line in open(AUFSTELLUNG, encoding="utf-8"):
            t = line.strip().split("|")
            if len(t) >= 4 and t[0].startswith(("nh:", "hk:")):
                try:
                    kippen[t[0]] = [float(t[1]), float(t[2]), float(t[3])]
                except ValueError:
                    pass
    old = parse_old()
    entries = []
    seen = set()
    for raw in open(NAMEN, encoding="utf-8-sig"):
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        t = line.split("|")
        if len(t) < 4:
            continue
        name = t[0].lower()
        if name in seen:
            continue
        seen.add(name)
        entries.append((name, t[1], t[2], float(t[3])))

    def file_for(src, key):
        if src == "nethack":
            return "NH_%s.glb" % key
        if src == "hack":
            return "HK_%s.glb" % key
        return "RG_%s.glb" % key

    # Hack (1982) creature list: names that only the Hack game has (its own
    # models from hack-monster/3d): demon -> HK_Und_Daemon, mimic -> HK_M_Mimic.
    HACK_NAMEN = os.path.join(WAH, "hack-monster/monster_namen.txt")
    HACK_OVERRIDES = {"mimic": ("hack", "M_Mimic")}   # the Hack list says rogue X; the Hack set has its own mimic
    if os.path.exists(HACK_NAMEN):
        for raw in open(HACK_NAMEN, encoding="utf-8-sig"):
            line = raw.strip()
            if not line or line.startswith("#"):
                continue
            t = line.split("|")
            if len(t) < 4:
                continue
            name = t[0].lower()
            if name in seen:
                continue
            src, key = t[1], t[2]
            if name in HACK_OVERRIDES:
                src, key = HACK_OVERRIDES[name]
            seen.add(name)
            entries.append((name, src, key, float(t[3])))

    # long worm tail: NetHack's tail segment uses the long worm model
    files = {file_for(s, k) for _, s, k, _ in entries}
    if "NH_w_Langwurm.glb" in files:
        lw = "NH_w_Langwurm.glb"
    elif "HK_w_Langwurm.glb" in files:
        lw = "HK_w_Langwurm.glb"
    else:
        lw = "HK_w_Langwurm.glb"
    entries.append(("long worm tail", "hack", "w_Langwurm", 2.0))

    FLOAT_WORDS = ["eye", "sphere", "spore", "bat", "bee", "light", "wisp", "homunculus", "ghost",
                   "wraith", "shade", "phantom", "spirit", "air elemental", "djinni", "vortex",
                   "cloud", "will-o-"]
    JELLY_WORDS = ["blob", "cube", "jelly", "slime", "pudding", "ooze", "lichen", "mold",
                   "fungi", "fungus"]
    HUMAN_NAMES = {"kobold", "hobgoblin", "orc", "gnome", "goblin", "troll", "vampire", "yeti",
                   "human zombie", "wood nymph", "medusa", "plains centaur", "black unicorn",
                   "jabberwock", "leprechaun"}

    out_lines = []
    missing_old = []
    for name, src, key, meters in sorted(entries, key=lambda e: e[0]):
        fid = ("nh:" if src == "nethack" else ("hk:" if src == "hack" else "")) + key
        fname = file_for(src, key)
        size = sizes.get(name) or ALIAS_SIZE.get(name)
        if size is None:
            raise SystemExit("no NetHack size class for species %r" % name)
        # WeAreHack heights (grafik/monster.gd _meter): Peter's hand-set size
        # wins, Rogue models use NH_ROGUE_GROESSE then MONSTER_GROESSE, and
        # every other model uses the list size capped at 3.0 m and floored at
        # 0.8 m (MINDESTGROESSE). Only GROESSE_PETER may go below 0.8 m (baby
# crocodile 0.35 m, newt 0.40 m).
        if src == "rogue":
            height = peter.get(key, nh_rogue.get(key, monster_groesse.get(key, 1.8)))
        else:
            height = peter.get(fid, max(min(meters, 3.0), 0.8))
        rec = {"file": fname, "size": size, "height": height}
        # hop, float, jelly: tuned values of the previous table are kept
        if name in old and src != "rogue":
            o = old[name]
            rec["hop"] = o["hop"]
            if '"float": true' in o["rest"]:
                rec["float"] = True
            if '"jelly": true' in o["rest"]:
                rec["jelly"] = True
        else:
            if name in old:
                missing_old.append(name)
            low = name.lower()
            is_float = has_word(low, FLOAT_WORDS)
            is_jelly = has_word(low, JELLY_WORDS)
            humanoid = key.startswith("At_") or src == "rogue" and name in HUMAN_NAMES
            if is_float:
                rec["hop"] = 0.18
                rec["float"] = True
            elif humanoid:
                rec["hop"] = 0.22
            else:
                rec["hop"] = 0.20
                if is_jelly:
                    rec["jelly"] = True
                    rec["hop"] = 0.14
        if fid in kippen:
            k = kippen[fid]
            if any(abs(v) > 0.001 for v in k):
                rec["tilt"] = [round(k[0], 2), round(k[1], 2), round(k[2], 2)]
        out_lines.append("\t%s: %s," % (gd_str(name), gd_dict(rec)))

    head = """class_name SpeciesData
extends RefCounted
## Every NetHack 3.6.7 monster species -> WeAreHack 3D model.
## Generated by tools/gen_species_data.py from the WeAreHack monster lists
## (nethack-monster/monster_namen.txt and grafik/monster.gd: sizes and KIPPEN
## straightening angles) and NetHack's monster size classes (src/monst.c).
## Do not edit by hand; run the generator again.
##
## keys: file (GLB in assets/models), size (NetHack size class), height (m),
## hop (m), float, jelly, tilt (degrees x y z: KIPPEN).
##
## Heights are WeAreHack's own curated sizes (grafik/monster.gd): GROESSE_PETER
## first, then Rogue-set models follow NH_ROGUE_GROESSE / MONSTER_GROESSE, and
## all other models use their WeAreHack list height capped at 3.0 m and at least
## 0.8 m. The NetHack size class stays in "size". Examples: newt 0.40 m,
## killer bee 0.80 m, goblin 1.30 m, gnome 1.50 m, kobold 1.20 m, Angel 1.80 m,
## Archon 2.60 m, knight 2.40 m, red dragon and storm giant 3.00 m (the 3.6 m
## dungeon ceiling is not pierced). SIZE_HEIGHT is kept as the NetHack size
## class reference table (medium = the 1.80 m hero and human werecreatures).
const SIZE_HEIGHT := {
\t"tiny": 0.45,
\t"small": 0.95,
\t"medium": 1.80,
\t"large": 2.70,
\t"huge": 3.25,
\t"gigantic": 3.45,
}

const SPECIES := {
"""
    # NetHack's human-form werecreatures (monster class S_HUMAN, map letter '@')
    # have the same monster name as the animal form; WeAreHack has separate
    # humanoid models for them (NH_At_*). The game picks these when the probe
    # letter is '@'. They are people: the human (medium) size, 1.80 m.
    were_lines = []
    for name, key in (("werejackal", "At_Werschakal"), ("wererat", "At_Werratte"), ("werewolf", "At_Werwolf")):
        fid = "nh:" + key
        rec = '{"file": "NH_%s.glb", "size": "medium", "height": %.2f' % (key, SIZE_HEIGHT["medium"])
        if fid in kippen:
            k = kippen[fid]
            if any(abs(v) > 0.001 for v in k):
                rec += ', "tilt": [%.2f, %.2f, %.2f]' % (round(k[0], 2), round(k[1], 2), round(k[2], 2))
        rec += "}"
        were_lines.append('\t%s: %s,' % (gd_str(name), rec))
    were_head = """
## Human-form werecreatures: same monster name as the animal form, map letter
## '@' (S_HUMAN) instead of the animal letter (r / d). Models NH_At_*.glb; a
## person, so the human (medium) size: 1.80 m.
const WERECREATURE_HUMAN := {
"""
    text = head + "\n".join(out_lines) + "\n}\n" + were_head + "\n".join(were_lines) + "\n}\n"
    open(OUT, "w", encoding="utf-8").write(text)
    from collections import Counter
    print("wrote", OUT, len(out_lines), "species", Counter(rec["size"] for rec in
          [{"size": (sizes.get(n) or ALIAS_SIZE.get(n))} for n, _, _, _ in entries]))
    if missing_old:
        print("OLD SPECIES NOT FOUND IN NAMEN:", missing_old)
    kept = [n for n in OLD_KEYS if n in old]
    print("old tuned keys parsed:", len(old), kept[:5], "...")
    files = sorted({re.search(r'"file": "([^"]+)"', l).group(1) for l in out_lines if '"file":' in l})
    open("/tmp/species_files.txt", "w").write("\n".join(files) + "\n")
    print("unique files:", len(files))
    print("human werecreatures:", len(were_lines))


def gd_str(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'


def gd_dict(rec):
    parts = []
    for k in ("file", "size", "height", "hop", "float", "jelly", "tilt"):
        if k not in rec:
            continue
        v = rec[k]
        if isinstance(v, bool):
            parts.append('"%s": %s' % (k, "true" if v else "false"))
        elif isinstance(v, list):
            parts.append('"%s": [%s]' % (k, ", ".join("%.2f" % x for x in v)))
        elif isinstance(v, str):
            parts.append('"%s": "%s"' % (k, v))
        else:
            parts.append('"%s": %.2f' % (k, v))
    return "{" + ", ".join(parts) + "}"


if __name__ == "__main__":
    main()
