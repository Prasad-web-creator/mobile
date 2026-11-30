import 'dart:io';
import 'package:flutter/services.dart' show ByteData, FontLoader;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';

import 'package:claimsupport/core/design/design.dart';
import 'package:claimsupport/core/design/widgets/document_card.dart';
import 'package:claimsupport/core/design/widgets/floating_nav_bar.dart';
import 'package:claimsupport/core/theme/app_palette.dart';
import 'package:claimsupport/l10n/app_localizations.dart';

Widget _tamilApp(Widget body, double scale) => MaterialApp(
  locale: const Locale('ta'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  theme: ThemeData(extensions: const [AppPalette.light]),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
    child: child!,
  ),
  home: Scaffold(body: body),
);

Future<void> _loadFont(String family, List<String> files) async {
  final loader = FontLoader(family);
  for (final file in files) {
    loader.addFont(File(file).readAsBytes().then((bytes) => ByteData.sublistView(bytes)));
  }
  await loader.load();
}

void main() {
  // Real fonts, so Tamil words measure as on a phone (the test font draws every
  // character, vowel signs included, as a full-width square).
  setUpAll(() async {
    await _loadFont(AppTextStyles.tamil, ['assets/fonts/noto-tamil/NotoSansTamil.ttf']);
    await _loadFont(AppTextStyles.sans, [
      'assets/fonts/Geist-Regular.ttf',
      'assets/fonts/Geist-Medium.ttf',
      'assets/fonts/Geist-SemiBold.ttf',
    ]);
  });
  setUp(() => AppTextStyles.useTamil(true));
  tearDown(() => AppTextStyles.useTamil(false));

  test('the Tamil scale uses Noto Sans Tamil, no negative tracking, taller lines', () {
    final style = AppTextStyles.largeTitle;
    expect(style.fontFamily, AppTextStyles.tamil);
    expect(style.letterSpacing, 0);
    expect(style.height! * style.fontSize!, greaterThan(style.fontSize! * 1.3));
    AppTextStyles.useTamil(false);
    expect(AppTextStyles.largeTitle.fontFamily, AppTextStyles.sans);
  });

  for (final scale in [1.0, 1.3]) {
    testWidgets('Tamil bottom nav keeps "Check coverage" on one line at ${scale}x', (tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _tamilApp(
          Align(
            alignment: Alignment.bottomCenter,
            child: FloatingNavBar(currentIndex: 0, onTabSelected: (_) {}, onNewCheck: () {}),
          ),
          scale,
        ),
      );
      expect(tester.takeException(), isNull);
      for (final label in ['காப்பீடு சரிபார்', 'முகப்பு', 'வரலாறு']) {
        final paragraph = tester.renderObject<RenderParagraph>(find.text(label));
        expect(paragraph.didExceedMaxLines, isFalse, reason: label);
      }
      // The tabs keep at least their minimum width.
      expect(tester.getSize(find.text('முகப்பு')).width, greaterThan(0));
    });

    testWidgets('Tamil document cards line up their titles and counts at ${scale}x', (tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _tamilApp(
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                Expanded(child: AppDocumentCard(type: DocumentCardType.prescription, count: 2, onTap: () {})),
                Expanded(child: AppDocumentCard(type: DocumentCardType.policy, count: 6, onTap: () {})),
              ],
            ),
          ),
          scale,
        ),
      );
      expect(tester.takeException(), isNull);
      final prescriptions = tester.getTopLeft(find.text('மருந்துச் சீட்டுகள்'));
      final policies = tester.getTopLeft(find.text('காப்பீடுகள்'));
      expect(prescriptions.dy, policies.dy);
      expect(tester.getTopLeft(find.text('2')).dy, tester.getTopLeft(find.text('6')).dy);
      expect(
        tester.renderObject<RenderParagraph>(find.text('மருந்துச் சீட்டுகள்')).didExceedMaxLines,
        isFalse,
      );
    });
  }
}
