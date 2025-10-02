import 'package:flutter/material.dart';

// TODO create widget thats button that opens a modal page showing all features in a list
// TODO create function that gets the list of features. A feature is defined a a folder in the features folder.
// TODO create function that reads existing description.txt to which contains a short description string
final kProjectRoot = '/Users/frankohlhof/Development/internal/ai_project_shaper/lib/features/';

class MyWidget extends StatefulWidget {
  const MyWidget({super.key});

  @override
  State<MyWidget> createState() => _MyWidgetState();
}

class _MyWidgetState extends State<MyWidget> {
  @override
  Widget build(BuildContext context) {
    return const Placeholder();
  }
}
