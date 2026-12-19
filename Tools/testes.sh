#!/bin/bash
# Testes XCTest (Tests/) pelo SwiftPM: sem janela; só leem pastas temporárias que eles mesmos criam.
# Saída curta: erros e linha-resumo. Pasta de build própria (build/spm), fora do build.sh.
set -uo pipefail
cd "$(dirname "$0")/.."
swift test --build-path build/spm 2>&1 | grep -E 'error:|failed|Executed|passed|✘' | tail -20
