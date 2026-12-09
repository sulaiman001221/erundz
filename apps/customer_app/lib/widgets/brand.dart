import 'package:flutter/material.dart';

/// The Erundz "E". One black image, recoloured wherever it is used.
class LogoMark extends StatelessWidget {
  const LogoMark({super.key, required this.width, this.color});

  /// The mark's width in the file: 1771 x 1467.
  static const aspect = 1771 / 1467;

  final double width;

  /// Paints the whole mark this colour (e.g. white on a dark background).
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/logo_mark.png',
      width: width,
      height: width / aspect,
      color: color,
      colorBlendMode: BlendMode.srcIn,
      filterQuality: FilterQuality.high,
      semanticLabel: 'Erundz',
    );
  }
}
