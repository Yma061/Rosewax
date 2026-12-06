import 'dart:ui' show PlatformDispatcher;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'strings.dart';

/// Langue de l'interface : celle du téléphone au premier lancement (français
/// ou anglais), puis celle choisie dans les réglages.
class AppLocalizations extends ChangeNotifier {
  String _lang =
      PlatformDispatcher.instance.locale.languageCode == 'fr' ? 'fr' : 'en';

  AppLocalizations() {
    SharedPreferences.getInstance().then((p) {
      final saved = p.getString('lang');
      if (saved != null && saved != _lang && kStrings.containsKey(saved)) {
        _lang = saved;
        notifyListeners();
      }
    });
  }

  String get lang => _lang;

  void setLang(String lang) {
    if (lang == _lang || !kStrings.containsKey(lang)) return;
    _lang = lang;
    notifyListeners();
    SharedPreferences.getInstance().then((p) => p.setString('lang', lang));
  }

  /// Texte traduit ; `{nom}` est remplacé par la valeur donnée dans [args].
  String t(String key, [Map<String, Object> args = const {}]) {
    var val = kStrings[_lang]?[key] ?? kStrings['fr']![key] ?? key;
    args.forEach((k, v) => val = val.replaceAll('{$k}', '$v'));
    return val;
  }

  /// Singulier ou pluriel selon [n] (clés `key_one` / `key_many`).
  String plural(String key, int n) =>
      // Français : 0 et 1 au singulier ; anglais : seul 1 est au singulier.
      t((_lang == 'fr' ? n > 1 : n != 1) ? '${key}_many' : '${key}_one', {'n': n});
}
