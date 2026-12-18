#!/bin/bash
# Roda `FileDiet --scan <alvo|all>` sem registrar nenhuma cópia do app no Launchpad: copia só o executável
# de build/ para uma pasta temporária (fora de um .app o macOS não registra nada), roda e apaga.
set -euo pipefail
cd "$(dirname "$0")/.."
bin=build/app.noindex/FileDiet.app/Contents/MacOS/FileDiet
[ -x "$bin" ] || { echo "ERRO: compile antes (./build.sh)"; exit 1; }
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp "$bin" "$tmp/filediet-scan"
"$tmp/filediet-scan" --scan "${1:-all}"
