import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../l10n/app_localizations.dart';
import '../pages/player_page.dart';
import '../services/music_service.dart';
import '../theme/app_theme.dart';
import 'cover_art.dart';

/// Barre de lecture au-dessus des onglets ; un appui ouvre le lecteur.
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context) {
    final music = context.watch<MusicService>();
    final loc = context.watch<AppLocalizations>();
    final track = music.currentTrack;
    if (track == null) return const SizedBox.shrink();

    final total = music.duration.inMilliseconds;
    final progress = total > 0 ? music.position.inMilliseconds / total : 0.0;

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
      child: Material(
        color: context.cardHigh,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => openPlayer(context),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 4, 8),
              child: Row(children: [
                Hero(tag: 'cover', child: CoverArt.track(track, size: 44, radius: 10)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(track.displayTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                      const SizedBox(height: 2),
                      Text(track.displayArtist ?? loc.t('unknown_artist'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12.5, color: context.muted)),
                    ],
                  ),
                ),
                IconButton(
                  icon: Icon(music.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      size: 30),
                  onPressed: music.playPause,
                ),
                IconButton(
                  icon: const Icon(Icons.skip_next_rounded, size: 28),
                  onPressed: music.playNext,
                ),
              ]),
            ),
            LinearProgressIndicator(value: progress.clamp(0.0, 1.0), minHeight: 2.5),
          ]),
        ),
      ),
    );
  }
}

void openPlayer(BuildContext context) {
  Navigator.of(context).push(PageRouteBuilder(
    pageBuilder: (_, _, _) => const PlayerPage(),
    transitionDuration: const Duration(milliseconds: 320),
    reverseTransitionDuration: const Duration(milliseconds: 260),
    transitionsBuilder: (_, anim, _, child) => SlideTransition(
      position: Tween(begin: const Offset(0, 1), end: Offset.zero)
          .chain(CurveTween(curve: Curves.easeOutCubic))
          .animate(anim),
      child: child,
    ),
  ));
}
