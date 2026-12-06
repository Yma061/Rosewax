# Rosewax — App Flutter (Android)

Application mobile Flutter pour écouter hors ligne les playlists de Rosewax sur le PC.
Description des fonctions pour les utilisateurs : [MOBILE/ANDROID/README.md](../ANDROID/README.md).

## Téléchargement

**[⬇ Télécharger l'APK](https://github.com/Yma061/Rosewax/releases/latest/download/Rosewax.apk)**

---

## Organisation du code

| Dossier | Contenu |
|---|---|
| `lib/pages/` | Écrans : bibliothèque, playlist, lecteur, synchro, playlist du PC, ajout de titres, réglages, présentation |
| `lib/services/music_service.dart` | Playlists du téléphone (fichier `playlists.json`), lecture, nettoyage des fichiers inutilisés |
| `lib/services/sync_service.dart` | Découverte du PC (mDNS `_playlist._tcp`), bibliothèque du PC, copie des titres et des pochettes, streaming |
| `lib/services/quality_service.dart` | Qualité des copies (originale, 128 ou 96 kbps) et place libre (canal `rosewax/storage` dans `MainActivity.kt`) |
| `lib/l10n/` | Textes français et anglais |

La musique est rangée dans `music/<playlist du PC>/<fichier>` ; une playlist créée sur le téléphone ne fait que référencer ces fichiers.
Un fichier est effacé quand plus aucune playlist ne l'utilise.

Côté PC, l'app utilise `GET /api/library`, `GET /music/<playlist>/<fichier>` (avec `?kbps=128` ou `96` pour une version allégée) et `GET /api/cover/<playlist>/<fichier>`.

---

## Lancer depuis les sources

```bash
cd MOBILE/playlist_app
flutter pub get
flutter run
```

## Build APK

```bash
flutter build apk --release
```

L'APK se trouve dans `build/app/outputs/flutter-apk/app-release.apk`.
Il est signé avec la clé indiquée dans `android/key.properties` (non suivi par git) ; sans ce fichier, la clé de debug est utilisée.

Icônes : `dart run flutter_launcher_icons` (à partir de `assets/icon*.png`).

---

## Technologies

Flutter · Dart · provider · audioplayers · http · multicast_dns · path_provider · shared_preferences · url_launcher
