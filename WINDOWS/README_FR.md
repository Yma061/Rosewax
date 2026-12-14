# Rosewax

Application Windows avec interface graphique pour télécharger et gérer des playlists musicales, avec un serveur Wi-Fi intégré pour synchroniser avec le mobile.

## Téléchargement

Dernière version : **v3.2.0**  
**[⬇ Télécharger Rosewax.exe](https://github.com/Yma061/Rosewax/releases/latest/download/Rosewax.exe)**

> Windows uniquement — aucune installation requise, double-cliquez pour lancer.

### ⚠️ Avertissement Windows au premier lancement

Windows peut afficher un message de sécurité car le fichier n'est pas signé par un éditeur certifié. C'est normal pour une application indépendante.

**Pour lancer l'application :**

1. Clique sur **"Informations complémentaires"**
2. Clique sur **"Exécuter quand même"**

Au premier lancement, une invite UAC apparaît pour autoriser le port 8888 dans le pare-feu — clique **Oui** une seule fois, c'est permanent.

---

## Fonctionnalités

### 🔗 Ajouter une playlist depuis un lien
Colle le lien d'une playlist publique : le service est reconnu automatiquement.

| Service | Fichiers MP3 | Compte nécessaire |
|---|---|---|
| Spotify | Oui | Non |
| Deezer | Oui | Non |
| Apple Music | Oui | Non |
| SoundCloud | Oui | Non |
| YouTube | Oui | Non |

- Pour Spotify, Deezer et Apple Music, chaque titre est recherché sur YouTube Music et la bonne version est choisie (titre, artiste, durée ; les versions live, karaoké ou reprises sont écartées).
- MP3 en 192 kbps avec titre, artiste et album dans les tags, rangés dans `~/Rosewax/<playlist>/`.
- Aucun compte ni clé d'API : la playlist doit simplement être publique.

### 📊 Depuis un fichier Excel
Glisse un fichier `.xlsx` : choix de la feuille, de la colonne et de la première ligne, puis téléchargement en MP3 dans l'ordre du fichier.

### 🎧 Bibliothèque et lecteur
Toutes les playlists téléchargées, avec leurs pochettes et un lecteur intégré (lecture, suivant, précédent, aléatoire, répétition, volume), une recherche dans tous les titres et la suppression d'une playlist.
Les playlists téléchargées avec une ancienne version peuvent récupérer leurs pochettes manquantes avec **Ajouter les pochettes**.

### 🎚️ Volume, paroles et favoris
- **Volume et paroles** (bouton de la Bibliothèque) : chaque titre est analysé pour être joué au même niveau sonore (tags ReplayGain), et ses paroles synchronisées sont cherchées sur [LRCLIB](https://lrclib.net). Les nouveaux téléchargements sont traités automatiquement. Le volume normalisé se désactive dans les Paramètres.
- **Paroles** : onglet à côté de la file d'attente, qui suit la chanson ; un clic sur une ligne y saute.
- **Favoris et écoutes** : le cœur du lecteur marque un titre ; les écoutes sont comptées. Tout est partagé entre le PC, les téléphones Android et le lecteur web.
- **Playlists intelligentes** : Favoris, Les plus écoutés, Ajoutés récemment (30 jours) et À redécouvrir (titres oubliés, renouvelés chaque jour).

### 📱 Synchro téléphone (serveur Wi-Fi intégré)
- L'app Android détecte l'ordinateur automatiquement sur le même Wi-Fi.
- L'écran Synchro affiche l'adresse de l'ordinateur et un QR code qui ouvre le lecteur web sur le téléphone (le téléphone doit être sur le Wi-Fi, pas en 4G/5G). Le lecteur web est pensé pour l'iPhone : pochettes, recherche, aléatoire, répétition et commandes sur l'écran verrouillé. Voir [iPhone](../MOBILE/IOS/README.md) pour copier aussi les playlists sur un iPhone.
- L'app Android peut copier une version allégée de chaque titre (128 ou 96 kbps, convertie à la volée par l'ordinateur) pour gagner de la place sur le téléphone, ou écouter une playlist en Wi-Fi sans rien copier.
- Les commandes de l'app de bureau (téléchargements, suppression de playlists, ouverture de dossiers) ne sont accessibles que depuis l'ordinateur lui-même.

### 🌐 Langues
Les deux apps existent en **français** et en **anglais**.
- **Windows** : **Paramètres → Langue**, puis **Français** ou **English**.
- **Android** : au premier lancement, l'app prend la langue du téléphone (français si le téléphone est en français, anglais sinon). Pour la changer : **Réglages → Apparence → Langue**, puis **FR** ou **EN**. Le choix est gardé en mémoire.

---

## Interface

- Design de l'identité Rosewax (police Inter, rose et argent)
- Suivi titre par titre : en cours, téléchargé, introuvable, avec temps restant estimé
- Bouton « Réessayer les titres manquants » et fichier `non_trouves.txt`
- Thème sombre / clair, langue FR / EN
- Historique des dernières activités, son de fin de traitement

Nécessite le moteur **WebView2** d'Edge, déjà présent sur Windows 10 et 11 à jour.

---

## Installation depuis les sources

```bash
pip install -r requirements.txt
python app.py
```

### Build .exe

```bash
pyinstaller Rosewax.spec
```

---

## Technologies

Python · pywebview (WebView2) · HTML/CSS · yt-dlp · FastAPI · uvicorn · ytmusicapi · Deezer API · Spotify · SoundCloud · Apple Music · mutagen · openpyxl · PyInstaller

---

## Crédits

Logo dessiné par **[@44_emmy.b](https://www.instagram.com/44_emmy.b/)** sur Instagram. Le logo reste l'œuvre de son autrice : il n'est pas couvert par la licence MIT du code.

---

## Licence

[MIT](../LICENSE) © 2026 Yma061
