#!/usr/bin/env bash
set -euo pipefail

runner=macos/Runner
window="$runner/MainFlutterWindow.swift"
grep -qF 'RegisterGeneratedPlugins(registry: flutterViewController)' "$window"
sed -i '' '/RegisterGeneratedPlugins(registry: flutterViewController)/a\
    OstinatoAudioBridge().register(with: flutterViewController.engine.binaryMessenger)\
    OstinatoGuitarProBridge().register(with: flutterViewController.engine.binaryMessenger)
' "$window"
printf '\n' >> "$window"
cat tool/macos/OstinatoAudioGraph.swift tool/macos/OstinatoAudioBridge.swift \
  tool/macos/OstinatoGuitarProReader.swift tool/macos/OstinatoGuitarProBridge.swift >> "$window"

for entitlements in "$runner/DebugProfile.entitlements" "$runner/Release.entitlements"; do
  /usr/libexec/PlistBuddy -c 'Add :com.apple.security.files.user-selected.read-write bool true' "$entitlements"
done

reader="$runner/Assets.xcassets/GuitarProReader.dataset"
dependencies="$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/ostinato-js.XXXXXX")"
trap 'rm -rf -- "$dependencies"' EXIT
npm install --prefix "$dependencies" --no-audit --no-fund --save-exact esbuild@0.25.12 text-encoding@0.7.0
mkdir -p "$reader"
NODE_PATH="$dependencies/node_modules" "$dependencies/node_modules/.bin/esbuild" \
  tool/macos/guitar-pro-entry.mjs --bundle --platform=neutral --main-fields=main \
  --format=iife --minify --outfile="$reader/reader.js"
printf '%s\n' '{"data":[{"filename":"reader.js","idiom":"universal"}],"info":{"author":"xcode","version":1}}' > "$reader/Contents.json"

icons="$runner/Assets.xcassets/AppIcon.appiconset"
for size in 16 32 64 128 256 512 1024; do
  target="$icons/app_icon_${size}.png"
  test -f "$target"
  sips -z "$size" "$size" tool/macos/AppIcon.png --out "$target" >/dev/null
done
