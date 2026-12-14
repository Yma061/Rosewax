/* Rosewax — lecteur web pour téléphone.
   Servi par le PC sur http://<ip>:8888 (QR code de l'écran Synchro).
   Lecture seule : bibliothèque, recherche, lecteur avec commandes sur l'écran verrouillé. */
"use strict";

// ---------- Textes ----------
const STRINGS = {
  fr: {
    back: "Retour", close: "Fermer", search: "Rechercher un titre, un artiste…",
    empty: "Aucune playlist sur le PC pour l'instant. Ajoutez-en une dans Rosewax sur l'ordinateur.",
    play: "Lecture", shuffle: "Aléatoire", playpause: "Lecture / pause", next: "Suivant",
    prev: "Précédent", repeat: "Répéter", seek: "Position dans le titre",
    tracks: n => `${n} titre${n > 1 ? "s" : ""}`, results: "Titres", noresult: "Aucun résultat.",
    offline_t: "PC injoignable",
    offline_b: "Vérifiez que Rosewax est ouvert sur l'ordinateur et que le téléphone est sur le même Wi-Fi (pas en 4G/5G).",
    install_t: "Ajouter Rosewax à l'écran d'accueil",
    install_b: "Touchez ⎙ Partager puis « Sur l'écran d'accueil » pour l'ouvrir comme une app.",
    wifi_t: "Écouter sans le Wi-Fi de la maison",
    wifi_b: "Ce lecteur lit la musique depuis le PC : il fonctionne seulement sur le même Wi-Fi. Pour emporter vos playlists, copiez-les sur le téléphone.",
    wifi_link: "Voir comment faire →",
    unknown: "Artiste inconnu",
  },
  en: {
    back: "Back", close: "Close", search: "Search a track, an artist…",
    empty: "No playlist on the computer yet. Add one in Rosewax on the computer.",
    play: "Play", shuffle: "Shuffle", playpause: "Play / pause", next: "Next",
    prev: "Previous", repeat: "Repeat", seek: "Track position",
    tracks: n => `${n} track${n !== 1 ? "s" : ""}`, results: "Tracks", noresult: "No results.",
    offline_t: "Computer unreachable",
    offline_b: "Check that Rosewax is open on the computer and that the phone is on the same Wi-Fi (not on 4G/5G).",
    install_t: "Add Rosewax to your Home Screen",
    install_b: "Tap ⎙ Share, then “Add to Home Screen” to open it like an app.",
    wifi_t: "Listen away from home Wi-Fi",
    wifi_b: "This player streams music from the computer, so it only works on the same Wi-Fi. To take your playlists with you, copy them to the phone.",
    wifi_link: "See how →",
    unknown: "Unknown artist",
  },
};
let lang = localStorage.getItem("lang") ||
  ((navigator.language || "").toLowerCase().startsWith("fr") ? "fr" : "en");
const t = key => STRINGS[lang][key];

// ---------- Outils ----------
const $ = id => document.getElementById(id);
const audio = $("audio");
const isIOS = /iphone|ipad|ipod/i.test(navigator.userAgent) ||
  (navigator.platform === "MacIntel" && navigator.maxTouchPoints > 1);
const standalone = navigator.standalone || matchMedia("(display-mode: standalone)").matches;

function el(tag, cls, text) {
  const e = document.createElement(tag);
  if (cls) e.className = cls;
  if (text != null) e.textContent = text;
  return e;
}
function fmt(s) {
  s = Math.max(0, Math.floor(s || 0));
  const h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60, sec = String(s % 60).padStart(2, "0");
  return h ? `${h}:${String(m).padStart(2, "0")}:${sec}` : `${m}:${sec}`;
}
function fmtLong(s) {
  const m = Math.round((s || 0) / 60);
  return m < 60 ? `${m} min` : `${Math.floor(m / 60)} h ${String(m % 60).padStart(2, "0")}`;
}
const enc = encodeURIComponent;
const trackUrl = tr => `/music/${enc(tr.pl)}/${enc(tr.file)}`;
const coverUrl = tr => `/api/cover/${enc(tr.pl)}/${enc(tr.file)}`;
const titleOf = tr => tr.title || tr.name;
const artistOf = tr => tr.artist || "";

const NOTE = '<svg class="note" viewBox="0 0 24 24"><path d="M9 18V5l12-2v13"/><circle cx="6" cy="18" r="3"/><circle cx="18" cy="16" r="3"/></svg>';

/** Pochette d'un titre (ou une note de musique s'il n'en a pas). */
function art(box, tr) {
  box.innerHTML = "";
  box.classList.remove("mosaic");
  if (tr && tr.cover) {
    const img = el("img");
    img.alt = "";
    img.loading = "lazy";
    img.src = coverUrl(tr);
    img.onerror = () => { box.innerHTML = NOTE; };
    box.append(img);
  } else {
    box.innerHTML = NOTE;
  }
  return box;
}

/** Pochette d'une playlist : mosaïque des 4 premières pochettes différentes. */
function playlistArt(box, pl) {
  const covers = [];
  const seen = new Set();
  for (const tr of pl.tracks) {
    if (!tr.cover || seen.has(tr.album || tr.file)) continue;
    seen.add(tr.album || tr.file);
    covers.push(tr);
    if (covers.length === 4) break;
  }
  if (covers.length < 4) return art(box, covers[0]);
  box.innerHTML = "";
  box.classList.add("mosaic");
  covers.forEach(tr => {
    const img = el("img");
    img.alt = "";
    img.loading = "lazy";
    img.src = coverUrl(tr);
    box.append(img);
  });
  return box;
}

// ---------- Bibliothèque ----------
let library = [];
let signature = "";

async function loadLibrary() {
  try {
    const ctrl = new AbortController();
    const timer = setTimeout(() => ctrl.abort(), 8000);
    const r = await fetch("/api/library", { signal: ctrl.signal, cache: "no-store" });
    clearTimeout(timer);
    if (!r.ok) throw new Error(r.status);
    const data = await r.json();
    $("offline").hidden = true;
    const sig = JSON.stringify(data.map(p => [p.name, p.tracks.map(x => x.file + x.size)]));
    if (sig === signature) return;
    signature = sig;
    library = data.map(p => ({
      name: p.name,
      tracks: p.tracks.map(x => ({ ...x, pl: p.name })),
    }));
    render();
  } catch {
    $("offline").hidden = false;
  }
}

function currentPlaylistName() {
  const m = location.hash.match(/^#pl=(.*)$/);
  return m ? decodeURIComponent(m[1]) : null;
}

function render() {
  const name = currentPlaylistName();
  const pl = name != null ? library.find(p => p.name === name) : null;
  $("view-library").hidden = !!pl;
  $("view-playlist").hidden = !pl;
  $("back").hidden = !pl;
  $("top-title").textContent = pl ? pl.name : "Rosewax";
  if (pl) renderPlaylist(pl);
  else renderLibrary();
  markCurrent();
}

function renderLibrary() {
  const grid = $("grid");
  grid.innerHTML = "";
  $("empty").hidden = library.length > 0 || !signature;
  for (const pl of library) {
    const card = el("button", "card");
    card.type = "button";
    card.append(playlistArt(el("div", "art"), pl), el("div", "name", pl.name),
      el("div", "count", t("tracks")(pl.tracks.length)));
    card.onclick = () => { location.hash = "pl=" + enc(pl.name); };
    grid.append(card);
  }
  renderSearch();
}

function trackRow(tr, onPlay, showPlaylist) {
  const li = el("li");
  const b = el("button", "track");
  b.type = "button";
  b.dataset.key = tr.pl + "/" + tr.file;
  const text = el("div", "text");
  text.append(el("div", "t", titleOf(tr)),
    el("div", "a", showPlaylist ? [artistOf(tr), tr.pl].filter(Boolean).join(" · ") : artistOf(tr) || t("unknown")));
  b.append(art(el("div", "art"), tr), text, el("span", "d", tr.duration ? fmt(tr.duration) : ""));
  b.onclick = onPlay;
  li.append(b);
  return li;
}

function renderSearch() {
  const q = $("q").value.trim().toLowerCase();
  const box = $("results");
  box.innerHTML = "";
  box.hidden = !q;
  $("grid").hidden = !!q;
  if (!q) return;
  const hits = [];
  for (const pl of library)
    for (const tr of pl.tracks)
      if ([tr.title, tr.artist, tr.album, tr.name].some(v => v && v.toLowerCase().includes(q))) hits.push(tr);
  box.append(el("h3", null, t("results")));
  if (!hits.length) { box.append(el("p", "empty", t("noresult"))); return; }
  const ol = el("ol", "tracks");
  hits.slice(0, 200).forEach((tr, i) => ol.append(trackRow(tr, () => playList(hits, i), true)));
  box.append(ol);
  markCurrent();
}

function renderPlaylist(pl) {
  playlistArt($("pl-art"), pl);
  $("pl-name").textContent = pl.name;
  const total = pl.tracks.reduce((s, x) => s + (x.duration || 0), 0);
  $("pl-meta").textContent = t("tracks")(pl.tracks.length) + (total ? " · " + fmtLong(total) : "");
  $("pl-play").onclick = () => { setShuffle(false); playList(pl.tracks, 0); };
  $("pl-shuffle").onclick = () => { setShuffle(true); playList(pl.tracks, Math.floor(Math.random() * pl.tracks.length)); };
  const ol = $("pl-tracks");
  ol.innerHTML = "";
  pl.tracks.forEach((tr, i) => ol.append(trackRow(tr, () => playList(pl.tracks, i), false)));
}

function markCurrent() {
  const cur = current();
  const key = cur ? cur.pl + "/" + cur.file : "";
  document.querySelectorAll(".track").forEach(b => b.classList.toggle("current", b.dataset.key === key));
}

// ---------- Lecture ----------
let queue = [];      // titres de la liste en cours
let order = [];      // ordre de lecture (indices dans queue)
let pos = -1;        // position dans order
let shuffle = localStorage.getItem("shuffle") === "1";
let repeat = localStorage.getItem("repeat") || "off"; // off | all | one
let errors = 0;

const current = () => (pos >= 0 ? queue[order[pos]] : null);

function buildOrder(startIdx) {
  order = queue.map((_, i) => i);
  if (shuffle) {
    order.splice(order.indexOf(startIdx), 1);
    for (let i = order.length - 1; i > 0; i--) {
      const j = Math.floor(Math.random() * (i + 1));
      [order[i], order[j]] = [order[j], order[i]];
    }
    order.unshift(startIdx);
    pos = 0;
  } else {
    pos = startIdx;
  }
}

function playList(tracks, idx) {
  queue = tracks.slice();
  buildOrder(idx);
  errors = 0;
  load(true);
}

function load(autoplay) {
  const tr = current();
  if (!tr) return;
  audio.src = trackUrl(tr);
  if (autoplay) audio.play().catch(() => {});
  updateNowPlaying();
}

function next(auto) {
  if (!queue.length) return;
  if (auto && repeat === "one") { audio.currentTime = 0; audio.play(); return; }
  if (pos + 1 < order.length) pos++;
  else if (repeat === "all" || !auto) {
    if (shuffle) buildOrder(order[Math.floor(Math.random() * order.length)]);
    else pos = 0;
  } else { audio.pause(); audio.currentTime = 0; return; }
  load(true);
}

function prev() {
  if (!queue.length) return;
  if (audio.currentTime > 3 || pos === 0) { audio.currentTime = 0; return; }
  pos--;
  load(true);
}

function togglePlay() {
  if (!current()) return;
  audio.paused ? audio.play().catch(() => {}) : audio.pause();
}

function setShuffle(on) {
  if (on === shuffle) return;
  shuffle = on;
  localStorage.setItem("shuffle", on ? "1" : "0");
  if (current()) {
    const idx = order[pos];
    buildOrder(idx);
  }
  updateToggles();
}

function cycleRepeat() {
  repeat = { off: "all", all: "one", one: "off" }[repeat];
  localStorage.setItem("repeat", repeat);
  updateToggles();
}

function updateToggles() {
  $("btn-shuffle").classList.toggle("on", shuffle);
  $("btn-repeat").classList.toggle("on", repeat !== "off");
  $("repeat-one").hidden = repeat !== "one";
}

const ICON_PLAY = '<svg viewBox="0 0 24 24" class="fill"><path d="M8 5v14l11-7z"/></svg>';
const ICON_PAUSE = '<svg viewBox="0 0 24 24" class="fill"><path d="M7 5h4v14H7zM13 5h4v14h-4z"/></svg>';

function updatePlayIcons() {
  const icon = audio.paused ? ICON_PLAY : ICON_PAUSE;
  $("mini-play").innerHTML = icon;
  $("btn-play").innerHTML = icon;
  if ("mediaSession" in navigator) navigator.mediaSession.playbackState = audio.paused ? "paused" : "playing";
}

function updateNowPlaying() {
  const tr = current();
  $("mini").hidden = !tr;
  if (!tr) return;
  $("mini-title").textContent = $("sheet-title").textContent = titleOf(tr);
  $("mini-artist").textContent = $("sheet-artist").textContent = artistOf(tr) || t("unknown");
  $("sheet-pl").textContent = tr.pl;
  art($("mini-art"), tr);
  art($("sheet-art"), tr);
  markCurrent();
  if ("mediaSession" in navigator) {
    navigator.mediaSession.metadata = new MediaMetadata({
      title: titleOf(tr),
      artist: artistOf(tr),
      album: tr.album || tr.pl,
      artwork: tr.cover
        ? [{ src: location.origin + coverUrl(tr), sizes: "512x512", type: "image/jpeg" }]
        : [{ src: location.origin + "/icon-512.png", sizes: "512x512", type: "image/png" }],
    });
  }
}

function updatePosition() {
  const d = audio.duration;
  if (!isFinite(d) || !d) return;
  $("mini-progress").style.width = (audio.currentTime / d * 100) + "%";
  if (!seeking) $("seek").value = Math.round(audio.currentTime / d * 1000);
  $("cur").textContent = fmt(audio.currentTime);
  $("dur").textContent = fmt(d);
}

let seeking = false;
$("seek").addEventListener("input", () => {
  seeking = true;
  if (isFinite(audio.duration)) $("cur").textContent = fmt($("seek").value / 1000 * audio.duration);
});
$("seek").addEventListener("change", () => {
  if (isFinite(audio.duration)) audio.currentTime = $("seek").value / 1000 * audio.duration;
  seeking = false;
});

audio.addEventListener("timeupdate", updatePosition);
audio.addEventListener("loadedmetadata", () => {
  updatePosition();
  errors = 0;
  if ("mediaSession" in navigator && navigator.mediaSession.setPositionState && isFinite(audio.duration)) {
    try { navigator.mediaSession.setPositionState({ duration: audio.duration, position: audio.currentTime, playbackRate: 1 }); } catch {}
  }
});
audio.addEventListener("play", updatePlayIcons);
audio.addEventListener("pause", updatePlayIcons);
audio.addEventListener("ended", () => next(true));
audio.addEventListener("error", () => {
  // Titre supprimé ou PC injoignable : on passe au suivant, sans boucler à l'infini.
  if (!audio.src || ++errors > 3) return;
  setTimeout(() => next(true), 800);
});

if ("mediaSession" in navigator) {
  const ms = navigator.mediaSession;
  const handlers = {
    play: () => audio.play(),
    pause: () => audio.pause(),
    previoustrack: prev,
    nexttrack: () => next(false),
    seekto: d => { if (d.seekTime != null) audio.currentTime = d.seekTime; },
    seekbackward: d => { audio.currentTime = Math.max(0, audio.currentTime - (d.seekOffset || 10)); },
    seekforward: d => { audio.currentTime = Math.min(audio.duration || 0, audio.currentTime + (d.seekOffset || 10)); },
  };
  for (const [action, fn] of Object.entries(handlers)) {
    try { ms.setActionHandler(action, fn); } catch {}
  }
}

// ---------- Plein écran ----------
function openSheet() { $("sheet").hidden = false; document.body.style.overflow = "hidden"; }
function closeSheet() { $("sheet").hidden = true; document.body.style.overflow = ""; }

$("mini-open").onclick = openSheet;
$("sheet-close").onclick = closeSheet;
$("mini-play").onclick = togglePlay;
$("mini-next").onclick = () => next(false);
$("btn-play").onclick = togglePlay;
$("btn-next").onclick = () => next(false);
$("btn-prev").onclick = prev;
$("btn-shuffle").onclick = () => setShuffle(!shuffle);
$("btn-repeat").onclick = cycleRepeat;
$("back").onclick = () => { history.length > 1 ? history.back() : (location.hash = ""); };
$("q").addEventListener("input", renderSearch);
window.addEventListener("hashchange", () => { render(); scrollTo(0, 0); });

// Glisser vers le bas pour fermer le lecteur plein écran
let startY = null;
$("sheet").addEventListener("touchstart", e => { startY = $("sheet").scrollTop <= 0 ? e.touches[0].clientY : null; }, { passive: true });
$("sheet").addEventListener("touchend", e => {
  if (startY != null && e.target.id !== "seek" && e.changedTouches[0].clientY - startY > 90) closeSheet();
  startY = null;
}, { passive: true });

// ---------- Langue ----------
function applyLang() {
  document.documentElement.lang = lang;
  $("lang").textContent = lang === "fr" ? "EN" : "FR";
  $("lang").setAttribute("aria-label", lang === "fr" ? "English" : "Français");
  document.querySelectorAll("[data-i18n]").forEach(e => { e.textContent = t(e.dataset.i18n); });
  document.querySelectorAll("[data-i18n-aria]").forEach(e => e.setAttribute("aria-label", t(e.dataset.i18nAria)));
  document.querySelectorAll("[data-i18n-ph]").forEach(e => { e.placeholder = t(e.dataset.i18nPh); });
  if (signature) render();
  updateNowPlaying();
}
$("lang").onclick = () => {
  lang = lang === "fr" ? "en" : "fr";
  localStorage.setItem("lang", lang);
  applyLang();
};

// ---------- Messages à fermer ----------
document.querySelectorAll("[data-close]").forEach(b => {
  b.onclick = () => {
    $(b.dataset.close).hidden = true;
    localStorage.setItem("hide-" + b.dataset.close, "1");
  };
});
$("install").hidden = !(isIOS && !standalone) || localStorage.getItem("hide-install") === "1";
$("ios-help").hidden = localStorage.getItem("hide-ios-help") === "1";

// ---------- Démarrage ----------
// Les anciennes versions installaient un service worker (sur http://localhost) : on le retire.
if (navigator.serviceWorker) {
  navigator.serviceWorker.getRegistrations().then(rs => rs.forEach(r => r.unregister())).catch(() => {});
}
applyLang();
updateToggles();
updatePlayIcons();
loadLibrary();
setInterval(loadLibrary, 15000);
document.addEventListener("visibilitychange", () => { if (!document.hidden) loadLibrary(); });
