import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../l10n/app_localizations.dart';
import '../services/music_service.dart';
import '../theme/app_theme.dart';
import '../widgets/cover_art.dart';
import '../widgets/mini_player.dart';
import 'library_page.dart' show confirmDeletePlaylist;

/// Page d'une playlist : grande image, boutons Lire / Aléatoire, liste des titres.
class LibraryDetailPage extends StatelessWidget {
  final String playlistName;
  const LibraryDetailPage({super.key, required this.playlistName});

  @override
  Widget build(BuildContext context) {
    final loc = context.watch<AppLocalizations>();
    final music = context.watch<MusicService>();
    final playlist = music.playlistNamed(playlistName);
    if (playlist == null) return const Scaffold();

    final isCurrentPl = music.currentPlaylist?.name == playlist.name;
    final total = playlist.totalDuration;
    final meta = [
      loc.plural('tracks', playlist.tracks.length),
      if (total.inMinutes > 0)
        total.inHours > 0
            ? '${total.inHours} h ${total.inMinutes.remainder(60).toString().padLeft(2, '0')}'
            : '${total.inMinutes} min',
    ].join(' · ');
    final artSize = (MediaQuery.sizeOf(context).width * 0.58).clamp(160.0, 300.0);

    return Scaffold(
      appBar: AppBar(
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert_rounded),
            onSelected: (v) async {
              if (v == 'delete' && await confirmDeletePlaylist(context, playlist.name) &&
                  context.mounted) {
                Navigator.of(context).pop();
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'delete',
                child: Row(children: [
                  const Icon(Icons.delete_outline_rounded, size: 20),
                  const SizedBox(width: 12),
                  Text(loc.t('delete_playlist')),
                ]),
              ),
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
              tag: 'pl-${playlist.name}',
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
            const SizedBox(height: 22),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(playlist.name, style: display(26), textAlign: TextAlign.center),
            ),
            const SizedBox(height: 6),
            Text(meta, style: TextStyle(color: context.muted, fontSize: 13.5)),
            const SizedBox(height: 20),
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
            const SizedBox(height: 14),
          ]),
        ),
        SliverList.builder(
          itemCount: playlist.tracks.length,
          itemBuilder: (context, i) {
            final t = playlist.tracks[i];
            final current = isCurrentPl && music.currentIndex == i && music.currentTrack != null;
            final accent = context.isDark ? kAccentRose : kAccentMauve;
            return InkWell(
              onTap: () {
                if (current) {
                  openPlayer(context);
                } else {
                  music.playPlaylist(playlist, index: i);
                }
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 7),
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
                    const SizedBox(width: 12),
                    Text(fmtDuration(Duration(seconds: t.duration!.round())),
                        style: TextStyle(
                            fontSize: 12.5,
                            color: context.muted,
                            fontFeatures: const [FontFeature.tabularFigures()])),
                  ],
                ]),
              ),
            );
          },
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 24)),
      ]),
    );
  }
}

String fmtDuration(Duration d) {
  final m = d.inMinutes;
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return '$m:$s';
}
