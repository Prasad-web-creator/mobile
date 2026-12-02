import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'package:claimsupport/core/design/design.dart';
import 'package:claimsupport/core/design/widgets/app_buttons.dart';
import 'package:claimsupport/core/design/widgets/app_shells.dart';
import 'package:claimsupport/core/design/widgets/app_status.dart';
import 'package:claimsupport/core/design/app_icons.dart';
import 'package:claimsupport/core/localization/localization.dart';
import 'package:claimsupport/features/analysis/presentation/widgets/clarification_dialog.dart'
    show clarificationOptionText;
import 'package:claimsupport/features/home/data/check_summary.dart';
import 'package:claimsupport/features/summary/presentation/widgets/localized_policy_wording.dart';

// Report sections that show data the backend already sends with every report.
// Each one renders nothing when its data is absent, so older reports still look
// right. Text from the report goes through [reportNarrative] so a report in the
// other language shows the same fallback as the rest of the screen.

// Sections built but hidden for now: stakeholders approved the report without
// them in the demo (Nov 2026). Set to true to show them again.
const kReportShowTerms = false;
const kReportShowNextSteps = false;
const kReportShowCostEstimate = false;

String? _text(Object? value) {
  final text = value?.toString().trim() ?? '';
  const missing = {'', '-', 'null', 'none', 'n/a', 'not specified', 'unknown'};
  return missing.contains(text.toLowerCase()) ? null : text;
}

List<Map<String, dynamic>> _maps(Object? value) => value is List
    ? [
        for (final entry in value)
          if (entry is Map) Map<String, dynamic>.from(entry),
      ]
    : const [];

List<String> _strings(Object? value) => value is List
    ? [
        for (final entry in value) ?_text(entry),
      ]
    : const [];

/// An answer the person actually gave. The analysis sometimes records its own
/// "Don't know" outcome as an answer, written as an object turned into text
/// (`{'option': "Don't know", 'coverageStatus': …}`); that was never asked, so
/// it isn't shown as "Your answer".
String? _givenAnswer(Object? value) {
  final text = _text(value);
  if (text == null) return null;
  if (text.startsWith('{') && text.contains('coverageStatus')) return null;
  return clarificationOptionText(text);
}

/// An item's raw result; older analyses store it as `status`.
String _itemStatus(Map item) => _text(item['coverageStatus']) ?? _text(item['status']) ?? '';

bool _needsVerification(Map item) =>
    _itemStatus(item).toLowerCase().replaceAll('_', ' ') == 'needs verification';

/// Section title used across the report (15 semibold), matching "What was checked".
class ReportSectionTitle extends StatelessWidget {
  const ReportSectionTitle(this.title, {super.key, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Semantics(
          header: true,
          child: Text(title, style: AppTextStyles.subheadStrong.copyWith(color: context.colors.textPrimary)),
        ),
      ),
      ?trailing,
    ],
  );
}

/// White card with a 1px border, radius 24 — the report's card surface.
class ReportCard extends StatelessWidget {
  const ReportCard({super.key, required this.child, this.padding = const EdgeInsets.all(18)});

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: c.surfaceCard,
        shape: DsShape.shape(DsShape.radiusXl, side: BorderSide(color: c.borderSubtle)),
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

/// Label on the left, value on the right (max 62% wide), as on the sheets.
class ReportFact extends StatelessWidget {
  const ReportFact({super.key, required this.label, required this.value, this.kind});

  final String label;
  final String value;
  final CheckStatusKind? kind;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return LayoutBuilder(
      builder: (context, constraints) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label, style: AppTextStyles.secondary.copyWith(color: c.textSecondary))),
          const SizedBox(width: DsSpace.s12),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.62),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (kind case final kind?)
                  Padding(
                    padding: const EdgeInsets.only(top: 6, right: DsSpace.s6),
                    child: AppStatusDot(kind: kind, size: 7),
                  ),
                Flexible(
                  child: Text(
                    value,
                    textAlign: TextAlign.end,
                    style: AppTextStyles.label.copyWith(color: c.textPrimary),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Items marked "Needs verification": what decides each one, with the policy
/// clauses one tap away in the clauses sheet.
class ReportConfirmCard extends StatelessWidget {
  const ReportConfirmCard({super.key, required this.items, required this.language, required this.onOpenClauses});

  final List<Map<String, dynamic>> items;
  final String language;

  /// Opens the policy clauses sheet for one item.
  final void Function(Map<String, dynamic> item) onOpenClauses;

  @override
  Widget build(BuildContext context) {
    final pending = items.where(_needsVerification).toList();
    if (pending.isEmpty) return const SizedBox.shrink();
    final c = context.colors;
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: DsSpace.s12,
      children: [
        ReportSectionTitle(l10n.reportConfirmTitle),
        ReportCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.reportConfirmHint, style: AppTextStyles.secondary.copyWith(color: c.textSecondary)),
              for (final item in pending) ...[
                const SizedBox(height: DsSpace.s16),
                Divider(height: 1, color: c.borderDivider),
                const SizedBox(height: DsSpace.s16),
                Row(
                  children: [
                    const AppStatusDot(kind: CheckStatusKind.verification),
                    const SizedBox(width: DsSpace.s8),
                    Expanded(
                      child: Text(
                        reportItemName(l10n, language, item),
                        style: AppTextStyles.rowTitle.copyWith(color: c.textPrimary),
                      ),
                    ),
                  ],
                ),
                ..._confirmDetails(context, item),
                const SizedBox(height: DsSpace.s4),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: AppLink(
                    label: l10n.analysisSeeClauses,
                    trailing: AppIcons.caretRight,
                    onPressed: () => onOpenClauses(item),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  /// What to confirm for one item: the condition and the clause it hinges on.
  /// The item's reason stays in its row under "What was checked".
  List<Widget> _confirmDetails(BuildContext context, Map<String, dynamic> item) {
    final l10n = context.l10n;
    final c = context.colors;
    final condition = reportNarrative(
      l10n,
      language,
      item['verificationCondition'],
      item['localizedVerificationCondition'],
    );
    final clause = (language == l10n.localeName ? _text(item['localizedVerificationClause']) : null) ??
        _text(item['verificationClause']);
    return [
      if (condition != null) ...[
        const SizedBox(height: DsSpace.s6),
        Text(condition, style: AppTextStyles.reportBody.copyWith(color: c.textPrimary)),
      ],
      if (clause != null) ...[
        const SizedBox(height: DsSpace.s6),
        Text('${l10n.analysisClauseLabel}$clause', style: AppTextStyles.secondary.copyWith(color: c.textSecondary)),
      ],
    ];
  }
}

/// How many items got each result, as a row of status dots with counts.
class ReportStatusCounts extends StatelessWidget {
  const ReportStatusCounts({super.key, required this.items});

  final List<Map<String, dynamic>> items;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final counts = <CheckStatusKind, int>{};
    for (final item in items) {
      final kind = _needsVerification(item)
          ? CheckStatusKind.verification
          : CheckSummary.statusKindFor(_itemStatus(item));
      counts[kind] = (counts[kind] ?? 0) + 1;
    }
    final order = [
      (CheckStatusKind.covered, l10n.analysisCovered),
      (CheckStatusKind.partial, l10n.analysisPartlyCovered),
      (CheckStatusKind.notCovered, l10n.analysisNotCovered),
      (CheckStatusKind.verification, l10n.analysisNeedsVerification),
    ];
    final c = context.colors;
    return Wrap(
      spacing: DsSpace.s16,
      runSpacing: DsSpace.s6,
      children: [
        for (final (kind, label) in order)
          if ((counts[kind] ?? 0) > 0)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppStatusDot(kind: kind, size: 8),
                const SizedBox(width: DsSpace.s6),
                Text(
                  '${counts[kind]} $label',
                  style: AppTextStyles.captionRegular.copyWith(color: c.textSecondary),
                ),
              ],
            ),
      ],
    );
  }
}

/// The AI's reasoning as a list of points: its own bullet lines when it wrote
/// them, otherwise one point per sentence (abbreviations such as "Rs." and
/// section numbers don't split a sentence).
List<String> reportReasonPoints(String text) {
  final lines = text
      .split(RegExp(r'\n|\s*•\s*'))
      .map((line) => line.trim().replaceFirst(RegExp(r'^[-*]\s+'), ''))
      .where((line) => line.isNotEmpty)
      .toList();
  if (lines.length > 1) return lines;
  final abbreviation = RegExp(r'\b(Rs|Dr|Mr|Mrs|Ms|No|Sec|vs|approx|e\.g|i\.e|Ltd|Co)\.$', caseSensitive: false);
  final points = <String>[];
  var current = '';
  for (final part in text.trim().split(RegExp(r'(?<=[.!?])\s+(?=[A-Z(])'))) {
    current = current.isEmpty ? part : '$current $part';
    if (!abbreviation.hasMatch(current)) {
      points.add(current);
      current = '';
    }
  }
  if (current.isNotEmpty) points.add(current);
  return points;
}

/// "Status reason": the reasoning for an item's result, as a list.
class ReportReasonList extends StatelessWidget {
  const ReportReasonList({super.key, required this.reason});

  final String reason;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final points = reportReasonPoints(reason);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: DsSpace.s6,
      children: [
        Text(context.l10n.reportStatusReason, style: AppTextStyles.captionRegular.copyWith(color: c.textSecondary)),
        for (final point in points)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (points.length > 1)
                Padding(
                  padding: const EdgeInsets.only(top: 9, right: DsSpace.s8),
                  child: SizedBox.square(
                    dimension: 4,
                    child: DecoratedBox(decoration: BoxDecoration(color: c.textSecondary, shape: BoxShape.circle)),
                  ),
                ),
              Expanded(child: Text(point, style: AppTextStyles.reportBody.copyWith(color: c.textPrimary))),
            ],
          ),
      ],
    );
  }
}

/// Inside an opened item: what it means for payment ("Financial status").
class ReportItemFacts extends StatelessWidget {
  const ReportItemFacts({super.key, required this.item, required this.language});

  final Map<String, dynamic> item;
  final String language;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final payment = reportNarrative(l10n, language, item['financialDecision'], item['localizedFinancialStatus']);
    if (payment == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: DsSpace.s8,
      children: [
        Text(l10n.reportFinancialStatus, style: AppTextStyles.captionRegular.copyWith(color: c.textSecondary)),
        Text(payment, style: AppTextStyles.reportBody.copyWith(color: c.textPrimary)),
      ],
    );
  }
}

/// The policy terms behind the overall result, kept short: the term's effect,
/// its name and one plain reason, then "Applies to N items · See policy
/// clauses", which opens the same clauses sheet the items use for the wording.
/// (Each item's own clauses stay inside that item; these are the few terms that
/// decided the result across items.)
class ReportMajorTerms extends StatelessWidget {
  const ReportMajorTerms({super.key, required this.terms, required this.language, required this.onOpenWording});

  final Object? terms;
  final String language;

  /// Opens the clauses sheet for one term: (heading, clause).
  final void Function(String heading, Map<String, dynamic> clause) onOpenWording;

  @override
  Widget build(BuildContext context) {
    final list = _maps(terms);
    if (list.isEmpty) return const SizedBox.shrink();
    final c = context.colors;
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: DsSpace.s12,
      children: [
        ReportSectionTitle(l10n.reportTermsTitle),
        ReportCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (index, term) in list.indexed) ...[
                if (index > 0) ...[
                  const SizedBox(height: DsSpace.s16),
                  Divider(height: 1, color: c.borderDivider),
                  const SizedBox(height: DsSpace.s16),
                ],
                if (_text(term['effect']) case final effect?)
                  Padding(
                    padding: const EdgeInsets.only(bottom: DsSpace.s6),
                    child: Text(effect, style: AppTextStyles.chip.copyWith(color: c.textSecondary)),
                  ),
                if (reportNarrative(l10n, language, term['title'] ?? term['section']) case final title?)
                  Text(title, style: AppTextStyles.rowTitle.copyWith(color: c.textPrimary)),
                // Three lines at most here; the full text is in the clauses sheet.
                if (reportNarrative(l10n, language, term['explanation']) case final text?) ...[
                  const SizedBox(height: DsSpace.s4),
                  Text(
                    text,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.secondary.copyWith(color: c.textSecondary),
                  ),
                ],
                const SizedBox(height: DsSpace.s8),
                Row(
                  children: [
                    if (_strings(term['items']) case final items when items.isNotEmpty)
                      Expanded(
                        child: Text(
                          l10n.reportAppliesToCount(items.length),
                          style: AppTextStyles.captionRegular.copyWith(color: c.textTertiary),
                        ),
                      )
                    else
                      const Spacer(),
                    if (_text(term['quote']) != null)
                      AppLink(
                        label: l10n.analysisSeeClauses,
                        trailing: AppIcons.caretRight,
                        onPressed: () => onOpenWording(
                          _strings(term['items']).join(', '),
                          {
                            'section': term['title'] ?? term['section'],
                            'effect': term['effect'],
                            'quote': term['quote'],
                            'explanation': term['explanation'],
                            'decisive': true,
                          },
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// The answers given during the check, as a question-and-answer list: each
/// question with a "Q" mark, the answer under it with an "A" mark.
class ReportAnswers extends StatelessWidget {
  const ReportAnswers({super.key, required this.answers, required this.language});

  final Object? answers;
  final String language;

  @override
  Widget build(BuildContext context) {
    final list = _maps(answers)
        .where((qa) => _givenAnswer(qa['displayAnswer'] ?? qa['User_Answer'] ?? qa['userAnswer'] ?? qa['answer']) != null)
        .toList();
    if (list.isEmpty) return const SizedBox.shrink();
    final c = context.colors;
    final l10n = context.l10n;

    Widget mark(String letter, {required bool answer}) => SizedBox.square(
      dimension: 22,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: answer ? c.surfaceSelected : c.surfaceCardSubtle,
          shape: DsShape.shape(DsShape.radiusXs),
        ),
        child: Center(
          child: Text(letter, style: AppTextStyles.chip.copyWith(color: answer ? c.textLink : c.textSecondary)),
        ),
      ),
    );

    Widget pairs(List<Map<String, dynamic>> answers) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, qa) in answers.indexed) ...[
          if (index > 0) ...[
            const SizedBox(height: DsSpace.s16),
            Divider(height: 1, color: c.borderDivider),
            const SizedBox(height: DsSpace.s16),
          ],
          if (reportNarrative(l10n, language, qa['Title'] ?? qa['title']) case final title?)
            Padding(
              padding: const EdgeInsets.only(bottom: DsSpace.s8),
              child: Text(title, style: AppTextStyles.captionRegular.copyWith(color: c.textSecondary)),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              mark('Q', answer: false),
              const SizedBox(width: DsSpace.s12),
              Expanded(
                child: Text(
                  reportNarrative(l10n, language, qa['displayQuestion'] ?? qa['Question'] ?? qa['question']) ?? '',
                  style: AppTextStyles.reportBody.copyWith(color: c.textPrimary),
                ),
              ),
            ],
          ),
          const SizedBox(height: DsSpace.s8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              mark('A', answer: true),
              const SizedBox(width: DsSpace.s12),
              Expanded(
                child: Text(
                  _givenAnswer(qa['displayAnswer'] ?? qa['User_Answer'] ?? qa['userAnswer'] ?? qa['answer'])!,
                  style: AppTextStyles.rowTitle.copyWith(color: c.textPrimary),
                ),
              ),
            ],
          ),
        ],
      ],
    );

    // The first two answers stay in the report; the rest open in a sheet, so a
    // check with many questions doesn't push the results far down.
    const shown = 2;
    final more = list.length - shown;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: DsSpace.s12,
      children: [
        ReportSectionTitle(l10n.reportAnswersTitle),
        ReportCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              pairs(list.take(shown).toList()),
              if (more > 0) ...[
                const SizedBox(height: DsSpace.s16),
                Divider(height: 1, color: c.borderDivider),
                const SizedBox(height: DsSpace.s8),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: AppLink(
                    label: l10n.reportAnswersMore(more),
                    trailing: AppIcons.caretRight,
                    onPressed: () => AppSheet.show<void>(
                      context: context,
                      title: l10n.reportAnswersTitle,
                      showClose: true,
                      bodyBuilder: (_) => pairs(list),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// What to do next, as a timeline: numbered points joined by a line.
class ReportNextSteps extends StatelessWidget {
  const ReportNextSteps({super.key, required this.steps, required this.language});

  final Object? steps;
  final String language;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final list = [
      for (final step in _strings(steps)) ?reportNarrative(l10n, language, step),
    ];
    if (list.isEmpty) return const SizedBox.shrink();
    final c = context.colors;
    const node = 26.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: DsSpace.s12,
      children: [
        ReportSectionTitle(l10n.reportNextSteps),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (index, step) in list.indexed)
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: node,
                      child: Column(
                        children: [
                          SizedBox.square(
                            dimension: node,
                            child: DecoratedBox(
                              decoration: ShapeDecoration(
                                color: c.surfaceCard,
                                shape: CircleBorder(side: BorderSide(color: c.buttonPrimary, width: 1.5)),
                              ),
                              child: Center(
                                child: Text('${index + 1}', style: AppTextStyles.chip.copyWith(color: c.textLink)),
                              ),
                            ),
                          ),
                          if (index < list.length - 1)
                            Expanded(
                              child: Container(
                                width: 1.5,
                                margin: const EdgeInsets.symmetric(vertical: DsSpace.s4),
                                color: c.borderStrong,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: DsSpace.s12),
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(top: 3, bottom: index < list.length - 1 ? DsSpace.s20 : 0),
                        child: Text(step, style: AppTextStyles.reportBody.copyWith(color: c.textPrimary)),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// Whether the report carries a cost estimate worth opening.
bool reportHasCostEstimate(Object? summary) =>
    summary is Map &&
    ((summary['estimatedTotalCost'] is num && summary['estimatedTotalCost'] > 0) ||
        _text(summary['roomRentCheck']) != null ||
        _text(summary['notes']) != null);

/// The bill estimate as its own section near the end of the report, so money
/// is never the headline result: estimated bill, what the policy may pay, what
/// you may pay, then the room-rent check and notes.
class ReportCostEstimate extends StatelessWidget {
  const ReportCostEstimate({super.key, required this.summary, required this.language});

  final Object? summary;
  final String language;

  @override
  Widget build(BuildContext context) {
    final data = summary;
    if (!reportHasCostEstimate(data)) return const SizedBox.shrink();
    data as Map;
    final c = context.colors;
    final l10n = context.l10n;
    final money = NumberFormat.currency(
      locale: l10n.localeName == 'ta' ? 'ta_IN' : 'en_IN',
      symbol: '₹',
      decimalDigits: 0,
    );
    String? amount(Object? value) => value is num && value >= 0 ? money.format(value) : null;
    final total = data['estimatedTotalCost'];
    final figures = [
      if (total is num && total > 0) ...[
        (l10n.reportEstimatedBill, amount(total)),
        (l10n.reportPolicyMayPay, amount(data['estimatedPayableAmount'])),
        (l10n.reportYouMayPay, amount(data['estimatedPatientPayable'])),
      ],
    ].where((row) => row.$2 != null).toList();
    final notes = [
      for (final (label, field) in [(l10n.reportRoomRent, 'roomRentCheck'), (l10n.reportNotes, 'notes')])
        if (reportNarrative(l10n, language, data[field]) case final text?) (label, text),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: DsSpace.s12,
      children: [
        ReportSectionTitle(l10n.reportCostEstimate),
        ReportCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: DsSpace.s12,
            children: [
              for (final (index, (label, value)) in figures.indexed) ...[
                if (index > 0) Divider(height: 1, color: c.borderDivider),
                ReportFact(label: label, value: value!),
              ],
              for (final (label, text) in notes) ...[
                if (figures.isNotEmpty || label != notes.first.$1) Divider(height: 1, color: c.borderDivider),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: DsSpace.s4,
                  children: [
                    Text(label, style: AppTextStyles.captionRegular.copyWith(color: c.textSecondary)),
                    Text(text, style: AppTextStyles.reportBody.copyWith(color: c.textPrimary)),
                  ],
                ),
              ],
              Text(l10n.reportEstimateDisclaimer, style: AppTextStyles.captionRegular.copyWith(color: c.textTertiary)),
            ],
          ),
        ),
      ],
    );
  }
}

/// The disclaimer at the end of every report, under its own heading.
class ReportDisclaimer extends StatelessWidget {
  const ReportDisclaimer({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: DsSpace.s6,
      children: [
        ReportSectionTitle(context.l10n.reportDisclaimerTitle),
        Text(context.l10n.reportDisclaimer, style: AppTextStyles.secondary.copyWith(color: c.textSecondary)),
      ],
    );
  }
}

/// "Checked in 31.2 s", when the report recorded how long it took.
String? reportCheckedIn(BuildContext context, Object? milliseconds) {
  if (milliseconds is! num || milliseconds <= 0) return null;
  final seconds = milliseconds / 1000;
  return context.l10n.reportCheckedIn(
    NumberFormat(seconds < 10 ? '0.0' : '0', context.l10n.localeName == 'ta' ? 'ta' : 'en').format(seconds),
  );
}
