import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Qualité des titres copiés sur le téléphone : 0 = fichier d'origine,
/// 128 ou 96 = version allégée préparée par le PC (environ 33 % ou 50 % de
/// place en moins pour un MP3 à 192 kbps).
class QualityService extends ChangeNotifier {
  static const choices = [0, 128, 96];
  int _kbps = 0;

  QualityService() {
    SharedPreferences.getInstance().then((p) {
      final saved = p.getInt('phone_kbps');
      if (saved != null && choices.contains(saved) && saved != _kbps) {
        _kbps = saved;
        notifyListeners();
      }
    });
  }

  int get kbps => _kbps;

  void setKbps(int value) {
    if (value == _kbps || !choices.contains(value)) return;
    _kbps = value;
    notifyListeners();
    SharedPreferences.getInstance().then((p) => p.setInt('phone_kbps', value));
  }
}

const _storage = MethodChannel('rosewax/storage');

/// Place libre sur le téléphone, en octets (null si inconnue).
Future<int?> freeBytes() async {
  try {
    return await _storage.invokeMethod<int>('freeBytes');
  } catch (_) {
    return null;
  }
}

/// « 12,4 Go », « 230 Mo »… (unités françaises ou anglaises).
String fmtSize(int bytes, String lang) {
  final u = lang == 'fr' ? ['Ko', 'Mo', 'Go'] : ['KB', 'MB', 'GB'];
  final sep = lang == 'fr' ? ',' : '.';
  if (bytes >= 1 << 30) {
    return '${(bytes / (1 << 30)).toStringAsFixed(1).replaceAll('.', sep)} ${u[2]}';
  }
  if (bytes >= 1 << 20) return '${(bytes / (1 << 20)).round()} ${u[1]}';
  return '${(bytes / 1024).round()} ${u[0]}';
}
