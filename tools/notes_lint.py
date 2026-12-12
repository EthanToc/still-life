#!/usr/bin/env python3
"""Check the game's notes against docs/story_bible.md.

    python3 tools/notes_lint.py            # every note
    python3 tools/notes_lint.py -v         # also print each note's word count

Flags:
  - a note with no entry in the bible's clue map, or an entry with no note
  - a note dated outside its author's life at the farm
  - a year (1966 or '66) later than the note was written
  - a person named before they turn up (Casey before Oct 1994...)
  - words that state the lore outright (creature, mimic, camouflage...)
  - lab words (subject, trial, series...) outside the lab's own papers
  - writing that reads as machine-made: em/en dashes, "something was wrong",
    ominous summaries, explained feelings, Oxford-comma triplets,
    "not this, but that"
  - a puzzle word missing (the bible's "must" list)
  - canon numbers that drift (P.O. Box 19, No. 4)
  - too long to read on the 320x180 paper, unbalanced ~~crossings-out~~
Exit code 1 if anything is flagged.
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BIBLE = ROOT / "docs" / "story_bible.md"
SOURCES = [ROOT / "scripts" / "chapter.gd", ROOT / "scripts" / "ch1_story.gd"]

# Outright lore. Nobody in the house knows any of this; the lab never names it.
LORE = [r"\bmonsters?\b", r"\bcreatures?\b", r"\bmimics?\b", r"\bcamouflag", r"\bchangeling",
        r"\bskin.?walker", r"\balien\b", r"\bshape.?shift", r"\bdisguis", r"\bimpostor",
        r"\breplaced\b", r"\bnot really (her|him|casey)\b", r"\bcopy of (her|him|casey)\b",
        r"\bit was alive\b", r"\bit'?s alive\b", r"\bit moves\b", r"\bit moved\b",
        r"\bthe thing\b", r"\bexperiment", r"\bbred\b", r"\bgrown\b", r"\bmade (her|him|it)\b"]
# The station's own vocabulary: fine in its papers, a giveaway anywhere else.
LAB_ONLY = [r"\bsubjects?\b", r"\btrials?\b", r"\bseries [a-c]\b", r"\bspecimen", r"\bconcealment\b",
            r"\bcontainment\b", r"\bobservers?\b", r"\bobs\.", r"\bprotocol\b"]
# Machine tells: narration and summaries real people don't write.
TELLS = [
    (r"[—–]", "em/en dash"),
    (r"\bsomething (was|is|felt) (wrong|off|not right)\b", "'something was wrong' narration"),
    (r"\bsomething (wasn'?t|isn'?t) right\b", "'something wasn't right' narration"),
    (r"\b(i|we) (can'?t|couldn'?t) (explain|describe|shake)\b", "explaining the inexplicable"),
    (r"\b(a chill|chills? (ran|went)|shivers?\b|blood ran cold|hairs? on (my|the) neck)", "stock dread"),
    (r"\b(it|they|something) (is|was|were|are) watching\b", "ominous summary"),
    (r"\b(i|we) (felt|feel) (so )?(scared|afraid|uneasy|watched|terrified|dread)", "explained feeling"),
    (r"\b(deep down|little did|i should have known|the truth is|from that day|never the same)\b", "ominous summary"),
    (r"\b(eerie|ominous|unsettling|uncanny|sinister|malevolent)\b", "narrator's adjective"),
    (r"\bnot (just|only|merely) [^.!?\n]{1,40}, but\b", "'not this, but that'"),
    (r"\b\w+(?: \w+){0,3}, \w+(?: \w+){0,3}, and \w+", "Oxford-comma triplet"),
    (r"\.\.\.\s*$", "trailing ellipsis summary"),
]
YEAR4 = re.compile(r"\b(19[0-9]{2})\b")
YEAR2 = re.compile(r"'([5-9][0-9])\b")
DATE_SLASH = re.compile(r"\b(\d{1,2})/([5-9][0-9])\b")


def load_bible() -> dict:
    text = BIBLE.read_text(encoding="utf-8")
    m = re.search(r"## Facts for the lint.*?```json\n(.*?)\n```", text, re.S)
    if not m:
        sys.exit("story_bible.md: no ```json block under '## Facts for the lint'")
    return json.loads(m.group(1))


def gd_unescape(s: str) -> str:
    return re.sub(r"\\(.)", lambda m: {"n": "\n", "t": "\t"}.get(m.group(1), m.group(1)), s)


def load_notes() -> dict:
    """id -> (title, text, file) from every `NOTES := {...}` in the sources."""
    notes = {}
    entry = re.compile(r'"(\w+)":\s*\[\s*"((?:[^"\\]|\\.)*)",\s*"((?:[^"\\]|\\.)*)"\s*\]', re.S)
    for src in SOURCES:
        code = src.read_text(encoding="utf-8")
        m = re.search(r"const NOTES := \{(.*?)\n\}", code, re.S)
        if not m:
            continue
        for e in entry.finditer(m.group(1)):
            notes[e.group(1)] = (gd_unescape(e.group(2)), gd_unescape(e.group(3)), src.name)
    return notes


def ym(s: str) -> tuple:
    y, mo = s.split("-")
    return int(y), int(mo)


def lint() -> int:
    facts = load_bible()
    notes = load_notes()
    verbose = "-v" in sys.argv
    problems = []

    def flag(nid, msg):
        problems.append(f"{nid}: {msg}")

    for nid in notes:
        if nid not in facts["notes"]:
            flag(nid, "not in the bible's clue map (docs/story_bible.md)")
    for nid in facts["notes"]:
        if nid not in notes:
            flag(nid, "in the bible's clue map but no such note in the game")

    for nid, (title, text, src) in notes.items():
        meta = facts["notes"].get(nid)
        if meta is None:
            continue
        plain = text.replace("~~", "")
        low = plain.lower()
        written = ym(meta["written"])
        author = facts["authors"].get(meta["author"])
        if author is None:
            flag(nid, f"author '{meta['author']}' isn't in the bible")
        elif not (ym(author["from"]) <= written <= ym(author["to"])):
            flag(nid, f"written {meta['written']}, but {meta['author']} only writes {author['from']}..{author['to']}")
        # years from the future of the note
        years = [int(y) for y in YEAR4.findall(plain)]
        years += [1900 + int(y) for y in YEAR2.findall(plain)]
        years += [1900 + int(y) for _, y in DATE_SLASH.findall(plain)]
        for y in years:
            if y > written[0]:
                flag(nid, f"mentions {y}, but it was written {meta['written']}")
        # people who weren't around yet
        for who, since in facts["people"].items():
            if re.search(r"\b" + who + r"\b", plain) and written < ym(since):
                flag(nid, f"names {who} before {since}")
        for pat in LORE:
            m = re.search(pat, low)
            if m:
                flag(nid, f"states the lore: '{m.group(0)}'")
        if not meta.get("lab"):
            for pat in LAB_ONLY:
                m = re.search(pat, low)
                if m:
                    flag(nid, f"lab word outside the lab's papers: '{m.group(0)}'")
        for pat, why in TELLS:
            for line in plain.split("\n"):
                m = re.search(pat, line, re.I)
                if m:
                    flag(nid, f"{why}: '{m.group(0).strip()}'")
        for word in meta.get("must", []):
            if word.lower() not in low:
                flag(nid, f"puzzle word missing: '{word}'")
        for box in re.findall(r"p\.?o\.? box (\d+)", low):
            if int(box) != facts["canon"]["po_box"]:
                flag(nid, f"P.O. Box {box}, canon is {facts['canon']['po_box']}")
        for no in re.findall(r"\b(?:subject|no\.) ?(\d+)\b", low):
            if meta.get("lab") and int(no) != facts["canon"]["subject_no"]:
                flag(nid, f"No. {no}, canon is {facts['canon']['subject_no']}")
        if text.count("~~") % 2:
            flag(nid, "unbalanced ~~ crossing-out")
        words = len(plain.split())
        cap = meta.get("max_words", facts["max_words"])
        if words > cap:
            flag(nid, f"{words} words, keep it under {cap} so it stays legible")
        if verbose:
            print(f"{nid:12} {words:3} words  ({src})")

    for p in problems:
        print(p)
    print(f"{len(notes)} notes, {len(problems)} flagged")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(lint())
