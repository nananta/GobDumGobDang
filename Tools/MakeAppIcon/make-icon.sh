#!/bin/sh
# Rebuilds AppIcon.png from the app's own artwork code. Run from the repository root.
set -eu

app=GobDumGobDang
work=build/make-app-icon
target="$(uname -m)-apple-macos15.0"
mkdir -p "$work"

# The card artwork needs the engine's Card type, so build the engine as a module first.
xcrun --sdk macosx swiftc \
    -target "$target" \
    -swift-version 6 \
    -parse-as-library \
    -emit-module -emit-library -static \
    -module-name GobEngine \
    -emit-module-path "$work/GobEngine.swiftmodule" \
    -o "$work/libGobEngine.a" \
    GobEngine/Sources/GobEngine/*.swift

xcrun --sdk macosx swiftc \
    -target "$target" \
    -swift-version 6 \
    -default-isolation MainActor \
    -I "$work" -L "$work" -lGobEngine \
    -o "$work/make-app-icon" \
    Tools/MakeAppIcon/main.swift \
    "$app/Model/MatchSetup.swift" \
    "$app/Theme/Theme.swift" \
    "$app/Views/CardView.swift" \
    "$app/Views/FrogView.swift" \
    "$app/Views/PondBackground.swift"

"$work/make-app-icon" "$app/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
