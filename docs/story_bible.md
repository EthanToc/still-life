# Still Life: story bible

The one place that says what really happened, who knew what, and which paper
in the game lets the player work out which part of it. Notes in the game must
agree with this file. `tools/notes_lint.py` checks them against the facts block
at the bottom.

Sources: the premise doc (https://claude.ai/artifact/QbVmK9UWRuVoBGiBkkWe7b)
and the chapter 1 paper canon (commit f23c82a). Where they disagree, this file
picks one and says so under "Decisions".

## The true timeline

| When | What happened | Who could know |
|---|---|---|
| 1958 | A defence programme buys the mineral rights under the Penner farm and builds a sealed station below the cellar (Harlow Field Station). Walt and Orla Penner, newly married, are paid to live above it and keep the farm ordinary. They are told it's a soil and water survey. Lt. A. Ashby is the liaison. | Programme staff, Ashby |
| 14 May 1958 | Series C trial with subject No. 4 in a mock parlour: six observers fail to pick it out, the room counts one item too many. Series A and B are disposed of. | Staff (the carbon) |
| 1958 to 1966 | Training in furnished mock rooms, light switches included. The records disagree about what it was grown from. | Staff |
| March 1966 | The programme closes on paper. The closing crew is found dead. The file says No. 4 was destroyed. It wasn't: it left inside a shipment of furniture to the house above. Monthly cheques start from the "Harlow Agricultural Trust", drawn by Walt himself on a Trust account. Mr Ashby visits Orla and asks for photographs of every room, every year ("likenesses"). He won't sit down. | Ashby. The Penners know only the conditions. |
| 1966 onward | A typed letter of conditions: keep the furniture where it is, photograph each room every winter from fixed marks, post them to P.O. Box 19, take one guest from out of town every winter. Orla types the conditions up as house rules. | Penners follow them without knowing why |
| 1967 to 1993 | Every January, likenesses go to P.O. Box 19 and a printed slip comes back. Every winter, a guest. The guests are the programme's yearly field trials. A person-shaped follow-on keeps running quietly through the box. | Programme only |
| 1968 | Walt bricks up the old mine workings off the barn tunnel (gas). | Walt |
| Aug 1971 | A blackout. Walt sketches the wiring: the gate has its own feed that comes up from under the cellar; the fifth circuit "is theirs". | Walt |
| Winter 1980 | Your family's cheap holiday week at the farm, answering an ad. Casey, 8, goes missing one night and is found hours later sitting very still in the parlour. After that she stops talking and watches people. Selective mutism, the family is told. (Later chapters. Chapter 1 only seeds it.) | Nobody in the family. The programme. |
| 1983 | Walt draws the real wiring map after Ashby's man relabels the panel wrongly. Puts it in his trunk, under a 1958 carbon he was never meant to keep. | Walt |
| 1986 to 1990 | Orla's sitting room ledger: the far armchair "warm to sit in", a count of three that Walt says is two. | Orla, confused |
| Jan 1987 | M., that winter's guest, writes a letter to the next one and never sends it: the coat stand that isn't on the list. | M., confused |
| 3 Oct 1994 | P.O. Box 19 writes to Casey at her home address. She never wrote to them first. "No interview will be necessary." | Programme |
| Nov 1994 | Walt fills in and signs the month's stub, never tears it out, and is gone. Orla keeps laying his place. The cheques stop. | Orla doesn't know where he went |
| 28 Nov 1994 | Casey arrives by rail as the winter help. Counts seven chairs on night one. Starts phoning "A." from the hall at nine every night with the count. | Casey, Ashby |
| about 30 Nov | Casey posts the postcard: "funny, I feel completely at home here". | |
| 3 Dec | Orla falls in the scullery and goes into hospital, then care. Casey is alone. A. tells her to stay put, and wants the handle off the fifth switch. | |
| 4 Dec | Casey takes the handle off anyway and buries it in her tobacco tin under the big pot by the greenhouse bench. Later the pot is somewhere else, and she didn't move it. Hides the 1966 to 1971 folder she took from behind the coal bin, with a note: "if I'm not back by the 12th, burn this". | Casey |
| 4 to 12 Dec | Casey goes down. Her last Polaroid, the dining room from seat height, ends up on the top step behind the steel door. Who left it there is deliberately open. | Nobody |
| mid Dec 1994 | You drive up at dusk with her postcard. The gate shuts behind you. Chapter 1. | |

## Who knew what

Being wrong is allowed and wanted. Nobody in the house ever writes "monster".

| Person | Believes | Truth |
|---|---|---|
| Orla Penner | The Trust pays for upkeep because of an old survey. The rules are fussy conditions from nice Mr Ashby. Furniture moves because Walt moves it, or her memory's going. | Paid jailer of a thing she sat beside for 28 years. |
| Walt Penner | Something under the house is "theirs" and dangerous, probably electrical or gas. He keeps it locked and doesn't ask. Suspects the chairs, won't say it. | Closest of anyone. Gone, November 1994. |
| The winter guests (M. in 1987) | Mrs P is a sweet, odd old lady. The house has a draught and too many coat stands. | Field trials, every one. |
| Casey | Thinks she's doing a job for A.: count the chairs, find the files, take the handle off when told. Feels at home. Knows the cellar light in the dark. | Came back to the place she was made, or swapped in. Never confirmed. |
| Ashby | Everything. | |
| The player | Starts: Casey took a weird job and vanished. Middle: the family was paid to hide something under the farm. Late (full game): Casey worked for them. Last: Casey was theirs. | |

## The clue map (chapter 1)

What each paper lets the player work out, and which ending it feeds. The
ending ids are the ones `Ch1Story.record()` tracks finds for.

- **Escape**: the default. You got out.
- **The truth**: you put Casey and Ashby together. Needs most of the optional papers.
- **Taken**: you missed a tell. Fed by what you didn't notice (chairs not counted, rack and lamp not doubted), not by papers.

| Note id | Author, when | Form | What it lets you work out (never stated) | Puzzle job | Feeds |
|---|---|---|---|---|---|
| postcard | Casey, ~30 Nov 94 | postcard | She took the job gladly, felt at home, hid it from Mum | Why you're here | Escape |
| fridge | Orla (typed), 1966 | typed card, taped | The rules are someone else's conditions; six chairs | Count the chairs | Taken (chairs) |
| polaroid_1 | Casey, 28 Nov 94 | Polaroid caption | The count was wrong from night one | Doubt beat | Taken |
| envelopes | P.O. Box 19 / Orla, 1967 to 1994 | slips, pencil | Someone collects the photos, still does | | The truth |
| stubs | Walt, 1966 to 1994 | cheque stubs | They were paid, rising, and it stopped with Walt | | The truth |
| sketch | Walt, Aug 71 | pencil on graph paper | The gate isn't the house's; something below is "theirs" | Points under the cellar | Escape |
| casey_bag | Casey / P.O. Box 19, Oct 94 | envelope + slip | They found Casey, not the other way round | Journal (saves) | The truth |
| casey_brick | Casey, 4 Dec 94 | folded scrap | Casey was taking things for someone; scared | Handle is "with the pots" | The truth |
| glovebox | Walt, 1994 | card in capitals | Walt had been shut in before; the gate isn't for them | Batteries | Escape |
| inventory | Orla, 1986 to 1990 | ledger | An armchair that is warm and sometimes counts as three | | Taken |
| casey_notes | Casey, 28 Nov to 4 Dec 94 | notebook pages | A. wanted counts and the handle; she knew the cellar blind | Tin under the big pot by the bench | The truth |
| sitter_1987 | M., Jan 87 | letter, never sent | Guests every winter, same confusion every time | Coat stand doubt | Taken |
| album_1966 | Orla, 1966 | album captions | The baseline room counts; Ashby wouldn't sit | Trunk code from the counts (6, 0, 1, 2) | The truth |
| wiring | Walt, 1983 | pencil map | Panel's real order; the fifth is theirs | Generator: petrol in the barn loft, plug in the drill drawer | Escape |
| carbon | R.D., station staff, 14 May 58 | typed carbon | It was a trial, it was counted, Ashby was there | | The truth |
| casey_tin | Casey, 4 Dec 94 | scratched lid | She was holding out on A. | The handle | The truth |
| farm_map | Walt, 1983 | pencil list | Where everything is kept | Generator parts, cutters, spade, key (demo) | Escape |
| money_note | Orla, 1980s | folded slip | Walt kept forgetting the number | Money box code is on the kitchen calendar | Escape |

## How each person writes

Notes are for their own reader, never for the player. Short. Something
mundane in nearly every one. Nobody explains how they feel or what it means.

- **Casey** (22, 1994). Biro, quick, lowercase starts, numerals ("7"), "&", "w/", "tmrw", double question marks, a joke when she's scared. Dates as "28th". Signs "C" or "C x". Says "Mum".
- **Orla Penner** (60s). Careful, old-fashioned, full words, "Mr Ashby", "the guest". Lists. Corrects herself by crossing out. Never complains. Domestic detail: eggs, coal man, church sale.
- **Walt Penner** (60s). Pencil capitals. Terse. Misspells ("seperate", "thru"). Practical, dated. Uses "THEIRS" and stops there. Signs "W.P." with month and year.
- **M., the 1987 guest**. Chatty, a bit indignant, exclamation marks, local tips (bread, hot tap). Doesn't know what she's seen.
- **Station staff, 1958**. Typed, clipped, times on the 24-hour clock, numbers not words, abbreviations (Obs., No.). One tired pencil aside from a junior (R.D.). Never says what the subject is.
- **P.O. Box 19**. Printed slips. Polite, nothing else.

Crossings-out: the paper view can't draw a struck line yet, so write the
correction the way people talk it through ("Armchairs 3, no 2") or as a
typewriter slip ("camxra camera").

Things that read as written by a machine, and that the lint flags: em or en
dashes, "something was wrong" narration, ominous summaries ("it was
watching"), anyone explaining the lore or their feelings, "X, Y, and Z"
triplets with the Oxford comma, "not this, but that" sentences, monster words
(creature, mimic, camouflage...) outside the lab's own vocabulary.

## Decisions

- Walt is alive until November 1994 (chapter 1 canon). The premise doc's
  "Walt dies in his armchair in 1983" is dropped; his 1983 is the wiring map.
- Orla went into care on 3 December, after Casey arrived. Casey's early
  notebook days still have her in the house.
- The chairs: Walt made six. The table has shown seven since at least 1971.
- Casey took the fifth handle off, not Walt.
- Ashby: "Lt. A. Ashby" in 1958, "Mr Ashby" to Orla, "A." to Casey. Nobody
  writes his first name.

## Facts for the lint

The lint reads this block. Dates are when the note was written (year-month).
`must` lists words the note has to keep because a puzzle depends on them.
`max_words` overrides the length cap for a bigger sheet (Casey's notebook page).
`lab` notes may use the lab's own words (subject, series, trial...).

```json
{
  "authors": {
    "casey": {"from": "1994-10", "to": "1994-12"},
    "orla":  {"from": "1958-01", "to": "1994-12"},
    "walt":  {"from": "1958-01", "to": "1994-11"},
    "m1987": {"from": "1986-11", "to": "1987-02"},
    "lab":   {"from": "1958-01", "to": "1966-03"},
    "box19": {"from": "1966-03", "to": "1994-12"}
  },
  "notes": {
    "postcard":    {"author": "casey", "written": "1994-11", "must": ["home", "Mum"]},
    "fridge":      {"author": "orla",  "written": "1966-04", "must": ["chairs", "six", "below the cellar"]},
    "polaroid_1":  {"author": "casey", "written": "1994-11", "must": ["7"]},
    "envelopes":   {"author": "box19", "written": "1994-12", "must": ["P.O. Box 19"]},
    "stubs":       {"author": "walt",  "written": "1994-11", "must": ["Trust", "11/94"]},
    "sketch":      {"author": "walt",  "written": "1971-08", "must": ["GATE", "CELLAR", "5TH"]},
    "casey_bag":   {"author": "box19", "written": "1994-10", "must": ["P.O. Box 19", "No interview"]},
    "casey_brick": {"author": "casey", "written": "1994-12", "must": ["pots", "12th"]},
    "glovebox":    {"author": "walt",  "written": "1994-10", "must": ["GATE", "batteries"]},
    "inventory":   {"author": "orla",  "written": "1990-01", "must": ["armchair"]},
    "casey_notes": {"author": "casey", "written": "1994-12", "must": ["tin", "big pot", "bench", "5th"], "max_words": 110},
    "sitter_1987": {"author": "m1987", "written": "1987-01", "must": ["coat stand", "chairs", "Trust"]},
    "album_1966":  {"author": "orla",  "written": "1966-05", "must": ["six", "No coat stand", "standard lamp", "both armchairs", "Ashby"]},
    "wiring":      {"author": "walt",  "written": "1983-06", "must": ["5", "PETROL", "LOFT", "PLUG", "DRILL DRAWER"]},
    "carbon":      {"author": "lab",   "written": "1958-05", "lab": true, "must": ["1958", "Ashby", "12"]},
    "casey_tin":   {"author": "casey", "written": "1994-12", "must": ["NOT YET"]},
    "farm_map":    {"author": "walt",  "written": "1983-06", "must": ["PETROL", "PLUG"]},
    "money_note":  {"author": "orla",  "written": "1985-03", "must": ["money box", "calendar"]}
  },
  "canon": {
    "po_box": 19,
    "subject_no": 4,
    "trust": "Harlow Agricultural Trust",
    "walt_last_stub": "11/94"
  },
  "people": {
    "Casey": "1994-10",
    "Ashby": "1958-01",
    "Walt": "1958-01",
    "Orla": "1958-01"
  },
  "max_words": 95
}
```
