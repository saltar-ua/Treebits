#!/bin/bash
# Treebits: збирає застосунок (macOS 13+, arm64 + x86_64), кладе його в ~/Applications
# і додає хуки в Claude Code, Cursor, Codex і Gemini CLI. Можна запускати повторно.
set -euo pipefail
cd "$(dirname "$0")"

# Ідентифікатор застосунку: заміни на свій, напр. io.github.<твій-нік>.treebits
BUNDLE_ID="${BUNDLE_ID:-io.github.saltar-ua.treebits}"
VERSION="$(cat VERSION)"
BUILD="$(date +%Y%m%d%H%M)"
MIN_MACOS="13.0"

if ! xcrun --find swiftc >/dev/null 2>&1; then
  echo "Потрібні Xcode Command Line Tools — відкриваю встановлення…"
  xcode-select --install || true
  echo "Коли встановлення завершиться, запусти ./install.sh ще раз."
  exit 1
fi

BASE="$HOME/.claude/treebits"            # дані та хук
APP="$HOME/Applications/Treebits.app"
mkdir -p build "$BASE/bin" "$BASE/sessions" "$HOME/Applications"

# Збирає модуль (усі .swift у теці) під обидві архітектури; якщо x86_64 не збирається — лише під поточну.
# Те саме збирає й `swift build -c release` через Package.swift; тут swiftc, щоб не залежати від SwiftPM і зробити універсальний бінарник.
build_universal() {   # $1 вихід, $2 тека з джерелами, $3… додаткові прапорці
  local out="$1" dir="$2"; shift 2
  local ok=() src=()
  while IFS= read -r f; do src+=("$f"); done < <(find "$dir" -name '*.swift' | sort)
  for arch in arm64 x86_64; do
    if xcrun swiftc -O -swift-version 5 -target "$arch-apple-macos$MIN_MACOS" "$@" -o "$out-$arch" "${src[@]}" 2>build/swiftc-$arch.log; then
      ok+=("$out-$arch")
    elif [ "$arch" = "$(uname -m)" ]; then
      cat build/swiftc-$arch.log >&2; exit 1
    fi
  done
  if [ ${#ok[@]} -gt 1 ]; then xcrun lipo -create "${ok[@]}" -output "$out"; else cp "${ok[0]}" "$out"; fi
  rm -f "$out-arm64" "$out-x86_64"
}

echo "→ Збираю хук…"
build_universal build/treebits-hook Sources/TreebitsHook

echo "→ Збираю застосунок…"
build_universal build/Treebits Sources/Treebits -parse-as-library

LOGIN_WAS=""

pkill -x Treebits 2>/dev/null || true
if [ -d "$APP" ]; then
  LOGIN_NOW="$("$APP/Contents/MacOS/Treebits" --unregister-login 2>/dev/null || true)"
  [ "$LOGIN_NOW" = "login-was-enabled" ] && LOGIN_WAS="login-was-enabled"
fi
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp build/Treebits "$APP/Contents/MacOS/Treebits"
sed -e "s/__BUNDLE_ID__/$BUNDLE_ID/" -e "s/__VERSION__/$VERSION/" -e "s/__BUILD__/$BUILD/" \
  Resources/Info.plist > "$APP/Contents/Info.plist"
iconutil -c icns Resources/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns" 2>/dev/null || true
install -m 755 build/treebits-hook "$BASE/bin/treebits-hook"
codesign --force --sign - "$BASE/bin/treebits-hook" >/dev/null 2>&1 || true
codesign --force --sign - "$APP" >/dev/null 2>&1 || true
[ "$LOGIN_WAS" = "login-was-enabled" ] && "$APP/Contents/MacOS/Treebits" --register-login 2>/dev/null || true

echo "→ Додаю хуки (копії конфігів поруч: *.treebits-backup)…"
"$BASE/bin/treebits-hook" install

echo "→ Збираю й ставлю міст Treebits Bridge у Cursor / VS Code…"
VSIX="build/treebits-bridge.vsix"
rm -rf build/vsix "$VSIX"
mkdir -p build/vsix/extension
cp Bridge/package.json Bridge/extension.js build/vsix/extension/
cp "Bridge/vsix/[Content_Types].xml" Bridge/vsix/extension.vsixmanifest build/vsix/
(cd build/vsix && zip -q -X -r "../treebits-bridge.vsix" "[Content_Types].xml" extension.vsixmanifest extension)
for CLI in \
  "/Applications/Cursor.app/Contents/Resources/app/bin/cursor" \
  "$HOME/Applications/Cursor.app/Contents/Resources/app/bin/cursor" \
  "/Applications/Visual Studio Code.app/Contents/Resources/app/bin/code" \
  "$HOME/Applications/Visual Studio Code.app/Contents/Resources/app/bin/code"; do
  if [ -x "$CLI" ]; then
    if "$CLI" --install-extension "$VSIX" --force >/dev/null 2>&1; then
      echo "   ✓ $(echo "$CLI" | sed -E 's#.*/([^/]+)\.app/.*#\1#')"
    else
      echo "   ✗ не вдалося: $CLI"
    fi
  fi
done

touch "$APP"
open "$APP"
echo
echo "✅ Готово. Treebits $VERSION у ~/Applications/Treebits.app (запускай через Spotlight: «Treebits»)."
echo "   Сесії агентів, запущені ДО встановлення, перезапусти — хуки підхоплюються на старті."
