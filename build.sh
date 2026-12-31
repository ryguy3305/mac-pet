#!/bin/zsh
# Builds "build/Mac Pet.app". Run with "test" to run the matching tests first.
set -e
cd "${0:A:h}"
mkdir -p build
if [[ $1 == test ]]; then
  swiftc Sources/Blocklist.swift Sources/Flight.swift Tests/main.swift -o build/tests
  build/tests; rm build/tests
fi
app="build/Mac Pet.app"
mkdir -p "$app"/Contents/MacOS
swiftc -Osize -wmo -swift-version 5 -target arm64-apple-macosx14.0 Sources/*.swift -o "$app"/Contents/MacOS/MacPet -Xlinker -dead_strip
strip -x "$app"/Contents/MacOS/MacPet
cat > "$app"/Contents/Info.plist <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.mochi.focus</string>
<key>CFBundleName</key><string>Mac Pet</string>
<key>CFBundleExecutable</key><string>MacPet</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
P
# A real signing identity keeps the Accessibility permission valid across rebuilds.
id=$(security find-identity -v -p codesigning | awk '/Apple Development/{print $2; exit}')
codesign --force --sign "${id:--}" "$app"
du -sh "$app"
