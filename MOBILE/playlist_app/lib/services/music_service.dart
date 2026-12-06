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
  final String path;
  String? title;
  String? artist;
  String? album;
  double? duration; // secondes
  String? cover;    // chemin local de la pochette (jpg)

  Track({
    required this.name,
    required this.path,
    this.title,
    this.artist,
    this.album,
    this.duration,
    this.cover,
  });

  /// Titre à afficher : le tag du MP3, sinon le nom du fichier nettoyé
  /// (« 03 - Titre - Artiste » → « Titre - Artiste »).
  String get displayTitle =>
      (title?.isNotEmpty ?? false) ? title! : name.replaceFirst(RegExp(r'^\d+\s*-\s*'), '');

  String? get displayArtist => (artist?.isNotEmpty ?? false) ? artist : null;

  bool get hasCover => cover != null && File(cover!).existsSync();

  Map<String, dynamic> toJson() => {
        'name': name,
        'path': path,
        if (title != null) 'title': title,
        if (artist != null) 'artist': artist,
        if (album != null) 'album': album,
        if (duration != null) 'duration': duration,
        if (cover != null) 'cover': cover,
      };

  factory Track.fromJson(Map<String, dynamic> j) => Track(
        name: j['name'] as String,
        path: j['path'] as String,
        title: j['title'] as String?,
        artist: j['artist'] as String?,
        album: j['album'] as String?,
        duration: (j['duration'] as num?)?.toDouble(),
        cover: j['cover'] as String?,
      );
}

class Playlist {
  final String name;
  final List<Track> tracks;

  Playlist({required this.name, required this.tracks});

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
      };

  factory Playlist.fromJson(Map<String, dynamic> j) => Playlist(
        name: j['name'] as String,
        tracks: (j['tracks'] as List)
            .map((t) => Track.fromJson(t as Map<String, dynamic>))
            .toList(),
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

  Future<void> _loadPlaylists() async {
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

  Future<void> _savePlaylists() async {
    final f = await _metaFile;
    await f.writeAsString(jsonEncode(_playlists.map((p) => p.toJson()).toList()));
  }

  Playlist? playlistNamed(String name) {
    for (final p in _playlists) {
      if (p.name == name) return p;
    }
    return null;
  }

  /// Ajoute un titre à une playlist, ou met à jour ses infos s'il y est déjà.
  /// [save] à false permet d'enregistrer une seule fois à la fin d'une synchro.
  Future<void> upsertTrack(String playlistName, Track track, {bool save = true}) async {
    var pl = playlistNamed(playlistName);
    if (pl == null) {
      pl = Playlist(name: playlistName, tracks: []);
      _playlists.add(pl);
    }
    final i = pl.tracks.indexWhere((t) => t.path == track.path);
    if (i == -1) {
      pl.tracks.add(track);
    } else {
      pl.tracks[i] = track;
    }
    if (save) await _savePlaylists();
    notifyListeners();
  }

  /// Remet les titres dans l'ordre de l'ordinateur (ordre des fichiers).
  Future<void> reorder(String playlistName, List<String> paths) async {
    final pl = playlistNamed(playlistName);
    if (pl == null) return;
    pl.tracks.sort((a, b) {
      final ia = paths.indexOf(a.path), ib = paths.indexOf(b.path);
      return (ia == -1 ? 1 << 30 : ia).compareTo(ib == -1 ? 1 << 30 : ib);
    });
    await _savePlaylists();
    notifyListeners();
  }

  Future<void> deletePlaylist(String name) async {
    if (_currentPlaylist?.name == name) {
      await _player.stop();
      _currentPlaylist = null;
      _order = [];
      _pos = 0;
    }
    _playlists.removeWhere((p) => p.name == name);
    final plDir = Directory('${(await musicDir).path}/$name');
    if (await plDir.exists()) await plDir.delete(recursive: true);
    await _savePlaylists();
    notifyListeners();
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
    final rest = [for (var i = 0; i < length; i++) if (i != first) i];
    if (_shuffle) rest.shuffle(_rand);
    return _shuffle ? [first, ...rest] : List.generate(length, (i) => i);
  }

  /// Lance [playlist] au titre [index]. [shuffle] force le mode aléatoire
  /// (bouton « Aléatoire ») et part d'un titre au hasard si [index] est nul.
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
    _position = Duration.zero;
    _duration = Duration(milliseconds: ((track.duration ?? 0) * 1000).round());
    notifyListeners();
    // URI file:// : évite les soucis de DeviceFileSource sur Android 9.
    await _player.play(UrlSource('file://${track.path}'));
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
    _player.dispose();
    super.dispose();
  }
}
