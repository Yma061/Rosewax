import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'sync_service.dart';

// ── Modèles ───────────────────────────────────────────────────────────────────

class Track {
  /// Nom du fichier sans extension (seule info des versions précédentes).
  final String name;

  /// Chemin du fichier sur le téléphone, ou adresse http:// pour un titre
  /// écouté en streaming depuis le PC.
  final String path;
  String? title;
  String? artist;
  String? album;
  double? duration; // secondes
  String? cover;    // chemin local de la pochette, ou adresse http://

  /// Playlist du PC et fichier d'origine : permettent de savoir d'où vient le
  /// titre (et de ne pas le retélécharger s'il a été retiré).
  String? pcPlaylist;
  String? file;

  /// Volume normalisé (tags ReplayGain mesurés par le PC) : gain en dB et crête.
  double? gain;
  double? peak;

  /// Paroles : chemin du fichier .lrc sur le téléphone, ou adresse http://.
  String? lyrics;

  /// Date d'ajout dans la bibliothèque du PC (ms), pour « Ajoutés récemment ».
  int? added;

  Track({
    required this.name,
    required this.path,
    this.title,
    this.artist,
    this.album,
    this.duration,
    this.cover,
    this.pcPlaylist,
    this.file,
    this.gain,
    this.peak,
    this.lyrics,
    this.added,
  });

  bool get isRemote => path.startsWith('http');

  /// Identifiant commun à tous les appareils (« playlist du PC/fichier ») pour
  /// les favoris et les écoutes ; null pour un titre d'origine inconnue.
  String? get statsKey => pcPlaylist != null && file != null ? '$pcPlaylist/$file' : null;

  /// Titre à afficher : le tag du MP3, sinon le nom du fichier nettoyé
  /// (« 03 - Titre - Artiste » → « Titre - Artiste »).
  String get displayTitle =>
      (title?.isNotEmpty ?? false) ? title! : name.replaceFirst(RegExp(r'^\d+\s*-\s*'), '');

  String? get displayArtist => (artist?.isNotEmpty ?? false) ? artist : null;

  bool get hasCover {
    final c = cover;
    if (c == null) return false;
    return c.startsWith('http') || File(c).existsSync();
  }

  Track copy() => Track.fromJson(toJson());

  Map<String, dynamic> toJson() => {
        'name': name,
        'path': path,
        if (title != null) 'title': title,
        if (artist != null) 'artist': artist,
        if (album != null) 'album': album,
        if (duration != null) 'duration': duration,
        if (cover != null) 'cover': cover,
        if (pcPlaylist != null) 'pcPlaylist': pcPlaylist,
        if (file != null) 'file': file,
        if (gain != null) 'gain': gain,
        if (peak != null) 'peak': peak,
        if (lyrics != null) 'lyrics': lyrics,
        if (added != null) 'added': added,
      };

  factory Track.fromJson(Map<String, dynamic> j) {
    final path = j['path'] as String;
    // Anciennes versions : le titre est rangé dans music/<playlist du PC>/<fichier>.
    final parts = path.split('/');
    return Track(
      name: j['name'] as String,
      path: path,
      title: j['title'] as String?,
      artist: j['artist'] as String?,
      album: j['album'] as String?,
      duration: (j['duration'] as num?)?.toDouble(),
      cover: j['cover'] as String?,
      pcPlaylist: j['pcPlaylist'] as String? ?? (parts.length >= 2 ? parts[parts.length - 2] : null),
      file: j['file'] as String? ?? parts.last,
      gain: (j['gain'] as num?)?.toDouble(),
      peak: (j['peak'] as num?)?.toDouble(),
      lyrics: j['lyrics'] as String?,
      added: (j['added'] as num?)?.toInt(),
    );
  }
}

class Playlist {
  String name;
  final List<Track> tracks;

  /// Playlist du PC dont celle-ci est la copie (null : créée sur le téléphone).
  String? pcName;

  /// Fichiers de la playlist du PC retirés sur le téléphone : la synchro ne
  /// les remet pas.
  final Set<String> excluded;

  /// Playlist intelligente (« smart:fav »…), calculée et jamais enregistrée.
  final String? smartId;

  Playlist({required this.name, required this.tracks, this.pcName, Set<String>? excluded, this.smartId})
      : excluded = excluded ?? {};

  bool get isFromPc => pcName != null;

  /// Pochette de la playlist : celle du premier titre qui en a une.
  String? get cover {
    for (final t in tracks) {
      if (t.hasCover) return t.cover;
    }
    return null;
  }

  /// Jusqu'à 4 pochettes différentes, pour une mosaïque.
  List<String> get covers {
    final seen = <String>[];
    for (final t in tracks) {
      if (t.hasCover && !seen.contains(t.cover)) seen.add(t.cover!);
      if (seen.length == 4) break;
    }
    return seen;
  }

  Duration get totalDuration => Duration(
      seconds: tracks.fold<double>(0, (s, t) => s + (t.duration ?? 0)).round());

  Map<String, dynamic> toJson() => {
        'name': name,
        'tracks': tracks.map((t) => t.toJson()).toList(),
        'pcName': pcName,
        if (excluded.isNotEmpty) 'excluded': excluded.toList(),
      };

  factory Playlist.fromJson(Map<String, dynamic> j) => Playlist(
        name: j['name'] as String,
        tracks: (j['tracks'] as List)
            .map((t) => Track.fromJson(t as Map<String, dynamic>))
            .toList(),
        // Anciennes versions : toutes les playlists venaient du PC, sous le même nom.
        pcName: j.containsKey('pcName') ? j['pcName'] as String? : j['name'] as String,
        excluded: {...((j['excluded'] as List?) ?? const []).cast<String>()},
      );
}

enum LoopMode { off, all, one }

/// Favori et écoutes d'un titre. [myPlays] : écoutes sur ce téléphone (envoyées
/// au PC) ; [plays] : total de tous les appareils, connu à la dernière synchro.
class TrackStats {
  bool fav;
  int favAt; // date du dernier changement de favori (ms) : la plus récente l'emporte
  int myPlays;
  int plays;
  int last; // dernière écoute (ms)

  TrackStats({this.fav = false, this.favAt = 0, this.myPlays = 0, this.plays = 0, this.last = 0});

  Map<String, dynamic> toJson() =>
      {'fav': fav, 'favAt': favAt, 'myPlays': myPlays, 'plays': plays, 'last': last};

  factory TrackStats.fromJson(Map<String, dynamic> j) => TrackStats(
        fav: j['fav'] as bool? ?? false,
        favAt: (j['favAt'] as num?)?.toInt() ?? 0,
        myPlays: (j['myPlays'] as num?)?.toInt() ?? 0,
        plays: (j['plays'] as num?)?.toInt() ?? 0,
        last: (j['last'] as num?)?.toInt() ?? 0,
      );
}

// ── Service ───────────────────────────────────────────────────────────────────

class MusicService extends ChangeNotifier {
  final _player = AudioPlayer();
  final _rand = Random();

  List<Playlist> _playlists = [];
  Playlist? _currentPlaylist;
  List<int> _order = [];   // ordre de lecture (indices dans la playlist)
  int _pos = 0;            // position dans _order
  bool _isPlaying = false;
  bool _shuffle = false;
  LoopMode _repeat = LoopMode.off;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  bool _loaded = false;
  Timer? _gcTimer;

  /// Fichiers en cours de copie par une synchro, pas encore rangés dans une
  /// playlist : le nettoyage ne doit pas les effacer.
  final Set<String> pending = {};

  /// Fichiers des titres retirés récemment : gardés un moment pour « Annuler ».
  final Map<String, DateTime> _trash = {};
  static const _trashDelay = Duration(seconds: 30);

  List<Playlist> get playlists => _playlists;
  Playlist? get currentPlaylist => _currentPlaylist;
  bool get isPlaying => _isPlaying;
  bool get shuffle => _shuffle;
  LoopMode get repeat => _repeat;
  Duration get position => _position;
  Duration get duration => _duration;
  bool get loaded => _loaded;

  /// Indice du titre en cours dans la playlist.
  int get currentIndex => _order.isEmpty ? 0 : _order[_pos];

  Track? get currentTrack {
    final pl = _currentPlaylist;
    if (pl == null || pl.tracks.isEmpty || _order.isEmpty) return null;
    final i = _order[_pos];
    return i < pl.tracks.length ? pl.tracks[i] : null;
  }

  MusicService() {
    _init();
  }

  // ── Volume normalisé ─────────────────────────────────────────────────────
  // Tags ReplayGain (référence -18 LUFS) + 4 dB de préampli, comme sur le PC.
  // Titre pas encore analysé : -9 dB, valeur typique d'un morceau récent.
  static const _normalizeKey = 'normalize';
  bool _normalize = true;
  bool get normalize => _normalize;

  Future<void> setNormalize(bool on) async {
    _normalize = on;
    (await SharedPreferences.getInstance()).setBool(_normalizeKey, on);
    await _applyVolume(currentTrack);
    notifyListeners();
  }

  double volumeFor(Track? t) {
    if (!_normalize || t == null) return 1;
    var f = pow(10, ((t.gain ?? -9) + 4) / 20).toDouble();
    if (t.peak != null && t.peak! > 0) f = min(f, 1 / t.peak!);
    return min(1, f);
  }

  Future<void> _applyVolume(Track? t) async {
    try {
      await _player.setVolume(volumeFor(t));
    } catch (_) {}
  }

  // ── Favoris et écoutes ───────────────────────────────────────────────────

  Map<String, TrackStats> _stats = {};
  String deviceId = '';
  bool _counted = false; // écoute du titre en cours déjà comptée

  /// Fichier hors du dossier de musique : le nettoyage ne le touche pas.
  Future<File> get _statsFile async =>
      File('${(await getApplicationDocumentsDirectory()).path}/stats.json');

  Future<void> _loadStats() async {
    final prefs = await SharedPreferences.getInstance();
    deviceId = prefs.getString('device_id') ?? '';
    if (deviceId.isEmpty) {
      deviceId = 'android-${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}${_rand.nextInt(1 << 30).toRadixString(36)}';
      await prefs.setString('device_id', deviceId);
    }
    try {
      final f = await _statsFile;
      if (await f.exists()) {
        final m = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        _stats = m.map((k, v) => MapEntry(k, TrackStats.fromJson(v as Map<String, dynamic>)));
      }
    } catch (_) {}
  }

  Future<void> _saveStats() async {
    try {
      final f = await _statsFile;
      await f.writeAsString(jsonEncode(_stats.map((k, v) => MapEntry(k, v.toJson()))));
    } catch (_) {}
  }

  Timer? _pushTimer;

  /// Envoie les changements au dernier PC connu quelques secondes plus tard
  /// (regroupés) ; s'il n'est pas joignable, ce sera à la prochaine synchro.
  void _pushStatsSoon() {
    _pushTimer?.cancel();
    _pushTimer = Timer(const Duration(seconds: 3), () async {
      final host = await SyncService.lastHost();
      if (host == null) return;
      final sync = SyncService();
      try {
        await sync.syncStats(host, this);
      } finally {
        sync.close();
      }
    });
  }

  TrackStats? statsOf(Track t) => t.statsKey == null ? null : _stats[t.statsKey];
  bool isFav(Track t) => statsOf(t)?.fav ?? false;
  int playsOf(Track t) => statsOf(t)?.plays ?? 0;

  Future<void> toggleFav(Track t) async {
    final key = t.statsKey;
    if (key == null) return;
    final s = _stats.putIfAbsent(key, TrackStats.new);
    s.fav = !s.fav;
    s.favAt = DateTime.now().millisecondsSinceEpoch;
    notifyListeners();
    await _saveStats();
    _pushStatsSoon();
  }

  /// Une écoute compte quand la moitié du titre (ou 4 minutes) a été jouée.
  void _maybeCountPlay() {
    final t = currentTrack;
    if (_counted || t == null || _duration.inMilliseconds <= 0) return;
    final threshold = min(_duration.inMilliseconds ~/ 2, 240000);
    if (_position.inMilliseconds < threshold) return;
    _counted = true;
    final key = t.statsKey;
    if (key == null) return;
    final s = _stats.putIfAbsent(key, TrackStats.new);
    s.myPlays++;
    s.plays++;
    s.last = DateTime.now().millisecondsSinceEpoch;
    _saveStats();
    _pushStatsSoon();
  }

  /// Données à envoyer au PC : favoris et compteur de ce téléphone.
  Map<String, dynamic> statsPayload() => _stats.map((k, s) =>
      MapEntry(k, {'fav': s.fav, 'favAt': s.favAt, 'plays': s.myPlays, 'last': s.last}));

  /// Résultat de la fusion faite par le PC (tous appareils confondus).
  Future<void> applyRemoteStats(Map<String, dynamic> remote) async {
    remote.forEach((key, v) {
      final r = v as Map<String, dynamic>;
      final s = _stats.putIfAbsent(key, TrackStats.new);
      final favAt = (r['favAt'] as num?)?.toInt() ?? 0;
      if (favAt >= s.favAt) {
        s.fav = r['fav'] as bool? ?? false;
        s.favAt = favAt;
      }
      s.plays = max(s.myPlays, (r['plays'] as num?)?.toInt() ?? 0);
      s.last = max(s.last, (r['last'] as num?)?.toInt() ?? 0);
    });
    // Rien d'utile à garder pour un titre jamais écouté ni aimé.
    _stats.removeWhere((_, s) => !s.fav && s.plays == 0 && s.myPlays == 0 && s.favAt == 0);
    notifyListeners();
    await _saveStats();
  }

  Future<void> _init() async {
    _normalize = (await SharedPreferences.getInstance()).getBool(_normalizeKey) ?? true;
    await _loadStats();
    await _loadPlaylists();
    // Rattrape les fichiers devenus inutiles lors des utilisations précédentes.
    Future.delayed(const Duration(seconds: 20), collectGarbage);
    _player.onPositionChanged.listen((p) {
      _position = p;
      _maybeCountPlay();
      notifyListeners();
    });
    _player.onDurationChanged.listen((d) {
      _duration = d;
      notifyListeners();
    });
    _player.onPlayerComplete.listen((_) => _onComplete());
    _player.onPlayerStateChanged.listen((s) {
      _isPlaying = s == PlayerState.playing;
      notifyListeners();
    });
  }

  // ── Stockage ─────────────────────────────────────────────────────────────

  Future<Directory> get musicDir async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/music');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<File> get _metaFile async => File('${(await musicDir).path}/playlists.json');

  /// Dossier de la musique (connu une fois la bibliothèque chargée).
  String musicRoot = '';

  Future<void> _loadPlaylists() async {
    musicRoot = (await musicDir).path;
    try {
      final f = await _metaFile;
      if (await f.exists()) {
        final list = jsonDecode(await f.readAsString()) as List;
        _playlists = list.map((e) => Playlist.fromJson(e as Map<String, dynamic>)).toList();
      }
    } catch (_) {}
    _loaded = true;
    notifyListeners();
  }

  Future<void> save() async {
    final f = await _metaFile;
    await f.writeAsString(jsonEncode(_playlists.map((p) => p.toJson()).toList()));
  }

  Playlist? playlistNamed(String name) {
    for (final p in _playlists) {
      if (p.name == name) return p;
    }
    return null;
  }

  /// Copie sur le téléphone de la playlist [pcName] du PC, s'il y en a une.
  Playlist? mirrorOf(String pcName) {
    for (final p in _playlists) {
      if (p.pcName == pcName) return p;
    }
    return null;
  }

  /// Nom libre : « Ma playlist », sinon « Ma playlist (2) »…
  String uniqueName(String base, {Playlist? except}) {
    base = base.trim().isEmpty ? 'Playlist' : base.trim();
    bool taken(String n) => _playlists.any((p) => p.name == n && !identical(p, except));
    if (!taken(base)) return base;
    for (var i = 2;; i++) {
      if (!taken('$base ($i)')) return '$base ($i)';
    }
  }

  /// Tous les titres présents sur le téléphone, sans doublon (même fichier).
  List<Track> get allTracks {
    final seen = <String>{};
    return [
      for (final p in _playlists)
        for (final t in p.tracks)
          if (seen.add(t.path)) t,
    ];
  }

  // ── Modifications des playlists ──────────────────────────────────────────

  Future<Playlist> createPlaylist(String name) async {
    final pl = Playlist(name: uniqueName(name), tracks: []);
    _playlists.add(pl);
    await save();
    notifyListeners();
    return pl;
  }

  /// Copie d'une playlist du PC (créée à la première synchro).
  Playlist mirrorFor(String pcName) {
    final existing = mirrorOf(pcName);
    if (existing != null) return existing;
    final pl = Playlist(name: uniqueName(pcName), tracks: [], pcName: pcName);
    _playlists.add(pl);
    notifyListeners();
    return pl;
  }

  Future<void> renamePlaylist(Playlist pl, String name) async {
    pl.name = uniqueName(name, except: pl);
    await save();
    notifyListeners();
  }

  /// Ajoute un titre à une playlist, ou met à jour ses infos s'il y est déjà.
  /// [save] à false permet d'enregistrer une seule fois à la fin d'une synchro.
  Future<void> upsertTrack(Playlist pl, Track track, {bool persist = true}) async {
    final i = pl.tracks.indexWhere((t) => t.path == track.path);
    if (i == -1) {
      pl.tracks.add(track);
      _remapOrder(pl);
    } else {
      pl.tracks[i] = track;
    }
    if (track.pcPlaylist == pl.pcName && track.file != null) pl.excluded.remove(track.file);
    if (persist) await save();
    notifyListeners();
  }

  /// Ajoute des titres déjà présents sur le téléphone (aucune place en plus).
  Future<int> addTracks(Playlist pl, Iterable<Track> tracks) async {
    var n = 0;
    for (final t in tracks) {
      if (pl.tracks.any((x) => x.path == t.path)) continue;
      pl.tracks.add(t.copy());
      if (t.pcPlaylist == pl.pcName && t.file != null) pl.excluded.remove(t.file);
      n++;
    }
    _remapOrder(pl);
    await save();
    notifyListeners();
    return n;
  }

  /// Retire le titre [index] de la playlist. Le fichier est effacé quelques
  /// secondes plus tard s'il n'est plus dans aucune playlist (le temps
  /// d'« Annuler »). Un titre venu du PC n'est plus remis par la synchro.
  Future<Track> removeTrack(Playlist pl, int index) async {
    final playingIt = identical(pl, _currentPlaylist) && currentIndex == index;
    final t = pl.tracks.removeAt(index);
    final now = DateTime.now();
    _trash[t.path] = now;
    if (t.cover != null) _trash[t.cover!] = now;
    if (t.lyrics != null) _trash[t.lyrics!] = now;
    if (pl.isFromPc && t.pcPlaylist == pl.pcName && t.file != null) pl.excluded.add(t.file!);
    if (playingIt) {
      await _player.stop();
      _position = Duration.zero;
    }
    _remapOrder(pl, removedIndex: index);
    await save();
    notifyListeners();
    _scheduleGc();
    return t;
  }

  Future<void> undoRemove(Playlist pl, int index, Track t) async {
    _trash.remove(t.path);
    if (t.cover != null) _trash.remove(t.cover);
    if (t.lyrics != null) _trash.remove(t.lyrics);
    pl.tracks.insert(index.clamp(0, pl.tracks.length), t);
    if (t.pcPlaylist == pl.pcName && t.file != null) pl.excluded.remove(t.file);
    _remapOrder(pl);
    await save();
    notifyListeners();
  }

  Future<void> moveTrack(Playlist pl, int from, int to) async {
    if (to > from) to--;
    if (from == to) return;
    final t = pl.tracks.removeAt(from);
    pl.tracks.insert(to, t);
    _remapOrder(pl);
    await save();
    notifyListeners();
  }

  Future<void> deletePlaylist(Playlist pl) async {
    if (identical(_currentPlaylist, pl)) {
      await _player.stop();
      _currentPlaylist = null;
      _order = [];
      _pos = 0;
    }
    _playlists.remove(pl);
    await save();
    notifyListeners();
    await collectGarbage();
  }

  void _scheduleGc() {
    _gcTimer?.cancel();
    _gcTimer = Timer(_trashDelay + const Duration(seconds: 2), collectGarbage);
  }

  /// Efface les fichiers (titres, pochettes) qui ne sont plus dans aucune
  /// playlist : c'est ce qui libère la place.
  Future<void> collectGarbage() async {
    final keep = <String>{};
    for (final p in _playlists) {
      for (final t in p.tracks) {
        keep.add(t.path);
        if (t.cover != null) keep.add(t.cover!);
        if (t.lyrics != null) keep.add(t.lyrics!);
      }
    }
    final cur = currentTrack;
    if (cur != null) keep.add(cur.path);
    final now = DateTime.now();
    _trash.removeWhere((_, at) => now.difference(at) > _trashDelay);
    keep.addAll(_trash.keys);
    try {
      final root = await musicDir;
      final dirs = <Directory>[];
      await for (final e in root.list(recursive: true)) {
        if (e is Directory) {
          dirs.add(e);
        } else if (e is File &&
            !e.path.endsWith('playlists.json') &&
            !e.path.endsWith('.part') && // téléchargement en cours
            !keep.contains(e.path) &&
            !pending.contains(e.path)) {
          await e.delete();
        }
      }
      // Dossiers vides, du plus profond au moins profond.
      dirs.sort((a, b) => b.path.length.compareTo(a.path.length));
      for (final d in dirs) {
        if (await d.exists() && await d.list().isEmpty) await d.delete();
      }
    } catch (_) {}
  }

  /// Place occupée par la musique sur le téléphone, en octets.
  Future<int> storageUsed() async {
    var total = 0;
    try {
      await for (final e in (await musicDir).list(recursive: true)) {
        if (e is File) total += await e.length();
      }
    } catch (_) {}
    return total;
  }

  // ── Lecture ───────────────────────────────────────────────────────────────

  List<int> _buildOrder(int length, int first) {
    if (length == 0) return [];
    final rest = [for (var i = 0; i < length; i++) if (i != first) i];
    if (_shuffle) rest.shuffle(_rand);
    return _shuffle ? [first, ...rest] : List.generate(length, (i) => i);
  }

  /// Après une modification de la playlist en cours de lecture : recalcule
  /// l'ordre de lecture en gardant le titre en cours.
  void _remapOrder(Playlist pl, {int? removedIndex}) {
    if (!identical(pl, _currentPlaylist)) return;
    if (pl.tracks.isEmpty) {
      _order = [];
      _pos = 0;
      return;
    }
    // Le titre en cours, retrouvé par son chemin ; s'il a été retiré, celui
    // qui a pris sa place.
    var keep = _lastPath == null ? -1 : pl.tracks.indexWhere((t) => t.path == _lastPath);
    if (keep == -1) keep = (removedIndex ?? 0).clamp(0, pl.tracks.length - 1);
    _order = _buildOrder(pl.tracks.length, keep);
    _pos = _shuffle ? 0 : keep;
  }

  String? _lastPath;

  /// Lance [playlist] au titre [index]. [shuffle] force le mode aléatoire
  /// (bouton « Aléatoire ») et part d'un titre au hasard si [index] est nul.
  /// La playlist peut être une liste de titres du PC (streaming).
  Future<void> playPlaylist(Playlist playlist, {int? index, bool? shuffle}) async {
    if (playlist.tracks.isEmpty) return;
    if (shuffle != null) _shuffle = shuffle;
    final first = index ?? (_shuffle ? _rand.nextInt(playlist.tracks.length) : 0);
    _currentPlaylist = playlist;
    _order = _buildOrder(playlist.tracks.length, first);
    _pos = _shuffle ? 0 : first;
    await _playCurrentTrack();
  }

  Future<void> _playCurrentTrack() async {
    final track = currentTrack;
    if (track == null) return;
    _lastPath = track.path;
    _counted = false;
    _position = Duration.zero;
    _duration = Duration(milliseconds: ((track.duration ?? 0) * 1000).round());
    notifyListeners();
    // URI file:// : évite les soucis de DeviceFileSource sur Android 9.
    await _player.play(UrlSource(track.isRemote ? track.path : 'file://${track.path}'),
        volume: volumeFor(track));
  }

  Future<void> playPause() async {
    if (_isPlaying) {
      await _player.pause();
    } else if (currentTrack != null) {
      if (_position == Duration.zero) {
        await _playCurrentTrack();
      } else {
        await _player.resume();
      }
    }
  }

  Future<void> _onComplete() async {
    if (_repeat == LoopMode.one) {
      await _playCurrentTrack();
    } else {
      await playNext(auto: true);
    }
  }

  Future<void> playNext({bool auto = false}) async {
    if (_currentPlaylist == null || _order.isEmpty) return;
    if (_pos < _order.length - 1) {
      _pos++;
      await _playCurrentTrack();
    } else if (_repeat != LoopMode.off || !auto) {
      // Fin de playlist : on reboucle (nouveau tirage en aléatoire).
      if (_shuffle) _order = _buildOrder(_order.length, _rand.nextInt(_order.length));
      _pos = 0;
      if (_repeat == LoopMode.off) {
        await _player.stop();
        _position = Duration.zero;
        notifyListeners();
      } else {
        await _playCurrentTrack();
      }
    } else {
      await _player.stop();
      _pos = 0;
      _position = Duration.zero;
      _isPlaying = false;
      notifyListeners();
    }
  }

  Future<void> playPrev() async {
    if (_currentPlaylist == null) return;
    if (_position.inSeconds > 3 || _pos == 0) {
      await _player.seek(Duration.zero);
    } else {
      _pos--;
      await _playCurrentTrack();
    }
  }

  Future<void> seekTo(Duration position) => _player.seek(position);

  void toggleShuffle() {
    _shuffle = !_shuffle;
    if (_currentPlaylist != null && _order.isNotEmpty) {
      final current = _order[_pos];
      _order = _buildOrder(_currentPlaylist!.tracks.length, current);
      _pos = _shuffle ? 0 : current;
    }
    notifyListeners();
  }

  void cycleRepeat() {
    _repeat = LoopMode.values[(_repeat.index + 1) % LoopMode.values.length];
    notifyListeners();
  }

  @override
  void dispose() {
    _gcTimer?.cancel();
    _pushTimer?.cancel();
    _player.dispose();
    super.dispose();
  }
}
