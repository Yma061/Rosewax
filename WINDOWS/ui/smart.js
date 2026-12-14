/* Rosewax — playlists intelligentes, calculées à partir de la bibliothèque du PC.
   Utilisé par l'application de bureau (ui/app.js) et le lecteur web (ui/phone/phone.js).
   Les mêmes règles sont reprises dans l'app Android (smart_playlists.dart). */
"use strict";

const SMART_DAY = 24 * 3600 * 1000;

/** Nombre pseudo-aléatoire reproductible : « À redécouvrir » ne change qu'une fois par jour. */
function smartRandom(seed) {
  // mulberry32 (entiers 32 bits, sans perte de précision)
  return () => {
    seed = (seed + 0x6D2B79F5) | 0;
    let t = Math.imul(seed ^ (seed >>> 15), 1 | seed);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

/**
 * playlists : [{ name, tracks: [{ file, fav, plays, last, added, … }] }]
 * Retourne [{ id, tracks }] (titres avec leur playlist dans `pl`), sans les listes vides.
 */
function smartPlaylists(playlists, now = Date.now()) {
  const all = [];
  const seen = new Set();
  for (const p of playlists)
    for (const tr of p.tracks) {
      const key = `${p.name}/${tr.file}`;
      if (!seen.has(key)) { seen.add(key); all.push({ ...tr, pl: p.name }); }
    }

  const fav = all.filter(tr => tr.fav);
  const top = all.filter(tr => tr.plays > 0)
    .sort((a, b) => b.plays - a.plays || (b.last || 0) - (a.last || 0)).slice(0, 50);
  const recent = all.filter(tr => tr.added && now - tr.added <= 30 * SMART_DAY)
    .sort((a, b) => b.added - a.added).slice(0, 100);

  // Jamais écoutés, ou pas depuis 2 mois ; tirés au hasard, 50 au plus.
  const rand = smartRandom(Math.floor(now / SMART_DAY));
  const rediscover = all.filter(tr => !tr.plays || !tr.last || now - tr.last > 60 * SMART_DAY)
    .map(tr => [rand(), tr]).sort((a, b) => a[0] - b[0]).slice(0, 50).map(x => x[1]);

  return [
    { id: "smart:fav", tracks: fav },
    { id: "smart:top", tracks: top },
    { id: "smart:recent", tracks: recent },
    { id: "smart:rediscover", tracks: rediscover },
  ].filter(s => s.tracks.length);
}
