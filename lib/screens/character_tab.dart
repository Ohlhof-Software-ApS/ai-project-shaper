import 'package:flutter/material.dart';
import 'package:rpg_calculator/models/rpg_character.dart';

class CharacterTab extends StatelessWidget {
  final RpgCharacter character;

  const CharacterTab({super.key, required this.character});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text("Hero Profile", style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold)),
          const SizedBox(height: 20),
          
          // Name Input
          TextFormField(
            initialValue: character.name,
            decoration: const InputDecoration(
              labelText: "Character Name",
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.badge),
            ),
            onChanged: (val) => character.name = val,
          ),
          const SizedBox(height: 24),

          // Stats Section
          const Text("Attributes", style: TextStyle(fontSize: 20, color: Colors.grey)),
          const Divider(),
          
          _buildStatSlider(
            label: "Luck",
            value: character.luck,
            color: Colors.amber,
            icon: Icons.star,
            description: "Increases critical calculation chance (x2 result).",
            onChanged: (val) => character.updateStats(luck: val),
          ),
          
          _buildStatSlider(
            label: "Stability",
            value: character.stability,
            color: Colors.blue,
            icon: Icons.shield,
            description: "Reduces chance of calculation fumbles (halved result).",
            onChanged: (val) => character.updateStats(stability: val),
          ),
          
          _buildStatSlider(
            label: "Chaos",
            value: character.chaos,
            color: Colors.purple,
            icon: Icons.bolt,
            description: "Chance to trigger Wild Magic (random value modification).",
            onChanged: (val) => character.updateStats(chaos: val),
          ),

          const SizedBox(height: 24),
          const Text("Theme", style: TextStyle(fontSize: 20, color: Colors.grey)),
          const Divider(),
          Wrap(
            spacing: 16,
            children: [
              _buildColorChoice(Colors.cyanAccent),
              _buildColorChoice(Colors.greenAccent),
              _buildColorChoice(Colors.pinkAccent),
              _buildColorChoice(Colors.orangeAccent),
              _buildColorChoice(Colors.purpleAccent),
            ],
          )
        ],
      ),
    );
  }

  Widget _buildStatSlider({
    required String label,
    required double value,
    required Color color,
    required IconData icon,
    required String description,
    required Function(double) onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 16),
        Row(
          children: [
            Icon(icon, color: color),
            const SizedBox(width: 8),
            Text("$label: ${(value * 100).toInt()}%", style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ],
        ),
        Slider(
          value: value,
          activeColor: color,
          onChanged: onChanged,
        ),
        Text(description, style: const TextStyle(fontSize: 12, color: Colors.grey)),
      ],
    );
  }

  Widget _buildColorChoice(Color color) {
    return GestureDetector(
      onTap: () => character.themeColor = color,
      child: Container(
        width: 40,
        height: 40,
        margin: const EdgeInsets.only(top: 8),
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: character.themeColor == color ? 3 : 0),
        ),
      ),
    );
  }
}
