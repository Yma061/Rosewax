import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../l10n/app_localizations.dart';
import '../services/music_service.dart';
import '../services/quality_service.dart';
import '../services/sync_service.dart';
import '../theme/app_theme.dart';
import '../widgets/cover_art.dart';
import 'remote_playlist_page.dart';

/// Ajout de titres à une playlist du téléphone : depuis les titres déjà sur
/// le téléphone (aucune place en plus) ou depuis les playlists du PC.
class AddTracksPage extends StatefulWidget {
  final Playlist target;
  const AddTracksPage({super.key, required this.target});

  @override
  State<AddTracksPage> createState() => _AddTracksPageState();
}

class _AddTracksPageState extends State<AddTracksPage> {
  final Set<String> _selected = {}; // chemins

  @override
  Widget build(BuildContext context) {
    final loc = context.watch<AppLocalizations>();
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(loc.t('add_tracks')),
          bottom: TabBar(
            indicatorColor: kAccentRose,
            labelColor: context.fg,
            unselectedLabelColor: context.muted,
            dividerColor: context.line,
            tabs: [
              Tab(icon: const Icon(Icons.smartphone_rounded), text: loc.t('source_phone')),
              Tab(icon: const Icon(Icons.computer_rounded), text: loc.t('source_pc')),
            ],
          ),
        ),
        body: TabBarView(children: [
          _PhoneTab(target: widget.target, selected: _selected, onChanged: () => setState(() {})),
          _PcTab(target: widget.target),
        ]),
      ),
    );
  }
}

class _PhoneTab extends StatelessWidget {
  final Playlist target;
  final Set<String> selected;
  final VoidCallback onChanged;
  const _PhoneTab({required this.target, required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final loc = context.watch<AppLocalizations>();
    final music = context.watch<MusicService>();
    final inTarget = {for (final t in target.tracks) t.path};
    final tracks = music.allTracks.where((t) => !inTarget.contains(t.path)).toList()
      ..sort((a, b) => a.displayTitle.toLowerCase().compareTo(b.displayTitle.toLowerCase()));

    if (tracks.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(loc.t('phone_all_added'),
              textAlign: TextAlign.center, style: TextStyle(color: context.muted)),
        ),
      );
    }
    return Column(children: [
      Expanded(
        child: ListView.builder(
          padding: const EdgeInsets.symmetric(vertical: 8),
          itemCount: tracks.length,
          itemBuilder: (context, i) {
            final t = tracks[i];
            final sel = selected.contains(t.path);
            return InkWell(
              onTap: () {
                sel ? selected.remove(t.path) : selected.add(t.path);
                onChanged();
              },
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 20, 4),
                child: Row(children: [
                  Checkbox(
                    value: sel,
                    onChanged: (_) {
                      sel ? selected.remove(t.path) : selected.add(t.path);
                      onChanged();
                    },
                  ),
                  CoverArt.track(t, size: 44, radius: 8),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(t.displayTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5)),
                      if (t.displayArtist != null)
                        Text(t.displayArtist!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12.5, color: context.muted)),
                    ]),
                  ),
                ]),
              ),
            );
          },
        ),
      ),
      if (selected.isNotEmpty)
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                icon: const Icon(Icons.playlist_add_rounded),
                label: Text(loc.t('add_n', {'n': selected.length})),
                onPressed: () async {
                  final chosen = tracks.where((t) => selected.contains(t.path));
                  final n = await music.addTracks(target, chosen);
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context)
                      .showSnackBar(SnackBar(content: Text(loc.t('added_n', {'n': n}))));
                  Navigator.of(context).pop();
                },
              ),
            ),
          ),
        ),
    ]);
  }
}

class _PcTab extends StatefulWidget {
  final Playlist target;
  const _PcTab({required this.target});

  @override
  State<_PcTab> createState() => _PcTabState();
}

class _PcTabState extends State<_PcTab> with AutomaticKeepAliveClientMixin {
  final _sync = SyncService();
  bool _loading = true;
  String? _host;
  List<RemotePlaylist> _remote = [];

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _sync.close();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    (String, List<RemotePlaylist>)? res;
    try {
      res = await _sync.connect();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _loading = false;
      _host = res?.$1;
      _remote = res?.$2 ?? [];
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final loc = context.watch<AppLocalizations>();
    final kbps = context.watch<QualityService>().kbps;

    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_host == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.wifi_off_rounded, size: 40, color: context.muted),
            const SizedBox(height: 12),
            Text(loc.t('pc_offline'), textAlign: TextAlign.center, style: TextStyle(color: context.muted)),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh_rounded),
              label: Text(loc.t('sync_retry')),
              style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 22)),
            ),
          ]),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        for (final pl in _remote)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
            leading: CoverArt(
              path: () {
                final c = pl.tracks.where((t) => t.cover).firstOrNull;
                return c == null ? null : SyncService.coverUrl(_host!, pl.name, c.file);
              }(),
              size: 48,
              radius: 10,
              seed: pl.name.hashCode,
            ),
            title: Text(pl.name, style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text('${loc.plural('tracks', pl.tracks.length)} · '
                '${fmtSize(pl.tracks.fold<int>(0, (s, t) => s + t.sizeAt(kbps)), loc.lang)}'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () async {
              final done = await openRemotePlaylist(context,
                  host: _host!, remote: pl, into: widget.target);
              if (done == true && context.mounted) Navigator.of(context).pop();
            },
          ),
      ],
    );
  }
}
