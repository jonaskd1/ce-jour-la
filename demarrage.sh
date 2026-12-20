#!/bin/bash
# Active ou désactive le lancement de Souvenirs à l'ouverture de session.
#   ./demarrage.sh on   → s'ouvre à chaque connexion (se tait si le tri du jour est fait)
#   ./demarrage.sh off  → retire le lancement automatique
set -e
APP="$(cd "$(dirname "$0")" && pwd)/Ce jour-là.app"
PLIST="$HOME/Library/LaunchAgents/fr.jonas.souvenirs.plist"
ID="gui/$(id -u)"
case "$1" in
  on)
    cat > "$PLIST" <<XML
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>fr.jonas.souvenirs</string>
  <key>ProgramArguments</key><array>
    <string>/usr/bin/open</string><string>-n</string><string>$APP</string>
    <string>--args</string><string>--connexion</string>
  </array>
  <key>RunAtLoad</key><true/>
</dict></plist>
XML
    launchctl bootout "$ID/fr.jonas.souvenirs" 2>/dev/null || true
    launchctl bootstrap "$ID" "$PLIST"
    echo "Activé : Souvenirs s'ouvrira à la connexion (une seule fois par jour de tri terminé)." ;;
  off)
    launchctl bootout "$ID/fr.jonas.souvenirs" 2>/dev/null || true
    rm -f "$PLIST"
    echo "Désactivé." ;;
  *) echo "Usage : $0 on|off"; exit 1 ;;
esac
