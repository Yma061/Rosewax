import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../l10n/app_localizations.dart';
import '../services/music_service.dart';
import '../services/quality_service.dart';
import '../services/sync_service.dart';
import '../theme/app_theme.dart';
import '../widgets/cover_art.dart';
import '../widgets/dialogs.dart';
import '../widgets/mini_player.dart';
import 'library_detail_page.dart' show fmtDuration;

/// Une playlist du PC : l'écouter en streaming (rien n'est copié), ou choisir
/// des titres à copier sur le téléphone.
///
/// Sans [into] : les titres choisis vont dans la copie de cette playlist sur
/// le téléphone. Avec [into] : ils sont ajoutés à cette playlist du téléphone.
class RemotePlaylistPage extends StatefulWidget {
  final String host;
  final RemotePlaylist remote;
  final Playlist? into;
  const RemotePlaylistPage({super.key, required this.host, required this.remote, this.into});

  @override
  State<RemotePlaylistPage> createState() => _RemotePlaylistPageState();
}

class _RemotePlaylistPageState extends State<RemotePlaylistPage> {
  final _sync = SyncService();
  final Set<String> _selected = {};
  Set<String> _onPhone = {}; // fichiers déjà dans la playlist cible
  bool _busy = false;
  int _done = 0, _total = 0;
  int? _free;
  Playlist? _stream;

  RemotePlaylist get remote => widget.remote;

  @override
  void initState() {
    super.initState();
    _refresh();
    freeBytes().then((f) => mounted ? setState(() => _free = f) : null);
  }

  @override
  void dispose() {
    _sync.cancel();
    _sync.close();
    super.dispose();
  }

  Future<void> _refresh() async {
    final music = context.read<MusicService>();
    final root = await music.musicDir;
    final target = widget.into ?? music.mirrorOf(remote.name);
    final paths = {for (final t in target?.tracks ?? const <Track>[]) t.path};
    setState(() {
      _onPhone = {
        for (final t in remote.tracks)
          if (paths.contains(SyncService.localPath(root, remote.name, t.file))) t.file,
      };
      _selected.removeAll(_onPhone);
    });
  }

  void _play({int? index, bool shuffle = false}) {
    final music = context.read<MusicService>();
    _stream ??= SyncService.streamable(widget.host, remote);
    music.playPlaylist(_stream!, index: index, shuffle: shuffle);
    openPlayer(context);
  }

  Future<void> _copy() async {
    final music = context.read<MusicService>();
    final loc = context.read<AppLocalizations>();
    final kbps = context.read<QualityService>().kbps;
    final need = remote.tracks
        .where((t) => _selected.contains(t.file))
        .fold<int>(0, (s, t) => s + t.sizeAt(kbps));
    if (!await confirmSpace(context, need) || !mounted) return;

    setState(() {
      _busy = true;
      _done = 0;
      _total = _selected.length;
    });
    var added = 0;
    await for (final ev in _sync.syncPlaylist(
      host: widget.host,
      remote: remote,
      music: music,
      kbps: kbps,
      only: {..._selected},
      into: widget.into,
    )) {
      if (!mounted) return;
      if (ev is SyncProgress) setState(() => _done = ev.done);
      if (ev is SyncDone) added = ev.saved + ev.skipped;
    }
    if (!mounted) return;
    _selected.clear();
    await _refresh();
    if (!mounted) return;
    setState(() => _busy = false);
    freeBytes().then((f) => mounted ? setState(() => _free = f) : null);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(loc.t('added_n', {'n': added}))));
    if (widget.into != null) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final loc = context.watch<AppLocalizations>();
    final kbps = context.watch<QualityService>().kbps;
    final music = context.watch<MusicService>();
    final selectable = remote.tracks.where((t) => !_onPhone.contains(t.file)).toList();
    final allSelected = selectable.isNotEmpty && _selected.length == selectable.length;
    final need = remote.tracks
        .where((t) => _selected.contains(t.file))
        .fold<int>(0, (s, t) => s + t.sizeAt(kbps));
    final cover = remote.tracks.where((t) => t.cover).firstOrNull;
    final accent = context.isDark ? kAccentRose : kAccentMauve;
    final streamingNow = identical(music.currentPlaylist, _stream) && _stream != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.into == null ? loc.t('source_pc') : loc.t('add_tracks')),
        actions: [
          if (selectable.isNotEmpty && !_busy)
            TextButton(
              onPressed: () => setState(() => allSelected
                  ? _selected.clear()
                  : _selected.addAll(selectable.map((t) => t.file))),
              child: Text(loc.t(allSelected ? 'sync_select_none' : 'sync_select_all')),
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (_selected.isNotEmpty || _busy)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (_busy) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                        value: _total > 0 ? _done / _total : null, minHeight: 6),
                  ),
                  const SizedBox(height: 8),
                  Text(loc.t('sync_progress', {'done': _done, 'total': _total}),
                      textAlign: TextAlign.center, style: TextStyle(color: context.muted)),
                ] else ...[
                  Text(
                    [
                      loc.t('size_needed', {'size': fmtSize(need, loc.lang)}),
                      if (_free != null) loc.t('free_space', {'size': fmtSize(_free!, loc.lang)}),
                    ].join(' · '),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: context.muted, fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    onPressed: _copy,
                    icon: const Icon(Icons.download_rounded),
                    label: Text(widget.into == null
                        ? loc.t('download_n', {'n': _selected.length})
                        : loc.t('add_to_n', {'name': widget.into!.name, 'n': _selected.length})),
                  ),
                ],
              ]),
            ),
          if (widget.into == null) const MiniPlayer(),
        ]),
      ),
      body: CustomScrollView(slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
            child: Row(children: [
              CoverArt(
                path: cover == null ? null : SyncService.coverUrl(widget.host, remote.name, cover.file),
                size: 96,
                radius: 14,
                seed: remote.name.hashCode,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(remote.name, style: display(22), maxLines: 2, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 4),
                  Text(
                    '${loc.plural('tracks', remote.tracks.length)} · '
                    '${fmtSize(remote.tracks.fold<int>(0, (s, t) => s + t.sizeAt(kbps)), loc.lang)}',
                    style: TextStyle(color: context.muted, fontSize: 13.5),
                  ),
                ]),
              ),
            ]),
          ),
        ),
        if (widget.into == null)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Expanded(
                    child: FilledButton.icon(
                      icon: const Icon(Icons.wifi_rounded),
                      label: Text(loc.t('listen')),
                      onPressed: () => _play(index: 0),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.shuffle_rounded),
                      label: Text(loc.t('shuffle')),
                      onPressed: () => _play(shuffle: true),
                    ),
                  ),
                ]),
                const SizedBox(height: 8),
                Text(loc.t('streaming_note'),
                    textAlign: TextAlign.center, style: TextStyle(color: context.muted, fontSize: 12.5)),
              ]),
            ),
          ),
        SliverList.builder(
          itemCount: remote.tracks.length,
          itemBuilder: (context, i) {
            final t = remote.tracks[i];
            final here = _onPhone.contains(t.file);
            final sel = _selected.contains(t.file);
            final playing = streamingNow && music.currentIndex == i;
            void toggle() => setState(() => sel ? _selected.remove(t.file) : _selected.add(t.file));
            return InkWell(
              onTap: _busy ? null : (widget.into == null ? () => _play(index: i) : (here ? null : toggle)),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 20, 4),
                child: Row(children: [
                  SizedBox(
                    width: 48,
                    child: here
                        ? Icon(Icons.download_done_rounded, color: accent, size: 20)
                        : Checkbox(value: sel, onChanged: _busy ? null : (_) => toggle()),
                  ),
                  CoverArt(
                    path: t.cover ? SyncService.coverUrl(widget.host, remote.name, t.file) : null,
                    size: 44,
                    radius: 8,
                    seed: t.name.hashCode,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(t.title ?? t.name.replaceFirst(RegExp(r'^\d+\s*-\s*'), ''),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontWeight: FontWeight.w600, fontSize: 14.5, color: playing ? accent : null)),
                      if (t.artist != null)
                        Text(t.artist!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12.5, color: context.muted)),
                    ]),
                  ),
                  if (t.duration != null)
                    Text(fmtDuration(Duration(seconds: t.duration!.round())),
                        style: TextStyle(fontSize: 12.5, color: context.muted)),
                ]),
              ),
            );
          },
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 16)),
      ]),
    );
  }
}

/// Ouvre une playlist du PC (écoute, choix de titres).
Future<bool?> openRemotePlaylist(BuildContext context,
    {required String host, required RemotePlaylist remote, Playlist? into}) {
  return Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => RemotePlaylistPage(host: host, remote: remote, into: into)));
}

