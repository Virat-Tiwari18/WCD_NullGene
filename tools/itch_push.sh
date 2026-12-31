#!/usr/bin/env bash
# Sends the unpacked game to itch.io with butler. Usage: bash tools/itch_push.sh ACCOUNT VERSION
# The game is the folder build/itch/NullGene. Nothing is sent before you type yes.
set -euo pipefail
cd "$(dirname "$0")/.."
[ $# -eq 2 ] || { echo "usage: bash tools/itch_push.sh ACCOUNT VERSION"; exit 2; }
own=$(sed -n 's/^config\/version="\(.*\)".*/\1/p' project.godot)
[ "$2" = "$own" ] || { echo "You said $2, project.godot says ${own:-nothing}. Nothing was sent."; exit 1; }
command -v butler >/dev/null || { echo "butler is missing. Get it from https://itchio.itch.io/butler and run: butler login"; exit 1; }
[ -f build/itch/NullGene/NullGene.exe ] || { echo "build/itch/NullGene/NullGene.exe is missing"; exit 1; }
butler push --dry-run build/itch/NullGene "$1/null-gene:windows"
read -r -p "Send version $2 to $1/null-gene? Type yes: " ok
[ "$ok" = yes ] || { echo "Nothing was sent."; exit 1; }
butler push build/itch/NullGene "$1/null-gene:windows" --userversion "$2"
