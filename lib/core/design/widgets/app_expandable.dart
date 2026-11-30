import 'package:flutter/material.dart';

import 'package:claimsupport/core/design/design.dart';

/// Accordion body: grows open and shrinks shut (motion/slow) while its content
/// fades, and drops the content from the tree once fully closed.
/// With reduce motion on, it opens and closes instantly.
class AppExpandable extends StatefulWidget {
  const AppExpandable({super.key, required this.expanded, required this.child});

  final bool expanded;
  final Widget child;

  @override
  State<AppExpandable> createState() => _AppExpandableState();
}

class _AppExpandableState extends State<AppExpandable> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: DsMotion.slow,
    value: widget.expanded ? 1 : 0,
  );
  late final Animation<double> _size = CurvedAnimation(parent: _controller, curve: DsMotion.slowCurve);
  late final Animation<double> _fade = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0.25, 1, curve: Curves.easeOut),
    reverseCurve: const Interval(0.4, 1, curve: Curves.easeIn),
  );

  @override
  void didUpdateWidget(AppExpandable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.expanded == widget.expanded) return;
    if (DsMotion.reduced(context)) {
      _controller.value = widget.expanded ? 1 : 0;
    } else if (widget.expanded) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, child) => _controller.isDismissed
        ? const SizedBox(width: double.infinity)
        : ClipRect(
            child: Align(
              alignment: Alignment.topCenter,
              heightFactor: _size.value,
              child: FadeTransition(opacity: _fade, child: child),
            ),
          ),
    child: widget.child,
  );
}
