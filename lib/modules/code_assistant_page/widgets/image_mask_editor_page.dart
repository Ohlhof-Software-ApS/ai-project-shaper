import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:convert';

import 'package:flutter/material.dart';
import '../utils/global_job_starter.dart';
import '../utils/image_finetune_mode.dart';

/// Simple mask editor for an image that lets the user draw colored strokes,
/// specify a short prompt, and choose imagePromptStrength. On continue it
/// saves a marked image and a mask file next to the original and starts a
/// finetune job using the composed image.
class ImageMaskEditorPage extends StatefulWidget {
  const ImageMaskEditorPage({super.key, required this.imageFilePath});

  final String imageFilePath;

  @override
  State<ImageMaskEditorPage> createState() => _ImageMaskEditorPageState();
}

class _ImageMaskEditorPageState extends State<ImageMaskEditorPage> {
  late Future<_LoadedImage> _loadFuture;
  final _promptController = TextEditingController();
  double _strength = 0.1; // 0.1..1.0
  double _brushWidth = 12;
  Color _brushColor = Colors.redAccent;
  FinetuneMode _mode = FinetuneMode.updateImage;

  // Store strokes in normalized coordinates [0..1] so we can render at any size
  final List<_Stroke> _strokes = [];
  Size _canvasSize = const Size(1, 1); // set from layout

  @override
  void initState() {
    super.initState();
    _loadFuture = _loadImage(widget.imageFilePath);
  }

  @override
  void dispose() {
    _promptController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_LoadedImage>(
      future: _loadFuture,
      builder: (context, snap) {
        final loaded = snap.data;
        final canContinue = snap.connectionState == ConnectionState.done && loaded != null;
        return Scaffold(
          appBar: AppBar(
            title: const Text('Image mask editor'),
            actions: [
              TextButton(
                onPressed: canContinue ? () => _onContinue(loaded) : null,
                child: const Text('Continue'),
              )
            ],
          ),
          body: snap.connectionState != ConnectionState.done
              ? const Center(child: CircularProgressIndicator())
              : _buildEditor(context, loaded!),
        );
      },
    );
  }

  Widget _buildEditor(BuildContext context, _LoadedImage img) {
    return Column(
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              // Fit the image inside while preserving aspect ratio
              final maxW = constraints.maxWidth;
              final maxH = constraints.maxHeight - 200; // leave space for controls
              final scale = _scaleToFit(img.width.toDouble(), img.height.toDouble(), maxW, maxH);
              final dispW = img.width * scale;
              final dispH = img.height * scale;
              final padX = (maxW - dispW) / 2.0;
              final padY = (maxH - dispH) / 2.0;

              _canvasSize = Size(dispW, dispH);

              return Stack(
                children: [
                  Positioned(
                    left: padX,
                    top: padY,
                    width: dispW,
                    height: dispH,
                    child: DecoratedBox(
                      decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceVariant),
                      child: FittedBox(
                        fit: BoxFit.fill,
                        child: SizedBox(
                          width: dispW,
                          height: dispH,
                          child: Stack(
                            children: [
                              Image.memory(img.bytes, fit: BoxFit.fill, width: dispW, height: dispH),
                              _DrawingLayer(
                                width: dispW,
                                height: dispH,
                                strokes: _strokes,
                                onStart: (local) {
                                  setState(() {
                                    _strokes.add(_Stroke(
                                      color: _brushColor,
                                      widthNorm: _brushWidth / dispW,
                                      points: [
                                        Offset(local.dx / dispW, local.dy / dispH),
                                      ],
                                    ));
                                  });
                                },
                                onUpdate: (local) {
                                  setState(() {
                                    if (_strokes.isEmpty) return;
                                    final s = _strokes.last;
                                    s.points.add(Offset(local.dx / dispW, local.dy / dispH));
                                  });
                                },
                                onEnd: () {},
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        const Divider(height: 1),
        _controls(),
      ],
    );
  }

  Widget _controls() {
    final isUpdateMode = _mode == FinetuneMode.updateImage;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Text('Brush'),
              const SizedBox(width: 8),
              DropdownButton<Color>(
                value: _brushColor,
                items: const [
                  Colors.redAccent,
                  Colors.greenAccent,
                  Colors.blueAccent,
                  Colors.amber,
                  Colors.purpleAccent,
                  Colors.cyanAccent,
                ].map((c) {
                  return DropdownMenuItem<Color>(
                    value: c,
                    child: Container(width: 24, height: 24, color: c),
                  );
                }).toList(),
                onChanged: (c) => setState(() => _brushColor = c ?? _brushColor),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Row(
                  children: [
                    const Text('Width'),
                    Expanded(
                      child: Slider(
                        min: 4,
                        max: 64,
                        value: _brushWidth,
                        onChanged: (v) => setState(() => _brushWidth = v),
                      ),
                    ),
                    Text(_brushWidth.toStringAsFixed(0)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const Text('Mode'),
              const SizedBox(width: 8),
              DropdownButton<FinetuneMode>(
                value: _mode,
                items: const [
                  DropdownMenuItem(
                    value: FinetuneMode.createFromImage,
                    child: Text('Create from image'),
                  ),
                  DropdownMenuItem(
                    value: FinetuneMode.updateImage,
                    child: Text('Update image'),
                  ),
                ],
                onChanged: (v) => setState(() => _mode = v ?? _mode),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: TextField(
                  controller: _promptController,
                  maxLength: 500,
                  decoration: const InputDecoration(
                    labelText: 'Short finetune prompt (max 500 chars)',
                    border: OutlineInputBorder(),
                    counterText: '',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Opacity(
                opacity: isUpdateMode ? 0.5 : 1.0,
                child: const Text('Strength'),
              ),
              const SizedBox(width: 8),
              IgnorePointer(
                ignoring: isUpdateMode,
                child: DropdownButton<double>(
                  value: _strength,
                  items: List<double>.generate(10, (i) => (i + 1) / 10)
                      .map((v) => DropdownMenuItem<double>(
                            value: v,
                            child: Text(v.toStringAsFixed(1)),
                          ))
                      .toList(),
                  onChanged: (v) => setState(() => _strength = v ?? _strength),
                ),
              ),
              const SizedBox(width: 16),
              ElevatedButton.icon(
                onPressed: () => setState(() => _strokes.clear()),
                icon: const Icon(Icons.delete_sweep),
                label: const Text('Clear markings'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _onContinue(_LoadedImage loaded) async {
    try {
      // Render mask and marked image at original image resolution
      // final maskBytes = await _renderMaskPng(loaded.width, loaded.height);
      final markedBytes = await _composeMarkedPng(loaded);

      // Save next to original file
      // final dirPath = _dirOf(widget.imageFilePath);
      // final baseName = _baseNameNoExt(widget.imageFilePath);
      // final markedPath = _join(dirPath, '${baseName}_marked.png');
      // final maskPath = _join(dirPath, '${baseName}_mask.png');

      // await File(markedPath).writeAsBytes(markedBytes);
      // await File(maskPath).writeAsBytes(maskBytes);

      // Prepare API call
      final prompt = _promptController.text.trim();

      // Choose which image to send to the model
      // - createFromImage: use the marked image to emphasize areas
      // - updateImage: use the original image (model updates in-place semantics)
      final bytesForApi = markedBytes;
      final b64 = base64Encode(bytesForApi);

      final titleSuffix =
          _mode == FinetuneMode.createFromImage ? 'mask ${_strength.toStringAsFixed(1)}' : 'update';

      await GlobalJobStarter.instance.startImageFinetuneJob(
        prompt: prompt.isEmpty ? 'Improve marked areas' : prompt,
        imageBase64: b64,
        imagePromptStrength: _mode == FinetuneMode.createFromImage ? _strength : null,
        mode: _mode,
        titleSuffix: titleSuffix,
      );

      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to process image: $e')),
      );
    }
  }

  Future<_LoadedImage> _loadImage(String filePath) async {
    final bytes = await File(filePath).readAsBytes();
    final uiImg = await decodeImageFromList(bytes);
    return _LoadedImage(bytes: bytes, width: uiImg.width, height: uiImg.height);
  }

  double _scaleToFit(double iw, double ih, double mw, double mh) {
    final sx = mw / iw;
    final sy = mh / ih;
    return sx < sy ? sx : sy;
  }

  Future<Uint8List> _renderMaskPng(int outW, int outH) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, outW.toDouble(), outH.toDouble()));

    for (final s in _strokes) {
      final paint = Paint()
        ..color = s.color
        ..strokeWidth = (s.widthNorm * outW)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      final path = Path();
      final points = s.points;
      if (points.isEmpty) continue;
      path.moveTo(points.first.dx * outW, points.first.dy * outH);
      for (int i = 1; i < points.length; i++) {
        path.lineTo(points[i].dx * outW, points[i].dy * outH);
      }
      canvas.drawPath(path, paint);
    }

    final img = await recorder.endRecording().toImage(outW, outH);
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    return bytes!.buffer.asUint8List();
  }

  Future<Uint8List> _composeMarkedPng(_LoadedImage base) async {
    final outW = base.width;
    final outH = base.height;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, outW.toDouble(), outH.toDouble()));

    // Draw base image
    final codec = await ui.instantiateImageCodec(base.bytes);
    final fi = await codec.getNextFrame();
    canvas.drawImageRect(
      fi.image,
      Rect.fromLTWH(0, 0, fi.image.width.toDouble(), fi.image.height.toDouble()),
      Rect.fromLTWH(0, 0, outW.toDouble(), outH.toDouble()),
      Paint(),
    );

    // Draw strokes
    for (final s in _strokes) {
      final paint = Paint()
        ..color = s.color
        ..strokeWidth = (s.widthNorm * outW)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      final path = Path();
      final points = s.points;
      if (points.isEmpty) continue;
      path.moveTo(points.first.dx * outW, points.first.dy * outH);
      for (int i = 1; i < points.length; i++) {
        path.lineTo(points[i].dx * outW, points[i].dy * outH);
      }
      canvas.drawPath(path, paint);
    }

    final img = await recorder.endRecording().toImage(outW, outH);
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    return bytes!.buffer.asUint8List();
  }

  String _dirOf(String path) {
    final sep = Platform.pathSeparator;
    final idx = path.lastIndexOf(sep);
    if (idx == -1) return '.';
    return path.substring(0, idx);
  }

  String _baseNameNoExt(String path) {
    final sep = Platform.pathSeparator;
    final idx = path.lastIndexOf(sep);
    final name = idx == -1 ? path : path.substring(idx + 1);
    final dot = name.lastIndexOf('.');
    return dot == -1 ? name : name.substring(0, dot);
  }

  String _join(String dir, String name) {
    final sep = Platform.pathSeparator;
    if (dir.endsWith(sep)) return '$dir$name';
    return '$dir$sep$name';
  }
}

class _DrawingLayer extends StatelessWidget {
  const _DrawingLayer({
    required this.width,
    required this.height,
    required this.strokes,
    required this.onStart,
    required this.onUpdate,
    required this.onEnd,
  });

  final double width;
  final double height;
  final List<_Stroke> strokes;
  final ValueChanged<Offset> onStart;
  final ValueChanged<Offset> onUpdate;
  final VoidCallback onEnd;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onPanStart: (d) => onStart(d.localPosition),
      onPanUpdate: (d) => onUpdate(d.localPosition),
      onPanEnd: (_) => onEnd(),
      child: CustomPaint(
        size: Size(width, height),
        painter: _MaskPainter(strokes: strokes),
      ),
    );
  }
}

class _MaskPainter extends CustomPainter {
  _MaskPainter({required this.strokes});
  final List<_Stroke> strokes;

  @override
  void paint(Canvas canvas, Size size) {
    for (final s in strokes) {
      final paint = Paint()
        ..color = s.color
        ..strokeWidth = s.widthNorm * size.width
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      final path = Path();
      final pts = s.points;
      if (pts.isEmpty) continue;
      path.moveTo(pts.first.dx * size.width, pts.first.dy * size.height);
      for (int i = 1; i < pts.length; i++) {
        path.lineTo(pts[i].dx * size.width, pts[i].dy * size.height);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _MaskPainter oldDelegate) => true;
}

class _Stroke {
  _Stroke({required this.color, required this.widthNorm, required this.points});
  final Color color;
  final double widthNorm; // relative to canvas width
  final List<Offset> points;
}

class _LoadedImage {
  _LoadedImage({required this.bytes, required this.width, required this.height});
  final Uint8List bytes;
  final int width;
  final int height;
}
