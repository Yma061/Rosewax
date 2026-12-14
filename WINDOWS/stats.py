"""
Favoris et compteur d'écoutes, partagés entre le PC et les téléphones.

Un titre est identifié par « playlist/fichier » (son emplacement sur le PC),
le même sur tous les appareils.

Fusion sans perte ni double comptage :
- chaque appareil garde son propre compteur d'écoutes, qui ne fait qu'augmenter ;
  le PC retient le plus grand reçu pour chaque appareil, et le total est la somme ;
- favori : la modification la plus récente l'emporte (date en millisecondes).

Les données sont dans <dossier de musique>/.rosewax-stats.json, avec la musique.
"""
import json
import threading
import time
from pathlib import Path

PC_DEVICE = "pc"
_lock = threading.Lock()
_data: dict | None = None
_path: Path | None = None


def init(music_dir: Path):
    global _path, _data
    _path = music_dir / ".rosewax-stats.json"
    _data = None


def _load() -> dict:
    global _data
    if _data is None:
        try:
            _data = json.loads(_path.read_text(encoding="utf-8"))
        except (OSError, ValueError, AttributeError):
            _data = {}
    return _data


def _save():
    tmp = _path.with_suffix(".tmp")
    tmp.write_text(json.dumps(_data, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    tmp.replace(_path)


def now_ms() -> int:
    return int(time.time() * 1000)


def _summary(entry: dict) -> dict:
    return {"fav": bool(entry.get("fav")), "favAt": entry.get("favAt", 0),
            "plays": sum(entry.get("plays", {}).values()), "last": entry.get("last", 0)}


def get(key: str) -> dict:
    with _lock:
        e = _load().get(key)
        return _summary(e) if e else {"fav": False, "favAt": 0, "plays": 0, "last": 0}


def all_summaries() -> dict:
    with _lock:
        return {k: _summary(e) for k, e in _load().items()}


def add_play(key: str, device: str = PC_DEVICE) -> dict:
    with _lock:
        e = _load().setdefault(key, {})
        plays = e.setdefault("plays", {})
        plays[device] = plays.get(device, 0) + 1
        e["last"] = now_ms()
        _save()
        return _summary(e)


def set_fav(key: str, fav: bool) -> dict:
    with _lock:
        e = _load().setdefault(key, {})
        e["fav"], e["favAt"] = bool(fav), now_ms()
        _save()
        return _summary(e)


def merge(device: str, incoming: dict) -> dict:
    """Fusionne les données d'un appareil ({clé: {fav, favAt, plays, last}}, où
    plays est le compteur de cet appareil) et renvoie le résultat pour tous les titres."""
    device = str(device)[:64] or "unknown"
    with _lock:
        data = _load()
        for key, inc in (incoming or {}).items():
            if not isinstance(inc, dict) or not isinstance(key, str) or len(key) > 600:
                continue
            e = data.setdefault(key, {})
            fav_at = int(inc.get("favAt") or 0)
            if fav_at > e.get("favAt", 0):
                e["fav"], e["favAt"] = bool(inc.get("fav")), fav_at
            plays = int(inc.get("plays") or 0)
            if plays > e.setdefault("plays", {}).get(device, 0):
                e["plays"][device] = plays
            e["last"] = max(e.get("last", 0), int(inc.get("last") or 0))
        _save()
        return {k: _summary(e) for k, e in data.items()}
