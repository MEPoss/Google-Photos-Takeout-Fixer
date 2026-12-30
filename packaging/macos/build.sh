#!/bin/zsh
# Crea l'app in dist/, con Sparkle e la finestra Impostazioni, e GooglePhotosTakeoutFixer.dmg. La versione sta in setup.py.
# Uso: packaging/macos/build.sh
set -e
cd "${0:A:h}/../.."
.venv/bin/python3 setup.py -q py2app
app="dist/Google Photos Takeout Fixer.app"
fw="$app/Contents/Frameworks/Sparkle.framework"
rm -rf "$fw"
ditto packaging/macos/Sparkle.framework "$fw"
codesign --force --sign - "$fw/Versions/B/Autoupdate"
codesign --force --sign - "$fw/Versions/B/Updater.app"
codesign --force --sign - "$fw"
lib="$app/Contents/Frameworks/libTakeoutSettings.dylib"
swiftc -O -swift-version 5 -target arm64-apple-macos12.0 -emit-library -module-name TakeoutSettings \
  -Xlinker -install_name -Xlinker @rpath/libTakeoutSettings.dylib packaging/macos/settings/Settings.swift -o "$lib"
cp packaging/macos/icone/png/*.png packaging/macos/settings/portfolio.png "$app/Contents/Resources/"
codesign --force --sign - "$lib"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
stage=$(mktemp -d)
ditto "$app" "$stage/${app:t}"
ln -s /Applications "$stage/Applications"
hdiutil create -quiet -ov -format UDZO -volname "Google Photos Takeout Fixer" -srcfolder "$stage" GooglePhotosTakeoutFixer.dmg
rm -rf "$stage"
echo "Pronti: $PWD/$app e $PWD/GooglePhotosTakeoutFixer.dmg"
