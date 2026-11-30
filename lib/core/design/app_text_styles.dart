import 'package:flutter/widgets.dart';

/// Figma text styles (Typography collection). Colours are applied separately
/// from [AppColors]; these styles carry no colour.
///
/// Two scales share the same names:
///  • Latin — Geist, the Figma scale.
///  • Tamil — Noto Sans Tamil. Tamil letters are taller (vowel signs above
///    and below) and its words longer, so each step is 1–6pt smaller, lines
///    are taller (about 1.45× instead of 1.3×) and there's no negative
///    tracking, which would crowd conjuncts. Weights stay the same, so the
///    hierarchy reads alike in both languages.
/// [useTamil] picks the scale; the app sets it from the chosen language.
///
/// Figma tracking is a percentage of the font size; Flutter's letterSpacing is
/// in logical pixels, hence `size * pct`.
class AppTextStyles {
  AppTextStyles._();

  static const String sans = 'Geist';
  static const String mono = 'GeistMono';
  static const String tamil = 'NotoSansTamil';
  static const tamilFallback = <String>[tamil];

  static const FontWeight regular = FontWeight.w400;
  static const FontWeight medium = FontWeight.w500;
  static const FontWeight semibold = FontWeight.w600;
  static const FontWeight bold = FontWeight.w700;

  static bool _tamil = false;

  /// Whether the Tamil scale is in use (the app is in Tamil).
  static bool get isTamil => _tamil;

  /// Switches every style below to the Tamil (or Latin) scale.
  static void useTamil(bool value) => _tamil = value;

  static TextStyle _latin(double size, double lineHeight, FontWeight weight, {double trackingPct = 0}) => TextStyle(
    fontFamily: sans,
    fontFamilyFallback: tamilFallback,
    fontSize: size,
    height: lineHeight / size,
    fontWeight: weight,
    letterSpacing: size * trackingPct,
    leadingDistribution: TextLeadingDistribution.even,
  );

  static TextStyle _ta(double size, double lineHeight, FontWeight weight) => TextStyle(
    fontFamily: tamil,
    fontFamilyFallback: const [sans],
    fontSize: size,
    height: lineHeight / size,
    fontWeight: weight,
    letterSpacing: 0,
    leadingDistribution: TextLeadingDistribution.even,
  );

  static TextStyle _pick(TextStyle latin, TextStyle tamil) => _tamil ? tamil : latin;

  //                                   Latin (Geist)                              Tamil (Noto Sans Tamil)
  /// 34/40 SemiBold −2.5% — Home title, screen titles. Tamil 28/38.
  static TextStyle get largeTitle => _pick(_largeTitle, _taLargeTitle);
  static final _largeTitle = _latin(34, 40, semibold, trackingPct: -0.025);
  static final _taLargeTitle = _ta(28, 38, semibold);

  /// 30/36 SemiBold −2% — counts on document cards. Tabular figures; digits
  /// stay in Geist in both languages.
  static final TextStyle numberCount = _latin(
    30,
    36,
    semibold,
    trackingPct: -0.02,
  ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

  /// 20/26 SemiBold −1% — bottom sheet titles. Tamil 18/26.
  static TextStyle get sheetTitle => _pick(_sheetTitle, _taSheetTitle);
  static final _sheetTitle = _latin(20, 26, semibold, trackingPct: -0.01);
  static final _taSheetTitle = _ta(18, 26, semibold);

  /// 22/28 SemiBold −1.5% — status label ("Fully covered"), report heading. Tamil 19/28.
  static TextStyle get title => _pick(_title, _taTitle);
  static final _title = _latin(22, 28, semibold, trackingPct: -0.015);
  static final _taTitle = _ta(19, 28, semibold);

  /// 17/22 SemiBold — section titles, card titles, full-width button labels. Tamil 16/24.
  static TextStyle get headline => _pick(_headline, _taHeadline);
  static final _headline = _latin(17, 22, semibold);
  static final _taHeadline = _ta(16, 24, semibold);

  /// 15/22 Regular — report text. Tamil 14/22.
  static TextStyle get reportBody => _pick(_reportBody, _taReportBody);
  static final _reportBody = _latin(15, 22, regular);
  static final _taReportBody = _ta(14, 22, regular);

  /// 16/22 SemiBold — row titles. Tamil 15/22.
  static TextStyle get rowTitle => _pick(_rowTitle, _taRowTitle);
  static final _rowTitle = _latin(16, 22, semibold);
  static final _taRowTitle = _ta(15, 22, semibold);

  /// 20/26 SemiBold −1% — status on the Home card. Tamil 18/26.
  static TextStyle get checkStatus => _pick(_checkStatus, _taCheckStatus);
  static final _checkStatus = _latin(20, 26, semibold, trackingPct: -0.01);
  static final _taCheckStatus = _ta(18, 26, semibold);

  /// 14/18 SemiBold — status in list rows. Tamil 13/20.
  static TextStyle get compactStatus => _pick(_compactStatus, _taCompactStatus);
  static final _compactStatus = _latin(14, 18, semibold);
  static final _taCompactStatus = _ta(13, 20, semibold);

  /// 14/20 Regular — secondary text. Tamil 13/20.
  static TextStyle get secondary => _pick(_secondary, _taSecondary);
  static final _secondary = _latin(14, 20, regular);
  static final _taSecondary = _ta(13, 20, regular);

  /// 12/16 SemiBold — small chips and badges. Tamil 11/16.
  static TextStyle get chip => _pick(_chip, _taChip);
  static final _chip = _latin(12, 16, semibold);
  static final _taChip = _ta(11, 16, semibold);

  /// 16/22 Medium — step labels, options. Tamil 15/22.
  static TextStyle get bodyStrong => _pick(_bodyStrong, _taBodyStrong);
  static final _bodyStrong = _latin(16, 22, medium);
  static final _taBodyStrong = _ta(15, 22, medium);

  /// 15/20 Medium — greeting. Tamil 14/21.
  static TextStyle get subheadRegular => _pick(_subheadRegular, _taSubheadRegular);
  static final _subheadRegular = _latin(15, 20, medium);
  static final _taSubheadRegular = _ta(14, 21, medium);

  /// 15/20 SemiBold — small card titles, compact button labels (New check). Tamil 14/21.
  static TextStyle get subheadStrong => _pick(_subheadStrong, _taSubheadStrong);
  static final _subheadStrong = _latin(15, 20, semibold);
  static final _taSubheadStrong = _ta(14, 21, semibold);

  /// 14/18 Medium — chips. Tamil 13/19.
  static TextStyle get label => _pick(_label, _taLabel);
  static final _label = _latin(14, 18, medium);
  static final _taLabel = _ta(13, 19, medium);

  /// 13/18 Regular — meta, dates. Tamil 12/18.
  static TextStyle get captionRegular => _pick(_captionRegular, _taCaptionRegular);
  static final _captionRegular = _latin(13, 18, regular);
  static final _taCaptionRegular = _ta(12, 18, regular);

  /// 13/18 SemiBold — avatar initials, "You pay ₹0". Tamil 12/18.
  static TextStyle get captionStrong => _pick(_captionStrong, _taCaptionStrong);
  static final _captionStrong = _latin(13, 18, semibold);
  static final _taCaptionStrong = _ta(12, 18, semibold);

  /// 11/14 Medium — tab labels. Tamil 11/15 (Tamil at 10 is too small to read).
  static TextStyle get microRegular => _pick(_microRegular, _taMicroRegular);
  static final _microRegular = _latin(11, 14, medium);
  static final _taMicroRegular = _ta(11, 15, medium);

  /// 11/14 SemiBold — selected tab label. Tamil 11/15.
  static TextStyle get microStrong => _pick(_microStrong, _taMicroStrong);
  static final _microStrong = _latin(11, 14, semibold);
  static final _taMicroStrong = _ta(11, 15, semibold);
}
