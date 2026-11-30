import 'package:flutter_test/flutter_test.dart';

import 'package:claimsupport/features/summary/presentation/widgets/report_sections.dart';

void main() {
  test('keeps the bullet lines the AI wrote', () {
    // Shape of a real reason from the rule engine.
    const reason =
        "Treatment for Room rent (3 days x Rs. 4,500) is not covered due to the following policy criteria:\n"
        "• Patient 'Mr. Rajesh Venkatraman' is not listed as an insured member on this policy schedule.\n"
        '• Patient age (45 Yrs) does not match any enrolled insured member.';
    expect(reportReasonPoints(reason), [
      'Treatment for Room rent (3 days x Rs. 4,500) is not covered due to the following policy criteria:',
      "Patient 'Mr. Rajesh Venkatraman' is not listed as an insured member on this policy schedule.",
      'Patient age (45 Yrs) does not match any enrolled insured member.',
    ]);
  });

  test('splits a paragraph into sentences without breaking on abbreviations', () {
    const reason =
        'The documented diagnosis is covered under Section C.1 (In-patient Hospitalisation). '
        'Room rent of Rs. 4,500 per day is within the limit. Dr. Aravindan advised admission.';
    expect(reportReasonPoints(reason), [
      'The documented diagnosis is covered under Section C.1 (In-patient Hospitalisation).',
      'Room rent of Rs. 4,500 per day is within the limit.',
      'Dr. Aravindan advised admission.',
    ]);
  });

  test('a single sentence stays one point', () {
    expect(reportReasonPoints('Covered in full.'), ['Covered in full.']);
  });
}
