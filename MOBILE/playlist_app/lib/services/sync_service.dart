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

  RemoteTrack({
    required this.name,
    required this.file,
    required this.size,
    this.title,
    this.artist,
    this.album,
    this.duration,
    this.cover = false,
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
      );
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

  // ── Bibliothèque distante ─────────────────────────────────────────────────

  Future<List<RemotePlaylist>> fetchLibrary(String host) async {
    final resp = await _client
        .get(Uri.parse('http://$host/api/library'))
        .timeout(const Duration(seconds: 8));
    if (resp.statusCode != 200) throw Exception('HTTP ${resp.statusCode}');
    final list = jsonDecode(utf8.decode(resp.bodyBytes)) as List;
    return list.map((e) => RemotePlaylist.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// Chemin local d'un titre (même règle que la synchro).
  static String localPath(Directory musicDir, String playlist, String file) =>
      '${musicDir.path}/$playlist/$file';

  // ── Synchronisation ───────────────────────────────────────────────────────

  /// Télécharge les titres absents (ou incomplets) du téléphone, et met à jour
  /// titre, artiste et pochette de tous les titres de la playlist.
  Stream<Object> syncPlaylist({
    required String host,
    required RemotePlaylist playlist,
    required MusicService music,
  }) async* {
    _cancelled = false;
    final total = playlist.tracks.length;
    final root = await music.musicDir;
    final plDir = Directory('${root.path}/${playlist.name}');
    final coverDir = Directory('${plDir.path}/.covers');
    await coverDir.create(recursive: true);
    var saved = 0, skipped = 0, failed = 0;
    final base = 'http://$host';
    String enc(String s) => Uri.encodeComponent(s);

    for (var i = 0; i < total; i++) {
      if (_cancelled) break;
      final t = playlist.tracks[i];
      final label = t.artist != null && t.title != null ? '${t.title} · ${t.artist}' : t.name;
      yield SyncProgress(i, total, label);

      final path = localPath(root, playlist.name, t.file);
      final file = File(path);
      try {
        if (await file.exists() && await file.length() == t.size) {
          skipped++;
        } else {
          await _download('$base/music/${enc(playlist.name)}/${enc(t.file)}', file);
          saved++;
        }

        String? coverPath;
        if (t.cover) {
          final c = File('${coverDir.path}/${t.file}.jpg');
          if (!await c.exists()) {
            try {
              await _download('$base/api/cover/${enc(playlist.name)}/${enc(t.file)}', c);
            } catch (_) {}
          }
          if (await c.exists()) coverPath = c.path;
        }

        await music.upsertTrack(
          playlist.name,
          Track(
            name: t.name,
            path: path,
            title: t.title,
            artist: t.artist,
            album: t.album,
            duration: t.duration,
            cover: coverPath,
          ),
          save: false,
        );
      } catch (e) {
        failed++;
        yield SyncProgress(i + 1, total, t.name, failed: true);
      }
    }

    await music.reorder(
        playlist.name, [for (final t in playlist.tracks) localPath(root, playlist.name, t.file)]);
    yield SyncProgress(total, total, '');
    yield SyncDone(saved, skipped, failed);
  }

  /// Écrit la réponse directement dans un fichier .part, renommé à la fin :
  /// un titre interrompu n'est jamais pris pour un titre complet.
  Future<void> _download(String url, File dest) async {
    final resp = await _client
        .send(http.Request('GET', Uri.parse(url)))
        .timeout(const Duration(seconds: 30));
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
