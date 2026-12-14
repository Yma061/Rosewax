import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import '../l10n/app_localizations.dart';
import '../services/music_service.dart';
import '../theme/app_theme.dart';

/// Une ligne de paroles ; [time] est null pour des paroles non synchronisées.
class LyricLine {
  final Duration? time;
  final String text;
  const LyricLine(this.time, this.text);
}

/// Lit un fichier .lrc : lignes « [mm:ss.xx] texte » (synchronisées) ou texte simple.
List<LyricLine> parseLrc(String text) {
  final stamp = RegExp(r'\[(\d+):(\d+(?:[.:]\d+)?)\]');
  final meta = RegExp(r'^\[[a-zA-Z]+:.*\]$');
  final timed = <LyricLine>[];
  final plain = <LyricLine>[];
  for (final raw in const LineSplitter().convert(text)) {
    final words = raw.replaceAll(RegExp(r'\[[^\]]*\]'), '').trim();
    final stamps = stamp.allMatches(raw).toList();
    if (stamps.isNotEmpty) {
      for (final m in stamps) {
        final secs = double.parse(m.group(2)!.replaceAll(':', '.'));
        timed.add(
          LyricLine(
            Duration(milliseconds: ((int.parse(m.group(1)!) * 60 + secs) * 1000).round()),
            words,
          ),
        );
      }
    } else if (!meta.hasMatch(raw.trim())) {
      plain.add(LyricLine(null, words));
    }
  }
  if (timed.isEmpty) return plain;
  timed.sort((a, b) => a.time!.compareTo(b.time!));
  return timed;
}

/// Paroles du titre en cours : la ligne chantée est surlignée et reste au
/// centre ; toucher une ligne y saute.
class LyricsView extends StatefulWidget {
  final Track track;
  final double height;
  const LyricsView({super.key, required this.track, required this.height});

  @override
  State<LyricsView> createState() => _LyricsViewState();
}

class _LyricsViewState extends State<LyricsView> {
  List<LyricLine>? _lines;
  bool _loading = true;
  int _current = -1;
  final _scroll = ScrollController();
  final _keys = <GlobalKey>[];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(LyricsView old) {
    super.didUpdateWidget(old);
    if (old.track.path != widget.track.path) _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _lines = null;
      _current = -1;
    });
    final src = widget.track.lyrics;
    String? text;
    try {
      if (src != null && src.startsWith('http')) {
        final r = await http.get(Uri.parse(src)).timeout(const Duration(seconds: 8));
        if (r.statusCode == 200) text = utf8.decode(r.bodyBytes);
      } else if (src != null && await File(src).exists()) {
        text = await File(src).readAsString();
      }
    } catch (_) {}
    if (!mounted) return;
    final lines = text == null ? null : parseLrc(text);
    _keys
      ..clear()
      ..addAll(List.generate(lines?.length ?? 0, (_) => GlobalKey()));
    setState(() {
      _lines = lines;
      _loading = false;
    });
  }

  bool get _synced => _lines != null && _lines!.isNotEmpty && _lines!.first.time != null;

  void _follow(Duration position) {
    if (!_synced) return;
    final now = position + const Duration(milliseconds: 250);
    var i = -1;
    while (i + 1 < _lines!.length && _lines![i + 1].time! <= now) {
      i++;
    }
    if (i == _current) return;
    _current = i;
    if (i < 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _keys[i].currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          alignment: 0.4,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final loc = context.watch<AppLocalizations>();
    final position = context.select<MusicService, Duration>((m) => m.position);
    final music = context.read<MusicService>();
    final accent = context.isDark ? kAccentRose : kAccentMauve;

    if (_loading) {
      return SizedBox(
        height: widget.height,
        child: const Center(child: CircularProgressIndicator()),
      );
    }
    final lines = _lines;
    if (lines == null || lines.isEmpty) {
      return SizedBox(
        height: widget.height,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.lyrics_outlined, size: 40, color: context.muted),
              const SizedBox(height: 12),
              Text(
                loc.t('no_lyrics'),
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              Text(
                loc.t('lyrics_hint'),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: context.muted),
              ),
            ],
          ),
        ),
      );
    }

    _follow(position);
    final synced = _synced;
    return SizedBox(
      height: widget.height,
      child: ShaderMask(
        // Fondu en haut et en bas.
        shaderCallback: (r) => const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Colors.black, Colors.black, Colors.transparent],
          stops: [0, 0.12, 0.88, 1],
        ).createShader(r),
        blendMode: BlendMode.dstIn,
        child: SingleChildScrollView(
          controller: _scroll,
          padding: EdgeInsets.symmetric(vertical: synced ? widget.height * 0.35 : 24),
          child: Column(
            crossAxisAlignment: synced ? CrossAxisAlignment.center : CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < lines.length; i++)
                GestureDetector(
                  key: _keys[i],
                  behavior: HitTestBehavior.opaque,
                  onTap: synced
                      ? () {
                          music.seekTo(lines[i].time!);
                          if (!music.isPlaying) music.playPause();
                        }
                      : null,
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: synced ? 7 : 2),
                    child: AnimatedDefaultTextStyle(
                      duration: const Duration(milliseconds: 250),
                      textAlign: synced ? TextAlign.center : TextAlign.start,
                      style: synced
                          ? TextStyle(
                              fontSize: 21,
                              height: 1.3,
                              fontWeight: FontWeight.w700,
                              color: i == _current
                                  ? accent
                                  : context.fg.withValues(alpha: i < _current ? 0.3 : 0.5),
                            )
                          : TextStyle(fontSize: 16, height: 1.45, color: context.fg),
                      child: Text(lines[i].text.isEmpty ? '♪' : lines[i].text),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
