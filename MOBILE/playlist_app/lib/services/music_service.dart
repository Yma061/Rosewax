import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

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
  });

  bool get isRemote => path.startsWith('http');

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

  Playlist({required this.name, required this.tracks, this.pcName, Set<String>? excluded})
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

  Future<void> _init() async {
    await _loadPlaylists();
    // Rattrape les fichiers devenus inutiles lors des utilisations précédentes.
    Future.delayed(const Duration(seconds: 20), collectGarbage);
    _player.onPositionChanged.listen((p) {
      _position = p;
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
    _position = Duration.zero;
    _duration = Duration(milliseconds: ((track.duration ?? 0) * 1000).round());
    notifyListeners();
    // URI file:// : évite les soucis de DeviceFileSource sur Android 9.
    await _player.play(UrlSource(track.isRemote ? track.path : 'file://${track.path}'));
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
    _player.dispose();
    super.dispose();
  }
}
