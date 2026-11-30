import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:claimsupport/features/analysis/data/models/multi_analysis_session.dart';
import 'package:claimsupport/features/analysis/presentation/widgets/policy_details_questions.dart';
import 'package:claimsupport/features/policies/data/models/policy_continuity.dart';
import 'package:claimsupport/l10n/app_localizations.dart';

void main() {
  final l10n = lookupAppLocalizations(const Locale('en'));
  final today = DateTime(2026, 11, 30);
  List<String> ids(List<Map<String, dynamic>> qs) => [for (final q in qs) q['id'] as String];

  // `/extract-details` for a policy that says nothing about renewals.
  final silent = PolicyContinuityReading.fromExtractDetails({
    'isRenewal': null,
    'startDate': null,
    'renewedWithoutBreak': null,
    'extractedFields': {'isRenewal': false, 'startDate': false, 'renewedWithoutBreak': false},
    'hints': {'policyStartDate': '2026-01-15'},
  });

  group('a policy that states nothing', () {
    test('asks new or renewed first', () {
      expect(ids(policyDetailsQuestions(l10n, silent, const {}, today: today)), [policyRenewalQuestionId]);
    });

    test('renewed: then when it was first taken and whether there was a break', () {
      final qs = policyDetailsQuestions(l10n, silent, {policyRenewalQuestionId: 'renewed'}, today: today);
      expect(ids(qs), [policyRenewalQuestionId, policyStartQuestionId, policyBreakQuestionId]);
      expect(qs[1]['question'], l10n.sharedWhenFirstTaken);
      expect(qs[1]['maxDate'], '2026-11-30');
      expect(qs[1]['initialDate'], '2026-01-15');
    });

    test('new: its start date is the one printed on it, so nothing more is asked', () {
      final answers = {policyRenewalQuestionId: 'new'};
      expect(ids(policyDetailsQuestions(l10n, silent, answers, today: today)), [policyRenewalQuestionId]);
      final saved = policyDetailsAnswers(silent, answers);
      expect(saved.isRenewal, false);
      expect(saved.startDate, DateTime(2026, 1, 15));
      expect(saved.renewedWithoutBreak, isNull);
    });

    test('renewed answers are stored as the upload screen sent them', () {
      final saved = policyDetailsAnswers(silent, {
        policyRenewalQuestionId: 'renewed',
        policyStartQuestionId: '15-Jan-2021',
        policyBreakQuestionId: 'yes',
      });
      expect(saved.toUpdateJson(), {
        'inceptionDate': DateTime(2021, 1, 15).toIso8601String(),
        'isRenewal': true,
        'continuousRenewal': true,
        'breakStartDate': null,
        'coverRestartDate': null,
      });
    });
  });

  test('a renewal that states its first start and no break asks nothing', () {
    final stated = PolicyContinuityReading.fromExtractDetails({
      'isRenewal': true,
      'startDate': '2021-01-15',
      'renewedWithoutBreak': true,
      'extractedFields': {'isRenewal': true, 'startDate': true, 'renewedWithoutBreak': true},
      'hints': {'policyStartDate': '2026-01-15'},
    });
    expect(policyDetailsQuestions(l10n, stated, const {}, today: today), isEmpty);
    final known = stated.known;
    expect((known.isRenewal, known.startDate, known.renewedWithoutBreak), (true, DateTime(2021, 1, 15), true));
  });

  test('a renewal without a first start date asks only the date and the break', () {
    final renewal = PolicyContinuityReading.fromExtractDetails({
      'isRenewal': true,
      'extractedFields': {'isRenewal': true, 'startDate': false, 'renewedWithoutBreak': false},
      'hints': {'policyStartDate': '2026-01-15'},
    });
    expect(ids(policyDetailsQuestions(l10n, renewal, const {}, today: today)), [
      policyStartQuestionId,
      policyBreakQuestionId,
    ]);
  });

  test('reads document dates as the policy reading stores them', () {
    final date = PolicyContinuityReading.documentDate;
    expect(date('15-Jan-2026 00:00 hrs'), DateTime(2026, 1, 15));
    expect(date('2026-01-15'), DateTime(2026, 1, 15));
    expect(date('15/01/2026'), DateTime(2026, 1, 15));
    expect(date('31-Feb-2026'), isNull);
    expect(date('Not stated'), isNull);
  });

  test('the "Uploaded Policy" placeholder is not shown as the asking policy', () {
    final result = PolicyAnalysisResult.fromJson({
      'policyName': 'Uploaded Policy',
      'insuranceCompany': 'Sahaya General Insurance Co. Ltd.',
    });
    expect(result.displayName, 'Sahaya General Insurance Co. Ltd.');
  });
}
