#!/bin/bash
# Compile Encotch et fabrique un bundle Encotch.app lançable.
set -e
cd "$(dirname "$0")"

echo "→ Compilation (release)…"
swift build -c release

APP="Encotch.app"
BIN=".build/release/Encotch"

echo "→ Fabrication de $APP…"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$BIN" "$APP/Contents/MacOS/Encotch"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Encotch</string>
  <key>CFBundleIdentifier</key><string>com.bryan.encotch</string>
  <key>CFBundleExecutable</key><string>Encotch</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1</string>
  <key>LSMinimumSystemVersion</key><string>15.0</string>
  <key>LSUIElement</key><true/>
  <key>NSAppleEventsUsageDescription</key><string>Encotch lit le morceau en cours dans Musique et Spotify pour l'afficher sous l'encoche.</string>
  <key>NSBluetoothAlwaysUsageDescription</key><string>Encotch détecte la connexion de vos AirPods et appareils Bluetooth.</string>
  <key>NSCalendarsUsageDescription</key><string>Encotch affiche vos prochains événements sous l'encoche.</string>
  <key>NSCalendarsFullAccessUsageDescription</key><string>Encotch affiche vos prochains événements sous l'encoche.</string>
  <key>NSRemindersUsageDescription</key><string>Encotch affiche vos rappels à échéance sous l'encoche.</string>
  <key>NSRemindersFullAccessUsageDescription</key><string>Encotch affiche vos rappels à échéance sous l'encoche.</string>
</dict>
</plist>
PLIST

# Signature avec le certificat stable « Encotch Self-Signed » si présent (les
# permissions Accessibilité/Bluetooth persistent alors entre recompilations),
# sinon repli en ad-hoc.
if security find-identity -p codesigning 2>/dev/null | grep -q "Encotch Self-Signed"; then
    codesign --force --deep --sign "Encotch Self-Signed" "$APP" 2>/dev/null || true
else
    codesign --force --sign - "$APP" 2>/dev/null || true
fi

# Relance l'app pour charger le nouveau binaire (sinon l'ancienne version
# continue de tourner et les changements n'apparaissent pas).
pkill -f "$APP/Contents/MacOS/Encotch" 2>/dev/null || true
sleep 0.5
open "$APP"

echo "✓ Terminé et relancé."
