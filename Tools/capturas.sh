#!/bin/bash
# Refaz as capturas do README pelo próprio app (modo --capture): janela real atrás das outras, sem mexer
# em mouse e teclado, dados de demonstração. Uso: Tools/capturas.sh [pasta] (padrão docs/screenshots).
# Precisa de Gravação de Tela liberada para o Terminal (Ajustes do Sistema › Privacidade e Segurança).
set -euo pipefail
cd "$(dirname "$0")/.."
out=${1:-docs/screenshots}
out="$(cd "$(dirname "$out")" && pwd)/$(basename "$out")"

# Pasta de demonstração: arquivos grandes como clones APFS de um só (quase nada de disco) e cópias idênticas.
# Em /Users/Shared para o caminho mostrado ser neutro (sem nome de usuário); apagada no fim.
demo="/Users/Shared/Demonstração"
[ -e "$demo" ] && { echo "ERRO: $demo já existe; apague ou renomeie antes"; exit 1; }
trap 'rm -rf "$demo"' EXIT
mkdir -p "$demo/Grandes" "$demo/Duplicados/Fotos" "$demo/Duplicados/Backup"
dd if=/dev/zero of="$demo/Grandes/base" bs=1m count=320 2>/dev/null
for n in "Gravação da reunião.mov" "Backup do iPhone antigo.zip" "ubuntu-22.04-desktop.iso" \
         "Projeto final.psd" "Instalador antigo.dmg"; do cp -c "$demo/Grandes/base" "$demo/Grandes/$n"; done
rm "$demo/Grandes/base"
touch -t 202301150900 "$demo/Grandes/ubuntu-22.04-desktop.iso" "$demo/Grandes/Instalador antigo.dmg"
touch -t 202406101200 "$demo/Grandes/Backup do iPhone antigo.zip"
for n in "Praia 2024.jpg" "Aniversário.jpg" "Contrato assinado.pdf" "Apresentação.key"; do
  head -c $((2 + RANDOM % 6))000000 /dev/urandom > "$demo/Duplicados/Fotos/$n"
  cp "$demo/Duplicados/Fotos/$n" "$demo/Duplicados/Backup/$n"
done
cp "$demo/Duplicados/Fotos/Praia 2024.jpg" "$demo/Duplicados/Fotos/Praia 2024 (1).jpg"

timeout 180 Tools/selftest.sh --capture "$out" "$demo"
