import 'dart:math';
import 'package:rpg_calculator/models/rpg_character.dart';

enum CalcEffect { normal, critical, fumble, glitch, wildMagic }

class CalculationResult {
  final double value;
  final CalcEffect effect;
  final String message;

  CalculationResult(this.value, this.effect, this.message);
}

class RpgCalculator {
  final Random _rng = Random();

  CalculationResult calculate(double a, double b, String op, RpgCharacter character) {
    double baseResult = _performBasicOp(a, b, op);
    
    // 1. Check for Glitch (Fumble) based on inverse Stability
    // If stability is 0.8, glitch chance is 0.2
    double glitchChance = (1.0 - character.stability) * 0.5;
    if (_rng.nextDouble() < glitchChance) {
      return CalculationResult(
        baseResult * 0.5,
        CalcEffect.fumble,
        "FUMBLE! Damage halved!",
      );
    }

    // 2. Check for Critical Hit based on Luck
    if (_rng.nextDouble() < character.luck) {
      return CalculationResult(
        baseResult * 2.0,
        CalcEffect.critical,
        "CRITICAL CALC! Result Doubled!",
      );
    }

    // 3. Check for Wild Magic based on Chaos
    if (_rng.nextDouble() < character.chaos) {
      double wildMod = (_rng.nextDouble() * 200) - 100;
      return CalculationResult(
        baseResult + wildMod,
        CalcEffect.wildMagic,
        "WILD MAGIC! 	${wildMod > 0 ? '+' : ''}${wildMod.toStringAsFixed(0)} added!",
      );
    }

    return CalculationResult(baseResult, CalcEffect.normal, "");
  }

  double _performBasicOp(double a, double b, String op) {
    switch (op) {
      case '+': return a + b;
      case '-': return a - b;
      case '×': return a * b;
      case '÷': return b != 0 ? a / b : 0;
      default: return 0;
    }
  }
}
