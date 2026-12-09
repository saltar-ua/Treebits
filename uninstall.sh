#!/bin/bash
# Прибирає хуки Treebits з Claude Code, Cursor, Codex і Gemini CLI, знімає автозапуск і видаляє застосунок.
# Твої звуки й інші дані в ~/.claude/treebits видаляються лише після підтвердження.
set -uo pipefail
BASE="$HOME/.claude/treebits"
HOOK="$BASE/bin/treebits-hook"

[ -x "$HOOK" ] && "$HOOK" uninstall
for CLI in \
  "/Applications/Cursor.app/Contents/Resources/app/bin/cursor" \
  "$HOME/Applications/Cursor.app/Contents/Resources/app/bin/cursor" \
  "/Applications/Visual Studio Code.app/Contents/Resources/app/bin/code" \
  "$HOME/Applications/Visual Studio Code.app/Contents/Resources/app/bin/code"; do
  [ -x "$CLI" ] && "$CLI" --uninstall-extension local.treebits-bridge >/dev/null 2>&1
done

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
