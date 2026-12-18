#!/usr/bin/env bash
# Bot playthroughs of the creature hunt, many seeds, no window needed.
#   tools/botruns.sh [SEEDS=12] [MINUTES=10] [PARALLEL=3]   -> build/botruns/summary.txt
# Needs Godot 4.7.2 (GODOT=/path, else ~/.cache/godot). Runs --headless, silent (--audio-driver Dummy).
set -euo pipefail
cd "$(dirname "$0")/.."
SEEDS=${1:-12}; MIN=${2:-10}; PAR=${3:-3}
GODOT=${GODOT:-$HOME/.cache/godot/Godot_v4.7.2-stable_linux.x86_64}
OUT=build/botruns; rm -rf "$OUT"; mkdir -p "$OUT"; touch build/.gdignore
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
run() { "$GODOT" --headless --audio-driver Dummy --fixed-fps 60 --path . -- --hunt --botrun --seed="$1" --minutes="$MIN" --out="$OUT/run$1.json" >"$OUT/run$1.log" 2>&1 || true; }   # Godot can abort on exit after saving its file
seq 1 "$SEEDS" | xargs -P "$PAR" -I{} bash -c "$(declare -f run); GODOT='$GODOT' OUT='$OUT' MIN='$MIN' run {}"
python3 tools/botsummary.py "$OUT" | tee "$OUT/summary.txt"
