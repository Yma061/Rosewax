# Security Policy

> 🇫🇷 Résumé en français en bas de page.

## Supported versions

Only the latest release receives security fixes. Please update before reporting.

| Version | Supported |
|---------|-----------|
| 3.1.x (latest) | ✅ |
| < 3.1 | ❌ |

## Reporting a vulnerability

**Please do not open a public issue** for a security problem.

Report it privately through GitHub:
**[Report a vulnerability](https://github.com/Yma061/Rosewax/security/advisories/new)**
(repository *Security* tab → *Report a vulnerability*).

Please include:
- what the problem is and its possible impact;
- the steps to reproduce it;
- the Rosewax version and the system (Windows version, Android version).

## What to expect

- An acknowledgement within **7 days**.
- If the report is confirmed, a fix in a new release as soon as possible, credited to you in the release notes if you wish.
- Rosewax is a personal open-source project maintained in free time: there is no bug bounty.

## Scope

In scope:
- the Windows app (`Rosewax.exe`), including its local server on port **8888**, which is reachable from the local network for phone sync — for example, a way for another device on the network to run desktop-only actions or to read files outside the music folder;
- the Android app (`Rosewax.apk`);
- the release files published on this repository.

Out of scope:
- problems in third-party dependencies (yt-dlp, ytmusicapi, FastAPI, Flutter packages…): please report them to their maintainers;
- attacks that need physical access to an unlocked computer or phone;
- the lack of HTTPS on the local network (sync uses plain HTTP between devices on the same Wi-Fi, by design);
- the Windows SmartScreen warning (the app is not code-signed).

---

## 🇫🇷 En français

Seule la dernière version reçoit des correctifs de sécurité. **N'ouvrez pas d'issue publique** pour une faille :
signalez-la en privé via **[Report a vulnerability](https://github.com/Yma061/Rosewax/security/advisories/new)**
(onglet *Security* du dépôt), avec une description, les étapes pour reproduire et la version concernée.
Vous recevrez une réponse sous **7 jours**.
