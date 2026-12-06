import 'package:flutter/foundation.dart';

/// Onglet affiché ; permet à une page d'en ouvrir une autre (ex. bibliothèque
/// vide → Synchro).
class ShellController extends ChangeNotifier {
  int _tab = 0;
  int get tab => _tab;
  void go(int tab) {
    if (tab == _tab) return;
    _tab = tab;
    notifyListeners();
  }
}
