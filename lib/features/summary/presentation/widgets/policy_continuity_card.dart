import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'package:claimsupport/core/design/app_check_status.dart';
import 'package:claimsupport/core/design/design.dart';
import 'package:claimsupport/core/design/widgets/app_status.dart';
import 'package:claimsupport/core/localization/localization.dart';
import 'package:claimsupport/core/localization/translation_mapper.dart';
import 'package:claimsupport/core/utils/json_utils.dart';
import 'package:claimsupport/features/summary/presentation/widgets/localized_policy_wording.dart';

/// Policy continuity on the report, as one card that reads like an insurance
/// card: the verdict, the key dates in a two-column grid, then any breaks, mismatches or missing
/// details. It shows the backend's deterministic result as-is.
class PolicyContinuityCard extends StatelessWidget {
  const PolicyContinuityCard({super.key, required this.continuity, this.isDark = false});

  final Map<String, dynamic> continuity;

  /// Kept for older callers; the card reads the theme itself.
  final bool isDark;

  static String formatDate(dynamic value, {String? locale}) {
    final parsed = _date(value);
    if (parsed == null) return value?.toString() ?? '';
    return DateFormat('d MMM yyyy', dateFormatLocale(locale)).format(parsed);
  }

  static DateTime? _date(dynamic value) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? null : DateTime.tryParse(text);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final locale = l10n.localeName;
    final tamil = locale == 'ta';
    String date(dynamic value) => formatDate(value, locale: locale);
    String? narrative(String field) =>
        reportNarrative(l10n, locale, continuity[field], tamil ? continuity['${field}Ta'] : null);
    List<String> details(String field) {
      final originals = asList(continuity[field]);
      final translated = tamil ? asList(continuity['${field}Ta']) : const [];
      return [
        for (var i = 0; i < originals.length; i++)
          ?reportNarrative(l10n, locale, originals[i], i < translated.length ? translated[i] : null),
      ];
    }

    final code = continuity['statusCode']?.toString() ?? '';
    final (kind, verdict) = switch (code) {
      'VERIFIED' => (CheckStatusKind.covered, l10n.continuityVerified),
      'GAP_DETECTED' => (CheckStatusKind.notCovered, l10n.continuityGap),
      'CONFLICT' => (CheckStatusKind.partial, l10n.continuityConflict),
      _ => (CheckStatusKind.other, l10n.continuityUnknown),
    };
    final summary = narrative('summary');
    final current = asMap(continuity['currentPolicy']);
    final gaps = asList(continuity['coverageGaps']).map(asMap).toList();
    final conflicts = details('continuityConflicts');
    final missing = code == 'VERIFIED' ? const <String>[] : details('missingInformation');

    final firstStart = continuity['originalPolicyStartDate'];
    final earliest = continuity['earliestDocumentedStartDate'];
    final unbrokenSince = continuity['continuousCoverageFrom'];
    final claimSource = narrative('claimDateSource');
    final periodStart = date(current['startDate']);
    final periodEnd = date(current['endDate']);
    final period = periodStart.isEmpty && periodEnd.isEmpty
        ? l10n.analysisNotStated
        : '${periodStart.isEmpty ? '…' : periodStart} – ${periodEnd.isEmpty ? '…' : periodEnd}';

    final fields = <_Field>[
      _Field(
        l10n.continuityFirstStart,
        date(firstStart).isNotEmpty
            ? date(firstStart)
            : date(earliest).isNotEmpty
            ? date(earliest)
            : l10n.analysisNotStated,
        note: date(firstStart).isEmpty && date(earliest).isNotEmpty ? l10n.continuityEarliestOnRecord : null,
      ),
      if (date(unbrokenSince).isNotEmpty && unbrokenSince != firstStart)
        _Field(l10n.continuityUnbrokenSince, date(unbrokenSince)),
      _Field(l10n.continuityCurrentPeriod, period, wide: true),
      _Field(
        l10n.continuityClaimDate,
        date(continuity['claimDate']).isEmpty ? l10n.analysisNotAvailable : date(continuity['claimDate']),
        note: claimSource == null ? null : l10n.analysisClaimFrom(claimSource),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: DsSpace.s12,
      children: [
        Semantics(
          header: true,
          child: Text(l10n.continuityTitle, style: AppTextStyles.subheadStrong.copyWith(color: c.textPrimary)),
        ),
        DecoratedBox(
          decoration: ShapeDecoration(
            color: c.surfaceCard,
            shape: DsShape.shape(DsShape.radiusXl, side: BorderSide(color: c.borderSubtle)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(DsSpace.s20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    AppStatusDot(kind: kind),
                    const SizedBox(width: DsSpace.s8),
                    Expanded(
                      child: Text(verdict, style: AppTextStyles.headline.copyWith(color: c.textPrimary)),
                    ),
                  ],
                ),
                if (summary != null) ...[
                  const SizedBox(height: DsSpace.s6),
                  Text(summary, style: AppTextStyles.secondary.copyWith(color: c.textSecondary)),
                ],
                const SizedBox(height: DsSpace.s16),
                Divider(height: 1, color: c.borderDivider),
                const SizedBox(height: DsSpace.s16),
                _FieldGrid(fields: fields),
                if (gaps.isNotEmpty) ...[
                  const SizedBox(height: DsSpace.s16),
                  _ListBlock(
                    title: l10n.continuityBreaks,
                    kind: CheckStatusKind.notCovered,
                    lines: [for (final gap in gaps) _gapText(context, gap)],
                  ),
                ],
                if (conflicts.isNotEmpty) ...[
                  const SizedBox(height: DsSpace.s16),
                  _ListBlock(title: l10n.continuityMismatches, kind: CheckStatusKind.partial, lines: conflicts),
                ],
                if (missing.isNotEmpty) ...[
                  const SizedBox(height: DsSpace.s16),
                  _ListBlock(title: l10n.continuityMissing, kind: CheckStatusKind.other, lines: missing),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  String _gapText(BuildContext context, Map<String, dynamic> gap) {
    final l10n = context.l10n;
    final locale = l10n.localeName;
    final from = formatDate(gap['from'], locale: locale);
    final to = formatDate(gap['to'], locale: locale);
    final days = gap['days'];
    final description = reportNarrative(l10n, locale, gap['description'], locale == 'ta' ? gap['descriptionTa'] : null);
    if (from.isNotEmpty && to.isNotEmpty && days is num) {
      return l10n.analysisGapDateRange(from, to, days.toInt());
    }
    if (description != null) return to.isEmpty ? description : '$description · ${l10n.analysisBeforeDate(to)}';
    return to.isEmpty ? l10n.analysisRenewalGap : '${l10n.analysisRenewalGap} · ${l10n.analysisBeforeDate(to)}';
  }
}

class _Field {
  const _Field(this.label, this.value, {this.note, this.wide = false});

  final String label;
  final String value;
  final String? note;
  final bool wide;
}

/// Two columns like the fields on a printed card; a wide field takes a row.
class _FieldGrid extends StatelessWidget {
  const _FieldGrid({required this.fields});

  final List<_Field> fields;

  @override
  Widget build(BuildContext context) {
    final rows = <List<_Field>>[];
    for (final field in fields) {
      if (field.wide || rows.isEmpty || rows.last.length == 2 || rows.last.first.wide) {
        rows.add([field]);
      } else {
        rows.last.add(field);
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: DsSpace.s16,
      children: [
        for (final row in rows)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: DsSpace.s16,
            children: [
              for (final field in row) Expanded(child: _FieldView(field: field)),
              if (row.length == 1 && !row.first.wide) const Spacer(),
            ],
          ),
      ],
    );
  }
}

class _FieldView extends StatelessWidget {
  const _FieldView({required this.field});

  final _Field field;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: DsSpace.s2,
      children: [
        Text(field.label, style: AppTextStyles.captionRegular.copyWith(color: c.textSecondary)),
        Text(field.value, style: AppTextStyles.bodyStrong.copyWith(color: c.textPrimary)),
        if (field.note case final note?)
          Text(note, style: AppTextStyles.captionRegular.copyWith(color: c.textTertiary)),
      ],
    );
  }
}

class _ListBlock extends StatelessWidget {
  const _ListBlock({required this.title, required this.kind, required this.lines});

  final String title;
  final CheckStatusKind kind;
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: DsSpace.s8,
      children: [
        Text(title, style: AppTextStyles.captionRegular.copyWith(color: c.textSecondary)),
        for (final line in lines)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 7, right: DsSpace.s8),
                child: AppStatusDot(kind: kind, size: 6),
              ),
              Expanded(child: Text(line, style: AppTextStyles.reportBody.copyWith(color: c.textPrimary))),
            ],
          ),
      ],
    );
  }
}
