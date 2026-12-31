#!/bin/sh
# docs/book/book.html -> docs/Null Gene design document.pdf   (run from the project root; needs Microsoft Edge)
ROOT="$(pwd -W)"
"/c/Program Files (x86)/Microsoft/Edge/Application/msedge.exe" --headless=new --disable-gpu --disable-sync --disable-extensions --no-first-run --no-pdf-header-footer --allow-file-access-from-files --user-data-dir="$ROOT/.local/edge" --print-to-pdf="$ROOT/docs/Null Gene design document.pdf" "file:///$(echo "$ROOT" | sed 's/ /%20/g')/docs/book/book.html"
