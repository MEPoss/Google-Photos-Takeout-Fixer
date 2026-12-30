#!/bin/zsh
# Crea appcast.xml, il file che annuncia la versione nuova alle app installate.
# Va caricato in ogni release insieme al DMG, altrimenti il controllo non trova niente.
# Uso: packaging/macos/appcast.sh note.md   (dopo build.sh; serve la chiave "takeout-fixer" nel Portachiavi)
set -e
notes=${1:A}
cd "${0:A:h}/../.."
version=$(plutil -extract CFBundleShortVersionString raw "dist/Google Photos Takeout Fixer.app/Contents/Info.plist")
stage=$(mktemp -d)
cp GooglePhotosTakeoutFixer.dmg "$stage/"
cp "$notes" "$stage/GooglePhotosTakeoutFixer.md"
packaging/macos/generate_appcast --account takeout-fixer --embed-release-notes --maximum-deltas 0 \
  --download-url-prefix "https://github.com/MEPoss/Google-Photos-Takeout-Fixer/releases/download/v$version/" \
  --link https://www.ugopossenti.com/takeout-fixer/ "$stage"
cp "$stage/appcast.xml" .
rm -rf "$stage"
echo "Creato: $PWD/appcast.xml per la $version"
