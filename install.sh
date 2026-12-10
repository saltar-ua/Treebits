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

# Перевірка інструментів: у нових SDK @State у SwiftUI — макрос, і компілятор має вміти його розгорнути.
# Якщо Command Line Tools не збігаються з SDK, пробуємо Xcode.app; інакше зупиняємось із поясненням.
mkdir -p build
preflight() {
  printf 'import SwiftUI\nstruct P: View { @State var on = false; var body: some View { Text(on ? "a" : "b") } }\n' > build/preflight.swift
  xcrun swiftc -typecheck -swift-version 5 -target "$(uname -m)-apple-macos$MIN_MACOS" build/preflight.swift >build/preflight.log 2>&1
}
if ! preflight; then
  XCODE=""
  for X in /Applications/Xcode.app /Applications/Xcode-beta.app; do [ -d "$X/Contents/Developer" ] && { XCODE="$X"; break; }; done
  if [ -n "$XCODE" ] && DEVELOPER_DIR="$XCODE/Contents/Developer" preflight; then
    export DEVELOPER_DIR="$XCODE/Contents/Developer"
    echo "→ Command Line Tools не підходять до SDK, збираю через $XCODE"
  else
    cat build/preflight.log >&2 2>/dev/null || true
    cat >&2 <<'MSG'

✗ The Swift compiler can't build SwiftUI with this macOS SDK (the SwiftUI macro plugin is
  missing or doesn't match). Usually the Command Line Tools are older/newer than the SDK.
  Fix one of these, then run ./install.sh again:
    sudo xcode-select -s /Applications/Xcode.app        # if Xcode is installed
    sudo rm -rf /Library/Developer/CommandLineTools && xcode-select --install

✗ Компілятор Swift не може зібрати SwiftUI з цим SDK macOS (немає плагіна макросів SwiftUI
  або він не збігається). Зазвичай Command Line Tools старші чи новіші за SDK.
  Виправ одним зі способів і запусти ./install.sh ще раз:
    sudo xcode-select -s /Applications/Xcode.app        # якщо встановлено Xcode
    sudo rm -rf /Library/Developer/CommandLineTools && xcode-select --install

MSG
    echo "swift --version:        $(xcrun swift --version 2>&1 | head -1)" >&2
    echo "xcrun --show-sdk-version: $(xcrun --sdk macosx --show-sdk-version 2>&1 | tail -1)" >&2
    echo "xcode-select -p:        $(xcode-select -p 2>&1)" >&2
    exit 1
  fi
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
FOUND=0
while IFS= read -r CLI; do
  FOUND=1
  if "$CLI" --install-extension "$VSIX" --force >/dev/null 2>&1; then
    echo "   ✓ $(echo "$CLI" | sed -E 's#.*/([^/]+)\.app/.*#\1#') (перезавантаж його вікна: Developer: Reload Window)"
  else
    echo "   ✗ не вдалося: $CLI"
  fi
done < <(editor_clis)
[ "$FOUND" = 1 ] || echo "   — Cursor / VS Code не знайдено; без мосту «OPEN» лише піднімає вікно редактора"

touch "$APP"
open "$APP"
echo
echo "✅ Готово. Treebits $VERSION у ~/Applications/Treebits.app (запускай через Spotlight: «Treebits»)."
echo "   Сесії агентів, запущені ДО встановлення, перезапусти — хуки підхоплюються на старті."
