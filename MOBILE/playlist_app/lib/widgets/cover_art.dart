import 'dart:io';
import 'package:flutter/material.dart';
import '../services/music_service.dart';
import '../theme/app_theme.dart';

/// Pochette d'un titre, ou un dégradé rose avec une note quand il n'y en a pas.
class CoverArt extends StatelessWidget {
  final String? path;
  final double size;
  final double radius;
  final int seed; // varie le dégradé de repli d'un titre à l'autre

  const CoverArt({super.key, this.path, required this.size, this.radius = 10, this.seed = 0});

  factory CoverArt.track(Track? t, {Key? key, required double size, double radius = 10}) =>
      CoverArt(key: key, path: t?.hasCover == true ? t!.cover : null, size: size, radius: radius,
          seed: (t?.name.hashCode ?? 0));

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final p = path;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox.square(
        dimension: size,
        child: p == null
            ? _Placeholder(size: size, seed: seed)
            : p.startsWith('http')
                // Titre écouté depuis le PC : pochette servie par Rosewax.
                ? Image.network(p,
                    fit: BoxFit.cover,
                    cacheWidth: (size * dpr).round().clamp(32, 1200),
                    gaplessPlayback: true,
                    errorBuilder: (_, _, _) => _Placeholder(size: size, seed: seed))
                : Image.file(File(p),
                    fit: BoxFit.cover,
                    cacheWidth: (size * dpr).round().clamp(32, 1200),
                    gaplessPlayback: true,
                    errorBuilder: (_, _, _) => _Placeholder(size: size, seed: seed)),
      ),
    );
  }
}

class _Placeholder extends StatelessWidget {
  final double size;
  final int seed;
  const _Placeholder({required this.size, required this.seed});

  static const _pairs = [
    [Color(0xFF6E4A52), Color(0xFF2A2A32)],
    [Color(0xFF5B4E5E), Color(0xFF26252C)],
    [Color(0xFF7A5560), Color(0xFF302A33)],
    [Color(0xFF4F4A55), Color(0xFF2A2530)],
  ];

  @override
  Widget build(BuildContext context) {
    final c = _pairs[seed.abs() % _pairs.length];
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: c),
      ),
      child: Center(
        child: Icon(Icons.music_note_rounded,
            size: size * 0.42, color: kAccentRose.withValues(alpha: 0.75)),
      ),
    );
  }
}

/// Image d'une playlist : mosaïque de 4 pochettes, sinon une seule, sinon le repli.
class PlaylistArt extends StatelessWidget {
  final Playlist playlist;
  final double size;
  final double radius;
  const PlaylistArt({super.key, required this.playlist, required this.size, this.radius = 14});

  @override
  Widget build(BuildContext context) {
    final covers = playlist.covers;
    if (covers.length < 4) {
      return CoverArt(path: covers.isEmpty ? null : covers.first, size: size, radius: radius,
          seed: playlist.name.hashCode);
    }
    final half = size / 2;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox.square(
        dimension: size,
        child: Column(children: [
          Row(children: [
            CoverArt(path: covers[0], size: half, radius: 0),
            CoverArt(path: covers[1], size: half, radius: 0),
          ]),
          Row(children: [
            CoverArt(path: covers[2], size: half, radius: 0),
            CoverArt(path: covers[3], size: half, radius: 0),
          ]),
        ]),
      ),
    );
  }
}
