# Rosewax

> 🇫🇷 [Version française disponible ici](README_FR.md)

A Windows GUI application to download and manage music playlists, with a built-in Wi-Fi server for mobile sync.

## Download

Latest version: **v3.2.0**  
**[⬇ Download Rosewax.exe](https://github.com/Yma061/Rosewax/releases/latest/download/Rosewax.exe)**

> Windows only — no installation required, just double-click to launch.

### ⚠️ Windows warning on first launch

Windows may display a security warning because the file is not signed by a certified publisher. This is normal for an independent application.

**To launch the application:**

1. Click **"More info"**
2. Click **"Run anyway"**

On first launch, a UAC prompt will appear to allow port 8888 through the firewall — click **Yes** once and it will never appear again.

---

## Features

### 🔗 Add a playlist from a link
Paste a public playlist link: the service is detected automatically.

| Service | MP3 files | Account needed |
|---|---|---|
| Spotify | Yes | No |
| Deezer | Yes | No |
| Apple Music | Yes | No |
| SoundCloud | Yes | No |
| YouTube | Yes | No |

- For Spotify, Deezer and Apple Music, each track is searched on YouTube Music and the right version is picked (title, artist, duration; live, karaoke and cover versions are rejected).
- 192 kbps MP3 with title, artist and album tags, saved to `~/Rosewax/<playlist>/`.
- No account or API key: the playlist just has to be public.

### 📊 From an Excel file
Drop an `.xlsx` file: pick the sheet, the column and the first row, then download as MP3 in file order.

### 🎧 Library and player
All downloaded playlists, with cover art and a built-in player (play, next, previous, shuffle, repeat, volume), a search across all tracks and playlist deletion.
Playlists downloaded with an older version can get their missing cover art with **Add cover art**.

### 🎚️ Volume, lyrics and favorites
- **Volume & lyrics** (Library button): each track is analysed so that every track plays at the same loudness (ReplayGain tags), and its synced lyrics are looked up on [LRCLIB](https://lrclib.net). New downloads are processed automatically. Normalized volume can be turned off in Settings.
- **Lyrics**: a tab next to the queue that follows the song; click a line to jump to it.
- **Favorites and plays**: the heart in the player marks a track; plays are counted. Everything is shared between the PC, Android phones and the web player.
- **Smart playlists**: Favorites, Most played, Recently added (30 days) and Rediscover (forgotten tracks, refreshed every day).

### 📱 Phone sync (built-in Wi-Fi server)
- The Android app finds the computer automatically on the same Wi-Fi.
- The Sync screen shows the computer's address and a QR code that opens the web player on the phone (the phone must be on Wi-Fi, not on 4G/5G). The web player is made for iPhone: cover art, search, shuffle, repeat and lock-screen controls. See [iPhone](../MOBILE/IOS/README.md) to also copy playlists to an iPhone.
- The Android app can copy a lighter version of each track (128 or 96 kbps, converted on the fly by the computer) to save space on the phone, or play a playlist over Wi-Fi without copying anything.
- Desktop commands (downloads, deleting playlists, opening folders) are only accepted from the computer itself.

### 🌐 Languages
Both apps are available in **English** and **French**.
- **Windows**: open **Settings → Language** and choose **Français** or **English**.
- **Android**: the app follows the phone's language on first launch (French if the phone is in French, English otherwise). To change it, open **Settings → Appearance → Language** and tap **FR** or **EN**. The choice is remembered.

---

## Interface

- Rosewax visual identity (Inter font, rose and silver)
- Track-by-track progress: in progress, downloaded, not found, with estimated time left
- "Retry missing tracks" button and `non_trouves.txt` file
- Dark / light theme, FR / EN language
- Recent activity history, sound when a task completes

Requires Edge's **WebView2** engine, already installed on up-to-date Windows 10 and 11.

---

## Installation from source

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

## Credits

Logo drawn by **[@44_emmy.b](https://www.instagram.com/44_emmy.b/)** on Instagram. The logo belongs to its artist and is not covered by the code's MIT license.

---

## License

[MIT](../LICENSE) © 2026 Yma061
