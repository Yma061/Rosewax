import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../l10n/app_localizations.dart';
import '../services/music_service.dart';
import '../services/smart_playlists.dart';
import '../theme/app_theme.dart';
import '../widgets/cover_art.dart';
import '../widgets/mini_player.dart';
import 'library_detail_page.dart' show fmtDuration;

/// Noms affichés des playlists intelligentes.
Map<String, String> smartNames(AppLocalizations loc) =>
    {for (final id in kSmartIds) id: loc.t(_key(id))};

String _key(String id) => id.replaceFirst(':', '_'); // smart:fav → smart_fav

const _icons = {
  'smart:fav': Icons.favorite_rounded,
  'smart:top': Icons.trending_up_rounded,
  'smart:recent': Icons.schedule_rounded,
  'smart:rediscover': Icons.auto_awesome_rounded,
};

/// Image d'une playlist intelligente : dégradé rose et icône.
class SmartArt extends StatelessWidget {
  final String id;
  final double size;
  final double radius;
  const SmartArt({super.key, required this.id, required this.size, this.radius = 14});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [kAccentRose, kAccentMauve, kRoseDeep],
        ),
      ),
      child: Icon(_icons[id] ?? Icons.queue_music_rounded, size: size * 0.38, color: kOnAccent),
    );
  }
}

/// Page d'une playlist intelligente. La liste est figée à l'ouverture : un
/// titre écouté ne disparaît pas d'« À redécouvrir » pendant qu'on l'écoute.
class SmartPlaylistPage extends StatefulWidget {
  final String id;
  const SmartPlaylistPage({super.key, required this.id});

  @override
  State<SmartPlaylistPage> createState() => _SmartPlaylistPageState();
}

class _SmartPlaylistPageState extends State<SmartPlaylistPage> {
  Playlist? _pl;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_pl != null) return;
    final music = context.read<MusicService>();
    final cur = music.currentPlaylist;
    // Déjà en lecture : on montre la liste qui joue.
    _pl = cur?.smartId == widget.id
        ? cur
        : smartPlaylists(music, smartNames(context.read<AppLocalizations>()))
            .where((p) => p.smartId == widget.id)
            .firstOrNull;
  }

  @override
  Widget build(BuildContext context) {
    final loc = context.watch<AppLocalizations>();
    final music = context.watch<MusicService>();
    final pl = _pl ?? Playlist(name: loc.t(_key(widget.id)), tracks: [], smartId: widget.id);
    final isCurrentPl = identical(music.currentPlaylist, pl);
    final total = pl.totalDuration;
    final meta = [
      loc.plural('tracks', pl.tracks.length),
      if (total.inMinutes > 0)
        total.inHours > 0
            ? '${total.inHours} h ${total.inMinutes.remainder(60).toString().padLeft(2, '0')}'
            : '${total.inMinutes} min',
    ].join(' · ');
    final artSize = (MediaQuery.sizeOf(context).width * 0.44).clamp(130.0, 240.0);
    final accent = context.isDark ? kAccentRose : kAccentMauve;
    final showPlays = widget.id == 'smart:top';

    return Scaffold(
      appBar: AppBar(),
      bottomNavigationBar: const SafeArea(child: MiniPlayer()),
      body: CustomScrollView(slivers: [
        SliverToBoxAdapter(
          child: Column(children: [
            const SizedBox(height: 4),
            Hero(tag: 'smart-${widget.id}', child: SmartArt(id: widget.id, size: artSize, radius: 18)),
            const SizedBox(height: 18),
            Text(loc.t('smart_kicker').toUpperCase(),
                style: TextStyle(
                    fontSize: 11, letterSpacing: 1.4, fontWeight: FontWeight.w600, color: context.muted)),
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(pl.name, style: display(26), textAlign: TextAlign.center),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Text(loc.t('${_key(widget.id)}_d'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: context.muted, fontSize: 13.5, height: 1.35)),
            ),
            const SizedBox(height: 4),
            Text(meta, style: TextStyle(color: context.muted, fontSize: 13)),
            const SizedBox(height: 18),
            if (pl.tracks.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(children: [
                  Expanded(
                    child: FilledButton.icon(
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: Text(loc.t('play')),
                      onPressed: () {
                        music.playPlaylist(pl, index: 0, shuffle: false);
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
                        music.playPlaylist(pl, shuffle: true);
                        openPlayer(context);
                      },
                    ),
                  ),
                ]),
              ),
            const SizedBox(height: 8),
          ]),
        ),
        if (pl.tracks.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Text(loc.t('smart_empty'),
                  textAlign: TextAlign.center, style: TextStyle(color: context.muted, height: 1.4)),
            ),
          )
        else
          SliverList.builder(
            itemCount: pl.tracks.length,
            itemBuilder: (context, i) {
              final t = pl.tracks[i];
              final current = isCurrentPl && music.currentIndex == i && music.currentTrack != null;
              final fav = music.isFav(t);
              return InkWell(
                onTap: () => current ? openPlayer(context) : music.playPlaylist(pl, index: i),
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
                          child: Icon(music.isPlaying ? Icons.graphic_eq_rounded : Icons.pause_rounded,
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
                                fontSize: 15, fontWeight: FontWeight.w600, color: current ? accent : null)),
                        const SizedBox(height: 2),
                        Text(
                            [
                              if (showPlays) loc.t('plays_n', {'n': music.playsOf(t)}),
                              t.displayArtist ?? loc.t('unknown_artist'),
                            ].join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 13, color: context.muted)),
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
                    if (t.statsKey != null)
                      IconButton(
                        tooltip: loc.t('favorite'),
                        icon: Icon(fav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                            size: 20, color: fav ? accent : context.muted),
                        onPressed: () => music.toggleFav(t),
                      )
                    else
                      const SizedBox(width: 12),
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
