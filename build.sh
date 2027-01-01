#!/bin/zsh
# Builds "build/Mac Pet.app". Run with "test" to run the tests first, or with "dmg" to also make the installer.
set -e
jobs=()
cd "${0:A:h}"
mkdir -p build
if [[ $1 == test || $1 == dmg ]]; then
  swiftc Sources/Blocklist.swift Sources/Flight.swift Sources/Chinese.swift Tests/main.swift -o build/tests
  build/tests; rm build/tests
fi
app="build/Mac Pet.app"
mkdir -p "$app"/Contents/{MacOS,Resources}
cp assets/AppIcon.icns "$app"/Contents/Resources/
# For Apple silicon and Intel, joined into one.
for cpu in arm64 x86_64; do
  swiftc -Osize -wmo -swift-version 5 -target $cpu-apple-macosx14.0 Sources/*.swift -o build/MacPet-$cpu -Xlinker -dead_strip &
  jobs+=($!)
done
for job in $jobs; do wait $job; done
lipo -create build/MacPet-{arm64,x86_64} -output "$app"/Contents/MacOS/MacPet
rm build/MacPet-{arm64,x86_64}
strip -x "$app"/Contents/MacOS/MacPet
cat > "$app"/Contents/Info.plist <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>io.github.ryguy3305.mac-pet</string>
<key>CFBundleName</key><string>Mac Pet</string>
<key>CFBundleExecutable</key><string>MacPet</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.2.1</string>
<key>CFBundleVersion</key><string>4</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
P
if [[ $1 == dmg ]]; then
  # Copied before it is signed below. A development certificate holds its owner's name and email address, and
  # signing again without it leaves traces of them in the file, so this copy must never have had it.
  disk=build/installer dmg="build/Mac Pet Installer.dmg"
  rm -rf $disk "$dmg"
  mkdir -p $disk/.background
  cp -R "$app" $disk/
  codesign --force --sign - "$disk/Mac Pet.app"
fi
# A real signing identity keeps the Accessibility permission valid across rebuilds.
id=$(security find-identity -v -p codesigning | awk '/Apple Development/{print $2; exit}')
codesign --force --sign "${id:--}" "$app"
du -sh "$app"

if [[ $1 == dmg ]]; then
  if grep -rqa "Apple Development" $disk; then echo "The installer has a certificate in it"; exit 1; fi
  ln -s /Applications $disk/Applications
  cp assets/installer.tiff $disk/.background/
  # Where Finder puts the icons and the picture behind them.
  [[ -f assets/installer.layout ]] && cp assets/installer.layout $disk/.DS_Store
  hdiutil create -quiet -volname "Mac Pet Installer" -srcfolder $disk -fs HFS+ -format ULFO "$dmg"
  rm -rf $disk
  du -sh "$dmg"
fi
