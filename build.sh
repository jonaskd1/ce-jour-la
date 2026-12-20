#!/bin/bash
# Construit Souvenirs.app (sans dépendance, Swift seulement).
set -e
cd "$(dirname "$0")"
rm -rf Souvenirs.app
mkdir -p Souvenirs.app/Contents/MacOS
swiftc -swift-version 5 -parse-as-library -O -o Souvenirs.app/Contents/MacOS/Souvenirs Souvenirs.swift
cp Info.plist Souvenirs.app/Contents/Info.plist
codesign --force --sign - Souvenirs.app
echo "OK : Souvenirs.app construit"
