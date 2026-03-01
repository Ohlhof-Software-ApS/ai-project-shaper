import 'package:flutter/material.dart';

class WorkingPreview extends StatelessWidget {
  const WorkingPreview({super.key, required this.height, required this.progress, this.label});

  final double height;
  final double? progress;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Transform.translate(
      offset: Offset(-250, -25),
      child: Transform.scale(
        scale: 3.5,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: Container(
            height: 40,
            // width: double.infinity,
            width: 33,
            color: cs.surfaceVariant.withOpacity(0.4),
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Try to show an optional working.gif from assets. If not present, fall back gracefully.
                Image.asset(
                  'assets/working.gif',
                  // fit: BoxFit.cover,
                  gaplessPlayback: true,
                  errorBuilder: (context, error, stackTrace) {
                    return Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const SizedBox(height: 12),
                          SizedBox(
                            width: 36,
                            height: 36,
                            child: CircularProgressIndicator(
                              value: progress,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            label ?? 'Working…',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ],
                      ),
                    );
                  },
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 4),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [
                          Colors.black.withOpacity(0.55),
                          Colors.black.withOpacity(0.0),
                        ],
                      ),
                    ),
                    child: Center(
                      child: Text(
                        label ?? 'Working…',
                        style: Theme.of(context)
                            .textTheme
                            .bodyMedium
                            ?.copyWith(color: Colors.white, fontSize: 4.4),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
