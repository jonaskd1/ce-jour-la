#!/bin/bash
# Active ou désactive le lancement de Souvenirs à l'ouverture de session.
#   ./demarrage.sh on   → s'ouvre à chaque connexion (se tait si le tri du jour est fait)
#   ./demarrage.sh off  → retire le lancement automatique
set -e
APP="$(cd "$(dirname "$0")" && pwd)/Ce jour-là.app"
PLIST="$HOME/Library/LaunchAgents/fr.jonas.souvenirs.plist"
ID="gui/$(id -u)"
DOSSIER="$(dirname "$APP")"
ICONE="$HOME/Library/LaunchAgents/fr.jonas.souvenirs.icone.plist"
case "$1" in
  on)
    mkdir -p "$HOME/Library/LaunchAgents"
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
    # Icône du jour : à la connexion et chaque nuit (au réveil si le Mac dormait).
    cat > "$ICONE" <<XML
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>fr.jonas.souvenirs.icone</string>
  <key>ProgramArguments</key><array>
    <string>/bin/bash</string><string>$DOSSIER/icone-du-jour.sh</string>
  </array>
  <key>RunAtLoad</key><true/>
  <key>StartCalendarInterval</key><dict><key>Hour</key><integer>0</integer><key>Minute</key><integer>5</integer></dict>
</dict></plist>
XML
    launchctl bootout "$ID/fr.jonas.souvenirs.icone" 2>/dev/null || true
    launchctl bootstrap "$ID" "$ICONE"
    echo "Activé : Souvenirs s'ouvrira à la connexion (une seule fois par jour de tri terminé)." ;;
  off)
    launchctl bootout "$ID/fr.jonas.souvenirs" 2>/dev/null || true
    rm -f "$PLIST"
    launchctl bootout "$ID/fr.jonas.souvenirs.icone" 2>/dev/null || true
    rm -f "$ICONE"
    echo "Désactivé." ;;
  *) echo "Usage : $0 on|off"; exit 1 ;;
esac
