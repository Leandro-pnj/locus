# Favoris et itinéraires

## Analyse
- `SpoofSession` porte la simulation, les favoris et les récents (`UserDefaults`, clés `locus.favorites` / `locus.recents`).
- Deux boutons étoile : `star.fill` (barre du bas, panneau Places) et `star.circle` (carte, ajout direct).
- `followRoute` rejouait à la vitesse du mode, sans horaires. Après « Stop », la tâche annulée appliquait encore une position (corrigé).
- Pendant une simulation, CoreLocation renvoie la position simulée : l'enregistrement y est interdit.

## Architecture
| Rôle | Fichier |
|---|---|
| Modèle / stockage / bibliothèque | `Support/SavedRoute`, `RouteRepository`, `RouteLibrary`, `GPXDocument` |
| Règles d'enregistrement / service GPS | `Engine/RecordingCore`, `LocationRecorder` |
| Préparation du rejeu / moteur | `Engine/ReplayPlan`, `SpoofSession.replayRoute` |
| Interface | `Features/Library/*` |

Favoris : format inchangé, aucune migration. Itinéraires : un JSON atomique par trajet dans
`Application Support/Locus/Routes`, plus un brouillon pendant l'enregistrement.

## Changements de comportement
- Étoile de la carte : toucher ouvre le panneau ; l'ajout en un geste est au maintien. Toujours visible.
- Le panneau « Places » devient « Favoris » + « Itinéraires » (les récents restent dans Favoris).
- Téléportation, joystick et Stop arrêtent le trajet en cours de lecture.
- Export GPX du planificateur : présenté depuis l'écran au premier plan.

## Tests
`./scripts/test-core.sh` (macOS ou Linux).

## À vérifier sur un iPhone
- [ ] Compilation Xcode (`xcodegen generate` ou le `.xcodeproj` mis à jour)
- [ ] Mise à jour par-dessus l'ancienne version : favoris et récents présents
- [ ] Autorisation : acceptée, refusée, « Position exacte » désactivée
- [ ] Marche réelle, écran verrouillé, pause, reprise, sauvegarde
- [ ] Fermeture forcée pendant l'enregistrement, puis récupération
- [ ] Stop après simulation, puis enregistrement : aucun point simulé
- [ ] Rejeu et arrêt du rejeu avec LocalDevVPN, app en arrière-plan
- [ ] Import / export GPX (bibliothèque et planificateur)
- [ ] Fonctions existantes : téléportation, recherche, joystick, dessin, route, réglages
