import 'package:claimsupport/core/localization/localization.dart';
import 'package:flutter/material.dart';

import 'package:claimsupport/core/design/design.dart';
import 'package:claimsupport/core/design/widgets/app_buttons.dart';
import 'package:claimsupport/core/design/widgets/app_shells.dart';

class AppSheetList extends StatelessWidget {
  const AppSheetList({super.key, required this.rows});

  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: DsSpace.s8,
    children: rows,
  );
}

class AppSheetKeyValue extends StatelessWidget {
  const AppSheetKeyValue({super.key, required this.label, required this.value, this.monospace = false});

  final String label;
  final String value;
  final bool monospace;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final style = AppTextStyles.bodyStrong.copyWith(color: c.textPrimary);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.borderDivider)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: DsSpace.s8),
        child: LayoutBuilder(
          builder: (context, constraints) => Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.reportBody.copyWith(color: c.textSecondary),
                ),
              ),
              const SizedBox(width: DsSpace.s12),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.62),
                child: monospace
                    ? SelectableText(
                        value,
                        textAlign: TextAlign.end,
                        style: style.copyWith(fontFamily: AppTextStyles.mono),
                      )
                    : Text(value, textAlign: TextAlign.end, style: style),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class AppSheetFieldList extends StatelessWidget {
  const AppSheetFieldList({super.key, required this.label, required this.values});

  final String label;
  final List<String> values;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final valueStyle = AppTextStyles.subheadStrong.copyWith(color: colors.textPrimary);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: DsSpace.s8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: DsSpace.s4,
        children: [
          Text(label, style: AppTextStyles.label.copyWith(color: colors.textSecondary)),
          for (final value in values) Text(value, style: valueStyle),
        ],
      ),
    );
  }
}

/// A yes/no question in a bottom sheet: the message, the action (red when it
/// discards something), then the way back. Every confirmation in the app uses
/// this, through [showAppConfirmation].
class AppSheetConfirmation extends StatelessWidget {
  const AppSheetConfirmation({
    super.key,
    required this.message,
    required this.actionLabel,
    required this.onConfirm,
    required this.onCancel,
    this.cancelLabel,
    this.destructive = false,
  });

  final String message;
  final String actionLabel;
  final VoidCallback onConfirm;
  final VoidCallback onCancel;

  /// Defaults to "Cancel".
  final String? cancelLabel;

  /// The action discards or deletes something: shown in red.
  final bool destructive;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: DsSpace.s8,
    children: [
      Text(message, style: AppTextStyles.bodyStrong.copyWith(color: context.colors.textPrimary)),
      const SizedBox(height: DsSpace.s4),
      AppButton(
        label: actionLabel,
        style: destructive ? AppButtonStyle.danger : AppButtonStyle.primary,
        onPressed: onConfirm,
      ),
      AppButton(
        label: cancelLabel ?? context.l10n.sharedCancel,
        style: AppButtonStyle.tertiary,
        onPressed: onCancel,
      ),
    ],
  );
}

/// Asks a yes/no question in the app's confirmation sheet. True when the
/// person chooses [confirmLabel]; false when they cancel or close the sheet.
Future<bool> showAppConfirmation(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  String? cancelLabel,
  bool destructive = false,
}) async =>
    await AppSheet.show<bool>(
      context: context,
      title: title,
      bodyBuilder: (sheetContext) => AppSheetConfirmation(
        message: message,
        actionLabel: confirmLabel,
        cancelLabel: cancelLabel,
        destructive: destructive,
        onConfirm: () => Navigator.of(sheetContext).pop(true),
        onCancel: () => Navigator.of(sheetContext).pop(false),
      ),
    ) ??
    false;
