import 'package:flutter/material.dart';

import 'package:claimsupport/core/design/app_icons.dart';
import 'package:claimsupport/core/design/design.dart';
import 'package:claimsupport/core/design/widgets/app_pressable.dart';
import 'package:claimsupport/core/localization/localization.dart';

/// Answer options: a rounded group of [AppOptionRow]s with full-width
/// dividers, as in the question sheet and "About this policy".
class AppOptionGroup extends StatelessWidget {
  const AppOptionGroup({super.key, required this.rows});

  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: c.surfaceCard,
        shape: DsShape.shape(DsShape.radiusLg, side: BorderSide(color: c.borderDivider)),
      ),
      child: ClipRSuperellipse(
        borderRadius: BorderRadius.circular(DsShape.radiusLg),
        child: Column(
          children: [
            for (final (index, row) in rows.indexed) ...[
              // Edge to edge, like AppRowGroup, so it lines up with the selected
              // row's full-width fill.
              if (index > 0) Divider(height: 1, thickness: 1, color: c.borderDivider),
              row,
            ],
          ],
        ),
      ),
    );
  }
}

/// One option: its label (and an optional detail under it), with a trailing
/// mark — [AppRadioMark], a checkbox, or [AppOptionRow.chevron] for options that
/// open a picker. The selected row is filled.
class AppOptionRow extends StatelessWidget {
  const AppOptionRow({
    super.key,
    required this.label,
    required this.trailing,
    required this.onTap,
    this.detail,
    this.selected,
  });

  final String label;
  final String? detail;
  final Widget trailing;
  final bool? selected;
  final VoidCallback onTap;

  /// The trailing mark for an option that opens a picker (a date).
  static Widget chevron(BuildContext context) =>
      Icon(AppIcons.caretRight, size: DsSize.iconSm, color: context.colors.iconDefault);

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      selected: selected,
      button: true,
      child: AppPressable(
        onTap: onTap,
        child: AnimatedContainer(
          duration: DsMotion.reduced(context) ? Duration.zero : DsMotion.base,
          color: selected == true ? c.surfaceSelected : Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: DsSpace.s16, vertical: 14),
          child: Row(
            spacing: DsSpace.s12,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: DsSpace.s2,
                  children: [
                    Text(label, style: AppTextStyles.bodyStrong.copyWith(color: c.textPrimary)),
                    if (detail case final text?)
                      Text(text, style: AppTextStyles.captionRegular.copyWith(color: c.textSecondary)),
                  ],
                ),
              ),
              ExcludeSemantics(child: trailing),
            ],
          ),
        ),
      ),
    );
  }
}

/// The round selection mark of a single-choice option.
class AppRadioMark extends StatelessWidget {
  const AppRadioMark({super.key, required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AnimatedContainer(
      duration: DsMotion.reduced(context) ? Duration.zero : DsMotion.base,
      curve: DsMotion.baseCurve,
      width: DsSize.selectionMark,
      height: DsSize.selectionMark,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: selected ? c.buttonPrimary : c.borderStrong, width: selected ? 7 : 1.4),
      ),
    );
  }
}

/// A typed answer ("Other: …") under the options.
class AppAnswerField extends StatelessWidget {
  const AppAnswerField({super.key, required this.controller, required this.onChanged});

  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    OutlineInputBorder border(Color color, [double width = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(DsShape.radiusMd),
      borderSide: BorderSide(color: color, width: width),
    );
    return TextField(
      controller: controller,
      onChanged: onChanged,
      minLines: 1,
      maxLines: 4,
      textCapitalization: TextCapitalization.sentences,
      style: AppTextStyles.bodyStrong.copyWith(color: c.textPrimary),
      decoration: InputDecoration(
        hintText: context.l10n.analysisTypeAnswer,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
        enabledBorder: border(c.borderStrong),
        focusedBorder: border(c.buttonPrimary, 2),
      ),
    );
  }
}
