/// New or renewed, when the policy was first taken, and whether it was renewed
/// without a break. Waiting periods are counted from these, so they are asked
/// when a policy is added (as the upload screen did before the redesign) and
/// stored on the policy record for the analysis to compare with the document.
library;

/// What the policy document itself states, read by `/policies/{id}/extract-details`.
/// A value is null when the document does not state it.
class PolicyContinuityReading {
  const PolicyContinuityReading({this.isRenewal, this.startDate, this.renewedWithoutBreak, this.documentStartDate});

  /// false = new (first year), true = renewed.
  final bool? isRenewal;

  /// For a renewed policy, the date it was first taken; for a new one, its start date.
  final DateTime? startDate;
  final bool? renewedWithoutBreak;

  /// The current period's start printed on the document, used when the user says "New".
  final DateTime? documentStartDate;

  static const empty = PolicyContinuityReading();

  factory PolicyContinuityReading.fromExtractDetails(Object? data) {
    if (data is! Map) return empty;
    final found = data['extractedFields'] is Map ? data['extractedFields'] as Map : const {};
    final hints = data['hints'] is Map ? data['hints'] as Map : const {};
    final renewal = found['isRenewal'] == true && data['isRenewal'] is bool ? data['isRenewal'] as bool : null;
    return PolicyContinuityReading(
      isRenewal: renewal,
      startDate: found['startDate'] == true ? documentDate(data['startDate']) : null,
      renewedWithoutBreak: found['renewedWithoutBreak'] == true && data['renewedWithoutBreak'] is bool
          ? data['renewedWithoutBreak'] as bool
          : null,
      documentStartDate: documentDate(hints['policyStartDate']),
    );
  }

  static const _months = {
    'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6,
    'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
  };

  /// A date as the document's reading stores it: ISO ("2026-01-15") or as
  /// printed ("15-Jan-2026 00:00 hrs", "15/01/2026"). Day first, as on Indian
  /// policies. Null when it isn't a date.
  static DateTime? documentDate(Object? value) {
    final text = '${value ?? ''}'.trim();
    final iso = DateTime.tryParse(text);
    if (iso != null) return DateTime(iso.year, iso.month, iso.day);
    final match = RegExp(r'^(\d{1,2})[-/. ]([A-Za-z]{3,9}|\d{1,2})[-/. ,]+(\d{4})').firstMatch(text);
    if (match == null) return null;
    final day = int.parse(match.group(1)!);
    final monthText = match.group(2)!;
    final month = int.tryParse(monthText) ?? _months[monthText.substring(0, 3).toLowerCase()];
    final year = int.parse(match.group(3)!);
    if (month == null || month > 12 || day < 1 || day > 31) return null;
    final date = DateTime(year, month, day);
    return date.month == month ? date : null;
  }

  /// The answers the document already gives, before the user adds the rest.
  PolicyContinuityAnswers get known {
    final renewed = isRenewal;
    return PolicyContinuityAnswers(
      isRenewal: renewed,
      startDate: renewed == false ? startDate ?? documentStartDate : startDate,
      renewedWithoutBreak: renewed == true ? renewedWithoutBreak : null,
    );
  }
}

class PolicyContinuityAnswers {
  const PolicyContinuityAnswers({this.isRenewal, this.startDate, this.renewedWithoutBreak});

  final bool? isRenewal;
  final DateTime? startDate;
  final bool? renewedWithoutBreak;

  /// Nothing to store until new or renewed is known.
  bool get hasAnswers => isRenewal != null;

  /// The body of `PUT /policies/{id}`, exactly as the upload screen sent it.
  /// Answers that do not apply are sent as null so an earlier answer is cleared.
  Map<String, dynamic> toUpdateJson() => {
    'inceptionDate': startDate?.toIso8601String(),
    'isRenewal': isRenewal,
    'continuousRenewal': isRenewal == true ? renewedWithoutBreak : null,
    'breakStartDate': null,
    'coverRestartDate': null,
  };
}
