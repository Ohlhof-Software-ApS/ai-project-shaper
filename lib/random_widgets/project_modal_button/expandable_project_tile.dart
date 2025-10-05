import 'package:flutter/material.dart';

class ExpandableProjectTile extends StatefulWidget {
  const ExpandableProjectTile({
    super.key,
    required this.title,
    required this.relPath,
    required this.description,
    required this.onTap,
    this.leading,
    this.isSelected = false,
    this.initiallyExpanded = false,
  });

  final Widget title;
  final String relPath;
  final List<Widget> description;
  final VoidCallback onTap;
  final Widget? leading;
  final bool isSelected;
  final bool initiallyExpanded;

  @override
  State<ExpandableProjectTile> createState() => _ExpandableProjectTileState();
}

class _ExpandableProjectTileState extends State<ExpandableProjectTile> {
  late bool _expanded = widget.initiallyExpanded;

  void _toggleExpanded() => setState(() => _expanded = !_expanded);

  @override
  Widget build(BuildContext context) {
    final trailing = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.isSelected) const Icon(Icons.check_circle, color: Colors.green),
        IconButton(
          tooltip: _expanded ? 'Hide details' : 'Show details',
          onPressed: _toggleExpanded,
          icon: AnimatedRotation(
            duration: const Duration(milliseconds: 200),
            turns: _expanded ? 0.5 : 0.0, // 0 -> down, 0.5 -> up
            child: const Icon(Icons.expand_more),
          ),
        ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          leading: widget.leading ?? const Icon(Icons.folder_open),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.relPath),
              DefaultTextStyle.merge(
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                child: widget.title,
              ),
            ],
          ),
          trailing: trailing,
          onTap: widget.onTap,
        ),
        AnimatedCrossFade(
          firstChild: const SizedBox.shrink(),
          secondChild: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: widget.description),
          ),
          crossFadeState: _expanded ? CrossFadeState.showSecond : CrossFadeState.showFirst,
          duration: const Duration(milliseconds: 200),
        ),
      ],
    );
  }
}
