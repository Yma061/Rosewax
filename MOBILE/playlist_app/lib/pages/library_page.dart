import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../l10n/app_localizations.dart';
import '../services/music_service.dart';
import '../services/shell_controller.dart';
import '../services/smart_playlists.dart';
import '../theme/app_theme.dart';
import '../widgets/cover_art.dart';
import '../widgets/dialogs.dart';
import 'library_detail_page.dart';
import 'smart_playlist_page.dart';

class LibraryPage extends StatelessWidget {
  const LibraryPage({super.key});

  @override
  Widget build(BuildContext context) {
    final loc = context.watch<AppLocalizations>();
    final music = context.watch<MusicService>();
    final playlists = music.playlists;
    final smart = music.loaded ? smartPlaylists(music, smartNames(loc)) : const <Playlist>[];

    return SafeArea(
      bottom: false,
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(child: _Header(loc: loc)),
          if (!music.loaded)
            const SliverFillRemaining(child: SizedBox.shrink())
          else if (playlists.isEmpty)
            SliverFillRemaining(hasScrollBody: false, child: _Empty(loc: loc))
          else ...[
            if (smart.isNotEmpty) ...[
              SliverToBoxAdapter(child: _GroupTitle(loc.t('smart_group'))),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 178,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: smart.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 14),
                    itemBuilder: (context, i) => _SmartCard(playlist: smart[i]),
                  ),
                ),
              ),
              SliverToBoxAdapter(child: _GroupTitle(loc.t('smart_group_pl'))),
            ],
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
        ],
      ),
    );
  }
}

/// Crée une playlist vide sur le téléphone et l'ouvre.
Future<void> createPlaylistFlow(BuildContext context) async {
  final loc = context.read<AppLocalizations>();
  final name = await askName(context, title: loc.t('new_playlist'), confirm: loc.t('create'));
  if (name == null || !context.mounted) return;
  final pl = await context.read<MusicService>().createPlaylist(name);
  if (!context.mounted) return;
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => LibraryDetailPage(playlist: pl)));
}

class _Header extends StatelessWidget {
  final AppLocalizations loc;
  const _Header({required this.loc});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 8, 18),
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
        IconButton(
          tooltip: loc.t('new_playlist'),
          icon: const Icon(Icons.add_rounded, size: 28),
          onPressed: () => createPlaylistFlow(context),
        ),
      ]),
    );
  }
}

class _GroupTitle extends StatelessWidget {
  final String text;
  const _GroupTitle(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
        child: Text(text.toUpperCase(),
            style: TextStyle(
                fontSize: 11.5, letterSpacing: 1.3, fontWeight: FontWeight.w700, color: context.muted)),
      );
}

/// Carte d'une playlist intelligente (rangée qui défile en haut).
class _SmartCard extends StatelessWidget {
  final Playlist playlist;
  const _SmartCard({required this.playlist});

  @override
  Widget build(BuildContext context) {
    final loc = context.watch<AppLocalizations>();
    final id = playlist.smartId!;
    return GestureDetector(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SmartPlaylistPage(id: id))),
      child: SizedBox(
        width: 124,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Hero(tag: 'smart-$id', child: SmartArt(id: id, size: 124)),
          const SizedBox(height: 8),
          Text(playlist.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
          Text(loc.plural('tracks', playlist.tracks.length),
              style: TextStyle(color: context.muted, fontSize: 12)),
        ]),
      ),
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
    final playingHere = identical(music.currentPlaylist, playlist) && music.isPlaying;

    return LayoutBuilder(builder: (context, c) {
      final size = c.maxWidth;
      return GestureDetector(
        onTap: () => Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => LibraryDetailPage(playlist: playlist))),
        onLongPress: () => confirmDeletePlaylist(context, playlist),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Stack(children: [
            Hero(
              tag: 'pl-${identityHashCode(playlist)}',
              child: PlaylistArt(playlist: playlist, size: size),
            ),
            if (playlist.tracks.isNotEmpty)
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
          Row(children: [
            if (!playlist.isFromPc) ...[
              Icon(Icons.smartphone_rounded, size: 14, color: context.muted),
              const SizedBox(width: 4),
            ],
            Expanded(
              child: Text(playlist.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
            ),
          ]),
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

/// Demande confirmation puis supprime la playlist du téléphone. Les fichiers
/// encore utilisés par une autre playlist sont gardés.
Future<bool> confirmDeletePlaylist(BuildContext context, Playlist playlist) async {
  final loc = context.read<AppLocalizations>();
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(loc.t('delete_title', {'name': playlist.name})),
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
  await context.read<MusicService>().deletePlaylist(playlist);
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(loc.t('deleted'))));
  }
  return true;
}
