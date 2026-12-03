#!/usr/bin/env bash
set -euo pipefail

runner=macos/Runner
window="$runner/MainFlutterWindow.swift"
grep -qF 'RegisterGeneratedPlugins(registry: flutterViewController)' "$window"
sed -i '' '/RegisterGeneratedPlugins(registry: flutterViewController)/a\
    OstinatoAudioBridge().register(with: flutterViewController.engine.binaryMessenger)
' "$window"
printf '\n' >> "$window"
cat tool/macos/OstinatoAudioGraph.swift tool/macos/OstinatoAudioBridge.swift >> "$window"

icons="$runner/Assets.xcassets/AppIcon.appiconset"
for size in 16 32 64 128 256 512 1024; do
  target="$icons/app_icon_${size}.png"
  test -f "$target"
  sips -z "$size" "$size" tool/macos/AppIcon.png --out "$target" >/dev/null
done
