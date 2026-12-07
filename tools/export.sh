#!/usr/bin/env bash
# Export Still Life for the web and Windows.
#   tools/export.sh            -> build/web/ (play in a browser) + build/StillLife-windows.zip
# Needs Godot 4.7.2. Set GODOT=/path/to/godot, or the script downloads it (Linux) into ~/.cache/godot.
set -euo pipefail
cd "$(dirname "$0")/.."
VER=4.7.2-stable
CACHE="${HOME}/.cache/godot"
TPL="${HOME}/.local/share/godot/export_templates/${VER/-/.}"
if [ -z "${GODOT:-}" ]; then
  GODOT="$CACHE/Godot_v${VER}_linux.x86_64"
  if [ ! -x "$GODOT" ]; then
    mkdir -p "$CACHE"
    curl -sSL -o "$CACHE/godot.zip" "https://github.com/godotengine/godot/releases/download/${VER}/Godot_v${VER}_linux.x86_64.zip"
    unzip -qo "$CACHE/godot.zip" -d "$CACHE" && rm "$CACHE/godot.zip"
  fi
fi
if [ ! -f "$TPL/web_nothreads_release.zip" ] || [ ! -f "$TPL/windows_release_x86_64.exe" ]; then
  mkdir -p "$TPL" "$CACHE/tpl"
  curl -sSL -o "$CACHE/tpl.tpz" "https://github.com/godotengine/godot/releases/download/${VER}/Godot_v${VER}_export_templates.tpz"
  unzip -qo "$CACHE/tpl.tpz" 'templates/web_nothreads_release.zip' 'templates/windows_release_x86_64.exe' 'templates/windows_release_x86_64_console.exe' 'templates/version.txt' -d "$CACHE/tpl"
  mv "$CACHE"/tpl/templates/* "$TPL/" && rm -rf "$CACHE/tpl" "$CACHE/tpl.tpz"
fi
rm -rf build && mkdir -p build/web build/windows && touch build/.gdignore
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
"$GODOT" --headless --path . --export-release "Web" build/web/index.html
"$GODOT" --headless --path . --export-release "Windows" build/windows/StillLife.exe
# build/web-artifact: same game packed into .txt/.js/.html only, for hosts with a strict file-type list.
python3 tools/pack_web_for_artifact.py build
(cd build/windows && zip -q -9 ../StillLife-windows.zip StillLife.exe)
echo "Done: build/web/ and build/StillLife-windows.zip"
