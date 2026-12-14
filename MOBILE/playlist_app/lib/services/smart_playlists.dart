import 'dart:io';
import 'dart:math';
import 'music_service.dart';

/// Playlists intelligentes, calculées à partir des titres du téléphone et des
/// favoris / écoutes (mêmes règles que WINDOWS/ui/smart.js sur le PC).
const kSmartIds = ['smart:fav', 'smart:top', 'smart:recent', 'smart:rediscover'];

const _day = 24 * 3600 * 1000;

/// Date d'ajout des titres copiés avant la v3.2 (le PC ne l'envoyait pas
/// encore) : date du fichier sur le téléphone, lue une seule fois.
final Map<String, int> _fileDates = {};

int? _addedOf(Track t) {
  if (t.added != null) return t.added;
  if (t.isRemote) return null;
  return _fileDates.putIfAbsent(t.path, () {
    try {
      return File(t.path).lastModifiedSync().millisecondsSinceEpoch;
    } catch (_) {
      return 0;
    }
  });
}

/// Retourne les playlists non vides, dans l'ordre de [kSmartIds]. [names]
/// donne le nom affiché de chaque identifiant.
List<Playlist> smartPlaylists(MusicService music, Map<String, String> names, {DateTime? at}) {
  final now = (at ?? DateTime.now()).millisecondsSinceEpoch;

  // Un même titre peut être dans plusieurs playlists : on ne le garde qu'une fois.
  final seen = <String>{};
  final all = [
    for (final t in music.allTracks)
      if (seen.add(t.statsKey ?? t.path)) t,
  ];

  int plays(Track t) => music.statsOf(t)?.plays ?? 0;
  int last(Track t) => music.statsOf(t)?.last ?? 0;

  final fav = all.where(music.isFav).toList();

  final top = all.where((t) => plays(t) > 0).toList()
    ..sort((a, b) {
      final c = plays(b).compareTo(plays(a));
      return c != 0 ? c : last(b).compareTo(last(a));
    });

  final recent = all.where((t) {
    final a = _addedOf(t) ?? 0;
    return a > 0 && now - a <= 30 * _day;
  }).toList()
    ..sort((a, b) => (_addedOf(b) ?? 0).compareTo(_addedOf(a) ?? 0));

  // Jamais écoutés, ou pas depuis 2 mois ; tirés au hasard (le même tirage
  // toute la journée), 50 au plus.
  final rand = Random(now ~/ _day);
  final rediscover = all.where((t) => plays(t) == 0 || last(t) == 0 || now - last(t) > 60 * _day).toList()
    ..shuffle(rand);

  final lists = {
    'smart:fav': fav,
    'smart:top': top.take(50).toList(),
    'smart:recent': recent.take(100).toList(),
    'smart:rediscover': rediscover.take(50).toList(),
  };
  return [
    for (final id in kSmartIds)
      if (lists[id]!.isNotEmpty) Playlist(name: names[id] ?? id, tracks: lists[id]!, smartId: id),
  ];
}
