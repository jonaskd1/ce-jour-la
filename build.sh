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
codesign --force --sign - "$APP"
echo "OK : $APP construit"
