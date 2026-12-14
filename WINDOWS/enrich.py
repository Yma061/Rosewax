"""
Volume normalisé et paroles des titres de la bibliothèque.

- Volume : le niveau sonore est mesuré par ffmpeg (EBU R128) et écrit dans les
  tags ReplayGain 2.0 du MP3 (référence -18 LUFS). Le son lui-même n'est pas
  modifié : ce sont les lecteurs (Rosewax, VLC, Jellyfin…) qui ajustent le volume.
- Paroles : cherchées sur LRCLIB (base libre et gratuite) et enregistrées dans un
  fichier .lrc à côté du MP3, synchronisées quand c'est possible.
"""
import re
import subprocess
from pathlib import Path

REFERENCE_LUFS = -18.0
GAIN_TAG = "REPLAYGAIN_TRACK_GAIN"
PEAK_TAG = "REPLAYGAIN_TRACK_PEAK"
LYRICS_TAG = "ROSEWAX_LYRICS"  # « none » : déjà cherchées, introuvables
LRCLIB = "https://lrclib.net/api"
USER_AGENT = "Rosewax (https://github.com/Yma061/Rosewax)"


def lrc_path(mp3: Path) -> Path:
    return mp3.with_suffix(".lrc")


# ── Lecture des tags ──────────────────────────────────────────────────────────

def _txxx(tags, name: str) -> str | None:
    frame = tags.get(f"TXXX:{name}") if tags else None
    return str(frame.text[0]) if frame and frame.text else None


def read_gain(tags) -> float | None:
    """Gain ReplayGain du titre en dB (None s'il n'a pas été analysé)."""
    value = _txxx(tags, GAIN_TAG) or _txxx(tags, GAIN_TAG.lower())
    if not value:
        return None
    try:
        return float(value.lower().replace("db", "").strip())
    except ValueError:
        return None


def read_peak(tags) -> float | None:
    value = _txxx(tags, PEAK_TAG) or _txxx(tags, PEAK_TAG.lower())
    try:
        return float(value) if value else None
    except ValueError:
        return None


def lyrics_state(mp3: Path, tags) -> str:
    """« synced », « plain », « none » (cherchées, introuvables) ou « todo »."""
    lrc = lrc_path(mp3)
    if lrc.exists():
        try:
            head = lrc.read_text(encoding="utf-8", errors="ignore")[:2000]
        except OSError:
            return "todo"
        return "synced" if re.search(r"^\[\d+:\d+", head, re.M) else "plain"
    return "none" if _txxx(tags, LYRICS_TAG) == "none" else "todo"


# ── Volume ────────────────────────────────────────────────────────────────────

def measure(mp3: Path, ffmpeg: str) -> tuple[float, float] | None:
    """(gain en dB, crête linéaire) du titre, ou None si ffmpeg échoue."""
    try:
        out = subprocess.run(
            [ffmpeg, "-hide_banner", "-nostats", "-i", str(mp3), "-map", "0:a:0",
             "-af", "ebur128=peak=true", "-f", "null", "-"],
            capture_output=True, text=True, encoding="utf-8", errors="ignore", timeout=180,
            creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
    except Exception:
        return None
    summary = out.stderr[out.stderr.rfind("Summary:"):] if "Summary:" in out.stderr else ""
    loud = re.search(r"I:\s*(-?[\d.]+)\s*LUFS", summary)
    if not loud:
        return None
    peak = re.search(r"Peak:\s*(-?[\d.]+|-inf)\s*dBFS", summary)
    peak_db = float(peak.group(1)) if peak and peak.group(1) != "-inf" else 0.0
    return round(REFERENCE_LUFS - float(loud.group(1)), 2), round(10 ** (peak_db / 20), 6)


def write_gain(mp3: Path, gain: float, peak: float):
    from mutagen.id3 import ID3, TXXX, ID3NoHeaderError
    try:
        tags = ID3(str(mp3))
    except ID3NoHeaderError:
        tags = ID3()
    tags.delall(f"TXXX:{GAIN_TAG}")
    tags.delall(f"TXXX:{PEAK_TAG}")
    tags.add(TXXX(encoding=3, desc=GAIN_TAG, text=[f"{gain:+.2f} dB"]))
    tags.add(TXXX(encoding=3, desc=PEAK_TAG, text=[f"{peak:.6f}"]))
    tags.save(str(mp3))


# ── Paroles ───────────────────────────────────────────────────────────────────

def fetch_lyrics(title: str, artist: str, album: str = "", duration: float | None = None) -> str | None:
    """Paroles du titre depuis LRCLIB : synchronisées si possible, sinon texte simple.
    None si introuvables (ou titre instrumental). Lève une exception en cas de panne réseau."""
    import requests
    headers = {"User-Agent": USER_AGENT}
    first_artist = artist.split(",")[0].strip()
    params = {"track_name": title, "artist_name": first_artist}
    if album:
        params["album_name"] = album
    if duration:
        params["duration"] = round(duration)

    r = requests.get(f"{LRCLIB}/get", params=params, headers=headers, timeout=15)
    best = r.json() if r.status_code == 200 else None
    if not best or not (best.get("syncedLyrics") or best.get("plainLyrics")):
        # Recherche plus souple : même titre et artiste, durée proche (± 4 s).
        r = requests.get(f"{LRCLIB}/search", params={"track_name": title, "artist_name": first_artist},
                         headers=headers, timeout=15)
        results = r.json() if r.status_code == 200 else []
        ok = [x for x in results if x.get("syncedLyrics") or x.get("plainLyrics")]
        if duration:
            ok = [x for x in ok if not x.get("duration") or abs(x["duration"] - duration) <= 4]
        ok.sort(key=lambda x: (not x.get("syncedLyrics"),))
        best = ok[0] if ok else None
    if not best or best.get("instrumental"):
        return None
    return best.get("syncedLyrics") or best.get("plainLyrics") or None


def mark_lyrics_missing(mp3: Path):
    from mutagen.id3 import ID3, TXXX, ID3NoHeaderError
    try:
        tags = ID3(str(mp3))
    except ID3NoHeaderError:
        tags = ID3()
    tags.delall(f"TXXX:{LYRICS_TAG}")
    tags.add(TXXX(encoding=3, desc=LYRICS_TAG, text=["none"]))
    tags.save(str(mp3))


# ── Les deux à la fois ────────────────────────────────────────────────────────

def track_info(mp3: Path) -> dict:
    """Titre, artiste, album, durée et état (volume, paroles) d'un MP3."""
    from mutagen.mp3 import MP3
    audio = MP3(str(mp3))
    tags = audio.tags or {}
    text = lambda k: str(tags[k].text[0]).strip() if k in tags and tags[k].text else ""  # noqa: E731
    return {"title": text("TIT2"), "artist": text("TPE1"), "album": text("TALB"),
            "duration": audio.info.length, "gain": read_gain(tags),
            "lyrics": lyrics_state(mp3, tags)}


def needs_work(mp3: Path) -> bool:
    try:
        info = track_info(mp3)
    except Exception:
        return False
    return info["gain"] is None or (info["lyrics"] == "todo" and bool(info["title"] and info["artist"]))


def enrich(mp3: Path, ffmpeg: str | None) -> dict:
    """Analyse le volume et cherche les paroles s'il en manque.
    Retourne {"gain": bool, "lyrics": "synced"|"plain"|"none"|"todo"}.
    Une panne réseau laisse les paroles à « todo » (on réessaiera plus tard)."""
    info = track_info(mp3)
    done = {"gain": info["gain"] is not None, "lyrics": info["lyrics"]}
    if not done["gain"] and ffmpeg:
        result = measure(mp3, ffmpeg)
        if result:
            write_gain(mp3, *result)
            done["gain"] = True
    if info["lyrics"] == "todo" and info["title"] and info["artist"]:
        try:
            text = fetch_lyrics(info["title"], info["artist"], info["album"], info["duration"])
        except Exception:
            return done
        if text:
            lrc_path(mp3).write_text(text.strip() + "\n", encoding="utf-8")
            done["lyrics"] = "synced" if re.search(r"^\[\d+:\d+", text, re.M) else "plain"
        else:
            mark_lyrics_missing(mp3)
            done["lyrics"] = "none"
    return done
