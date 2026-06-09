#!/bin/bash
# Double-clique pour ACTIVER ou DÉSACTIVER le lancement d'Encotch à l'ouverture de session.
PLIST="$HOME/Library/LaunchAgents/com.bryan.encotch.login.plist"
APP="$(cd "$(dirname "$0")" && pwd)/Encotch.app"

if [ -f "$PLIST" ]; then
    rm -f "$PLIST"
    echo "✗ Lancement automatique DÉSACTIVÉ."
else
    mkdir -p "$HOME/Library/LaunchAgents"
    cat > "$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>com.bryan.encotch.login</string>
  <key>ProgramArguments</key>
  <array>
    <string>/usr/bin/open</string>
    <string>$APP</string>
  </array>
  <key>RunAtLoad</key><true/>
</dict>
</plist>
EOF
    echo "✓ Lancement automatique ACTIVÉ."
fi
sleep 1
