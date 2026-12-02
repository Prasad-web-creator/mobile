import 'package:claimsupport/core/localization/localization.dart';
import 'package:claimsupport/core/design/design.dart';
import 'package:claimsupport/core/design/widgets/app_buttons.dart';
import 'package:go_router/go_router.dart';
import 'package:claimsupport/core/design/widgets/app_illustration.dart';
import 'package:claimsupport/core/design/widgets/app_sheet_content.dart';
import 'package:claimsupport/core/design/widgets/app_shells.dart';
import 'package:claimsupport/features/documents/data/document_fields.dart';
import 'package:claimsupport/features/documents/data/document_detail_fields.dart';
import 'package:claimsupport/features/documents/presentation/document_summary.dart';
import 'package:claimsupport/features/documents/presentation/saved_list_feedback.dart';
import 'package:claimsupport/features/documents/presentation/view_document_button.dart';
import 'package:claimsupport/features/documents/presentation/screens/saved_document_list.dart';
import 'package:claimsupport/features/policies/data/models/policy.dart';
import 'package:claimsupport/features/policies/presentation/controllers/policy_controller.dart';
import 'package:flutter/material.dart';
import 'package:claimsupport/features/policies/presentation/screens/policy_benefits_screen.dart' show kBenefitsEnabled;
import 'package:claimsupport/features/analysis_reports/data/models/analysis_report_group.dart';
import 'package:claimsupport/features/analysis_reports/presentation/controllers/analysis_report_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class PolicyListScreen extends ConsumerWidget {
  const PolicyListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // How often each policy was used in a check (from the checks already loaded for History).
    final checks = <String, int>{};
    for (final group in ref.watch(analysisReportProvider).value?.docs ?? const <AnalysisReportGroup>[]) {
      for (final id in {for (final row in group.policyReports) row.policyId}) {
        if (id.isNotEmpty) checks.update(id, (count) => count + 1, ifAbsent: () => 1);
      }
    }
    final state = ref.watch(policiesProvider);
    final notifier = ref.read(policiesProvider.notifier);
    return SavedDocumentList<Policy>(
      title: context.l10n.sharedPolicies,
      singular: 'policy',
      page: state.value ?? notifier.cachedPage,
      isLoading: state.isLoading,
      error: state.error,
      describe: (policy) {
        final summary = DocumentSummary.policy(policy, l10n: context.l10n);
        final checked = checks[policy.id] ?? 0;
        return checked == 0 ? summary : summary.withMetaLead(context.l10n.policiesCheckedTimes(checked));
      },
      createdAt: (policy) => policy.createdAt,
      idOf: (policy) => policy.id,
      onOpen: _showPolicy,
      onRefresh: () => notifier.fetchPolicies(isRefresh: true),
      fetchPage: notifier.fetchAndKeepPage,
      onDelete: notifier.deletePolicies,
    );
  }

  void _showPolicy(BuildContext context, Policy policy, DocumentSummary summary) {
    final fields = withoutHeading(policyDetailFields(policy, l10n: context.l10n), summary.title);
    final fileId = documentText(policy.gridFsFileId);
    final hasBenefits = kBenefitsEnabled && policy.id.isNotEmpty && policy.extracted.isNotEmpty;
    AppSheet.show<void>(
      context: context,
      title: summary.title,
      showClose: true,
      artwork: AppIllustrationKind.policy,
      footerBuilder: fileId == null && !hasBenefits
          ? null
          : (sheetContext) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: DsSpace.s8,
              children: [
                if (fileId != null) ViewDocumentButton(fileId: fileId, title: summary.title),
                if (hasBenefits)
                  AppButton(
                    label: sheetContext.l10n.benefitsSee,
                    style: AppButtonStyle.tertiary,
                    onPressed: () {
                      final router = GoRouter.of(sheetContext);
                      Navigator.of(sheetContext).pop();
                      router.push('/policies/${policy.id}/benefits', extra: policy);
                    },
                  ),
              ],
            ),
      bodyBuilder: (context) => AppSheetList(
        rows: [
          for (final (label, value) in fields)
            AppSheetKeyValue(label: label, value: value, monospace: label == context.l10n.sharedPolicyNumber),
          if (policy.insuredMembers.isNotEmpty) AppSheetFieldList(label: context.l10n.sharedMembers, values: policy.insuredMembers),
          if (fields.isEmpty && policy.insuredMembers.isEmpty)
            SavedListMessage(context.l10n.sharedNoPolicyDetails),
        ],
      ),
    );
  }
}
