import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../l10n/app_localizations.dart';
import '../services/music_service.dart';
import '../services/sync_service.dart';
import '../theme/app_theme.dart';

enum _Conn { idle, searching, connected, failed }

/// Onglet Synchro : trouve l'ordinateur (dernière adresse connue, puis mDNS),
/// liste ses playlists et récupère celles choisies.
class SyncPage extends StatefulWidget {
  const SyncPage({super.key});

  @override
  State<SyncPage> createState() => _SyncPageState();
}

class _SyncPageState extends State<SyncPage> {
  final _sync = SyncService();
  final _ipCtrl = TextEditingController();

  _Conn _conn = _Conn.idle;
  String? _host;
  String? _error;
  bool _manual = false;

  List<RemotePlaylist> _remote = [];
  final Set<String> _selected = {};
  Map<String, int> _onPhone = {}; // playlist → nombre de titres déjà présents

  bool _syncing = false;
  int _done = 0, _total = 0;
  String _current = '';
  (int, int, int)? _summary; // nouveaux, déjà présents, échecs
  final List<String> _failures = [];

  @override
  void initState() {
    super.initState();
    _autoConnect();
  }

  @override
  void dispose() {
    _sync.cancel();
    _sync.close();
    _ipCtrl.dispose();
    super.dispose();
  }

  // ── Connexion ─────────────────────────────────────────────────────────────

  Future<void> _autoConnect() async {
    setState(() {
      _conn = _Conn.searching;
      _error = null;
    });
    final last = await SyncService.lastHost();
    if (last != null && await _connectTo(last, quiet: true)) return;
    final found = await _sync.discoverDesktop();
    if (!mounted) return;
    if (found != null && await _connectTo(found)) return;
    if (!mounted) return;
    setState(() {
      _conn = _Conn.failed;
      _error ??= context.read<AppLocalizations>().t('sync_not_found');
      if (last != null && _ipCtrl.text.isEmpty) _ipCtrl.text = last;
    });
  }

  Future<void> _connectManual() async {
    var ip = _ipCtrl.text.trim().replaceFirst(RegExp(r'^https?://'), '');
    if (ip.endsWith('/')) ip = ip.substring(0, ip.length - 1);
    if (ip.isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _conn = _Conn.searching;
      _error = null;
    });
    await _connectTo(ip.contains(':') ? ip : '$ip:8888');
  }

  Future<bool> _connectTo(String host, {bool quiet = false}) async {
    try {
      final playlists = await _sync.fetchLibrary(host);
      if (!mounted) return true;
      await SyncService.saveHost(host);
      _host = host;
      _remote = playlists;
      _selected.removeWhere((n) => !playlists.any((p) => p.name == n));
      await _refreshOnPhone();
      setState(() {
        _conn = _Conn.connected;
        _manual = false;
      });
      return true;
    } catch (e) {
      if (!quiet && mounted) {
        setState(() {
          _conn = _Conn.failed;
          _error = context.read<AppLocalizations>().t('sync_error', {'host': host, 'err': _short(e)});
        });
      }
      return false;
    }
  }

  String _short(Object e) {
    final s = e.toString();
    final loc = context.read<AppLocalizations>();
    if (e is SocketException || s.contains('SocketException')) return loc.t('err_network');
    if (s.contains('TimeoutException')) return loc.t('err_timeout');
    return s.length > 80 ? '${s.substring(0, 80)}…' : s;
  }

  /// Compte, pour chaque playlist du PC, les titres déjà complets sur le téléphone.
  Future<void> _refreshOnPhone() async {
    final root = await context.read<MusicService>().musicDir;
    final result = <String, int>{};
    for (final pl in _remote) {
      var n = 0;
      for (final t in pl.tracks) {
        final f = File(SyncService.localPath(root, pl.name, t.file));
        if (f.existsSync() && f.lengthSync() == t.size) n++;
      }
      result[pl.name] = n;
    }
    _onPhone = result;
  }

  // ── Synchronisation ───────────────────────────────────────────────────────

  Future<void> _startSync() async {
    if (_host == null || _selected.isEmpty) return;
    final music = context.read<MusicService>();
    final todo = _remote.where((p) => _selected.contains(p.name)).toList();

    setState(() {
      _syncing = true;
      _done = 0;
      _total = todo.fold(0, (s, p) => s + p.tracks.length);
      _current = '';
      _summary = null;
      _failures.clear();
    });

    var before = 0, saved = 0, skipped = 0, failed = 0;
    for (final pl in todo) {
      if (!_syncing) break;
      await for (final ev in _sync.syncPlaylist(host: _host!, playlist: pl, music: music)) {
        if (!mounted) return;
        if (ev is SyncProgress) {
          setState(() {
            _done = before + ev.done;
            if (ev.failed) {
              _failures.add(ev.current);
            } else if (ev.current.isNotEmpty) {
              _current = ev.current;
            }
          });
        } else if (ev is SyncDone) {
          saved += ev.saved;
          skipped += ev.skipped;
          failed += ev.failed;
        }
      }
      before += pl.tracks.length;
    }
    if (!mounted) return;
    await _refreshOnPhone();
    setState(() {
      _syncing = false;
      _summary = (saved, skipped, failed);
      _selected.clear();
    });
  }

  void _stop() {
    _sync.cancel();
    setState(() => _syncing = false);
  }

  // ── Interface ─────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final loc = context.watch<AppLocalizations>();

    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: () async {
          if (_syncing) return;
          if (_host != null && await _connectTo(_host!)) return;
          await _autoConnect();
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
          children: [
            Text(loc.t('sync_title'), style: display(28)),
            const SizedBox(height: 4),
            Text(loc.t('sync_sub'), style: TextStyle(color: context.muted, fontSize: 14)),
            const SizedBox(height: 20),
            _connectionCard(loc),
            if (_conn == _Conn.connected) ...[
              const SizedBox(height: 24),
              _playlistsSection(loc),
            ],
          ],
        ),
      ),
    );
  }

  Widget _connectionCard(AppLocalizations loc) {
    final accent = context.isDark ? kAccentRose : kAccentMauve;
    final Widget status = switch (_conn) {
      _Conn.searching || _Conn.idle => Row(children: [
          const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2.2)),
          const SizedBox(width: 12),
          Expanded(child: Text(loc.t('sync_searching'))),
        ]),
      _Conn.connected => Row(children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: accent.withValues(alpha: 0.15), shape: BoxShape.circle),
            child: Icon(Icons.computer_rounded, color: accent, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(loc.t('sync_connected', {'host': _host ?? ''}),
                style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
          if (!_syncing)
            TextButton(
              onPressed: () => setState(() {
                _manual = !_manual;
                _ipCtrl.text = _host ?? '';
              }),
              child: Text(loc.t('sync_change')),
            ),
        ]),
      _Conn.failed => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.wifi_off_rounded, color: context.muted),
            const SizedBox(width: 12),
            Expanded(child: Text(_error ?? '', style: const TextStyle(height: 1.4))),
          ]),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: _autoConnect,
                icon: const Icon(Icons.refresh_rounded),
                label: Text(loc.t('sync_retry')),
              ),
            ),
          ]),
          if (!_manual)
            Center(
              child: TextButton(
                onPressed: () => setState(() => _manual = true),
                child: Text(loc.t('sync_manual')),
              ),
            ),
        ]),
    };

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: context.card, borderRadius: BorderRadius.circular(18)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        status,
        if (_manual && !_syncing) ...[
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _ipCtrl,
                keyboardType: TextInputType.url,
                autocorrect: false,
                decoration: const InputDecoration(hintText: '192.168.1.20:8888', isDense: true),
                onSubmitted: (_) => _connectManual(),
              ),
            ),
            const SizedBox(width: 10),
            FilledButton(
              onPressed: _conn == _Conn.searching ? null : _connectManual,
              style: FilledButton.styleFrom(minimumSize: const Size(0, 46)),
              child: Text(loc.t('sync_connect')),
            ),
          ]),
          const SizedBox(height: 8),
          Text(loc.t('sync_manual_hint'), style: TextStyle(color: context.muted, fontSize: 12.5)),
        ],
      ]),
    );
  }

  Widget _playlistsSection(AppLocalizations loc) {
    if (_remote.isEmpty) {
      return Text(loc.t('sync_pc_empty'), style: TextStyle(color: context.muted));
    }
    final allSelected = _selected.length == _remote.length;
    final n = _selected.length;

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: Text(loc.t('sync_playlists'), style: display(18))),
        if (!_syncing)
          TextButton(
            onPressed: () => setState(() {
              if (allSelected) {
                _selected.clear();
              } else {
                _selected.addAll(_remote.map((p) => p.name));
              }
            }),
            child: Text(loc.t(allSelected ? 'sync_select_none' : 'sync_select_all')),
          ),
      ]),
      const SizedBox(height: 6),
      Container(
        decoration: BoxDecoration(color: context.card, borderRadius: BorderRadius.circular(18)),
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          for (final (i, pl) in _remote.indexed) ...[
            if (i > 0) Divider(height: 1, indent: 60, color: context.line),
            _remoteTile(loc, pl),
          ],
        ]),
      ),
      const SizedBox(height: 18),
      if (_syncing) ...[
        _progressCard(loc),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: _stop,
          icon: const Icon(Icons.stop_rounded),
          label: Text(loc.t('sync_stop')),
        ),
      ] else ...[
        FilledButton.icon(
          onPressed: n == 0 ? null : _startSync,
          icon: const Icon(Icons.download_rounded),
          label: Text(n == 0 ? loc.t('sync_choose') : loc.plural('sync_start', n)),
        ),
        if (_summary != null) ...[
          const SizedBox(height: 14),
          Row(children: [
            Icon(Icons.check_circle_rounded, color: context.isDark ? kAccentRose : kAccentMauve, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(loc.t('sync_done', {'saved': _summary!.$1, 'skipped': _summary!.$2}) +
                  (_summary!.$3 > 0 ? ' · ${loc.t('sync_done_failed', {'failed': _summary!.$3})}' : '')),
            ),
          ]),
        ],
        for (final f in _failures.take(5))
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(loc.t('sync_fail_item', {'name': f}),
                style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 13)),
          ),
      ],
    ]);
  }

  Widget _remoteTile(AppLocalizations loc, RemotePlaylist pl) {
    final have = _onPhone[pl.name] ?? 0;
    final total = pl.tracks.length;
    final complete = have == total && total > 0;
    final sub = complete
        ? loc.t('sync_on_phone')
        : have > 0
            ? loc.t('sync_partial', {'have': have, 'total': total})
            : loc.plural('tracks', total);
    final selected = _selected.contains(pl.name);

    return InkWell(
      onTap: _syncing
          ? null
          : () => setState(() => selected ? _selected.remove(pl.name) : _selected.add(pl.name)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(children: [
          Checkbox(
            value: selected,
            onChanged: _syncing
                ? null
                : (v) => setState(() => v == true ? _selected.add(pl.name) : _selected.remove(pl.name)),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(pl.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
              const SizedBox(height: 2),
              Text(sub, style: TextStyle(color: context.muted, fontSize: 12.5)),
            ]),
          ),
          if (complete)
            Icon(Icons.download_done_rounded,
                color: context.isDark ? kAccentRose : kAccentMauve, size: 20),
        ]),
      ),
    );
  }

  Widget _progressCard(AppLocalizations loc) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: context.card, borderRadius: BorderRadius.circular(18)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(_current,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: context.muted)),
          ),
          Text(loc.t('sync_progress', {'done': _done, 'total': _total}),
              style: const TextStyle(fontWeight: FontWeight.w600)),
        ]),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(value: _total > 0 ? _done / _total : null, minHeight: 6),
        ),
      ]),
    );
  }
}
