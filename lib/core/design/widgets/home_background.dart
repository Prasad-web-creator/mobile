import 'package:flutter/material.dart';

import 'package:claimsupport/core/design/design.dart';

/// Pre-blurred artwork. Flutter selects a resolution variant when available.
class HomeBackground extends StatelessWidget {
  const HomeBackground({super.key, this.extraHeight = 0});

  /// Added to the artwork's height. Home uses it while the list is pulled down,
  /// so the stretched artwork keeps covering the top instead of leaving a gap.
  final double extraHeight;

  @override
  Widget build(BuildContext context) {
    final mode = Theme.of(context).brightness.name;
    return IgnorePointer(
      child: Image.asset(
        'assets/backgrounds/home_bg_$mode.png',
        height: DsSize.homeBackgroundHeight + extraHeight,
        width: double.infinity,
        fit: BoxFit.fill,
        alignment: Alignment.topCenter,
        filterQuality: FilterQuality.high,
        excludeFromSemantics: true,
      ),
    );
  }
}
