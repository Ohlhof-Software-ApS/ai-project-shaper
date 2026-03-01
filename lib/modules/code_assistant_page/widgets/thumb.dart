import 'dart:typed_data';

import 'package:flutter/material.dart';

class Thumb extends StatelessWidget {
  const Thumb({super.key, required this.img});
  final Uint8List img;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: Container(
        width: 56,
        height: 56,
        color: cs.surfaceVariant,
        child: Image.memory(img, fit: BoxFit.cover),
      ),
    );
  }
}
