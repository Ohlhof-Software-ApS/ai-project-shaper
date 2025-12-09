import 'package:flutter/material.dart';
import 'package:rpg_calculator/models/rpg_character.dart';
import 'package:rpg_calculator/screens/calculator_tab.dart';
import 'package:rpg_calculator/screens/character_tab.dart';

class GameHome extends StatefulWidget {
  final RpgCharacter character;

  const GameHome({super.key, required this.character});

  @override
  State<GameHome> createState() => _GameHomeState();
}

class _GameHomeState extends State<GameHome> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.character,
      builder: (context, child) {
        return Scaffold(
          appBar: AppBar(
            title: Text(widget.character.name),
            backgroundColor: Colors.black45,
            bottom: TabBar(
              controller: _tabController,
              indicatorColor: widget.character.themeColor,
              labelColor: widget.character.themeColor,
              unselectedLabelColor: Colors.grey,
              tabs: const [
                Tab(icon: Icon(Icons.calculate), text: "Calculator"),
                Tab(icon: Icon(Icons.person), text: "Character"),
              ],
            ),
          ),
          body: TabBarView(
            controller: _tabController,
            children: [
              CalculatorTab(character: widget.character),
              CharacterTab(character: widget.character),
            ],
          ),
        );
      },
    );
  }
}
