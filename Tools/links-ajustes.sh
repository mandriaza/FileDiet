#!/bin/bash
# Confere se os links dos Ajustes do Sistema usados no código (x-apple.systempreferences:<id>[?âncora])
# apontam para extensões que existem neste macOS. Rodar a cada macOS novo. Sai com 1 se faltar alguma.
cd "$(dirname "$0")/.."
ids=$(for f in /System/Library/ExtensionKit/Extensions/*.appex; do
  /usr/libexec/PlistBuddy -c "Print CFBundleIdentifier" "$f/Contents/Info.plist" 2>/dev/null; done)
fail=0
while read -r u; do
  id=${u%%\?*}
  if echo "$ids" | grep -qx "$id"; then echo "OK    $u"; else echo "ERRO  $u (extensão não existe)"; fail=1; fi
done < <(grep -rhoE '(systemSettings \+ |x-apple\.systempreferences:)"?[A-Za-z0-9.\-]+[^"]*' Sources \
          | sed -E 's/systemSettings \+ "?//; s/x-apple\.systempreferences://' | sort -u)
exit $fail
