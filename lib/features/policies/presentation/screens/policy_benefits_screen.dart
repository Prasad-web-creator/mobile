import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import 'package:claimsupport/core/design/design.dart';
import 'package:claimsupport/core/design/widgets/app_buttons.dart';
import 'package:claimsupport/core/design/widgets/app_expandable.dart';
import 'package:claimsupport/core/design/widgets/app_sections.dart';
import 'package:claimsupport/core/design/widgets/app_shells.dart';
import 'package:claimsupport/core/localization/localization.dart';
import 'package:claimsupport/features/documents/data/document_fields.dart';
import 'package:claimsupport/features/documents/presentation/document_summary.dart';
import 'package:claimsupport/features/policies/data/models/policy.dart';
import 'package:claimsupport/features/policies/data/repositories/policy_repository.dart';
import 'package:claimsupport/features/summary/presentation/widgets/report_sections.dart';

/// Benefits is built but hidden: stakeholders don't want it shown for now
/// (Nov 2026). Set to true to bring back the "See benefits" buttons.
const kBenefitsEnabled = false;

final _policyProvider = FutureProvider.autoDispose.family<Policy, String>(
  (ref, id) => PolicyRepository().getPolicy(id),
);

/// A policy's benefits, read from what the server extracted from the policy
/// document: who is covered, what is covered, limits and costs, waiting
/// periods, the long lists of covered and excluded treatments, and conditions.
/// Replaces the old My Benefits screen, without its retired endpoint.
class PolicyBenefitsScreen extends ConsumerWidget {
  const PolicyBenefitsScreen({super.key, required this.policyId, this.policy});

  final String policyId;
  final Policy? policy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final known = policy;
    if (known != null) return _Benefits(policy: known);
    final state = ref.watch(_policyProvider(policyId));
    return state.when(
      data: (policy) => _Benefits(policy: policy),
      loading: () => PushedShell(
        title: context.l10n.benefitsTitle,
        onBack: () => context.pop(),
        body: const Padding(
          padding: EdgeInsets.symmetric(horizontal: DsSpace.screenPadding),
          child: AppSkeleton(kind: AppSkeletonKind.card),
        ),
      ),
      error: (_, _) => PushedShell(
        title: context.l10n.benefitsTitle,
        onBack: () => context.pop(),
        body: Padding(
          padding: const EdgeInsets.symmetric(horizontal: DsSpace.screenPadding),
          child: AppInlineBanner(
            kind: AppInlineBannerKind.error,
            message: context.l10n.benefitsEmpty,
            onRetry: () => ref.invalidate(_policyProvider(policyId)),
          ),
        ),
      ),
    );
  }
}

class _Benefits extends StatelessWidget {
  const _Benefits({required this.policy});

  final Policy policy;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final x = policy.extracted;
    String? text(Object? value) => documentText(value is num ? '$value' : value);
    int? days(Object? value) => value is num && value > 0 ? value.toInt() : int.tryParse('${value ?? ''}');
    String? daysText(Object? value) => switch (days(value)) {
      final d? when d > 0 => l10n.benefitsDays(d),
      _ => text(value),
    };
    final money = NumberFormat.currency(locale: l10n.localeName == 'ta' ? 'ta_IN' : 'en_IN', symbol: '₹', decimalDigits: 0);

    final members = [
      for (final m in (x['insuredMembers'] is List ? x['insuredMembers'] as List : const []))
        if (m is Map && documentText(m['name']) != null)
          (
            documentText(m['name'])!,
            [documentText(m['relationship']), if (m['age'] is num) '${(m['age'] as num).toInt()}'].nonNulls.join(' · '),
          )
        else if (documentText(m) case final name?)
          (name, ''),
    ];

    final covered = <(String, String)>[
      if (text(x['hospitalization']) case final v?) (l10n.docHospitalStay, v),
      if (text(x['icu']) case final v?) (l10n.benefitsIcu, v),
      if (text(x['dayCare']) case final v?) (l10n.benefitsDayCare, v),
      if (text(x['emergency']) case final v?) (l10n.benefitsEmergency, v),
      if (text(x['medicinesCoverage']) case final v?) (l10n.docMedicines, v),
      if (text(x['medicalTestsCoverage']) case final v?) (l10n.docTests, v),
      if (daysText(x['preHospitalizationDays']) case final v?) (l10n.benefitsBeforeAdmission, v),
      if (daysText(x['postHospitalizationDays']) case final v?) (l10n.benefitsAfterDischarge, v),
      if (text(x['modernTreatmentsLimit']) case final v?) (l10n.benefitsModern, v),
    ];

    final sum = policy.coverageAmount;
    final limits = <(String, String)>[
      if (sum != null && sum > 0) (l10n.sharedSumInsured, money.format(sum)),
      if (text(x['roomEligibility']) case final v?) (l10n.reportRoomRent, v),
      if (text(x['coPay']) case final v?) (l10n.reportCoPayment, v),
      if (text(x['deductibles']) case final v?) (l10n.reportDeductible, v),
    ];
    final subLimits = _entries(x['subLimits']);
    final coPayRules = _entries(x['coPaymentRules']);

    final waiting = <(String, String)>[
      if (daysText(x['waitingPeriodDays']) case final v?) (l10n.benefitsInitialWaiting, v),
    ];
    final waitingList = _entries(x['waitingPeriods']);
    final preExisting = text(x['preExistingDiseases']);

    final lists = [
      (l10n.benefitsCoveredTreatments, _entries(x['coveredTreatments']), true),
      (l10n.benefitsCoveredConditions, _entries(x['coveredDiseases']), true),
      (l10n.benefitsExcludedTreatments, _entries(x['excludedTreatments']), false),
      (l10n.benefitsExcludedConditions, _entries(x['excludedDiseases']), false),
      (l10n.benefitsExclusions, _entries(x['exclusions']), false),
    ].where((list) => list.$2.isNotEmpty).toList();

    final conditions = [
      ..._entries(x['specialConditions']),
      if (text(x['networkHospitalRules']) case final v?) '${l10n.benefitsNetwork}: $v',
      for (final rider in _entries(x['riders'])) '${l10n.benefitsRiders}: $rider',
      ..._entries(x['coverages']),
    ];

    final empty = members.isEmpty &&
        covered.isEmpty &&
        limits.isEmpty &&
        waiting.isEmpty &&
        preExisting == null &&
        lists.isEmpty &&
        conditions.isEmpty;
    final title = DocumentSummary.policy(policy, l10n: l10n).title;

    Widget factsCard(List<(String, String)> facts, {List<Widget> extra = const []}) => ReportCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: DsSpace.s12,
        children: [
          for (final (index, (label, value)) in facts.indexed) ...[
            if (index > 0) Divider(height: 1, color: c.borderDivider),
            ReportFact(label: label, value: value),
          ],
          ...extra,
        ],
      ),
    );

    Widget section(String heading, Widget child) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: DsSpace.s12,
      children: [ReportSectionTitle(heading), child],
    );

    Widget bulletBlock(String label, List<String> lines) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: DsSpace.s6,
      children: [
        Divider(height: 1, color: c.borderDivider),
        const SizedBox(height: DsSpace.s4),
        Text(label, style: AppTextStyles.captionRegular.copyWith(color: c.textSecondary)),
        for (final line in lines) Text(line, style: AppTextStyles.reportBody.copyWith(color: c.textPrimary)),
      ],
    );

    return PushedShell(
      title: l10n.benefitsTitle,
      subtitle: title,
      onBack: () => context.pop(),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(DsSpace.screenPadding, 0, DsSpace.screenPadding, DsSpace.sectionGap),
        children: [
          if (empty)
            AppInlineBanner(kind: AppInlineBannerKind.info, message: l10n.benefitsEmpty)
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: DsSpace.sectionGap,
              children: [
                if (members.isNotEmpty)
                  section(
                    l10n.benefitsWhosCovered,
                    factsCard([for (final (name, detail) in members) (name, detail.isEmpty ? '—' : detail)]),
                  ),
                if (covered.isNotEmpty) section(l10n.benefitsWhatsCovered, factsCard(covered)),
                if (limits.isNotEmpty || subLimits.isNotEmpty || coPayRules.isNotEmpty)
                  section(
                    l10n.benefitsLimits,
                    factsCard(
                      limits,
                      extra: [
                        if (subLimits.isNotEmpty) bulletBlock(l10n.benefitsSubLimits, subLimits),
                        if (coPayRules.isNotEmpty) bulletBlock(l10n.reportCoPayment, coPayRules),
                      ],
                    ),
                  ),
                if (waiting.isNotEmpty || waitingList.isNotEmpty || preExisting != null)
                  section(
                    l10n.benefitsWaiting,
                    factsCard(
                      waiting,
                      extra: [
                        if (waitingList.isNotEmpty) bulletBlock(l10n.benefitsWaiting, waitingList),
                        if (preExisting != null) bulletBlock(l10n.benefitsPreExisting, [preExisting]),
                      ],
                    ),
                  ),
                if (lists.isNotEmpty)
                  section(
                    l10n.benefitsLists,
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: DsSpace.s12,
                      children: [
                        for (final (label, entries, good) in lists)
                          _LongList(label: label, entries: entries, covered: good),
                      ],
                    ),
                  ),
                if (conditions.isNotEmpty)
                  section(
                    l10n.benefitsConditions,
                    ReportCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: DsSpace.s12,
                        children: [
                          for (final line in conditions)
                            Text(line, style: AppTextStyles.reportBody.copyWith(color: c.textPrimary)),
                        ],
                      ),
                    ),
                  ),
                Text(l10n.benefitsSource, style: AppTextStyles.captionRegular.copyWith(color: c.textSecondary)),
              ],
            ),
        ],
      ),
    );
  }
}

/// Text lines from a list the extractor stored as strings or small objects.
List<String> _entries(Object? value) {
  if (value is! List) return const [];
  return [
    for (final entry in value)
      if (entry is Map)
        ?[
          firstDocumentText([entry['name'], entry['title'], entry['item'], entry['condition'], entry['benefit']]),
          firstDocumentText([entry['limit'], entry['duration'], entry['period'], entry['amount'], entry['description']]),
        ].nonNulls.join(': ').let((line) => line.isEmpty ? null : line)
      else
        ?documentText(entry),
  ];
}

extension<T> on T {
  R let<R>(R Function(T) apply) => apply(this);
}

/// A long list (e.g. 66 covered treatments) that shows five and folds the rest.
class _LongList extends StatefulWidget {
  const _LongList({required this.label, required this.entries, required this.covered});

  final String label;
  final List<String> entries;
  final bool covered;

  @override
  State<_LongList> createState() => _LongListState();
}

class _LongListState extends State<_LongList> {
  static const _preview = 5;
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final entries = widget.entries;
    Widget line(String text) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 8, right: DsSpace.s8),
          child: SizedBox.square(
            dimension: 6,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: widget.covered ? c.statusCovered : c.statusNotCovered,
              ),
            ),
          ),
        ),
        Expanded(child: Text(text, style: AppTextStyles.reportBody.copyWith(color: c.textPrimary))),
      ],
    );
    return ReportCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: DsSpace.s8,
        children: [
          Row(
            children: [
              Expanded(child: Text(widget.label, style: AppTextStyles.rowTitle.copyWith(color: c.textPrimary))),
              Text('${entries.length}', style: AppTextStyles.captionRegular.copyWith(color: c.textSecondary)),
            ],
          ),
          for (final entry in entries.take(_preview)) line(entry),
          if (entries.length > _preview) ...[
            AppExpandable(
              expanded: _open,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: DsSpace.s8,
                children: [for (final entry in entries.skip(_preview)) line(entry)],
              ),
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppLink(
                label: _open ? l10n.benefitsShowFewer : l10n.benefitsShowAll(entries.length),
                onPressed: () => setState(() => _open = !_open),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
