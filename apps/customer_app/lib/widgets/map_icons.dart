import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

/// The map markers, drawn in code so they stay sharp on every screen: a
/// motorcycle seen from above (so it can turn with the direction of travel), a
/// round pickup point and a square delivery point.
class MapIcons {
  const MapIcons({
    required this.rider,
    required this.pickup,
    required this.delivery,
  });

  final BitmapDescriptor rider;
  final BitmapDescriptor pickup;
  final BitmapDescriptor delivery;

  static const riderSize = Size(40, 60);
  static const pointSize = Size(26, 26);

  static Future<MapIcons> load() async {
    Future<BitmapDescriptor> icon(
      Size size,
      void Function(Canvas) paint,
    ) async => BitmapDescriptor.bytes(
      await renderPng(size, paint),
      width: size.width,
      height: size.height,
    );

    return MapIcons(
      rider: await icon(riderSize, paintRider),
      pickup: await icon(pointSize, paintPickup),
      delivery: await icon(pointSize, paintDelivery),
    );
  }

  static Future<Uint8List> renderPng(
    Size size,
    void Function(Canvas) paint, {
    double scale = 3,
  }) async {
    final recorder = ui.PictureRecorder();
    paint(Canvas(recorder)..scale(scale));
    final picture = recorder.endRecording();
    final image = await picture.toImage(
      (size.width * scale).round(),
      (size.height * scale).round(),
    );
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    picture.dispose();
    return data!.buffer.asUint8List();
  }

  static const _ink = Color(0xFF17171B);

  static Paint _fill(Color c) => Paint()
    ..color = c
    ..isAntiAlias = true;

  static Paint _line(Color c, double width) => Paint()
    ..color = c
    ..strokeWidth = width
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..isAntiAlias = true;

  static RRect _box(double cx, double top, double w, double h, double r) =>
      RRect.fromRectAndRadius(
        Rect.fromLTWH(cx - w / 2, top, w, h),
        Radius.circular(r),
      );

  /// Top-down delivery motorcycle pointing north (up), 40 x 60.
  static void paintRider(Canvas canvas) {
    const cx = 20.0;
    canvas.drawOval(
      const Rect.fromLTWH(8, 8, 26, 50),
      Paint()
        ..color = const Color(0x40000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    canvas.drawRRect(_box(cx, 2, 7, 15, 3.5), _fill(_ink)); // front wheel
    canvas.drawRRect(_box(cx, 43, 8, 15, 4), _fill(_ink)); // rear wheel

    final body = _box(cx, 11, 15, 38, 7.5);
    canvas.drawRRect(body.inflate(1.4), _fill(Colors.white));
    canvas.drawRRect(body, _fill(_ink));

    canvas.drawLine(
      const Offset(8, 18),
      const Offset(32, 18),
      _line(_ink, 3),
    ); // handlebars
    canvas.drawCircle(const Offset(cx, 13), 2.2, _fill(Colors.white)); // light

    // rider: shoulders, then helmet with a visor facing forward
    canvas.drawOval(
      const Rect.fromLTWH(9, 24, 22, 13),
      _fill(const Color(0xFF45454D)),
    );
    canvas.drawCircle(const Offset(cx, 27), 7.5, _fill(Colors.white));
    canvas.drawCircle(const Offset(cx, 27), 7.5, _line(_ink, 1.6));
    canvas.drawArc(
      const Rect.fromLTWH(15, 22, 10, 10),
      3.77,
      1.88,
      false,
      _line(_ink, 2.4),
    );

    // delivery box on the back
    final box = _box(cx, 37, 19, 16, 3.5);
    canvas.drawRRect(box, _fill(Colors.white));
    canvas.drawRRect(box, _line(_ink, 2));
    canvas.drawLine(
      const Offset(14, 45),
      const Offset(26, 45),
      _line(_ink, 1.4),
    );
  }

  static void _shadow(Canvas canvas) => canvas.drawCircle(
    const Offset(13, 14),
    11,
    Paint()
      ..color = const Color(0x40000000)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
  );

  static void paintPickup(Canvas canvas) {
    _shadow(canvas);
    canvas.drawCircle(const Offset(13, 13), 11, _fill(Colors.white));
    canvas.drawCircle(const Offset(13, 13), 9, _fill(_ink));
    canvas.drawCircle(const Offset(13, 13), 3.2, _fill(Colors.white));
  }

  static void paintDelivery(Canvas canvas) {
    _shadow(canvas);
    canvas.drawRRect(_box(13, 2, 22, 22, 6), _fill(Colors.white));
    canvas.drawRRect(_box(13, 4, 18, 18, 4), _fill(_ink));
    canvas.drawRRect(_box(13, 10, 6, 6, 1.2), _fill(Colors.white));
  }
}

/// Null until drawn (a few milliseconds); maps fall back to default pins.
final mapIconsProvider = FutureProvider<MapIcons>((ref) => MapIcons.load());
