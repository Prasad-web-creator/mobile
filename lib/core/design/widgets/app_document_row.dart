import 'dart:math' as math;

import 'package:claimsupport/core/localization/localization.dart';
import 'package:flutter/material.dart';

import 'package:claimsupport/core/design/app_icons.dart';
import 'package:claimsupport/core/design/design.dart';
import 'package:claimsupport/core/design/widgets/app_illustration.dart';
import 'package:claimsupport/core/design/widgets/app_pressable.dart';
import 'package:claimsupport/core/design/widgets/app_selection_checkbox.dart';
import 'package:claimsupport/core/design/widgets/document_card.dart';

enum AppDocumentState {
  ready(null),
  expired('Expired'),
  reading('Reading…'),
  failed('Couldn’t read'),
  unknown('Status unavailable');

  const AppDocumentState(this.label);
  final String? label;
}

class AppDocumentRow extends StatelessWidget {
  const AppDocumentRow({
    super.key,
    required this.type,
    required this.title,
    this.meta = '',
    this.timestamp,
    this.state = AppDocumentState.ready,
    this.selected,
    this.addAction = false,
    this.checkbox = false,
    this.grouped = false,
    this.category,
    this.leadingIcon,
    this.onLongPress,
    this.progress,
    required this.onTap,
  });

  final DocumentCardType type;
  final String title;
  final String meta;
  final String? timestamp;
  final AppDocumentState state;

  /// Pass a value when this row represents a selection rather than navigation.
  final bool? selected;
  final bool addAction;
  final bool checkbox;
  final bool grouped;
  final String? category;
  final IconData? leadingIcon;
  final VoidCallback? onLongPress;
  final VoidCallback? onTap;

  /// While [state] is reading: how far along it is (0–1), shown as a bar inside
  /// the card. Null shows a moving bar, for reads whose progress isn't known.
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final warm = type == DocumentCardType.prescription;
    final title = this.title.trim().isEmpty
        ? (warm ? context.l10n.sharedPrescription : context.l10n.sharedPolicy)
        : this.title;
    final issue = state == AppDocumentState.expired || state == AppDocumentState.failed;
    final label = switch (state) {
      AppDocumentState.ready => null,
      AppDocumentState.expired => context.l10n.sharedExpired,
      AppDocumentState.reading => context.l10n.sharedReading,
      AppDocumentState.failed => context.l10n.sharedCouldNotRead,
      AppDocumentState.unknown => context.l10n.sharedStatusUnavailable,
    };
    final description = [?category, title, meta, ?timestamp, ?label].where((part) => part.isNotEmpty).join(', ');
    final metaStyle = AppTextStyles.captionRegular.copyWith(color: colors.textSecondary);
    final isSelected = selected == true;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final badge = label == null
        ? null
        : DecoratedBox(
            decoration: ShapeDecoration(
              color: issue ? colors.statusNotCoveredBackground : colors.surfaceSelected,
              shape: DsShape.shape(DsShape.radiusFull),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: DsSpace.s8, vertical: DsSpace.s2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: DsSpace.s4,
                children: [
                  if (state == AppDocumentState.reading)
                    SizedBox.square(
                      dimension: 10,
                      child: CircularProgressIndicator(
                        strokeWidth: 1.5,
                        value: DsMotion.reduced(context) ? 0.7 : null,
                        color: colors.textLink,
                      ),
                    ),
                  Text(
                    label,
                    style: AppTextStyles.chip.copyWith(color: issue ? colors.statusNotCovered : colors.textLink),
                  ),
                ],
              ),
            ),
          );
    final inlineBadge = state == AppDocumentState.expired || state == AppDocumentState.reading;
    return Semantics(
      selected: checkbox ? null : selected,
      checked: checkbox ? selected : null,
      enabled: onTap != null,
      label: onTap == null ? description : null,
      child: AppPressableSurface(
        color: grouped ? (isSelected ? colors.surfaceSelected : Colors.transparent) : colors.surfaceCard,
        border: grouped
            ? BorderSide.none
            : BorderSide(
                color: isSelected ? colors.buttonPrimary : colors.borderSubtle,
                width: isSelected ? 2 : DsShape.strokeDefault,
              ),
        radius: grouped ? 0 : DsShape.radiusLg,
        onTap: onTap,
        onLongPress: onLongPress,
        semanticLabel: description,
        child: ExcludeSemantics(
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: leadingIcon != null ? 0 : DsSpace.s16,
              vertical: grouped ? DsSpace.s12 : DsSpace.s8,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    SizedBox.square(
                      dimension: leadingIcon != null ? 42 : 48,
                      child: DecoratedBox(
                        decoration: ShapeDecoration(
                          // Phase F §0.4: mini illustration tile — #F4F6FA light / transparent dark.
                          color: addAction
                              ? colors.buttonPrimary
                              : isDark
                              ? Colors.transparent
                              : colors.surfaceCardSubtle,
                          shape: DsShape.shape(
                            14,
                            side: leadingIcon != null && !addAction
                                ? BorderSide(color: colors.borderSubtle)
                                : BorderSide.none,
                          ),
                        ),
                        child: addAction || leadingIcon != null
                            ? Icon(
                                leadingIcon ?? AppIcons.plus,
                                color: addAction ? colors.textOnButton : colors.iconDefault,
                              )
                            : Padding(
                                padding: const EdgeInsets.all(DsSpace.s4),
                                child: FittedBox(
                                  fit: BoxFit.contain,
                                  child: AppIllustration(
                                    warm ? AppIllustrationKind.prescription : AppIllustrationKind.policy,
                                  ),
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(width: DsSpace.s12),
                    Expanded(
                      child: _SizeChange(
                        alignment: Alignment.topLeft,
                        child: AnimatedSwitcher(
                          duration: DsMotion.reduced(context) ? Duration.zero : DsMotion.slow,
                          switchInCurve: DsMotion.baseCurve,
                          switchOutCurve: DsMotion.fastCurve,
                          layoutBuilder: (current, previous) =>
                              Stack(alignment: Alignment.topLeft, children: [...previous, ?current]),
                          child: Column(
                            key: ValueKey((title, meta, timestamp, state == AppDocumentState.reading)),
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (category case final name?)
                                Text(name, style: AppTextStyles.captionRegular.copyWith(color: colors.textSecondary)),
                              Text(
                                title,
                                maxLines: grouped && selected != null ? 1 : 2,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.rowTitle.copyWith(color: colors.textPrimary),
                              ),
                              if (timestamp case final time?)
                                Wrap(
                                  spacing: DsSpace.s8,
                                  children: [
                                    if (meta.isNotEmpty)
                                      Text(meta, maxLines: 1, overflow: TextOverflow.ellipsis, style: metaStyle),
                                    Text(time, style: metaStyle),
                                  ],
                                )
                              else if (meta.isNotEmpty)
                                Text(meta, maxLines: 1, overflow: TextOverflow.ellipsis, style: metaStyle),
                              if (!inlineBadge && badge != null) badge,
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (inlineBadge && badge != null) ...[const SizedBox(width: DsSpace.s8), badge],
                    const SizedBox(width: DsSpace.s8),
                    if (selected == null && (onTap != null || leadingIcon != null))
                      Icon(AppIcons.caretRight, size: DsSize.iconSm, color: colors.iconDefault)
                    else if (selected != null && checkbox)
                      AppSelectionCheckbox(checked: isSelected)
                    else if (selected != null)
                      SizedBox.square(
                        dimension: DsSize.iconXl,
                        child: DecoratedBox(
                          decoration: ShapeDecoration(
                            color: isSelected ? colors.buttonPrimary : null,
                            shape: DsShape.shape(
                              DsShape.radiusFull,
                              side: BorderSide(color: isSelected ? colors.buttonPrimary : colors.borderStrong),
                            ),
                          ),
                          child: isSelected
                              ? Center(child: Icon(Icons.circle, size: 8, color: colors.surfaceCard))
                              : null,
                        ),
                      ),
                  ],
                ),
                // The bar lives inside the card while it reads, then folds away.
                _SizeChange(
                  child: state == AppDocumentState.reading
                      ? Padding(
                          padding: EdgeInsets.only(
                            top: DsSpace.s8,
                            left: leadingIcon != null ? 0 : 60,
                            bottom: grouped ? 0 : DsSpace.s4,
                          ),
                          child: AppReadingBar(progress: progress),
                        )
                      : const SizedBox(width: double.infinity),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Animates size changes (motion/slow); with reduce motion on, changes size at once.
/// (A zero-length AnimatedSize trips a layout assertion, so it is left out.)
class _SizeChange extends StatelessWidget {
  const _SizeChange({required this.child, this.alignment = Alignment.center});

  final Widget child;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) => DsMotion.reduced(context)
      ? child
      : AnimatedSize(duration: DsMotion.slow, curve: DsMotion.slowCurve, alignment: alignment, child: child);
}

/// A slim progress bar for a document being read. With a [progress] it eases to
/// that value; without one it shows a short segment sliding across.
class AppReadingBar extends StatefulWidget {
  const AppReadingBar({super.key, this.progress});

  final double? progress;

  @override
  State<AppReadingBar> createState() => _AppReadingBarState();
}

class _AppReadingBarState extends State<AppReadingBar> with SingleTickerProviderStateMixin {
  late final AnimationController _slide = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  void _sync() {
    if (widget.progress == null && !DsMotion.reduced(context)) {
      if (!_slide.isAnimating) _slide.repeat();
    } else {
      _slide.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(AppReadingBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  @override
  void dispose() {
    _slide.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    const height = 4.0;
    final track = DecoratedBox(
      decoration: ShapeDecoration(color: colors.borderSubtle, shape: const StadiumBorder()),
    );
    Widget fill(double from, double to) => FractionallySizedBox(
      alignment: Alignment.centerLeft,
      widthFactor: 1,
      child: CustomPaint(
        painter: _BarPainter(from: from, to: to, color: colors.buttonPrimary),
      ),
    );
    final progress = widget.progress;
    return ExcludeSemantics(
      child: SizedBox(
        height: height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            track,
            if (progress != null)
              TweenAnimationBuilder<double>(
                tween: Tween(end: progress.clamp(0.0, 1.0)),
                duration: DsMotion.reduced(context) ? Duration.zero : const Duration(milliseconds: 450),
                curve: DsMotion.baseCurve,
                builder: (context, value, _) => fill(0, value),
              )
            else if (DsMotion.reduced(context))
              fill(0, 0.45)
            else
              AnimatedBuilder(
                animation: _slide,
                builder: (context, _) {
                  final t = Curves.easeInOut.transform(_slide.value);
                  return fill(t * 1.3 - 0.3, t * 1.3);
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _BarPainter extends CustomPainter {
  const _BarPainter({required this.from, required this.to, required this.color});

  final double from;
  final double to;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final left = from.clamp(0.0, 1.0) * size.width;
    final right = to.clamp(0.0, 1.0) * size.width;
    if (right - left <= 0) return;
    canvas.drawRRect(
      RRect.fromLTRBR(left, 0, math.max(right, left + size.height), size.height, Radius.circular(size.height / 2)),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_BarPainter old) => old.from != from || old.to != to || old.color != color;
}
