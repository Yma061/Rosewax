import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../l10n/app_localizations.dart';
import '../services/music_service.dart';
import '../theme/app_theme.dart';
import '../widgets/cover_art.dart';
import '../widgets/dialogs.dart';
import '../widgets/mini_player.dart';
import 'add_tracks_page.dart';
import 'library_page.dart' show confirmDeletePlaylist;

/// Page d'une playlist : grande image, Lire / Aléatoire, liste des titres
/// (appui long pour déplacer, menu ⋮ pour retirer ou ajouter ailleurs).
class LibraryDetailPage extends StatelessWidget {
  final Playlist playlist;
  const LibraryDetailPage({super.key, required this.playlist});

  void _addTracks(BuildContext context) => Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => AddTracksPage(target: playlist)));

  Future<void> _rename(BuildContext context) async {
    final loc = context.read<AppLocalizations>();
    final name = await askName(context,
        title: loc.t('rename'), confirm: loc.t('save'), initial: playlist.name);
    if (name != null && context.mounted) {
      await context.read<MusicService>().renamePlaylist(playlist, name);
    }
  }

  Future<void> _remove(BuildContext context, int index) async {
    final music = context.read<MusicService>();
    final loc = context.read<AppLocalizations>();
    final t = await music.removeTrack(playlist, index);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(loc.t('track_removed')),
        action: SnackBarAction(
          label: loc.t('undo'),
          textColor: kAccentMauve,
          onPressed: () => music.undoRemove(playlist, index, t),
        ),
      ));
  }

  Future<void> _addElsewhere(BuildContext context, Track t) async {
    final loc = context.read<AppLocalizations>();
    final target = await choosePlaylist(context, exclude: playlist);
    if (target == null || !context.mounted) return;
    final n = await context.read<MusicService>().addTracks(target, [t]);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(loc.t('added_n', {'n': n}))));
  }

  @override
  Widget build(BuildContext context) {
    final loc = context.watch<AppLocalizations>();
    final music = context.watch<MusicService>();
    if (!music.playlists.contains(playlist)) return const Scaffold();

    final isCurrentPl = identical(music.currentPlaylist, playlist);
    final total = playlist.totalDuration;
    final meta = [
      loc.plural('tracks', playlist.tracks.length),
      if (total.inMinutes > 0)
        total.inHours > 0
            ? '${total.inHours} h ${total.inMinutes.remainder(60).toString().padLeft(2, '0')}'
            : '${total.inMinutes} min',
    ].join(' · ');
    final artSize = (MediaQuery.sizeOf(context).width * 0.52).clamp(150.0, 280.0);
    final accent = context.isDark ? kAccentRose : kAccentMauve;

    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            tooltip: loc.t('add_tracks'),
            icon: const Icon(Icons.playlist_add_rounded),
            onPressed: () => _addTracks(context),
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert_rounded),
            onSelected: (v) async {
              if (v == 'rename') _rename(context);
              if (v == 'add') _addTracks(context);
              if (v == 'delete' && await confirmDeletePlaylist(context, playlist) && context.mounted) {
                Navigator.of(context).pop();
              }
            },
            itemBuilder: (_) => [
              _menuItem('add', Icons.playlist_add_rounded, loc.t('add_tracks')),
              _menuItem('rename', Icons.edit_outlined, loc.t('rename')),
              _menuItem('delete', Icons.delete_outline_rounded, loc.t('delete_playlist')),
            ],
          ),
        ],
      ),
      bottomNavigationBar: const SafeArea(child: MiniPlayer()),
      body: CustomScrollView(slivers: [
        SliverToBoxAdapter(
          child: Column(children: [
            const SizedBox(height: 4),
            Hero(
              tag: 'pl-${identityHashCode(playlist)}',
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: context.isDark ? 0.45 : 0.18),
                      blurRadius: 30,
                      offset: const Offset(0, 14),
                    ),
                  ],
                ),
                child: PlaylistArt(playlist: playlist, size: artSize, radius: 18),
              ),
            ),
            const SizedBox(height: 20),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(playlist.name, style: display(26), textAlign: TextAlign.center),
            ),
            const SizedBox(height: 6),
            Text(meta, style: TextStyle(color: context.muted, fontSize: 13.5)),
            if (playlist.excluded.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(loc.t('excluded_n', {'n': playlist.excluded.length}),
                  style: TextStyle(color: context.muted, fontSize: 12.5)),
            ],
            const SizedBox(height: 18),
            if (playlist.tracks.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(children: [
                  Expanded(
                    child: FilledButton.icon(
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: Text(loc.t('play')),
                      onPressed: () {
                        music.playPlaylist(playlist, index: 0, shuffle: false);
                        openPlayer(context);
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.shuffle_rounded),
                      label: Text(loc.t('shuffle')),
                      onPressed: () {
                        music.playPlaylist(playlist, shuffle: true);
                        openPlayer(context);
                      },
                    ),
                  ),
                ]),
              ),
            if (playlist.tracks.length > 1)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(loc.t('reorder_hint'), style: TextStyle(color: context.muted, fontSize: 12)),
              ),
            const SizedBox(height: 8),
          ]),
        ),
        if (playlist.tracks.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(32, 12, 32, 32),
              child: Column(children: [
                Text(loc.t('playlist_empty'), style: display(19), textAlign: TextAlign.center),
                const SizedBox(height: 8),
                Text(loc.t('playlist_empty_body'),
                    textAlign: TextAlign.center, style: TextStyle(color: context.muted, height: 1.4)),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: () => _addTracks(context),
                  icon: const Icon(Icons.playlist_add_rounded),
                  label: Text(loc.t('add_tracks')),
                  style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 22)),
                ),
              ]),
            ),
          )
        else
          SliverReorderableList(
            itemCount: playlist.tracks.length,
            onReorder: (from, to) => music.moveTrack(playlist, from, to),
            proxyDecorator: (child, _, _) => Material(
              color: context.cardHigh,
              elevation: 6,
              borderRadius: BorderRadius.circular(12),
              child: child,
            ),
            itemBuilder: (context, i) {
              final t = playlist.tracks[i];
              final current = isCurrentPl && music.currentIndex == i && music.currentTrack != null;
              return ReorderableDelayedDragStartListener(
                key: ValueKey(t.path),
                index: i,
                child: InkWell(
                  onTap: () {
                    if (current) {
                      openPlayer(context);
                    } else {
                      music.playPlaylist(playlist, index: i);
                    }
                  },
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 6, 4, 6),
                    child: Row(children: [
                      Stack(alignment: Alignment.center, children: [
                        CoverArt.track(t, size: 48, radius: 8),
                        if (current)
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.5),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(
                                music.isPlaying ? Icons.graphic_eq_rounded : Icons.pause_rounded,
                                color: kAccentRose),
                          ),
                      ]),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(t.displayTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: current ? accent : null,
                              )),
                          if (t.displayArtist != null) ...[
                            const SizedBox(height: 2),
                            Text(t.displayArtist!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 13, color: context.muted)),
                          ],
                        ]),
                      ),
                      if (t.duration != null) ...[
                        const SizedBox(width: 8),
                        Text(fmtDuration(Duration(seconds: t.duration!.round())),
                            style: TextStyle(
                                fontSize: 12.5,
                                color: context.muted,
                                fontFeatures: const [FontFeature.tabularFigures()])),
                      ],
                      PopupMenuButton<String>(
                        icon: Icon(Icons.more_vert_rounded, color: context.muted, size: 20),
                        onSelected: (v) {
                          if (v == 'remove') _remove(context, i);
                          if (v == 'add') _addElsewhere(context, t);
                        },
                        itemBuilder: (_) => [
                          _menuItem('add', Icons.playlist_add_rounded, loc.t('add_to_playlist')),
                          _menuItem('remove', Icons.remove_circle_outline_rounded,
                              loc.t('remove_from_playlist')),
                        ],
                      ),
                    ]),
                  ),
                ),
              );
            },
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 24)),
      ]),
    );
  }

  PopupMenuItem<String> _menuItem(String value, IconData icon, String label) => PopupMenuItem(
        value: value,
        child: Row(children: [Icon(icon, size: 20), const SizedBox(width: 12), Text(label)]),
      );
}

String fmtDuration(Duration d) {
  final m = d.inMinutes;
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return '$m:$s';
}
