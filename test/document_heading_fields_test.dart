import 'package:flutter_test/flutter_test.dart';

import 'package:claimsupport/features/documents/data/document_detail_fields.dart';
import 'package:claimsupport/features/policies/data/models/policy.dart';

void main() {
  test('a field that only repeats the sheet heading is left out', () {
    final fields = [('Diagnosis', 'Lasik surgery'), ('Hospital stay', 'Needed'), ('Visit date', '30 Nov 2026')];
    expect(withoutHeading(fields, ' lasik  Surgery '), [('Hospital stay', 'Needed'), ('Visit date', '30 Nov 2026')]);
  });

  test('fields that only contain the heading are kept', () {
    final fields = [('Policy name', 'Navyug Health Plus'), ('Insurer', 'Navyug Health Insurance Co. Ltd.')];
    expect(withoutHeading(fields, 'Navyug Health Plus'), [('Insurer', 'Navyug Health Insurance Co. Ltd.')]);
  });

  test('rupee amounts written as "Rs. 10,00,000" are not read as 0.1', () {
    final policy = Policy.fromJson({
      '_id': 'p1',
      'policyNumber': 'PGI/HL/26/4410287',
      'extractedPolicyJson': {'sumInsured': 'Rs. 10,00,000', 'maximumClaimAmount': 'Rs. 5,00,000'},
    });
    final fields = Map.fromEntries(policyDetailFields(policy).map((f) => MapEntry(f.$1, f.$2)));
    expect(fields['Sum insured'], '₹10,00,000');
    expect(fields['Max claim'], '₹5,00,000');
  });
}
