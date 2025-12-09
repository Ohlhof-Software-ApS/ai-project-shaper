import 'package:flutter/material.dart';
import 'package:rpg_calculator/logic/rpg_calculator.dart';
import 'package:rpg_calculator/models/rpg_character.dart';

class CalculatorTab extends StatefulWidget {
  final RpgCharacter character;

  const CalculatorTab({super.key, required this.character});

  @override
  State<CalculatorTab> createState() => _CalculatorTabState();
}

class _CalculatorTabState extends State<CalculatorTab> {
  final RpgCalculator _engine = RpgCalculator();
  
  String _display = "0";
  String _log = "";
  double? _firstOperand;
  String? _operator;
  bool _shouldResetDisplay = false;
  
  // Visual feedback state
  Color _displayColor = Colors.white;
  String _effectText = "";

  void _onNumberPress(String num) {
    setState(() {
      if (_display == "0" || _shouldResetDisplay) {
        _display = num;
        _shouldResetDisplay = false;
        _displayColor = Colors.white;
        _effectText = "";
      } else {
        _display += num;
      }
    });
  }

  void _onOperatorPress(String op) {
    setState(() {
      _firstOperand = double.tryParse(_display);
      _operator = op;
      _shouldResetDisplay = true;
      _log = "$_display $op";
      _effectText = "";
    });
  }

  void _onEqualPress() {
    if (_firstOperand == null || _operator == null) return;

    double secondOperand = double.tryParse(_display) ?? 0;
    
    // Perform RPG Calculation
    final result = _engine.calculate(_firstOperand!, secondOperand, _operator!, widget.character);

    setState(() {
      _display = result.value.toStringAsFixed(2);
      // Remove trailing zeros
      if (_display.endsWith(".00")) _display = _display.substring(0, _display.length - 3);
      
      _firstOperand = null;
      _operator = null;
      _shouldResetDisplay = true;
      _log = "";
      
      // Handle effects
      _effectText = result.message;
      switch (result.effect) {
        case CalcEffect.critical:
          _displayColor = Colors.orangeAccent;
          break;
        case CalcEffect.fumble:
          _displayColor = Colors.redAccent;
          break;
        case CalcEffect.wildMagic:
          _displayColor = Colors.purpleAccent;
          break;
        case CalcEffect.normal:
          _displayColor = widget.character.themeColor;
          break;
        case CalcEffect.glitch:
          _displayColor = Colors.grey;
          break;
      }
    });
  }

  void _onClear() {
    setState(() {
      _display = "0";
      _firstOperand = null;
      _operator = null;
      _log = "";
      _effectText = "";
      _displayColor = Colors.white;
    });
  }

  Widget _buildButton(String text, {Color? color, VoidCallback? onTap}) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(4.0),
        child: ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: color ?? Colors.grey[850],
            padding: const EdgeInsets.all(20),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          onPressed: onTap ?? () => _onNumberPress(text),
          child: Text(
            text,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final themeColor = widget.character.themeColor;

    return Column(
      children: [
        Expanded(
          flex: 2,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            color: Colors.black26,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(_log, style: const TextStyle(color: Colors.grey, fontSize: 18)),
                const SizedBox(height: 8),
                AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 300),
                  style: TextStyle(color: _displayColor, fontSize: 48, fontWeight: FontWeight.bold),
                  child: Text(_display),
                ),
                if (_effectText.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8.0),
                    child: Text(
                      _effectText,
                      style: TextStyle(color: _displayColor, fontStyle: FontStyle.italic, fontWeight: FontWeight.bold),
                      textAlign: TextAlign.right,
                    ),
                  ),
              ],
            ),
          ),
        ),
        Expanded(
          flex: 4,
          child: Padding(
            padding: const EdgeInsets.all(8.0),
            child: Column(
              children: [
                Row(children: [
                  _buildButton('C', color: Colors.red[900], onTap: _onClear),
                  _buildButton('÷', color: themeColor.withOpacity(0.5), onTap: () => _onOperatorPress('÷')),
                  _buildButton('×', color: themeColor.withOpacity(0.5), onTap: () => _onOperatorPress('×')),
                ]),
                Row(children: [
                  _buildButton('7'), _buildButton('8'), _buildButton('9'),
                  _buildButton('-', color: themeColor.withOpacity(0.5), onTap: () => _onOperatorPress('-')),
                ]),
                Row(children: [
                  _buildButton('4'), _buildButton('5'), _buildButton('6'),
                  _buildButton('+', color: themeColor.withOpacity(0.5), onTap: () => _onOperatorPress('+')),
                ]),
                Row(children: [
                  _buildButton('1'), _buildButton('2'), _buildButton('3'),
                  _buildButton('=', color: themeColor, onTap: _onEqualPress),
                ]),
                Row(children: [
                  _buildButton('0'),
                  _buildButton('.', onTap: () => _onNumberPress('.'), color: Colors.grey[800]),
                ]),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
