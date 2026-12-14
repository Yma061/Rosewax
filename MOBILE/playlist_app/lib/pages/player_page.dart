import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../l10n/app_localizations.dart';
import '../services/music_service.dart';
import '../theme/app_theme.dart';
import '../widgets/cover_art.dart';
import '../widgets/lyrics_view.dart';
import 'library_detail_page.dart' show fmtDuration;

/// Lecteur plein écran.
class PlayerPage extends StatefulWidget {
  const PlayerPage({super.key});

  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<PlayerPage> {
  double? _dragValue; // position pendant qu'on fait glisser le curseur

  /// Paroles à la place de la pochette (gardé d'une ouverture à l'autre).
  static bool _showLyrics = false;

  void _toast(String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg), duration: const Duration(milliseconds: 1200)));
  }

  @override
  Widget build(BuildContext context) {
    final music = context.watch<MusicService>();
    final loc = context.watch<AppLocalizations>();
    final track = music.currentTrack;
    if (track == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && Navigator.of(context).canPop()) Navigator.of(context).pop();
      });
      return const Scaffold();
    }

    final dur = music.duration.inMilliseconds;
    final pos = music.position.inMilliseconds;
    final value = _dragValue ?? (dur > 0 ? (pos / dur).clamp(0.0, 1.0) : 0.0);
    final shown = Duration(milliseconds: (value * dur).round());
    final width = MediaQuery.sizeOf(context).width;
    final artSize = (width - 64).clamp(180.0, 380.0);
    final fg = context.fg;
    final accent = context.isDark ? kAccentRose : kAccentMauve;

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: context.isDark
                ? const [kRoseDeep, kBg]
                : [kAccentRose.withValues(alpha: 0.55), kLightBg],
            stops: const [0, 0.62],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Column(children: [
              // ── Barre du haut ───────────────────────────────────────────
              SizedBox(
                height: 56,
                child: Row(children: [
                  IconButton(
                    icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 34),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  Expanded(
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Text(loc.t('now_playing').toUpperCase(),
                          style: TextStyle(
                              fontSize: 11, letterSpacing: 1.4, fontWeight: FontWeight.w600,
                              color: fg.withValues(alpha: 0.7))),
                      if (music.currentPlaylist != null)
                        Text(music.currentPlaylist!.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                    ]),
                  ),
                  IconButton(
                    tooltip: loc.t('lyrics'),
                    icon: Icon(Icons.lyrics_outlined, color: _showLyrics ? accent : null),
                    onPressed: () => setState(() => _showLyrics = !_showLyrics),
                  ),
                ]),
              ),
              const Spacer(),

              // ── Pochette (ou paroles) ───────────────────────────────────
              if (_showLyrics)
                LyricsView(track: track, height: artSize + 40)
              else
              GestureDetector(
                onHorizontalDragEnd: (d) {
                  final v = d.primaryVelocity ?? 0;
                  if (v < -300) music.playNext();
                  if (v > 300) music.playPrev();
                },
                child: Hero(
                  tag: 'cover',
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: context.isDark ? 0.5 : 0.2),
                          blurRadius: 40,
                          offset: const Offset(0, 20),
                        ),
                      ],
                    ),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 250),
                      child: CoverArt.track(track,
                          key: ValueKey(track.path), size: artSize, radius: 20),
                    ),
                  ),
                ),
              ),
              const Spacer(),

              // ── Titre, artiste ──────────────────────────────────────────
              Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(track.displayTitle,
                        maxLines: 2, overflow: TextOverflow.ellipsis, style: display(24)),
                    const SizedBox(height: 6),
                    Text(track.displayArtist ?? loc.t('unknown_artist'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 16, color: context.muted)),
                  ]),
                ),
                if (track.statsKey != null)
                  IconButton(
                    iconSize: 30,
                    tooltip: loc.t('favorite'),
                    icon: Icon(
                      music.isFav(track) ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                      color: music.isFav(track) ? accent : context.muted,
                    ),
                    onPressed: () {
                      music.toggleFav(track);
                      _toast(loc.t(music.isFav(track) ? 'fav_on' : 'fav_off'));
                    },
                  ),
              ]),
              const SizedBox(height: 18),

              // ── Curseur ─────────────────────────────────────────────────
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
                ),
                child: Slider(
                  padding: EdgeInsets.zero,
                  value: value,
                  onChanged: dur > 0 ? (v) => setState(() => _dragValue = v) : null,
                  onChangeEnd: (v) {
                    music.seekTo(Duration(milliseconds: (v * dur).round()));
                    setState(() => _dragValue = null);
                  },
                ),
              ),
              const SizedBox(height: 8),
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Text(fmtDuration(shown), style: _timeStyle(context)),
                Text(fmtDuration(music.duration), style: _timeStyle(context)),
              ]),
              const SizedBox(height: 14),

              // ── Commandes ───────────────────────────────────────────────
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                IconButton(
                  icon: Icon(Icons.shuffle_rounded,
                      color: music.shuffle ? accent : context.muted),
                  onPressed: () {
                    music.toggleShuffle();
                    _toast(loc.t(music.shuffle ? 'shuffle_on' : 'shuffle_off'));
                  },
                ),
                IconButton(
                  iconSize: 44,
                  icon: const Icon(Icons.skip_previous_rounded),
                  onPressed: music.playPrev,
                ),
                Material(
                  color: kAccentRose,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: music.playPause,
                    child: SizedBox.square(
                      dimension: 74,
                      child: Icon(music.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                          size: 42, color: kOnAccent),
                    ),
                  ),
                ),
                IconButton(
                  iconSize: 44,
                  icon: const Icon(Icons.skip_next_rounded),
                  onPressed: music.playNext,
                ),
                IconButton(
                  icon: Icon(
                    music.repeat == LoopMode.one ? Icons.repeat_one_rounded : Icons.repeat_rounded,
                    color: music.repeat == LoopMode.off ? context.muted : accent,
                  ),
                  onPressed: () {
                    music.cycleRepeat();
                    _toast(loc.t(switch (music.repeat) {
                      LoopMode.off => 'repeat_off',
                      LoopMode.all => 'repeat_all',
                      LoopMode.one => 'repeat_one',
                    }));
                  },
                ),
              ]),
              const SizedBox(height: 28),
            ]),
          ),
        ),
      ),
    );
  }

  TextStyle _timeStyle(BuildContext context) => TextStyle(
        fontSize: 12.5,
        color: context.muted,
        fontFeatures: const [FontFeature.tabularFigures()],
      );
}
