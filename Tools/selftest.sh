#!/bin/bash
# Roda o executável do FileDiet com os argumentos dados (--render, --scan…) sem registrar nenhuma cópia
# do app no Launchpad: copia só o executável para uma pasta temporária, fora de um .app.
set -euo pipefail
cd "$(dirname "$0")/.."
bin=build/app.noindex/FileDiet.app/Contents/MacOS/FileDiet
[ -x "$bin" ] || { echo "ERRO: compile antes (./build.sh)"; exit 1; }
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp "$bin" "$tmp/filediet-selftest"
"$tmp/filediet-selftest" "$@"
