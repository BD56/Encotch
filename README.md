# Encotch

Une **Dynamic Island** pour le MacBook Pro : Encotch transforme l'encoche de macOS en un îlot interactif façon iPhone — lecteur média, agenda, météo, minuteur, étagère/presse-papiers et miroir des notifications, le tout calé sous l'encoche.

App **macOS native** (Swift / SwiftUI / AppKit), sans dépendance externe.

> ⚠️ **À savoir** : Encotch s'appuie sur des **APIs privées d'Apple** (MediaRemote pour le « Now Playing », DisplayServices pour la luminosité) et lit la base locale du Centre de notifications. C'est ce qui lui permet de fonctionner comme l'app Réglages/Centre de notifications, mais cela signifie qu'il **ne peut pas passer sur le Mac App Store** et que c'est à utiliser en connaissance de cause. Rien ne quitte votre Mac.

## Fonctionnalités

- 🎵 **Lecteur média universel** — pochette, titre/artiste, lecture/pause/suivant/précédent, barre de progression déplaçable (seek), équaliseur animé. Capte toutes les sources (Musique, Spotify, navigateur…).
- 🔊 **HUD volume / luminosité** qui remplace celui de macOS, affiché sous l'encoche.
- 📅 **Agenda** — vrai calendrier mensuel + événements/rappels (EventKit), création / édition / suppression / complétion, et une **pilule « live activity »** avec compte à rebours du prochain événement.
- 🌤 **Météo** (via wttr.in, sans clé) — conditions actuelles, prévisions horaires et sur plusieurs jours, lever/coucher du soleil, **fond dégradé dynamique** selon la météo + effets animés (pluie, neige, orage…) en SpriteKit, choix du lieu.
- 🔔 **Notifications** — liste dans l'encoche, **miroir live** des bannières, masquage de la bannière système, suppression, et **réponse aux iMessages** directement depuis l'encoche.
- 🗂 **Étagère** — dépôt de fichiers/textes par glisser-déposer (persistant), avec Quick Look, ouverture, partage/AirDrop, et **historique du presse-papiers**.
- ⏱ **Minuteur** avec présets et son de fin.
- 🔋 Bannières **batterie** (charge/faible) et **AirPods** (à la mise).
- Gestes : survol pour déplier, swipe 2 doigts pour changer d'onglet / de mode, tap sur une pilule pour ouvrir l'onglet correspondant.

## Prérequis

- macOS 15 (Sequoia) sur un Mac à encoche (testé sur MacBook Pro 16").
- **Command Line Tools** Xcode (`xcode-select --install`) — pas besoin d'Xcode complet.

## Compiler & lancer

```bash
./build.sh
```

Le script compile en *release*, fabrique le bundle `Encotch.app` et (re)lance l'app. Ou double-cliquez **« Lancer Encotch.command »** dans le Finder.

Au premier lancement, macOS peut demander « Ouvrir quand même » (app non signée par Apple).

## Permissions à accorder

Selon les fonctionnalités utilisées (Réglages système › Confidentialité et sécurité) :

- **Accessibilité** — HUD volume/luminosité + miroir/masquage des notifications.
- **Accès complet au disque** — lecture de la liste des notifications.
- **Calendriers** / **Rappels** — onglet Agenda.
- **Automation → Messages** — répondre aux iMessages.

Astuce : pour que les permissions persistent entre recompilations, signez l'app avec un certificat auto-signé stable nommé `Encotch Self-Signed` (sinon `build.sh` signe en ad-hoc).

## Pile technique

Swift 6 (mode langage 5) · SwiftUI + AppKit · SwiftPM (pas de projet Xcode) · EventKit · CoreAudio · SpriteKit · QuickLook · Accessibility · MediaRemote (privé).

## Licence

[GPL-3.0](LICENSE) © 2026 Bryan Desjardins.
