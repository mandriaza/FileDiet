#!/usr/bin/env bash
# Compila o FileDiet e monta build/app.noindex/FileDiet.app (assinado ad-hoc).
set -euo pipefail

cd "$(dirname "$0")"

APP="build/app.noindex/FileDiet.app"
BIN="$APP/Contents/MacOS/FileDiet"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

# Compilação de teste (padrão): sem otimização e em paralelo, bem mais rápida. A de versão
# (FILEDIET_RELEASE=1, usada pelo release.sh e pelo install.sh) otimiza, também usando todos os núcleos.
NCPU=$(sysctl -n hw.ncpu)
if [ "${FILEDIET_RELEASE:-0}" = 1 ]; then
    OPT=(-O -num-threads "$NCPU")
else
    # Incremental: recompila só o que mudou (objetos e dependências em build/obj, mapa gerado a cada build).
    mkdir -p build/obj
    python3 - <<'PY'
import json, glob, os
files = sorted(glob.glob("Sources/**/*.swift", recursive=True))
m = {"": {"swift-dependencies": "build/obj/master.swiftdeps"}}
for f in files:
    b = "build/obj/" + f.replace("/", "_")[:-6]
    m[f] = {"object": b + ".o", "swift-dependencies": b + ".swiftdeps"}
json.dump(m, open("build/obj/map.json", "w"))
PY
    OPT=(-Onone -j "$NCPU" -incremental -output-file-map build/obj/map.json)
fi
swiftc "${OPT[@]}" -parse-as-library -swift-version 6 \
    -target "$(uname -m)-apple-macosx14.0" \
    -framework AppKit -framework SwiftUI -framework Vision \
    $(find Sources -name "*.swift" | sort) \
    -o "$BIN"

cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
# Ícone em camadas (Icon Composer, macOS 26+: claro, escuro e tingido). O .icns acima segue valendo nas versões antigas.
if [ -d Resources/FileDietIcon.icon ] && xcrun --find actool >/dev/null 2>&1; then
    ICTMP=$(mktemp -d)  # caminhos absolutos: o actool resolve os relativos pela pasta de outro projeto (já pegou o ícone do BarStats)
    xcrun actool "$PWD/Resources/FileDietIcon.icon" --compile "$ICTMP" --output-format human-readable-text \
        --output-partial-info-plist "$ICTMP/p.plist" --app-icon FileDietIcon --include-all-app-icons \
        --development-region pt-BR --target-device mac --minimum-deployment-target 14.0 --platform macosx >/dev/null 2>&1 \
        && [ -f "$ICTMP/Assets.car" ] && cp "$ICTMP/Assets.car" "$APP/Contents/Resources/Assets.car" || { echo "ERRO: actool falhou ao compilar o ícone" >&2; exit 1; }
    rm -rf "$ICTMP"
fi
# Pasta de idioma: sem ela o macOS mostra os menus padrão (File, Edit, View, Help) em inglês.
mkdir -p "$APP/Contents/Resources/pt-BR.lproj"
printf '"CFBundleName" = "FileDiet";\n' > "$APP/Contents/Resources/pt-BR.lproj/InfoPlist.strings"

# Assina com o certificado próprio do projeto ("FileDiet Signing 2", num chaveiro só dele fora do repositório,
# em ~/.config/filediet-signing) para todas as versões terem a mesma identidade: assim o macOS mantém o Acesso
# Total ao Disco entre atualizações. Sem o chaveiro, assina sem identidade (ad-hoc) e avisa.
SIGN_DIR="$HOME/.config/filediet-signing"
SIGN_KC="$SIGN_DIR/filediet-signing.keychain-db"
SIGN_ID="9EACE33091A0DFDBAF0231DC209035FA8E3D929E"
if [ -f "$SIGN_KC" ] && [ -f "$SIGN_DIR/senha" ]; then
    security unlock-keychain -p "$(cat "$SIGN_DIR/senha")" "$SIGN_KC"
    codesign --force --timestamp=none --keychain "$SIGN_KC" -s "$SIGN_ID" "$APP"
else
    echo "aviso: chaveiro de assinatura não encontrado ($SIGN_KC); assinando ad-hoc" >&2
    codesign --force -s - "$APP"
fi

# A cópia de teste não deve aparecer no Launchpad ao lado da instalada. Ela fica numa pasta .noindex:
# sem isso o Spotlight a indexa e a registra de novo sozinho em segundos (achado em 2026-12-18).
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -u "$APP" >/dev/null 2>&1 || true

echo "OK: $APP"
