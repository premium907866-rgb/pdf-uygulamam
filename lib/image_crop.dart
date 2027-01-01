// Sayfaya eklenen gorseli kirpma ekrani.
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

class CroppedImage {
  final Uint8List bytes;
  final double widthPart; // eski genisligin ne kadari kaldi (0..1)
  final double aspect; // en / boy
  const CroppedImage(this.bytes, this.widthPart, this.aspect);
}

class ImageCropScreen extends StatefulWidget {
  final Uint8List bytes;
  const ImageCropScreen({super.key, required this.bytes});

  @override
  State<ImageCropScreen> createState() => _ImageCropScreenState();
}

class _ImageCropScreenState extends State<ImageCropScreen> {
  static const _full = Rect.fromLTRB(0, 0, 1, 1);
  static const _min = 0.08;
  ui.Image? _img;
  Rect _r = _full; // secim, resme gore 0..1
  int _corner = -1; // -1 tasi; 0 sol ust, 1 sag ust, 2 sol alt, 3 sag alt
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _decode();
  }

  Future<void> _decode() async {
    try {
      final codec = await ui.instantiateImageCodec(widget.bytes);
      final img = (await codec.getNextFrame()).image;
      codec.dispose();
      if (!mounted) {
        img.dispose();
        return;
      }
      setState(() => _img = img);
    } catch (_) {
      if (mounted) Navigator.pop(context);
    }
  }

  @override
  void dispose() {
    _img?.dispose();
    super.dispose();
  }

  void _start(Offset p, Size s) {
    final corners = [_r.topLeft, _r.topRight, _r.bottomLeft, _r.bottomRight];
    _corner = -1;
    var best = 44.0;
    for (var i = 0; i < 4; i++) {
      final d = (Offset(corners[i].dx * s.width, corners[i].dy * s.height) - p).distance;
      if (d < best) {
        best = d;
        _corner = i;
      }
    }
  }

  void _drag(Offset delta, Size s) {
    final dx = delta.dx / s.width, dy = delta.dy / s.height;
    var l = _r.left, t = _r.top, r = _r.right, b = _r.bottom;
    if (_corner < 0) {
      final mx = dx.clamp(-l, 1 - r).toDouble();
      final my = dy.clamp(-t, 1 - b).toDouble();
      l += mx;
      r += mx;
      t += my;
      b += my;
    } else {
      if (_corner.isEven) {
        l = (l + dx).clamp(0.0, math.max(0.0, r - _min)).toDouble();
      } else {
        r = (r + dx).clamp(math.min(1.0, l + _min), 1.0).toDouble();
      }
      if (_corner < 2) {
        t = (t + dy).clamp(0.0, math.max(0.0, b - _min)).toDouble();
      } else {
        b = (b + dy).clamp(math.min(1.0, t + _min), 1.0).toDouble();
      }
    }
    setState(() => _r = Rect.fromLTRB(l, t, r, b));
  }

  Future<void> _apply() async {
    final img = _img;
    if (img == null || _busy) return;
    if (_r == _full) {
      Navigator.pop(context);
      return;
    }
    setState(() => _busy = true);
    try {
      final src = Rect.fromLTRB(_r.left * img.width, _r.top * img.height, _r.right * img.width, _r.bottom * img.height);
      final w = math.max(1, src.width.round());
      final h = math.max(1, src.height.round());
      final rec = ui.PictureRecorder();
      Canvas(rec).drawImageRect(img, src, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), Paint()..filterQuality = FilterQuality.high);
      final pic = rec.endRecording();
      final out = await pic.toImage(w, h);
      pic.dispose();
      final data = await out.toByteData(format: ui.ImageByteFormat.png);
      out.dispose();
      if (!mounted) return;
      if (data == null) throw 'bos';
      Navigator.pop(context, CroppedImage(data.buffer.asUint8List(), _r.width, w / h));
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(persist: false, duration: Duration(milliseconds: 4000), content: Text('Kırpılamadı.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final img = _img;
    return Scaffold(
      backgroundColor: const Color(0xFF121417),
      appBar: AppBar(
        title: const Text('Görseli Kırp'),
        actions: [TextButton(onPressed: img == null || _busy ? null : _apply, child: const Text('Uygula'))],
      ),
      body: img == null
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: AspectRatio(
                    aspectRatio: img.width / img.height,
                    child: LayoutBuilder(
                      builder: (_, c) {
                        final s = Size(c.maxWidth, c.maxHeight);
                        return GestureDetector(
                          onPanDown: (d) => _start(d.localPosition, s),
                          onPanUpdate: (d) => _drag(d.delta, s),
                          child: CustomPaint(foregroundPainter: _CropPainter(_r), child: Image.memory(widget.bytes, fit: BoxFit.fill)),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}

class _CropPainter extends CustomPainter {
  final Rect r;
  const _CropPainter(this.r);

  @override
  void paint(Canvas canvas, Size size) {
    final box = Rect.fromLTRB(r.left * size.width, r.top * size.height, r.right * size.width, r.bottom * size.height);
    final shade = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRect(box);
    canvas.drawPath(shade, Paint()..color = const Color(0x99000000));
    canvas.drawRect(
        box,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = Colors.white);
    for (final p in [box.topLeft, box.topRight, box.bottomLeft, box.bottomRight]) {
      canvas.drawCircle(p, 10, Paint()..color = const Color(0xFF1E88FF));
    }
  }

  @override
  bool shouldRepaint(_CropPainter old) => old.r != r;
}
