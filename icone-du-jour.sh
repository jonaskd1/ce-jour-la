#!/bin/bash
# Redessine l'icône de « Ce jour-là » une seule fois par jour, puis relance le Dock.
cd "$(dirname "$0")" || exit 1
MARQUE="$HOME/Library/Application Support/CeJourLa/icone-date"
JOUR=$(date +%F)
[ "$(cat "$MARQUE" 2>/dev/null)" = "$JOUR" ] && exit 0
mkdir -p "$(dirname "$MARQUE")"
"Ce jour-là.app/Contents/MacOS/Souvenirs" --icone && echo "$JOUR" > "$MARQUE" && killall Dock
