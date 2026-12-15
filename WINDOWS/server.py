"""
Rosewax — Serveur de synchronisation Wi-Fi
Démarré automatiquement par l'application desktop.
Interface web : http://localhost:8888
"""
import asyncio
import json
import shutil
import socket
import sys
import threading
import time
from contextlib import asynccontextmanager
from pathlib import Path

from fastapi import Depends, FastAPI, HTTPException, Request
from fastapi.responses import FileResponse, HTMLResponse, JSONResponse, Response, StreamingResponse
from pydantic import BaseModel

import enrich  # noqa: E402
import stats  # noqa: E402
from jobs import MUSIC_DIR  # noqa: E402  (~/Rosewax, avec reprise de l'ancien dossier)
PORT = 8888
stats.init(MUSIC_DIR)

if getattr(sys, "frozen", False):
    _BASE_DIR = Path(sys._MEIPASS)
else:
    _BASE_DIR = Path(__file__).parent

def get_local_ip() -> str:
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try:
        s.connect(("8.8.8.8", 80))
        return s.getsockname()[0]
    except Exception:
        return "127.0.0.1"
    finally:
        s.close()


@asynccontextmanager
async def lifespan(app: FastAPI):
    ip = get_local_ip()
    print(f"[Serveur Wi-Fi] Démarré — téléphone : http://{ip}:{PORT}")
    await _start_mdns(ip, PORT)
    yield


app = FastAPI(title="Rosewax", lifespan=lifespan)


@app.middleware("http")
async def _refuse_other_sites(request: Request, call_next):
    """Un site web ouvert dans le navigateur ne doit pas pouvoir commander
    Rosewax : toute action doit venir de nos propres pages (même origine) ou
    d'une application, qui n'envoie pas d'en-tête Origin."""
    origin = request.headers.get("origin")
    if origin and request.method not in ("GET", "HEAD", "OPTIONS"):
        host = request.headers.get("host", "")
        if origin.lower() != f"{request.url.scheme}://{host}".lower():
            return JSONResponse({"detail": "Requête venant d'un autre site refusée."}, status_code=403)
    return await call_next(request)


def _local_only(request: Request):
    """Le serveur écoute tout le Wi-Fi (pour le téléphone) : les commandes de
    l'app de bureau ne sont acceptées que depuis cet ordinateur."""
    if not request.client or request.client.host not in ("127.0.0.1", "::1"):
        raise HTTPException(status_code=403, detail="Réservé à l'application de bureau.")
    # Un nom de domaine étranger peut pointer vers 127.0.0.1 (« DNS rebinding »).
    if request.url.hostname not in ("127.0.0.1", "localhost", "::1"):
        raise HTTPException(status_code=403, detail="Réservé à l'application de bureau.")


_desktop = [Depends(_local_only)]


# ── API bibliothèque ──────────────────────────────────────────────────────────

def _inside_music_dir(*parts: str) -> Path:
    """Chemin dans MUSIC_DIR, en refusant « .. » et les chemins absolus
    (ces routes sont accessibles depuis tout le réseau Wi-Fi)."""
    root = MUSIC_DIR.resolve()
    path = root.joinpath(*parts).resolve()
    if path == root or root not in path.parents:
        raise HTTPException(status_code=404, detail="Introuvable")
    return path


_meta_cache: dict[tuple, dict] = {}


def _track_meta(f: Path, stat) -> dict:
    """Tags du MP3 (titre, artiste, album, durée, pochette), mis en cache."""
    lrc = f.with_suffix(".lrc")
    key = (str(f), stat.st_mtime, stat.st_size, lrc.exists() and lrc.stat().st_mtime)
    if key not in _meta_cache:
        meta = {"title": None, "artist": None, "album": None, "duration": None, "cover": False,
                "gain": None, "peak": None, "lyrics": "todo"}
        try:
            from mutagen.mp3 import MP3
            audio = MP3(str(f))
            meta["duration"] = round(audio.info.length, 1)
            tags = audio.tags or {}
            text = lambda k: str(tags[k].text[0]) if k in tags and tags[k].text else None  # noqa: E731
            meta.update(title=text("TIT2"), artist=text("TPE1"), album=text("TALB"),
                        cover=any(k.startswith("APIC") for k in tags.keys()),
                        gain=enrich.read_gain(tags), peak=enrich.read_peak(tags),
                        lyrics=enrich.lyrics_state(f, tags))
        except Exception:
            pass
        _meta_cache[key] = meta
    return _meta_cache[key]


@app.get("/api/library")
def get_library():
    """Playlists du PC, avec pour chaque titre ses tags, son volume, ses paroles,
    sa date d'ajout et ses statistiques (favori, écoutes)."""
    all_stats = stats.all_summaries()
    playlists = []
    for pl_dir in sorted(MUSIC_DIR.iterdir()):
        if not pl_dir.is_dir():
            continue
        tracks = []
        for f in sorted(pl_dir.glob("*.mp3")):
            stat = f.stat()
            st = all_stats.get(f"{pl_dir.name}/{f.name}", {})
            tracks.append({"name": f.stem, "file": f.name, "size": stat.st_size,
                           "added": int(stat.st_ctime * 1000),  # création (Windows) : yt-dlp met la date de la vidéo en modification
                           "fav": st.get("fav", False), "plays": st.get("plays", 0),
                           "last": st.get("last", 0), **_track_meta(f, stat)})
        if tracks:
            playlists.append({"name": pl_dir.name, "tracks": tracks})
    return playlists


_PHONE_BITRATES = (96, 128)
_transcode_lock = threading.Lock()


def _transcoded(path: Path, kbps: int) -> Path:
    """Copie du MP3 réencodée en `kbps` pour le téléphone (moins de place), avec
    les tags et la pochette. Mise en cache dans le dossier temporaire, tant que
    le fichier d'origine ne change pas."""
    import hashlib
    import subprocess
    import tempfile

    stat = path.stat()
    key = hashlib.sha1(f"{path}|{stat.st_mtime_ns}|{stat.st_size}|{kbps}".encode()).hexdigest()
    cache = Path(tempfile.gettempdir()) / "rosewax-phone"
    out = cache / f"{key}.mp3"
    with _transcode_lock:
        if out.exists():
            return out
        cache.mkdir(parents=True, exist_ok=True)
        ffmpeg = jobs._ffmpeg_exe()
        if not ffmpeg:
            return path
        tmp = cache / f"{key}.part.mp3"
        flags = getattr(subprocess, "CREATE_NO_WINDOW", 0)
        result = subprocess.run(
            [ffmpeg, "-y", "-v", "error", "-i", str(path), "-map", "0", "-c:v", "copy",
             "-c:a", "libmp3lame", "-b:a", f"{kbps}k", "-id3v2_version", "3",
             "-map_metadata", "0", str(tmp)],
            capture_output=True, creationflags=flags, timeout=300)
        if result.returncode != 0 or not tmp.exists():
            tmp.unlink(missing_ok=True)
            return path  # en cas d'échec, le titre d'origine plutôt qu'une erreur
        tmp.replace(out)
        return out


def _bitrate(path: Path) -> int:
    """Débit du MP3 en bit/s (0 si illisible) : inutile de réencoder un titre déjà léger."""
    try:
        from mutagen.mp3 import MP3
        return MP3(str(path)).info.bitrate
    except Exception:
        return 0


@app.get("/music/{playlist}/{filename}")
def serve_track(playlist: str, filename: str, kbps: int | None = None):
    """Un titre de la bibliothèque. `?kbps=128` (ou 96) : version allégée pour le
    téléphone ; sans paramètre, le fichier d'origine (écoute en streaming)."""
    path = _inside_music_dir(playlist, filename)
    if not path.is_file():
        raise HTTPException(status_code=404, detail="Not found")
    if kbps in _PHONE_BITRATES and _bitrate(path) > kbps * 1000 * 1.1:
        path = _transcoded(path, kbps)
    return FileResponse(str(path), media_type="audio/mpeg",
                        headers={"Accept-Ranges": "bytes"})


@app.get("/api/cover/{playlist}/{filename}")
def track_cover(playlist: str, filename: str):
    """Pochette intégrée au MP3 (ajoutée au téléchargement)."""
    path = _inside_music_dir(playlist, filename)
    try:
        from mutagen.id3 import ID3
        apic = next(f for k, f in ID3(str(path)).items() if k.startswith("APIC"))
    except Exception:
        raise HTTPException(status_code=404, detail="Pas de pochette")
    return Response(content=apic.data, media_type=apic.mime or "image/jpeg",
                    headers={"Cache-Control": "max-age=86400"})


@app.get("/api/lyrics/{playlist}/{filename}")
def track_lyrics(playlist: str, filename: str):
    """Paroles du titre (fichier .lrc à côté du MP3), synchronisées ou non."""
    path = _inside_music_dir(playlist, filename).with_suffix(".lrc")
    if not path.is_file():
        raise HTTPException(status_code=404, detail="Pas de paroles")
    return Response(content=path.read_text(encoding="utf-8", errors="replace"),
                    media_type="text/plain; charset=utf-8")


# ── Favoris et écoutes ────────────────────────────────────────────────────────
# Accessibles depuis le Wi-Fi : l'app Android et le lecteur web les utilisent.

class PlayEvent(BaseModel):
    key: str            # « playlist/fichier »
    device: str = stats.PC_DEVICE


class FavEvent(BaseModel):
    key: str
    fav: bool


class StatsSync(BaseModel):
    device: str
    stats: dict = {}


@app.post("/api/stats/play")
def stats_play(ev: PlayEvent):
    return stats.add_play(ev.key[:600], ev.device[:64] or stats.PC_DEVICE)


@app.post("/api/stats/fav")
def stats_fav(ev: FavEvent):
    return stats.set_fav(ev.key[:600], ev.fav)


@app.post("/api/stats/sync")
def stats_sync(req: StatsSync):
    """Fusion avec les données d'un téléphone ; renvoie l'état de tous les titres."""
    return stats.merge(req.device, req.stats)


@app.delete("/api/library/{playlist_name}", dependencies=_desktop)
def delete_playlist(playlist_name: str):
    path = _inside_music_dir(playlist_name)
    if not path.is_dir():
        raise HTTPException(status_code=404, detail="Playlist introuvable")
    shutil.rmtree(path)
    return {"deleted": playlist_name}


@app.get("/api/ip")
def get_ip():
    return {"ip": get_local_ip()}


# ── PWA ───────────────────────────────────────────────────────────────────────

@app.get("/manifest.json")
def manifest():
    data = {
        "name": "Rosewax",
        "short_name": "Rosewax",
        "start_url": "/",
        "display": "standalone",
        "background_color": "#17171C",
        "theme_color": "#17171C",
        "icons": [
            {"src": "/icon-192.png", "sizes": "192x192", "type": "image/png"},
            {"src": "/icon-512.png", "sizes": "512x512", "type": "image/png"},
        ],
    }
    return Response(content=json.dumps(data), media_type="application/json")


@app.get("/sw.js")
def service_worker():
    """Les anciennes versions installaient un service worker qui gardait les
    titres en cache : celui-ci vide ce cache et se désinstalle."""
    sw = """
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', e => e.waitUntil(
  caches.keys().then(keys => Promise.all(keys.map(k => caches.delete(k))))
    .then(() => self.registration.unregister())
));
"""
    return Response(content=sw, media_type="application/javascript")


@app.get("/icon-192.png")
def icon_192():
    for name in ("icon-192.png", "icon-256.png"):
        p = _BASE_DIR / name
        if p.exists():
            return FileResponse(str(p), media_type="image/png")
    raise HTTPException(status_code=404)


@app.get("/icon-512.png")
def icon_512():
    p = _BASE_DIR / "icon-512.png"
    if p.exists():
        return FileResponse(str(p), media_type="image/png")
    raise HTTPException(status_code=404)


# ── Lecteur web (téléphone) ───────────────────────────────────────────────────

@app.get("/", response_class=HTMLResponse)
def web_ui():
    """Lecteur pour téléphone (iPhone, ou Android sans l'app) : ui/phone/."""
    return FileResponse(str(_BASE_DIR / "ui" / "phone" / "index.html"), media_type="text/html",
                        headers={"Cache-Control": "no-cache"})


# ── Application de bureau (fenêtre pywebview) ─────────────────────────────────

import jobs  # noqa: E402


@app.get("/api/history", dependencies=_desktop)
def get_history():
    return jobs.load_history()


@app.get("/api/qr.svg")
def sync_qr():
    """QR code de l'adresse du serveur : ouvre le lecteur web sur le téléphone."""
    import io
    import segno
    buf = io.BytesIO()
    segno.make(f"http://{get_local_ip()}:{PORT}", error="m").save(
        buf, kind="svg", scale=6, border=2, dark="#17171C", light="#F5F3F4")
    return Response(content=buf.getvalue(), media_type="image/svg+xml")


@app.get("/api/info", dependencies=_desktop)
def get_info():
    return {"ip": get_local_ip(), "port": PORT, "music_dir": str(MUSIC_DIR)}


class JobRequest(BaseModel):
    url: str
    name: str = ""


def _job_or_404(job_id: str) -> "jobs.Job":
    job = jobs.get_job(job_id)
    if not job:
        raise HTTPException(status_code=404, detail="Tâche inconnue.")
    return job


def _start(fn, *args):
    try:
        return fn(*args).to_dict()
    except jobs.Busy as e:
        raise HTTPException(status_code=409, detail=str(e))
    except ValueError as e:
        raise HTTPException(status_code=400, detail=str(e))


@app.post("/api/jobs", dependencies=_desktop)
def create_job(req: JobRequest):
    return _start(jobs.start_link_job, req.url.strip(), req.name)


@app.post("/api/excel/sheets", dependencies=_desktop)
async def excel_sheets(request: Request):
    from sources import excel_sheets as read_sheets
    try:
        return read_sheets(await request.body())
    except Exception:
        raise HTTPException(status_code=400, detail="Fichier Excel illisible (.xlsx attendu).")


@app.post("/api/jobs/excel", dependencies=_desktop)
async def create_excel_job(request: Request, sheet: str, column: str = "E",
                           first_row: int = 7, name: str = ""):
    return _start(jobs.start_excel_job, await request.body(), sheet, column, first_row, name)


@app.get("/api/jobs/current", dependencies=_desktop)
def current_job():
    job = jobs.current_job()
    return job.to_dict() if job else None


@app.get("/api/jobs/{job_id}", dependencies=_desktop)
def job_state(job_id: str):
    return _job_or_404(job_id).to_dict()


@app.post("/api/jobs/{job_id}/stop", dependencies=_desktop)
def stop_job(job_id: str):
    _job_or_404(job_id).stop()
    return {"ok": True}


@app.post("/api/jobs/{job_id}/retry", dependencies=_desktop)
def retry_job(job_id: str):
    return _start(jobs.retry_failed, job_id)


@app.post("/api/library/{playlist_name}/covers", dependencies=_desktop)
def fetch_covers(playlist_name: str):
    """Ajoute les pochettes manquantes d'une playlist (téléchargée avant cette fonction)."""
    folder = _inside_music_dir(playlist_name)
    if not folder.is_dir():
        raise HTTPException(status_code=404, detail="Playlist introuvable.")
    return _start(jobs.start_covers_job, folder)


@app.post("/api/library/{playlist_name}/enrich", dependencies=_desktop)
def enrich_playlist(playlist_name: str):
    """Volume normalisé et paroles pour les titres d'une playlist qui n'en ont pas."""
    folder = _inside_music_dir(playlist_name)
    if not folder.is_dir():
        raise HTTPException(status_code=404, detail="Playlist introuvable.")
    return _start(jobs.start_enrich_job, folder)


class OpenRequest(BaseModel):
    target: str = ""


@app.post("/api/open", dependencies=_desktop)
def open_target(req: OpenRequest):
    """Ouvre le dossier de musique ou celui d'une playlist."""
    import os
    # Le nom reçu sert seulement à choisir parmi les dossiers existants : il
    # n'entre jamais dans le chemin, et un fichier ne peut pas être lancé.
    path = MUSIC_DIR
    if req.target:
        path = next((d for d in MUSIC_DIR.iterdir() if d.is_dir() and d.name == req.target), None)
    if path is None or not path.is_dir():
        raise HTTPException(status_code=404, detail="Dossier introuvable.")
    os.startfile(str(path))
    return {"ok": True}


from fastapi.staticfiles import StaticFiles  # noqa: E402
app.mount("/app", StaticFiles(directory=str(_BASE_DIR / "ui"), html=True), name="desktop-ui")


# ── mDNS ─────────────────────────────────────────────────────────────────────

async def _start_mdns(ip: str, port: int):
    try:
        from zeroconf import ServiceInfo
        from zeroconf.asyncio import AsyncZeroconf
        zc = AsyncZeroconf()
        info = ServiceInfo(
            "_playlist._tcp.local.",
            "Rosewax._playlist._tcp.local.",
            addresses=[socket.inet_aton(ip)],
            port=port,
            properties={"version": b"1"},
        )
        await zc.async_register_service(info)
        print(f"[mDNS] Annoncé : Rosewax @ {ip}:{port}")
    except Exception as e:
        print(f"[mDNS] Non disponible : {e}")


# ── Démarrage en thread (appelé par interface.py) ─────────────────────────────

def start_in_background():
    import asyncio
    import sys
    import traceback
    if sys.platform == "win32":
        asyncio.set_event_loop_policy(asyncio.WindowsSelectorEventLoopPolicy())
    loop = asyncio.new_event_loop()
    asyncio.set_event_loop(loop)
    try:
        loop.run_until_complete(_serve())
    except Exception:
        log = MUSIC_DIR / "server_error.log"
        with open(log, "w", encoding="utf-8") as f:
            traceback.print_exc(file=f)
    finally:
        try:
            loop.close()
        except Exception:
            pass


async def _serve():
    import uvicorn
    config = uvicorn.Config(
        app,
        host="0.0.0.0",
        port=PORT,
        log_level="warning",
        loop="asyncio",
        http="h11",
        log_config=None,
    )
    server = uvicorn.Server(config)
    await server.serve()
