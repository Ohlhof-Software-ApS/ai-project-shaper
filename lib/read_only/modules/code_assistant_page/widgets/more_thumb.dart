import 'package:flutter/material.dart';

class MoreThumb extends StatelessWidget {
  const MoreThumb({super.key, required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: Container(
        width: 56,
        height: 56,
        alignment: Alignment.center,
        color: cs.secondaryContainer,
        child: Text(
          '+$count',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(color: cs.onSecondaryContainer),
        ),
      ),
    );
  }
}
