#!/bin/bash
# Double-clique pour arrêter Encotch.
pkill -x Encotch 2>/dev/null && echo "✓ Encotch arrêté." || echo "Encotch n'était pas lancé."
sleep 1
