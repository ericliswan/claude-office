#!/bin/zsh
set -euo pipefail
cd "${0:A:h}/.."

# own folder so it can build while the tests run
build=(swift build -c release --scratch-path .build/app)
$build
app="build/Claude Office.app"
# start with a new folder so macos notices when the icon changes
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Support/Info.plist "$app/Contents/Info.plist"
cp Support/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
cp "$($build --show-bin-path)/ClaudeOffice" "$app/Contents/MacOS/ClaudeOffice"
# macos wont show notifications from an unsigned app
codesign --force --sign - "$app"
echo "Built $app"
