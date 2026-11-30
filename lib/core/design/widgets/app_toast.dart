import 'dart:async';

import 'package:flutter/material.dart';

import 'package:claimsupport/core/design/design.dart';
import 'package:claimsupport/core/theme/app_tokens.dart';

export 'package:claimsupport/core/theme/app_tokens.dart' show AppTone;

/// Unified notification manager: displays a non-overlapping floating banner at the top of the screen.
/// Avoids covering bottom action bars, bottom navigation bars, and inputs.
class AppNotification {
  static OverlayEntry? _currentEntry;
  static Timer? _dismissTimer;

  /// Shows a top-floating notification banner. Replaces any active notification to prevent stacking.
  static void show(
    BuildContext context, {
    required String message,
    AppTone tone = AppTone.neutral,
    String? title,
    Duration duration = const Duration(seconds: 3),
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    hide();

    final overlay = Navigator.maybeOf(context, rootNavigator: true)?.overlay ?? Overlay.maybeOf(context);
    if (overlay == null) {
      // Fallback to scaffold messenger if overlay is not available
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text(message)),
      );
      return;
    }

    OverlayEntry? entry;
    entry = OverlayEntry(
      builder: (ctx) => _AppNotificationBanner(
        message: message,
        tone: tone,
        title: title,
        duration: duration,
        actionLabel: actionLabel,
        onAction: onAction,
        onDismiss: () {
          if (_currentEntry == entry) {
            hide();
          }
        },
      ),
    );

    _currentEntry = entry;
    overlay.insert(entry);
  }

  /// Convenience helper for error notifications.
  static void error(
    BuildContext context, {
    required String message,
    String? title,
    Duration duration = const Duration(seconds: 4),
  }) {
    show(context, message: message, tone: AppTone.danger, title: title, duration: duration);
  }

  /// Convenience helper for success notifications.
  static void success(
    BuildContext context, {
    required String message,
    String? title,
    Duration duration = const Duration(seconds: 3),
  }) {
    show(context, message: message, tone: AppTone.success, title: title, duration: duration);
  }

  /// Convenience helper for warning notifications.
  static void warning(
    BuildContext context, {
    required String message,
    String? title,
    Duration duration = const Duration(seconds: 3),
  }) {
    show(context, message: message, tone: AppTone.warning, title: title, duration: duration);
  }

  /// Convenience helper for info notifications.
  static void info(
    BuildContext context, {
    required String message,
    String? title,
    Duration duration = const Duration(seconds: 3),
  }) {
    show(context, message: message, tone: AppTone.info, title: title, duration: duration);
  }

  /// Dismisses any active notification banner.
  static void hide() {
    _dismissTimer?.cancel();
    _dismissTimer = null;
    if (_currentEntry != null) {
      try {
        if (_currentEntry!.mounted) {
          _currentEntry?.remove();
        }
      } catch (_) {}
      _currentEntry = null;
    }
  }
}

class _AppNotificationBanner extends StatefulWidget {
  final String message;
  final AppTone tone;
  final String? title;
  final Duration duration;
  final VoidCallback onDismiss;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _AppNotificationBanner({
    required this.message,
    required this.tone,
    this.title,
    this.duration = const Duration(seconds: 3),
    required this.onDismiss,
    this.actionLabel,
    this.onAction,
  });

  @override
  State<_AppNotificationBanner> createState() => _AppNotificationBannerState();
}

class _AppNotificationBannerState extends State<_AppNotificationBanner> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<Offset> _offsetAnimation;
  late final Animation<double> _fadeAnimation;
  Timer? _autoDismissTimer;
  bool _isDismissing = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
      reverseDuration: const Duration(milliseconds: 220),
    );
    _offsetAnimation = Tween<Offset>(
      begin: const Offset(0, -0.4),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));
    _fadeAnimation = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
    _controller.forward();

    if (widget.duration > Duration.zero) {
      _autoDismissTimer = Timer(widget.duration, _handleDismiss);
    }
  }

  @override
  void dispose() {
    _autoDismissTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _handleDismiss() async {
    if (!mounted || _isDismissing) return;
    _isDismissing = true;
    _autoDismissTimer?.cancel();
    try {
      await _controller.reverse();
    } catch (_) {}
    if (mounted) {
      widget.onDismiss();
    }
  }

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final topPadding = mediaQuery.padding.top + DsSpace.s8;
    final leftPadding = mediaQuery.padding.left + DsSpace.s16;
    final rightPadding = mediaQuery.padding.right + DsSpace.s16;

    // Inverted: a dark toast in light mode, a light one in dark mode, so it
    // stands apart from whatever screen it covers. Colours come from the other
    // mode's palette, where they're made for that background.
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = dark ? AppColors.light : AppColors.dark;
    final surface = context.colors.surfaceToast;
    final (IconData icon, Color iconColor) = switch (widget.tone) {
      AppTone.success => (Icons.verified_rounded, ink.statusCovered),
      AppTone.danger => (Icons.warning_rounded, ink.statusNotCovered),
      AppTone.warning => (Icons.warning_rounded, ink.statusPartialDot),
      _ => (Icons.info_rounded, ink.textLink),
    };
    final title = widget.title?.trim() ?? '';
    final headline = title.isNotEmpty ? title : widget.message;
    final description = title.isNotEmpty ? widget.message : null;
    final action = widget.actionLabel;

    return Positioned(
      top: topPadding,
      left: leftPadding,
      right: rightPadding,
      child: Material(
        type: MaterialType.transparency,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SlideTransition(
              position: _offsetAnimation,
              child: FadeTransition(
                opacity: _fadeAnimation,
                child: Dismissible(
                  key: const ValueKey('app_notification_banner_dismissible'),
                  direction: DismissDirection.up,
                  onDismissed: (_) {
                    _autoDismissTimer?.cancel();
                    widget.onDismiss();
                  },
                  child: Semantics(
                    liveRegion: true,
                    child: GestureDetector(
                      onTap: action == null ? _handleDismiss : null,
                      child: DecoratedBox(
                        decoration: ShapeDecoration(
                          color: surface,
                          shape: DsShape.shape(
                            DsShape.radiusLg,
                            side: BorderSide(color: ink.borderSubtle),
                          ),
                          shadows: DsEffect.toastShadows,
                        ),
                        child: Padding(
                          padding: const EdgeInsetsDirectional.fromSTEB(
                            DsSpace.s16,
                            DsSpace.s12,
                            DsSpace.s12,
                            DsSpace.s12,
                          ),
                          child: Row(
                            children: [
                              ExcludeSemantics(child: Icon(icon, size: 24, color: iconColor)),
                              const SizedBox(width: DsSpace.s12),
                              Expanded(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  spacing: DsSpace.s2,
                                  children: [
                                    Text(
                                      headline,
                                      maxLines: description == null ? 3 : 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTextStyles.subheadStrong.copyWith(color: ink.textPrimary),
                                    ),
                                    if (description != null)
                                      Text(
                                        description,
                                        maxLines: 3,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTextStyles.secondary.copyWith(color: ink.textSecondary),
                                      ),
                                  ],
                                ),
                              ),
                              if (action != null) ...[
                                const SizedBox(width: DsSpace.s12),
                                _ToastAction(
                                  label: action,
                                  // Errors get the filled button: the thing to do next.
                                  filled: widget.tone == AppTone.danger,
                                  ink: ink,
                                  onTap: () {
                                    widget.onAction?.call();
                                    _handleDismiss();
                                  },
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The toast's button: outlined on the toast, or filled for errors.
class _ToastAction extends StatelessWidget {
  const _ToastAction({required this.label, required this.filled, required this.ink, required this.onTap});

  final String label;
  final bool filled;
  final AppColors ink;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: filled ? ink.textPrimary : ink.surfaceCard,
    shape: DsShape.shape(DsShape.radiusMd, side: filled ? BorderSide.none : BorderSide(color: ink.borderStrong)),
    child: InkWell(
      onTap: onTap,
      customBorder: DsShape.shape(DsShape.radiusMd),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: DsSpace.s12, vertical: DsSpace.s8),
        child: Text(
          label,
          style: AppTextStyles.subheadStrong.copyWith(color: filled ? ink.surfaceCard : ink.textPrimary),
        ),
      ),
    ),
  );
}

/// Shows a non-overlapping themed notification banner at the top of the screen.
/// Never covers bottom buttons or navigation bars.
void showAppSnackBar(
  BuildContext context,
  String message, {
  AppTone tone = AppTone.neutral,
  String? title,
  Duration duration = const Duration(seconds: 3),
  String? actionLabel,
  VoidCallback? onAction,
}) {
  AppNotification.show(
    context,
    message: message,
    tone: tone,
    title: title,
    duration: duration,
    actionLabel: actionLabel,
    onAction: onAction,
  );
}
