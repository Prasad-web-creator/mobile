import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'package:claimsupport/core/localization/localization.dart';
import 'package:claimsupport/features/analysis/presentation/widgets/check_questions_sheet.dart';
import 'package:claimsupport/features/policies/data/models/policy_continuity.dart';

/// The questions asked when a policy is added, in the order the upload screen
/// asked them before the redesign: new or renewed, then the date (its start
/// date, or the date it was first taken), then — renewed only — whether it was
/// renewed every year without a break. Anything the document already states is
/// not asked. Waiting periods are counted from these answers.
const policyRenewalQuestionId = 'policy_is_renewal';
const policyStartQuestionId = 'policy_start_date';
const policyBreakQuestionId = 'policy_renewed_without_break';

const _newOption = 'new';
const _renewedOption = 'renewed';
const _yesOption = 'yes';
const _noOption = 'no';

/// The questions still to ask, for the answers given so far.
List<Map<String, dynamic>> policyDetailsQuestions(
  AppLocalizations l10n,
  PolicyContinuityReading reading,
  Map<String, dynamic> answers, {
  DateTime? today,
}) {
  final now = today ?? DateTime.now();
  final renewed = _renewal(reading, answers);
  Map<String, dynamic> question(String id, String title, String text, String reason, {List<String>? options, Map<String, String>? labels}) => {
    'id': id,
    'title': title,
    'question': text,
    'reason': reason,
    'type': options == null ? 'date' : 'single_choice',
    'required': true,
    'options': options ?? const <String>[],
    'displayOptions': ?labels,
    'responseLanguage': l10n.localeName,
  };

  return [
    if (reading.isRenewal == null)
      question(
        policyRenewalQuestionId,
        l10n.sharedPolicyType,
        l10n.sharedNewOrRenewed,
        l10n.policyDetailsWhy,
        options: const [_newOption, _renewedOption],
        labels: {_newOption: l10n.sharedNewFirstYear, _renewedOption: l10n.sharedRenewed},
      ),
    if (renewed != null && _asksDate(reading, renewed))
      {
        ...question(
          policyStartQuestionId,
          renewed ? l10n.sharedFirstTakenOn : l10n.sharedStartDate,
          renewed ? l10n.sharedWhenFirstTaken : l10n.sharedPolicyStartDate,
          renewed ? l10n.sharedFirstDateHint : l10n.sharedPolicyDateHint,
        ),
        'minDate': '1970-01-01',
        'maxDate': DateFormat('yyyy-MM-dd').format(now),
        if (reading.documentStartDate case final start? when !start.isAfter(now))
          'initialDate': DateFormat('yyyy-MM-dd').format(start),
      },
    if (renewed == true && reading.renewedWithoutBreak == null)
      question(
        policyBreakQuestionId,
        l10n.sharedRenewedContinuously,
        l10n.sharedContinuousRenewalQuestion,
        l10n.sharedPortabilityHint,
        options: const [_yesOption, _noOption],
        labels: {_yesOption: l10n.sharedYes, _noOption: l10n.sharedNo},
      ),
  ];
}

/// The document's answers with the user's added: what is stored on the policy.
PolicyContinuityAnswers policyDetailsAnswers(PolicyContinuityReading reading, Map<String, dynamic> answers) {
  final renewed = _renewal(reading, answers);
  final known = reading.known;
  if (renewed == null) return known;
  final picked = _date(answers[policyStartQuestionId]);
  final documentDate = reading.isRenewal == renewed ? known.startDate : (renewed ? null : reading.documentStartDate);
  final breakAnswer = answers[policyBreakQuestionId];
  return PolicyContinuityAnswers(
    isRenewal: renewed,
    startDate: picked ?? documentDate,
    renewedWithoutBreak: !renewed
        ? null
        : reading.renewedWithoutBreak ?? (breakAnswer == _yesOption ? true : breakAnswer == _noOption ? false : null),
  );
}

/// Asks what the document doesn't state about [reading]'s policy. Returns the
/// answers to store (the document's own when nothing needs asking), or null
/// when the sheet is closed before every question is answered: a policy is
/// saved only once all of them are.
Future<PolicyContinuityAnswers?> askPolicyDetails(
  BuildContext context,
  PolicyContinuityReading reading, {
  String? policyName,
}) async {
  final l10n = context.l10n;
  final questions = policyDetailsQuestions(l10n, reading, const {});
  if (questions.isEmpty) return reading.known;
  final given = await CheckQuestionsSheet.show(
    context,
    title: l10n.policyDetailsTitle,
    doneLabel: l10n.sharedDone,
    policyName: policyName,
    questions: questions,
    questionsFor: (answers) => policyDetailsQuestions(l10n, reading, answers),
  );
  return given == null ? null : policyDetailsAnswers(reading, given);
}

bool? _renewal(PolicyContinuityReading reading, Map<String, dynamic> answers) =>
    reading.isRenewal ??
    switch (answers[policyRenewalQuestionId]) {
      _newOption => false,
      _renewedOption => true,
      _ => null,
    };

/// A new policy's start date is printed on it, so it is asked only when the
/// document has none; a renewed policy's first start is asked unless the
/// document states it.
bool _asksDate(PolicyContinuityReading reading, bool renewed) {
  if (reading.isRenewal == renewed && reading.startDate != null) return false;
  return renewed || reading.documentStartDate == null;
}

DateTime? _date(Object? answer) {
  if (answer is! String || answer.isEmpty) return null;
  try {
    return DateFormat('dd-MMM-yyyy', 'en_US').parseStrict(answer);
  } on FormatException {
    return null;
  }
}
