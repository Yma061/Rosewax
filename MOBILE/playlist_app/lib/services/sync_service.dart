import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:multicast_dns/multicast_dns.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'music_service.dart';

class RemotePlaylist {
  final String name;
  final List<RemoteTrack> tracks;
  RemotePlaylist({required this.name, required this.tracks});
  factory RemotePlaylist.fromJson(Map<String, dynamic> j) => RemotePlaylist(
        name: j['name'] as String,
        tracks: (j['tracks'] as List)
            .map((t) => RemoteTrack.fromJson(t as Map<String, dynamic>))
            .toList(),
      );
}

class RemoteTrack {
  final String name;
  final String file;
  final int size;
  final String? title, artist, album;
  final double? duration;
  final bool cover;
  final double? gain, peak;
  final int? added; // date d'ajout sur le PC (ms)

  /// « synced », « plain » (paroles disponibles), « none » ou « todo ».
  final String lyrics;
  bool get hasLyrics => lyrics == 'synced' || lyrics == 'plain';

  RemoteTrack({
    required this.name,
    required this.file,
    required this.size,
    this.title,
    this.artist,
    this.album,
    this.duration,
    this.cover = false,
    this.gain,
    this.peak,
    this.lyrics = 'todo',
    this.added,
  });

  factory RemoteTrack.fromJson(Map<String, dynamic> j) => RemoteTrack(
        name: j['name'] as String,
        file: j['file'] as String,
        size: j['size'] as int? ?? 0,
        title: j['title'] as String?,
        artist: j['artist'] as String?,
        album: j['album'] as String?,
        duration: (j['duration'] as num?)?.toDouble(),
        cover: j['cover'] as bool? ?? false,
        gain: (j['gain'] as num?)?.toDouble(),
        peak: (j['peak'] as num?)?.toDouble(),
        lyrics: j['lyrics'] as String? ?? 'todo',
        added: (j['added'] as num?)?.toInt(),
      );

  /// Taille sur le téléphone à la qualité [kbps] (0 : fichier d'origine).
  /// Le PC ne réencode que les titres plus lourds que la qualité demandée.
  int sizeAt(int kbps) {
    final d = duration ?? 0;
    if (kbps == 0 || d <= 0 || size <= 0) return size;
    final original = size * 8 / d; // bit/s, pochette comprise
    final target = kbps * 1000;
    if (original <= target * 1.1) return size;
    return (size * target / original).round();
  }
}

class SyncProgress {
  final int done, total;
  final String current;
  final bool failed;
  const SyncProgress(this.done, this.total, this.current, {this.failed = false});
}

class SyncDone {
  final int saved, skipped, failed;
  const SyncDone(this.saved, this.skipped, this.failed);
}

class SyncService {
  static const _hostKey = 'last_host';
  bool _cancelled = false;
  final _client = http.Client();

  void cancel() => _cancelled = true;
  void close() => _client.close();

  static Future<String?> lastHost() async =>
      (await SharedPreferences.getInstance()).getString(_hostKey);

  static Future<void> saveHost(String host) async =>
      (await SharedPreferences.getInstance()).setString(_hostKey, host);

  // ── Découverte mDNS ──────────────────────────────────────────────────────

  Future<String?> discoverDesktop({Duration timeout = const Duration(seconds: 5)}) async {
    final client = MDnsClient();
    try {
      await client.start();
      await for (final PtrResourceRecord ptr in client
          .lookup<PtrResourceRecord>(ResourceRecordQuery.serverPointer('_playlist._tcp'))
          .timeout(timeout, onTimeout: (s) => s.close())) {
        await for (final SrvResourceRecord srv in client
            .lookup<SrvResourceRecord>(ResourceRecordQuery.service(ptr.domainName))
            .timeout(const Duration(seconds: 2), onTimeout: (s) => s.close())) {
          await for (final IPAddressResourceRecord ip in client
              .lookup<IPAddressResourceRecord>(ResourceRecordQuery.addressIPv4(srv.target))
              .timeout(const Duration(seconds: 2), onTimeout: (s) => s.close())) {
            return '${ip.address.address}:${srv.port}';
          }
        }
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      client.stop();
    }
  }

  /// Dernier PC connu s'il répond, sinon recherche sur le Wi-Fi.
  Future<(String, List<RemotePlaylist>)?> connect() async {
    final last = await lastHost();
    if (last != null) {
      try {
        return (last, await fetchLibrary(last));
      } catch (_) {}
    }
    final found = await discoverDesktop();
    if (found == null) return null;
    final lib = await fetchLibrary(found);
    await saveHost(found);
    return (found, lib);
  }

  // ── Bibliothèque distante ─────────────────────────────────────────────────

  Future<List<RemotePlaylist>> fetchLibrary(String host) async {
    final resp = await _client
        .get(Uri.parse('http://$host/api/library'))
        .timeout(const Duration(seconds: 8));
    if (resp.statusCode != 200) throw Exception('HTTP ${resp.statusCode}');
    final list = jsonDecode(utf8.decode(resp.bodyBytes)) as List;
    return list.map((e) => RemotePlaylist.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// Envoie au PC les favoris et écoutes du téléphone, et récupère ceux de
  /// tous les appareils. Sans effet (silencieux) si le PC est trop ancien.
  Future<void> syncStats(String host, MusicService music) async {
    try {
      final resp = await _client
          .post(Uri.parse('http://$host/api/stats/sync'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({'device': music.deviceId, 'stats': music.statsPayload()}))
          .timeout(const Duration(seconds: 10));
      if (resp.statusCode != 200) return;
      await music.applyRemoteStats(jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>);
    } catch (_) {}
  }

  static String _enc(String s) => Uri.encodeComponent(s);

  static String trackUrl(String host, String playlist, String file, {int kbps = 0}) =>
      'http://$host/music/${_enc(playlist)}/${_enc(file)}${kbps > 0 ? '?kbps=$kbps' : ''}';

  static String coverUrl(String host, String playlist, String file) =>
      'http://$host/api/cover/${_enc(playlist)}/${_enc(file)}';

  static String lyricsUrl(String host, String playlist, String file) =>
      'http://$host/api/lyrics/${_enc(playlist)}/${_enc(file)}';

  /// Fichier .lrc à côté du MP3 sur le téléphone.
  static String lyricsPath(String mp3Path) =>
      '${mp3Path.replaceFirst(RegExp(r'\.mp3$', caseSensitive: false), '')}.lrc';

  /// Chemin local d'un titre : `music/<playlist du PC>/<fichier>`.
  static String localPath(Directory musicDir, String pcPlaylist, String file) =>
      '${musicDir.path}/$pcPlaylist/$file';

  /// Playlist du PC à écouter en streaming (rien n'est copié).
  static Playlist streamable(String host, RemotePlaylist pl) => Playlist(
        name: pl.name,
        tracks: [
          for (final t in pl.tracks)
            Track(
              name: t.name,
              path: trackUrl(host, pl.name, t.file),
              title: t.title,
              artist: t.artist,
              album: t.album,
              duration: t.duration,
              cover: t.cover ? coverUrl(host, pl.name, t.file) : null,
              pcPlaylist: pl.name,
              file: t.file,
              gain: t.gain,
              peak: t.peak,
              lyrics: t.hasLyrics ? lyricsUrl(host, pl.name, t.file) : null,
              added: t.added,
            ),
        ],
      );

  // ── Synchronisation ───────────────────────────────────────────────────────

  /// Copie des titres de la playlist [remote] du PC sur le téléphone.
  ///
  /// - Sans [only] : synchro de toute la playlist dans sa copie sur le
  ///   téléphone, sauf les titres qu'on y a retirés.
  /// - Avec [only] (noms de fichiers) et [into] : ajoute ces titres à la
  ///   playlist [into] du téléphone (n'importe laquelle).
  ///
  /// Un titre déjà présent n'est pas retéléchargé ; les infos (titre,
  /// artiste, pochette) sont mises à jour.
  Stream<Object> syncPlaylist({
    required String host,
    required RemotePlaylist remote,
    required MusicService music,
    int kbps = 0,
    Set<String>? only,
    Playlist? into,
  }) async* {
    _cancelled = false;
    final target = into ?? music.mirrorFor(remote.name);
    final todo = remote.tracks
        .where((t) => only != null ? only.contains(t.file) : !target.excluded.contains(t.file))
        .toList();
    final total = todo.length;
    final root = await music.musicDir;
    final coverDir = Directory('${root.path}/${remote.name}/.covers');
    await coverDir.create(recursive: true);
    var saved = 0, skipped = 0, failed = 0;

    for (var i = 0; i < total; i++) {
      if (_cancelled) break;
      final t = todo[i];
      final label = t.artist != null && t.title != null ? '${t.title} · ${t.artist}' : t.name;
      yield SyncProgress(i, total, label);

      final path = localPath(root, remote.name, t.file);
      final coverFile = '${coverDir.path}/${t.file}.jpg';
      final lyricsFile = lyricsPath(path);
      final file = File(path);
      music.pending.addAll([path, coverFile, lyricsFile]);
      try {
        // Les téléchargements passent par un fichier .part renommé à la fin :
        // un fichier présent est forcément complet.
        if (await file.exists()) {
          skipped++;
        } else {
          await _download(trackUrl(host, remote.name, t.file, kbps: kbps), file);
          saved++;
        }

        String? coverPath;
        if (t.cover) {
          final c = File(coverFile);
          if (!await c.exists()) {
            try {
              await _download(coverUrl(host, remote.name, t.file), c);
            } catch (_) {}
          }
          if (await c.exists()) coverPath = c.path;
        }

        // Paroles : aussi pour un titre déjà copié (analysé depuis sur le PC).
        String? lyricsLocal;
        if (t.hasLyrics) {
          final l = File(lyricsFile);
          if (!await l.exists()) {
            try {
              await _download(lyricsUrl(host, remote.name, t.file), l);
            } catch (_) {}
          }
          if (await l.exists()) lyricsLocal = l.path;
        }

        await music.upsertTrack(
          target,
          Track(
            name: t.name,
            path: path,
            title: t.title,
            artist: t.artist,
            album: t.album,
            duration: t.duration,
            cover: coverPath,
            pcPlaylist: remote.name,
            file: t.file,
            gain: t.gain,
            peak: t.peak,
            lyrics: lyricsLocal,
            added: t.added,
          ),
          persist: false,
        );
      } catch (e) {
        failed++;
        yield SyncProgress(i + 1, total, t.name, failed: true);
      } finally {
        music.pending.removeAll([path, coverFile, lyricsFile]);
      }
    }

    await music.save();
    yield SyncProgress(total, total, '');
    yield SyncDone(saved, skipped, failed);
  }

  /// Écrit la réponse directement dans un fichier .part, renommé à la fin :
  /// un titre interrompu n'est jamais pris pour un titre complet.
  Future<void> _download(String url, File dest) async {
    final resp = await _client
        .send(http.Request('GET', Uri.parse(url)))
        // Le PC peut mettre quelques secondes à préparer une version allégée.
        .timeout(const Duration(seconds: 90));
    if (resp.statusCode != 200) {
      await resp.stream.drain<void>();
      throw HttpException('HTTP ${resp.statusCode}');
    }
    await dest.parent.create(recursive: true);
    final part = File('${dest.path}.part');
    final sink = part.openWrite();
    try {
      await sink.addStream(resp.stream.timeout(const Duration(seconds: 60)));
    } finally {
      await sink.close();
    }
    await part.rename(dest.path);
  }
}
