import 'package:flutter/material.dart';

/// The Policy Pal logo. Use this everywhere the brand mark appears so a new logo
/// only has to change [asset] (regenerate it with tool/brand/generate_icons.py).
///
/// The image already carries its rounded tile shape and transparent corners, so
/// it is drawn without any extra clipping.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, required this.size});

  static const asset = 'assets/logo.png';

  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
    asset,
    width: size,
    height: size,
    fit: BoxFit.contain,
    filterQuality: FilterQuality.high,
    excludeFromSemantics: true,
  );
}
