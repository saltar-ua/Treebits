#!/bin/bash
# Прибирає хуки Treebits з Claude Code, Cursor, Codex і Gemini CLI, знімає автозапуск і видаляє застосунок.
# Твої звуки й інші дані в ~/.claude/treebits видаляються лише після підтвердження.
set -uo pipefail
BASE="$HOME/.claude/treebits"
HOOK="$BASE/bin/treebits-hook"

[ -x "$HOOK" ] && "$HOOK" uninstall
# CLI редакторів (Cursor, VS Code, Insiders, VSCodium, Windsurf). Застосунок шукаємо за bundle id через Spotlight:
# він може лежати будь-де й називатися інакше (Cursor буває перейменований). Відомі шляхи — на випадок вимкненого Spotlight.
editor_clis() {
  local apps=() a b cli
  for b in com.todesktop.230313mzl4w4u92 com.microsoft.VSCode com.microsoft.VSCodeInsiders com.vscodium com.exafunction.windsurf; do
    while IFS= read -r a; do [ -n "$a" ] && apps+=("$a"); done < <(mdfind "kMDItemCFBundleIdentifier == '$b'" 2>/dev/null)
  done
  apps+=("/Applications/Cursor.app" "$HOME/Applications/Cursor.app"
         "/Applications/Visual Studio Code.app" "$HOME/Applications/Visual Studio Code.app")
  for a in "${apps[@]}"; do
    for cli in cursor code-insiders code codium windsurf; do
      if [ -x "$a/Contents/Resources/app/bin/$cli" ]; then echo "$a/Contents/Resources/app/bin/$cli"; break; fi
    done
  done | awk '!seen[$0]++'
}
while IFS= read -r CLI; do
  "$CLI" --uninstall-extension local.treebits-bridge >/dev/null 2>&1
done < <(editor_clis)

pkill -x Treebits 2>/dev/null
# автозапуск (SMAppService) знімає сам застосунок
EXE="$HOME/Applications/Treebits.app/Contents/MacOS/Treebits"
[ -x "$EXE" ] && "$EXE" --unregister-login >/dev/null 2>&1
rm -rf "$HOME/Applications/Treebits.app"

# службове (бінарник хука, стани сесій) — завжди; дані користувача — лише за згодою
rm -rf "$BASE/bin" "$BASE/sessions" "$BASE/cmd"
if [ -d "$BASE" ] && [ -n "$(ls -A "$BASE" 2>/dev/null)" ]; then
  echo "У $BASE лишились твої дані :"
  ls -A "$BASE" | sed 's/^/   /'
  ANSWER="n"
  if [ -t 0 ]; then read -r -p "Видалити їх теж? [y/N] " ANSWER; fi
  case "$ANSWER" in
    y|Y|yes|так) rm -rf "$BASE"; echo "Дані видалено." ;;
    *) echo "Дані лишились у $BASE." ;;
  esac
else
  rm -rf "$BASE"
fi
echo "Treebits видалено. Копії конфігів до встановлення лежать поруч з ними: *.treebits-backup."
