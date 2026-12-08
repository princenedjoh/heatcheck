#!/bin/zsh
# Builds Heatcheck.app (release) and installs it to ~/Applications. Low priority so it doesn't heat the Mac.
#   UNIVERSAL=1 scripts/bundle.sh   → Intel + Apple Silicon binary (used for releases)
#   NO_INSTALL=1                    → leave the app in build/ only
set -e
cd "${0:a:h:h}"
APP=build/Heatcheck.app
if [[ ! -f Resources/AppIcon.icns ]]; then
  mkdir -p build && nice -n 15 swift scripts/make-icon.swift build/AppIcon.iconset
  iconutil -c icns build/AppIcon.iconset -o Resources/AppIcon.icns
fi
if [[ -n $UNIVERSAL ]]; then
  nice -n 15 swift build -c release -j 2 --arch arm64 --arch x86_64
  BIN=.build/apple/Products/Release/Heatcheck
else
  nice -n 15 swift build -c release -j 2
  BIN=.build/release/Heatcheck
fi
VERSION=${VERSION:-0.1.0}
rm -rf $APP && mkdir -p $APP/Contents/{MacOS,Resources}
cp $BIN $APP/Contents/MacOS/Heatcheck
cp Resources/AppIcon.icns $APP/Contents/Resources/
cat > $APP/Contents/Info.plist <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Heatcheck</string>
  <key>CFBundleDisplayName</key><string>Heatcheck</string>
  <key>CFBundleIdentifier</key><string>com.nedjoh.heatcheck</string>
  <key>CFBundleExecutable</key><string>Heatcheck</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSHumanReadableCopyright</key><string>MIT License. Read-only: never changes settings, fans or files.</string>
</dict></plist>
PLIST
xattr -cr $APP
codesign --force --sign - $APP
[[ -n $NO_INSTALL ]] && { echo "Built $APP"; exit 0; }
mkdir -p ~/Applications
rm -rf ~/Applications/Heatcheck.app && cp -R $APP ~/Applications/
echo "Installed ~/Applications/Heatcheck.app"
