import 'package:flutter_test/flutter_test.dart';

import 'package:claimsupport/features/analysis/presentation/widgets/clarification_dialog.dart';

void main() {
  test('shows the text of options that arrive as object text', () {
    // Exactly as saved for a recent "Surgical consumables" question.
    expect(
      clarificationOptionText("{'id': 'yes', 'text': 'Yes, includes non-payable items from Annexure I'}"),
      'Yes, includes non-payable items from Annexure I',
    );
    expect(clarificationOptionText("{'id': 'dont_know', 'text': \"Don't know\"}"), "Don't know");
    expect(clarificationOptionText('{"id": "no", "label": "No, all payable"}'), 'No, all payable');
    // Python escapes a quote inside a quoted value: 'It\'s fine'.
    expect(clarificationOptionText(r"{'id': 'x', 'text': 'It\'s fine'}"), "It's fine");
  });

  test('leaves ordinary options unchanged', () {
    expect(clarificationOptionText('Below 61'), 'Below 61');
    expect(clarificationOptionText("Don't know"), "Don't know");
    expect(clarificationOptionText('{no text key}'), '{no text key}');
  });
}
