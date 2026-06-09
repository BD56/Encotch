#!/bin/bash
# Double-clique ce fichier dans le Finder pour lancer Encotch.
# Il compile la dernière version puis ouvre l'app. Rien d'autre à faire.

cd "$(dirname "$0")" || exit 1

echo "════════════════════════════════════════"
echo "  Lancement d'Encotch…"
echo "════════════════════════════════════════"

# 1. Arrête une éventuelle instance déjà ouverte.
pkill -x Encotch 2>/dev/null
sleep 1

# 2. Compile + fabrique Encotch.app.
if ! ./build.sh; then
    echo ""
    echo "✗ La compilation a échoué. Préviens-moi avec le message ci-dessus."
    echo "Appuie sur une touche pour fermer…"
    read -n 1 -s
    exit 1
fi

# 3. Lance l'app.
open Encotch.app

echo ""
echo "✓ Encotch est lancé !"
echo ""
echo "  • Un message « Encotch est prêt ✓ » apparaît ~3 s sous l'encoche."
echo "  • Ensuite, l'île est INVISIBLE au repos (elle se fond dans l'encoche)."
echo "  • Monte la souris SUR l'encoche pour l'ouvrir."
echo "  • Pour quitter l'app plus tard : ouvre ce dossier et lance"
echo "    « Arreter Encotch.command », ou tape  pkill Encotch  dans le Terminal."
echo ""
echo "Tu peux fermer cette fenêtre."
