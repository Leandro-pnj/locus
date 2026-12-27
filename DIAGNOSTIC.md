# Diagnostic technique : Locus, favoris et itinéraires (27/12/2026)

## État
**Terminé (vérifié)**
- Code des fonctionnalités écrit et branché dans l'application.
- 7 tests XCTest de la logique pure (Swift 6.0.3, Linux).
- 20 scénarios moteur/enregistreur avec DOUBLURES de CoreLocation, Combine, UIKit et du tunnel.
- Tous les fichiers Swift passent `swiftc -parse` ; les 40 références de fichiers du .xcodeproj livré avant ce diagnostic existent dans le dépôt complet.

**Non vérifié**
- Aucune compilation avec un SDK Apple, aucune édition de liens, aucune IPA, aucun essai sur appareil.
- Les vues SwiftUI/MapKit n'ont pas été vérifiées en types (syntaxe, existence des membres du projet et quelques expressions seulement).
- Le workflow GitHub Actions n'a jamais été exécuté.

**Reste à faire** : lancer le workflow, corriger les erreurs éventuelles, signer, tester sur iPhone.

## 1. Base utilisée
- https://github.com/ChrisMack32/Locus, branche `main`
- commit `bd0c1c39509ddc76ffe2c295624df903132b556f` (21/11/2026, « Fix LocalDevVPN status when the tunnel only routes 10.7.0.1 »)
- correspond au tag `v1.0.3` (MARKETING_VERSION 1.0.3, build 4)

## 2. Fichiers
Aucun fichier supprimé. La structure `PlacesView` a été retirée de `SettingsView.swift` ; son contenu (favoris, récents) est repris dans `FavoritesList.swift`.

Modifiés (8) : `Locus.xcodeproj/project.pbxproj` (édité par script, pas par Xcode), `Locus/App/LocusApp.swift`, `Locus/Engine/SpoofSession.swift`, `Locus/Features/Map/MapHomeView.swift`, `Locus/Features/Map/RootView.swift`, `Locus/Features/Settings/SettingsView.swift`, `Locus/Resources/Info.plist`, `README.md`.

Créés (15) : `Locus/Engine/{LocationRecorder,RecordingCore,ReplayPlan}.swift`, `Locus/Features/Library/{ActivityBanners,FavoritesList,LibrarySheet,RouteDetailView,RoutesList}.swift`, `Locus/Support/{GPXDocument,RouteLibrary,RouteRepository,SavedRoute}.swift`, `Tests/CoreTests.swift`, `docs/FAVORIS_ITINERAIRES.md`, `scripts/test-core.sh`.

Ajoutés pour ce diagnostic (2) : `.github/workflows/build-ipa.yml`, `DIAGNOSTIC.md`.

## 3 et 4. Pourquoi l'ancien ZIP était incomplet
`locus-fichiers-modifies.zip` a été créé à partir de la seule liste `git diff --name-only` : 23 fichiers créés ou modifiés. Ce n'était pas un projet complet, seulement un complément au patch, et je ne l'ai pas dit assez clairement. Il manquait les 40 fichiers d'origine listés à la fin, dont `Vendor/idevice`. `Locus-complet.zip` les contient.

## 5. Dépendances
| Élément | Version / détail | Source |
|---|---|---|
| `Vendor/idevice/libidevice_ffi.a` | 95 405 912 octets, SHA-256 `05e6f58f082ee9f866a60763debe9b016e003005d424ac227b8d459686a2b575` | dans le dépôt : https://github.com/ChrisMack32/Locus/raw/bd0c1c39509ddc76ffe2c295624df903132b556f/Vendor/idevice/libidevice_ffi.a |
| `idevice.h`, `module.modulemap` | même commit | dans le dépôt |
| Xcode | **26 minimum** (icône Icon Composer `AppIcon.icon`, API `glassEffect`) ; workflow réglé sur 26.6 | runner `macos-26` |
| XcodeGen | via Homebrew (2.49.1 = dernier tag relevé) | https://github.com/yonaskolb/XcodeGen |

- La bibliothèque est **arm64 iPhone uniquement** : pas de Simulateur.
- Projet amont : https://github.com/jkcoxson/idevice (MIT). La version ou le commit exact ayant produit le `.a` **n'est pas identifiable** (compilé depuis des sources locales ; il embarque `idevice-srp 0.6.0`). Ne pas le remplacer par le dernier tag (`v0.1.69`) : l'API peut différer.
- Au moins un objet du `.a` a été produit avec le SDK 27.0 ; avec le SDK 26, un avertissement de l'éditeur de liens est possible.
- Aucune dépendance Swift Package.
- À l'exécution : LocalDevVPN (https://apps.apple.com/us/app/localdevvpn/id6755608044) et un fichier RPPairing (https://github.com/jkcoxson/idevice_pair/releases) ; voir `SETUP.md`.

## 6. Intégration et limites
Branché : `LocusApp` crée la bibliothèque et l'enregistreur ; `RootView` ouvre `LibrarySheet` ; l'étoile de la carte aussi ; le rejeu passe par `SpoofSession.replayRoute` (même `apply` que le reste).

Limites et manques :
- « Ouvrir dans Locus » un GPX l'envoie au planificateur, pas à la bibliothèque.
- Un itinéraire dessiné ou calculé dans le planificateur ne peut pas être enregistré dans la bibliothèque.
- Rejeu : démarrer et arrêter, pas de pause.
- « Placer l'épingle sans téléporter » est écrasé si un rejeu, un trajet ou le joystick est actif.
- « Afficher sur la carte » relie les segments par une droite ; « Follow » sur ce tracé parcourt aussi ces coupures.
- Application tuée : l'enregistrement s'arrête ; il est récupéré en pause au relancement (les dernières secondes, jusqu'à environ 15 s, peuvent manquer).
- Détection `isSimulatedBySoftware` avec la simulation DVT : à confirmer sur appareil.
- Nouveaux écrans en français, reste de l'app en anglais, pas de localisation.
- Aperçu en liste = dessin du tracé ; vraie carte dans le détail.
- Pas de cible de test dans Xcode. Le harnais des 20 scénarios (doublures Linux) n'est pas livré et n'est pas nécessaire à la compilation.
- Préexistant, non corrigé : type de fichier `com.topografixix.gpx` (faute probable) dans `Info.plist`.

## 7. Risques de compilation (non exclus)
- Signatures SwiftUI/MapKit dans les nouvelles vues et `MapHomeView` (`Map`, `Marker`, `Menu(primaryAction:)`).
- `MapHomeView` a grossi : erreur « unable to type-check in reasonable time » possible.
- Isolation `@MainActor` (`LocationRecorder`, `LocusApp.init`) : le projet est en `SWIFT_VERSION 5.0`, donc plutôt des avertissements.
- `project.yml` indique `xcodeVersion: 16.0`, mais Xcode 26 est nécessaire.

## 8. Produire l'IPA avec GitHub Actions
Voie recommandée (conserve la bibliothèque de 95 Mo sans la téléverser) :
1. Sur GitHub, « Fork » de ChrisMack32/Locus.
2. `git clone https://github.com/VOTRE_COMPTE/Locus && cd Locus`
3. `git checkout -b favoris bd0c1c39509ddc76ffe2c295624df903132b556f`
4. `git apply /chemin/locus-complet.patch`
5. `git add -A && git commit -m "Favoris et itinéraires"`
6. `git push origin favoris:main` (si refusé parce que `main` a avancé, fusionner d'abord `origin/main`).
7. Onglet Actions : activer les workflows du fork, puis « Build unsigned IPA » > « Run workflow ».
8. Télécharger l'artefact `Locus-unsigned-ipa` (un ZIP contenant l'IPA). En cas d'échec, lire `build-log`.

Sans fork : décompresser `Locus-complet.zip`, `git init -b main`, commit, pousser vers un dépôt vide avec `git`. Ne pas passer par le téléversement web (limite de 25 Mo par fichier ; `git push` accepte jusqu'à 100 Mo).
Les minutes macOS sont gratuites sur un dépôt public avec les runners standard ; sur un dépôt privé elles consomment le quota.

## 9. Sans compte développeur payant
Oui. La compilation non signée ne demande aucun compte Apple. L'installation demande une signature, possible avec un identifiant Apple gratuit via Sideloadly, AltStore ou SideStore :
- signature valable 7 jours, à renouveler ;
- 3 applications installées en même temps (SideStore compte dans les 3) ;
- 10 App IDs par période de 7 jours ;
- Mode développeur activé sur l'iPhone.
Compte payant (99 $/an) : signature jusqu'à un an.
Sources : https://sideloadly.org/help/app-limits/

**Données existantes** : les favoris sont dans le conteneur de l'app. Pour les garder, installer par-dessus avec le même outil, le même identifiant Apple et le même identifiant d'app (bundle ID), sans supprimer l'ancienne. Sinon iOS crée une seconde app, vide.

## 10. Ce qu'il faut encore
Aucun fichier source ni dépendance connu ne manque dans `Locus-complet.zip`. Pour l'IPA non signée, aucun certificat. Seule une compilation réelle peut le confirmer.

## Liste des fichiers absents de l'ancien ZIP (présents dans le complet)
- `.gitignore`
- `AppIcon.icon/Assets/Loci.svg`
- `AppIcon.icon/Assets/PinLeft.svg`
- `AppIcon.icon/Assets/PinRight.svg`
- `AppIcon.icon/icon.json`
- `LICENSE`
- `Locus.xcodeproj/project.xcworkspace/contents.xcworkspacedata`
- `Locus/Engine/BackgroundKeepAlive.swift`
- `Locus/Engine/DeviceTunnel.swift`
- `Locus/Engine/LocationEngine.swift`
- `Locus/Engine/PairOnDeviceService.swift`
- `Locus/Engine/PairableHostAdvertiser.swift`
- `Locus/Engine/PairingStore.swift`
- `Locus/Engine/RouteBuilder.swift`
- `Locus/Engine/SilentAudioKeepAlive.swift`
- `Locus/Features/Joystick/JoystickPad.swift`
- `Locus/Features/Map/MapDropPin.swift`
- `Locus/Features/Routes/RoutePlannerSheet.swift`
- `Locus/Features/Settings/LocusEasterEggView.swift`
- `Locus/Features/Settings/PairOnDeviceView.swift`
- `Locus/Features/Setup/SetupFlowView.swift`
- `Locus/Resources/Assets.xcassets/AccentColor.colorset/Contents.json`
- `Locus/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png`
- `Locus/Resources/Assets.xcassets/AppIcon.appiconset/Contents.json`
- `Locus/Resources/Assets.xcassets/Contents.json`
- `Locus/Resources/Assets.xcassets/LaunchBackground.colorset/Contents.json`
- `Locus/Resources/Locus.entitlements`
- `Locus/Support/LocalDevVPN.swift`
- `Locus/Support/PairingDocumentPicker.swift`
- `Locus/Support/SavedPlace.swift`
- `Locus/Support/Theme.swift`
- `SETUP.md`
- `Vendor/idevice/idevice.h`
- `Vendor/idevice/libidevice_ffi.a`
- `Vendor/idevice/module.modulemap`
- `docs/screenshots/joystick.png`
- `docs/screenshots/map.png`
- `docs/screenshots/route.png`
- `docs/screenshots/spoofing.png`
- `project.yml`
