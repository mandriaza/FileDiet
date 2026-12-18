#!/bin/bash
# Gera as telas do FileDiet num tamanho de janela (padrão: o mínimo, 680x548 de conteúdo) e monta folhas
# para revisar textos cortados. Uso: Tools/telas.sh <pasta-saida> [LxA]. Não abre janela nem registra app.
set -euo pipefail
cd "$(dirname "$0")/.."
out=${1:?pasta de saída}; size=${2:-680x548}
mkdir -p "$out"
screens=(smartscan smartscan-idle cleanup largefiles diskmap startup privacy duplicates-versions duplicates-files
         duplicates-photos uninstaller-extensions uninstaller-history security-demo maintenance app-updates growth
         heavy-apps cleanup-preview fda-guide)
for s in "${screens[@]}"; do
  wait=1.5; case $s in smartscan|cleanup|privacy) wait=12;; esac
  FILEDIET_RENDER_WAIT=$wait FILEDIET_RENDER_SIZE=$size timeout 90 Tools/selftest.sh --render "$s" "$out/$s.png" \
    >/dev/null 2>&1 || echo "ERRO: $s"
done
python3 - "$out" "$size" <<'PY'
import sys, glob, os
from PIL import Image, ImageDraw
out, size = sys.argv[1], sys.argv[2]; W, H = map(int, size.split("x")); cols = 3
fs = sorted(f for f in glob.glob(out + "/*.png"))
for k in range(0, len(fs), 6):
    part = fs[k:k+6]; rows = (len(part) + cols - 1) // cols
    sheet = Image.new("RGB", (W*cols, (H+24)*rows), "white"); d = ImageDraw.Draw(sheet)
    for i, f in enumerate(part):
        x, y = (i % cols) * W, (i // cols) * (H + 24)
        d.text((x+6, y+5), os.path.basename(f), fill="black")
        sheet.paste(Image.open(f).convert("RGB").resize((W, H)), (x, y + 24))
    sheet.save(f"{out}/folha{k//6+1}.jpg", quality=80)
print(f"OK: {len(fs)} telas, folhas em {out}")
PY
