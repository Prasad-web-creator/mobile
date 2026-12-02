import 'package:claimsupport/features/documents/data/document_fields.dart';
import 'package:claimsupport/features/policies/data/models/policy.dart';
import 'package:claimsupport/features/prescriptions/data/models/prescription.dart';
import 'package:intl/intl.dart';
import 'package:flutter/widgets.dart';
import 'package:claimsupport/core/localization/localization.dart';
import 'package:claimsupport/core/localization/translation_mapper.dart';

String _money(AppLocalizations l10n, num amount) => NumberFormat.currency(
  locale: l10n.localeName == 'ta' ? 'ta_IN' : 'en_IN',
  symbol: '₹',
  decimalDigits: amount % 1 == 0 ? 0 : 2,
).format(amount);

// Strips the "Rs." prefix before parsing; keeping every "." read "Rs. 10,00,000" as 0.1.
num? _amount(Object? value) => firstDocumentAmount([value]);

/// A list the extractor stored (strings, or objects with a name) as one line.
String? _listText(Object? value, {int max = 6}) {
  if (value is! List) return documentText(value);
  final names = [
    for (final entry in value)
      if (entry is Map)
        ?firstDocumentText([
          entry['name'],
          entry['testName'],
          entry['procedure'],
          entry['medicine'],
          entry['item'],
          entry['title'],
        ])
      else
        ?documentText(entry),
  ];
  if (names.isEmpty) return null;
  final shown = names.take(max).join(', ');
  return names.length > max ? '$shown +${names.length - max}' : shown;
}

List<(String, String)> policyDetailFields(Policy policy, {AppLocalizations? l10n}) {
  l10n ??= lookupAppLocalizations(const Locale('en'));
  String date(DateTime value) => formatLocalizedDate(l10n!, value);
  final start = policy.policyStartDate;
  final end = policy.policyEndDate;
  final amount = policy.coverageAmount;
  final period = policy.policyPeriod;
  final extracted = policy.extracted;
  final insurer = documentText(policy.insuranceCompany);
  final name = documentText(policy.policyName);
  final maxClaim = _amount(extracted['maximumClaimAmount'] ?? extracted['maxClaimAmount']);
  return [
    if (name != null && name.toLowerCase() != insurer?.toLowerCase()) (l10n.docPolicyName, name),
    if (insurer != null) (l10n.sharedInsurer, insurer),
    if (documentText(policy.policyNumber) case final number?) (l10n.sharedPolicyNumber, number),
    if (documentText(policy.policyType) case final type?) (l10n.sharedPolicyType, type),
    if (start != null && end != null)
      (l10n.sharedPolicyPeriod, '${date(start)} – ${date(end)}')
    else if (period != null)
      (l10n.sharedPolicyPeriod, period)
    else if (start != null)
      (l10n.sharedStartDate, date(start))
    else if (end != null)
      (l10n.sharedPolicyPeriod, l10n.sharedEnds(date(end)))
    else if (policy.inceptionDate case final inception?)
      (l10n.sharedStartDate, date(inception)),
    if (amount != null && amount.isFinite && amount > 0) (l10n.sharedSumInsured, _money(l10n, amount)),
    if (maxClaim != null) (l10n.docMaxClaim, _money(l10n, maxClaim)),
    if (firstDocumentText([extracted['roomEligibility'], extracted['roomRent'], extracted['roomRentLimit']])
        case final room?)
      (l10n.reportRoomRent, room),
    if (firstDocumentText([extracted['coPay'], extracted['coPayment'], extracted['copay']]) case final coPay?)
      (l10n.reportCoPayment, coPay),
    if (policy.renewalDate case final renewal?)
      (l10n.sharedRenewalDate, date(renewal))
    else if (policy.isRenewal case final renewed?)
      (l10n.sharedRenewal, renewed ? l10n.sharedYes : l10n.sharedNo),
    if (policy.continuousRenewal case final continuous?) (l10n.sharedContinuity, continuous ? l10n.sharedYes : l10n.sharedNo),
  ];
}

List<(String, String)> prescriptionDetailFields(Prescription prescription, {AppLocalizations? l10n}) {
  l10n ??= lookupAppLocalizations(const Locale('en'));
  final x = prescription.extracted;
  final stay = x['hospitalizationRequired'];
  final estimate = _amount(x['estimatedCost'] ?? x['estimatedTreatmentCost']);
  return [
    if (documentText(prescription.patientName) case final patient?)
      (l10n.sharedPatient, patient),
    if (documentText(prescription.doctorName) case final doctor?) (l10n.sharedDoctor, doctor),
    if (firstDocumentText([prescription.hospitalName, x['hospital'], x['hospitalName']]) case final hospital?)
      (l10n.docHospital, hospital),
    if (firstDocumentText([prescription.diagnosis, x['diagnosis']]) case final diagnosis?) (l10n.docDiagnosis, diagnosis),
    // Medicines, tests and procedures are already listed as the prescription's items.
    if (_listText(x['symptoms']) case final symptoms?) (l10n.docSymptoms, symptoms),
    if (stay is bool) (l10n.docHospitalStay, stay ? l10n.docNeeded : l10n.docNotNeeded),
    if (prescription.visitDate case final date?)
      (l10n.sharedVisitDate, formatLocalizedDate(l10n, date))
    else if (prescription.treatmentDate case final date?)
      (l10n.sharedTreatmentDate, formatLocalizedDate(l10n, date)),
    if (estimate != null) (l10n.docEstimate, _money(l10n, estimate)),
  ];
}

/// The fields without any that only repeat the sheet's heading (the policy
/// name or insurer, the diagnosis): the heading already says it.
List<(String, String)> withoutHeading(List<(String, String)> fields, String heading) {
  String key(String text) => text.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  final title = key(heading);
  return [for (final field in fields) if (key(field.$2) != title) field];
}
