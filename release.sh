#!/usr/bin/env bash
# Publica uma versão do FileDiet no GitHub, no formato que o atualizador do app espera:
#   ./release.sh X.Y.Z notas.md
# Gera build/FileDiet-X.Y.Z.zip (com FileDiet.app) e build/FileDiet-X.Y.Z.zip.sha256 e cria a release vX.Y.Z.
# Com RELEASE_DRY_RUN=1, faz tudo menos criar a release.
set -euo pipefail

die() { echo "erro: $*" >&2; exit 1; }

[ $# -eq 2 ] || die "uso: ./release.sh X.Y.Z notas.md"
VERSION="$1"
NOTES="$2"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "versão inválida: $VERSION (use X.Y.Z)"
[ -f "$NOTES" ] && [ -s "$NOTES" ] || die "arquivo de notas não encontrado ou vazio: $NOTES"
# Caminho absoluto antes de trocar de pasta (as notas podem estar fora do projeto).
NOTES="$(cd "$(dirname "$NOTES")" && pwd)/$(basename "$NOTES")"

cd "$(dirname "$0")"

TAG="v$VERSION"
APP="build/app.noindex/FileDiet.app"
ZIP="FileDiet-$VERSION.zip"
SUM="$ZIP.sha256"
CERT="FileDiet Signing 2"
BUNDLE_ID="br.local.filediet"
# SHA-1 do certificado "FileDiet Signing 2" (desde a v0.9.1; antes, ad-hoc). Os apps instalados só aceitam versões assinadas por ele:
# um certificado novo com o mesmo nome geraria uma release que ninguém consegue instalar.
CERT_LEAF="9eace33091a0dfdbaf0231dc209035fa8e3d929e"

# 1. Árvore limpa (inclusive sem arquivos novos fora do .gitignore), commit já enviado, tag livre e
#    versão maior que a última publicada (o atualizador recusa versões menores ou iguais).
[ -z "$(git status --porcelain)" ] || die "há mudanças não salvas no git; faça o commit antes"
COMMIT=$(git rev-parse HEAD)
git fetch -q --tags origin || die "não foi possível consultar o GitHub (git fetch)"
[ -n "$(git branch -r --contains "$COMMIT")" ] || die "o commit $COMMIT ainda não foi enviado (git push)"
if git rev-parse -q --verify "refs/tags/$TAG" >/dev/null; then die "a tag $TAG já existe"; fi
LAST_TAG=$(git tag -l 'v[0-9]*' | sort -V | tail -n 1)
if [ -n "$LAST_TAG" ] && [ "$(printf '%s\n%s\n' "$LAST_TAG" "$TAG" | sort -V | tail -n 1)" != "$TAG" ]; then
    die "$TAG não é maior que a última versão publicada ($LAST_TAG)"
fi
if [ "${RELEASE_DRY_RUN:-0}" != 1 ]; then
    gh auth status >/dev/null 2>&1 || die "o gh não está autenticado (gh auth login)"
fi

# 2. Versão no Info.plist.
PLIST_VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Resources/Info.plist)
[ "$PLIST_VERSION" = "$VERSION" ] || die "Resources/Info.plist está com a versão $PLIST_VERSION, não $VERSION"

# 3. Compila e confere a assinatura. Sem certificado no Chaveiro a assinatura é ad-hoc (o atualizador aceita);
#    se houver o certificado "FileDiet Signing", ele precisa ser o mesmo das versões anteriores.
FILEDIET_RELEASE=1 ./build.sh
codesign --verify --deep --strict "$APP" || die "assinatura inválida em $APP"
SIGN_INFO=$(codesign -dvv "$APP" 2>&1)
REQ=$(codesign -d -r- "$APP" 2>&1 | sed -n 's/^\(# \)\{0,1\}designated => //p')
if grep -q "^Signature=adhoc" <<<"$SIGN_INFO"; then
    die "assinatura ad-hoc: sem o chaveiro de assinatura, a release faria o macOS esquecer o Acesso Total ao Disco"
else
    grep -q "^Authority=$CERT\$" <<<"$SIGN_INFO" || die "$APP não foi assinado com o certificado \"$CERT\""
    [ "$REQ" = "identifier \"$BUNDLE_ID\" and certificate leaf = H\"$CERT_LEAF\"" ] \
        || die "requisito designado inesperado (certificado diferente do usado nas versões anteriores?): $REQ"
fi
BUILT_VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP/Contents/Info.plist")
[ "$BUILT_VERSION" = "$VERSION" ] || die "o app compilado está com a versão $BUILT_VERSION"

# 4. Pacote e SHA-256.
rm -f "build/$ZIP" "build/$SUM"
ditto -c -k --keepParent "$APP" "build/$ZIP"
(cd build && shasum -a 256 "$ZIP" > "$SUM" && shasum -a 256 -c "$SUM" >/dev/null) || die "falha no SHA-256"

# 5. Confere o pacote como o atualizador vai conferir: só FileDiet.app, mesma assinatura.
CHECK=$(mktemp -d "${TMPDIR:-/tmp}/FileDiet-release.XXXXXX")
trap 'rm -rf "$CHECK"' EXIT
ditto -x -k "build/$ZIP" "$CHECK"
[ "$(ls -A "$CHECK")" = "FileDiet.app" ] || die "o pacote deveria conter só FileDiet.app"
codesign --verify --deep --strict -R "=$REQ" "$CHECK/FileDiet.app" || die "o app dentro do pacote não confere"

echo "Pacote: build/$ZIP"
echo "SHA-256: $(cut -d' ' -f1 "build/$SUM")"
echo "Assinatura: $REQ"

if [ "${RELEASE_DRY_RUN:-0}" = 1 ]; then
    echo "RELEASE_DRY_RUN=1: a release $TAG não foi criada."
    exit 0
fi

# 6. Publica.
gh release create "$TAG" "build/$ZIP" "build/$SUM" --target "$COMMIT" --title "FileDiet $VERSION" \
    --notes-file "$NOTES"
# Confere que os dois arquivos chegaram (sem o .sha256 o atualizador recusa a versão).
ASSETS=$(gh release view "$TAG" --json assets --jq '.assets[].name')
grep -qx "$ZIP" <<<"$ASSETS" && grep -qx "$SUM" <<<"$ASSETS" \
    || die "a release $TAG foi criada, mas faltam arquivos: $(tr '\n' ' ' <<<"$ASSETS")"
echo "OK: release $TAG publicada"
