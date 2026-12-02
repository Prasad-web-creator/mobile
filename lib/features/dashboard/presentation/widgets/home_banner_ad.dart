import 'package:flutter/material.dart';

import 'package:claimsupport/core/design/design.dart';
import 'package:claimsupport/core/localization/localization.dart';
import 'package:claimsupport/core/services/admob_service.dart';

/// The ad at the bottom of Home: a quiet card with a "Sponsored" label and a
/// full-width banner strip inside. The banner is Google's own rectangle — its
/// content and shape can't be restyled — so the card frames it rather than
/// changing it.
///
/// Nothing shows (no card, no gap) until an ad has loaded, and the slot is
/// removed if AdMob is off or no ad is available.
class HomeBannerAd extends StatefulWidget {
  const HomeBannerAd({super.key});

  @override
  State<HomeBannerAd> createState() => _HomeBannerAdState();
}

class _HomeBannerAdState extends State<HomeBannerAd> {
  bool _loaded = false;
  bool _failed = false;

  @override
  Widget build(BuildContext context) {
    if (!AdMobConfig.isEnabled || _failed) return const SizedBox.shrink();
    final c = context.colors;
    // No card: the small "Sponsored" label and the strip sit on the page.
    return AdSlotReveal(
      visible: _loaded,
      child: Padding(
        padding: const EdgeInsets.only(top: DsSpace.sectionGap),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: DsSpace.s6,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: DsSpace.s4),
              child: Text(
                context.l10n.sharedSponsored,
                style: AppTextStyles.captionRegular.copyWith(color: c.textTertiary),
              ),
            ),
            // Anchored adaptive banner: a full-width strip of a fixed height.
            AdMobBannerWidget(
              adUnitId: AdMobConfig.carouselBannerAdUnitId,
              layout: AdBannerLayout.anchored,
              onLoadResult: (loaded) {
                if (!mounted) return;
                setState(() {
                  _loaded = loaded;
                  _failed = !loaded;
                });
              },
            ),
          ],
        ),
      ),
    );
  }
}
