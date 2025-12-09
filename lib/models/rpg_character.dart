import 'package:flutter/material.dart';

class RpgCharacter extends ChangeNotifier {
  String _name = "Math Wizard";
  Color _themeColor = Colors.cyanAccent;
  
  // Stats range from 0.0 to 1.0 (0% to 100%)
  double _luck = 0.1;      // Chance to Critical (x2)
  double _stability = 0.9; // Chance to avoid Glitch (x?)
  double _chaos = 0.1;     // Chance to trigger wild magic

  String get name => _name;
  Color get themeColor => _themeColor;
  double get luck => _luck;
  double get stability => _stability;
  double get chaos => _chaos;

  set name(String value) {
    _name = value;
    notifyListeners();
  }

  set themeColor(Color value) {
    _themeColor = value;
    notifyListeners();
  }

  void updateStats({double? luck, double? stability, double? chaos}) {
    if (luck != null) _luck = luck.clamp(0.0, 1.0);
    if (stability != null) _stability = stability.clamp(0.0, 1.0);
    if (chaos != null) _chaos = chaos.clamp(0.0, 1.0);
    notifyListeners();
  }
}
