import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../l10n/app_localizations.dart';
import '../services/music_service.dart';
import '../services/shell_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/cover_art.dart';
import 'library_detail_page.dart';

class LibraryPage extends StatelessWidget {
  const LibraryPage({super.key});

  @override
  Widget build(BuildContext context) {
    final loc = context.watch<AppLocalizations>();
    final music = context.watch<MusicService>();
    final playlists = music.playlists;

    return SafeArea(
      bottom: false,
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(child: _Header(loc: loc)),
          if (!music.loaded)
            const SliverFillRemaining(child: SizedBox.shrink())
          else if (playlists.isEmpty)
            SliverFillRemaining(hasScrollBody: false, child: _Empty(loc: loc))
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 220,
                  mainAxisSpacing: 18,
                  crossAxisSpacing: 14,
                  childAspectRatio: 0.78,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, i) => _PlaylistCard(playlist: playlists[i]),
                  childCount: playlists.length,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final AppLocalizations loc;
  const _Header({required this.loc});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: Row(children: [
        Image.asset('assets/logo.png', width: 40, height: 40),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text.rich(
              TextSpan(children: [
                TextSpan(text: 'Rose', style: TextStyle(color: context.fg)),
                TextSpan(text: 'wax', style: TextStyle(color: context.isDark ? kAccentRose : kAccentMauve)),
              ]),
              style: display(26),
            ),
            Text(loc.t('library_hello'), style: TextStyle(color: context.muted, fontSize: 13.5)),
          ]),
        ),
      ]),
    );
  }
}

class _PlaylistCard extends StatelessWidget {
  final Playlist playlist;
  const _PlaylistCard({required this.playlist});

  @override
  Widget build(BuildContext context) {
    final loc = context.watch<AppLocalizations>();
    final music = context.watch<MusicService>();
    final playingHere = music.currentPlaylist?.name == playlist.name && music.isPlaying;

    return LayoutBuilder(builder: (context, c) {
      final size = c.maxWidth;
      return GestureDetector(
        onTap: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => LibraryDetailPage(playlistName: playlist.name))),
        onLongPress: () => confirmDeletePlaylist(context, playlist.name),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Stack(children: [
            Hero(
              tag: 'pl-${playlist.name}',
              child: PlaylistArt(playlist: playlist, size: size),
            ),
            Positioned(
              right: 8,
              bottom: 8,
              child: Material(
                color: kAccentRose,
                shape: const CircleBorder(),
                elevation: 3,
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => playingHere
                      ? music.playPause()
                      : music.playPlaylist(playlist, shuffle: false),
                  child: Padding(
                    padding: const EdgeInsets.all(9),
                    child: Icon(playingHere ? Icons.pause_rounded : Icons.play_arrow_rounded,
                        color: kOnAccent, size: 24),
                  ),
                ),
              ),
            ),
          ]),
          const SizedBox(height: 10),
          Text(playlist.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
          const SizedBox(height: 2),
          Text(loc.plural('tracks', playlist.tracks.length),
              style: TextStyle(color: context.muted, fontSize: 12.5)),
        ]),
      );
    });
  }
}

class _Empty extends StatelessWidget {
  final AppLocalizations loc;
  const _Empty({required this.loc});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 0, 32, 40),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Image.asset('assets/illustration.png', width: 200, height: 200),
        const SizedBox(height: 20),
        Text(loc.t('library_empty_title'), style: display(22), textAlign: TextAlign.center),
        const SizedBox(height: 10),
        Text(loc.t('library_empty_body'),
            textAlign: TextAlign.center,
            style: TextStyle(color: context.muted, fontSize: 15, height: 1.45)),
        const SizedBox(height: 26),
        FilledButton.icon(
          onPressed: () => context.read<ShellController>().go(1),
          icon: const Icon(Icons.wifi_rounded),
          label: Text(loc.t('library_empty_cta')),
          style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 24)),
        ),
      ]),
    );
  }
}

/// Demande confirmation puis supprime la playlist du téléphone.
Future<bool> confirmDeletePlaylist(BuildContext context, String name) async {
  final loc = context.read<AppLocalizations>();
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(loc.t('delete_title', {'name': name})),
      content: Text(loc.t('delete_body')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(loc.t('cancel'))),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          style: TextButton.styleFrom(foregroundColor: Theme.of(ctx).colorScheme.error),
          child: Text(loc.t('delete')),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return false;
  await context.read<MusicService>().deletePlaylist(name);
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(loc.t('deleted'))));
  }
  return true;
}
