import 'package:flutter/material.dart';
import 'package:rpg_calculator/models/rpg_character.dart';
import 'package:rpg_calculator/screens/game_home.dart';

void main() {
  runApp(const RpgCalculatorApp());
}

class RpgCalculatorApp extends StatefulWidget {
  const RpgCalculatorApp({super.key});

  @override
  State<RpgCalculatorApp> createState() => _RpgCalculatorAppState();
}

class _RpgCalculatorAppState extends State<RpgCalculatorApp> {
  // Lifted state: The character profile used across the app
  final RpgCharacter _character = RpgCharacter();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'RPG Calculator',
      theme: ThemeData(
        brightness: Brightness.dark,
        primarySwatch: Colors.deepPurple,
        scaffoldBackgroundColor: const Color(0xFF1E1E2C),
        useMaterial3: true,
      ),
      home: GameHome(character: _character),
    );
  }
}
