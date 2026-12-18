#!/usr/bin/env bash
# Compila o FileDiet e instala em /Applications (substitui a versão anterior e reabre o app).
set -euo pipefail

cd "$(dirname "$0")"

FILEDIET_RELEASE=1 ./build.sh
pkill -x FileDiet 2>/dev/null || true
rm -rf /Applications/FileDiet.app
ditto build/app.noindex/FileDiet.app /Applications/FileDiet.app
codesign -v /Applications/FileDiet.app
open /Applications/FileDiet.app

echo "OK: /Applications/FileDiet.app"
