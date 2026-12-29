import 'dart:io';
import 'package:flutter/material.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/context_image.dart';

class ContextImagesEnlargeView extends StatefulWidget {
  final List<ContextImage> images;
  final int initialIndex;
  final Function(int) onRemove;
  final Function(int, String) onDescriptionChanged;

  const ContextImagesEnlargeView({
    super.key,
    required this.images,
    required this.initialIndex,
    required this.onRemove,
    required this.onDescriptionChanged,
  });

  static Future<void> show(
    BuildContext context, {
    required List<ContextImage> images,
    required int initialIndex,
    required Function(int) onRemove,
    required Function(int, String) onDescriptionChanged,
  }) {
    return Navigator.of(context).push(
      PageRouteBuilder(
        opaque: false,
        barrierColor: Colors.black87,
        pageBuilder: (context, _, __) => ContextImagesEnlargeView(
          images: images,
          initialIndex: initialIndex,
          onRemove: onRemove,
          onDescriptionChanged: onDescriptionChanged,
        ),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return FadeTransition(opacity: animation, child: child);
        },
      ),
    );
  }

  @override
  State<ContextImagesEnlargeView> createState() => _ContextImagesEnlargeViewState();
}

class _ContextImagesEnlargeViewState extends State<ContextImagesEnlargeView> {
  late PageController _pageController;
  late List<ContextImage> _localImages;
  late int _currentIndex;
  late TextEditingController _descController;

  @override
  void initState() {
    super.initState();
    _localImages = List.from(widget.images);
    _currentIndex = widget.initialIndex;
    _pageController = PageController(initialPage: _currentIndex);
    _descController = TextEditingController(text: _localImages[_currentIndex].description);
  }

  @override
  void dispose() {
    _pageController.dispose();
    _descController.dispose();
    super.dispose();
  }

  void _onPageChanged(int index) {
    setState(() {
      _currentIndex = index;
      _descController.text = _localImages[_currentIndex].description;
    });
  }

  void _removeCurrent() {
    final idToRemove = _localImages[_currentIndex].id;
    final parentIndex = widget.images.indexWhere((img) => img.id == idToRemove);
    if (parentIndex != -1) {
      widget.onRemove(parentIndex);
    }

    setState(() {
      _localImages.removeAt(_currentIndex);
      if (_localImages.isEmpty) {
        Navigator.of(context).pop();
      } else {
        if (_currentIndex >= _localImages.length) {
          _currentIndex = _localImages.length - 1;
        }
        _descController.text = _localImages[_currentIndex].description;
      }
    });
  }

  void _updateDescription(String val) {
    final idToUpdate = _localImages[_currentIndex].id;
    final parentIndex = widget.images.indexWhere((img) => img.id == idToUpdate);
    if (parentIndex != -1) {
      widget.onDescriptionChanged(parentIndex, val);
    }
    _localImages[_currentIndex].description = val;
  }

  @override
  Widget build(BuildContext context) {
    if (_localImages.isEmpty) return const SizedBox.shrink();

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          PageView.builder(
            controller: _pageController,
            itemCount: _localImages.length,
            onPageChanged: _onPageChanged,
            itemBuilder: (context, index) {
              final img = _localImages[index];
              return Center(
                child: InteractiveViewer(
                  minScale: 0.5,
                  maxScale: 5.0,
                  child: Hero(
                    tag: img.id,
                    child: Image.file(
                      File(img.path),
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
              );
            },
          ),
          Positioned(
            top: 40,
            right: 20,
            child: IconButton(
              icon: const Icon(Icons.close, color: Colors.white, size: 30),
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
          Positioned(
            bottom: 40,
            left: 20,
            right: 20,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.black87,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _descController,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(
                        labelText: 'Description',
                        labelStyle: TextStyle(color: Colors.white70),
                        border: InputBorder.none,
                      ),
                      onChanged: _updateDescription,
                    ),
                  ),
                  const SizedBox(width: 16),
                  IconButton(
                    icon: const Icon(Icons.delete, color: Colors.redAccent),
                    onPressed: _removeCurrent,
                    tooltip: 'Remove Image',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
