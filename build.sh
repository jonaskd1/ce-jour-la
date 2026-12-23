#!/bin/bash
# Construit Souvenirs.app (sans dépendance, Swift seulement).
set -e
cd "$(dirname "$0")"
APP="Ce jour-là.app"
rm -rf "$APP" Souvenirs.app
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -swift-version 5 -parse-as-library -O -o "$APP/Contents/MacOS/Souvenirs" Souvenirs.swift
cp Info.plist "$APP/Contents/Info.plist"
cp icone/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
xattr -cr "$APP"   # enlève les marques « téléchargé d'internet »
# Exigence de signature fixe (identifiant de l'appli) : macOS garde l'autorisation Photos
# même quand on recompile, au lieu de la redemander à chaque nouvelle version.
codesign --force --sign - -r='designated => identifier "fr.jonas.souvenirs"' "$APP"
"$APP/Contents/MacOS/Souvenirs" --icone   # sinon l'icône de base reste affichée
echo "OK : $APP construit"
