import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../l10n/app_localizations.dart';
import '../services/music_service.dart';
import '../theme/app_theme.dart';
import '../services/quality_service.dart';
import 'cover_art.dart';

/// Demande un nom (création ou renommage de playlist).
Future<String?> askName(BuildContext context,
    {required String title, required String confirm, String initial = ''}) {
  final loc = context.read<AppLocalizations>();
  final ctrl = TextEditingController(text: initial)
    ..selection = TextSelection(baseOffset: 0, extentOffset: initial.length);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(hintText: loc.t('playlist_name')),
        onSubmitted: (v) => v.trim().isEmpty ? null : Navigator.pop(ctx, v.trim()),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(loc.t('cancel'))),
        ValueListenableBuilder(
          valueListenable: ctrl,
          builder: (_, v, _) => TextButton(
            onPressed: v.text.trim().isEmpty ? null : () => Navigator.pop(ctx, v.text.trim()),
            child: Text(confirm),
          ),
        ),
      ],
    ),
  );
}

/// Choix d'une playlist du téléphone (ou création d'une nouvelle).
Future<Playlist?> choosePlaylist(BuildContext context, {Playlist? exclude}) async {
  final loc = context.read<AppLocalizations>();
  final music = context.read<MusicService>();
  final picked = await showModalBottomSheet<Object>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.7),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Align(
                alignment: Alignment.centerLeft,
                child: Text(loc.t('choose_playlist'), style: display(20))),
          ),
          ListTile(
            leading: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                  color: kAccentRose.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(10)),
              child: const Icon(Icons.add_rounded, color: kAccentRose),
            ),
            title: Text(loc.t('new_playlist'), style: const TextStyle(fontWeight: FontWeight.w600)),
            onTap: () => Navigator.pop(ctx, 'new'),
          ),
          Flexible(
            child: ListView(shrinkWrap: true, children: [
              for (final p in music.playlists)
                if (!identical(p, exclude))
                  ListTile(
                    leading: PlaylistArt(playlist: p, size: 44, radius: 10),
                    title: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(loc.plural('tracks', p.tracks.length)),
                    onTap: () => Navigator.pop(ctx, p),
                  ),
            ]),
          ),
        ]),
      ),
    ),
  );
  if (picked is Playlist) return picked;
  if (picked == 'new' && context.mounted) {
    final name = await askName(context, title: loc.t('new_playlist'), confirm: loc.t('create'));
    if (name != null) return music.createPlaylist(name);
  }
  return null;
}

/// Vérifie qu'il y a la place pour [need] octets ; sinon, prévient et laisse
/// choisir. Renvoie true pour continuer.
Future<bool> confirmSpace(BuildContext context, int need) async {
  final free = await freeBytes();
  if (free == null || need < free - (200 << 20) || !context.mounted) return true;
  final loc = context.read<AppLocalizations>();
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(loc.t('not_enough_title')),
      content: Text(loc.t('not_enough_body', {
        'need': fmtSize(need, loc.lang),
        'free': fmtSize(free, loc.lang),
      })),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(loc.t('cancel'))),
        TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(loc.t('continue_anyway'))),
      ],
    ),
  );
  return ok == true;
}
