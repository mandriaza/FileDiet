#!/bin/bash
# Confere os links dos Ajustes do Sistema usados num app Mac: a extensão (x-apple.systempreferences:<id>)
# tem que existir neste macOS e a âncora (?<âncora>, inclusive "Privacy_*" montadas no código) tem que
# aparecer nos termos de busca ou no binário dela. Uso: links-ajustes.sh <pasta-do-projeto> [Sources]
# Rodar a cada macOS novo e antes de publicar. Sai com 1 se algo faltar.
dir=${1:-.}; src=${2:-Sources}
cd "$dir" || exit 2
E=/System/Library/ExtensionKit/Extensions
# Tabela "identificador caminho" (o bash do macOS é o 3.2, sem mapas).
table=$(for f in $E/*.appex; do
  id=$(/usr/libexec/PlistBuddy -c "Print CFBundleIdentifier" "$f/Contents/Info.plist" 2>/dev/null) && echo "$id $f"
done)
has_anchor() { # extensão, âncora
  grep -rqs -- "\"$2\"\|>$2<\|^$2\$" "$1"/Contents/Resources/*.lproj/*.searchTerms "$1"/Contents/Resources/*.plist 2>/dev/null \
    || strings "$1"/Contents/MacOS/* 2>/dev/null | grep -qx -- "$2"
}
fail=0
links=$(grep -rhoE '(systemSettings \+ |x-apple\.systempreferences:)"?[A-Za-z0-9.-]+(\?[A-Za-z0-9_-]+)?' "$src" \
        | sed -E 's/systemSettings \+ "?//; s/x-apple\.systempreferences://' | sort -u)
# Âncoras de Privacidade montadas no código ("Privacy_Camera" etc.) valem para a extensão de Privacidade.
privacy=$(grep -rhoE '"Privacy_[A-Za-z]+"' "$src" | tr -d '"' | sort -u | sed 's/^/com.apple.settings.PrivacySecurity.extension?/')
for u in $links $privacy; do
  id=${u%%\?*}; a=""; [[ $u == *\?* ]] && a=${u#*\?}
  f=$(echo "$table" | awk -v id="$id" '$1 == id { print $2; exit }')
  if [ -z "$f" ]; then echo "ERRO  $u (extensão não existe)"; fail=1
  elif [ -n "$a" ] && ! has_anchor "$f" "$a"; then echo "ERRO  $u (âncora não achada)"; fail=1
  else echo "OK    $u"; fi
done
exit $fail
