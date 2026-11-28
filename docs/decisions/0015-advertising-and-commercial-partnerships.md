# ADR 0015: Advertising and commercial partnerships

Status: Accepted by owner (2026-11-26). **Legal, privacy and supplement-safety reviews are
required before activation.** Ads and affiliate infrastructure are **outside the mandatory v1
launch scope** but stay on the monetization roadmap.

## Who can see commercial content

- Ads: **verified adult (18+) free-tier users only**; contextual and limited.
- **No advertising or affiliate promotion for anyone under 18.**
- Premium members get **no automatic ads**; adult members may voluntarily browse clearly
  labeled affiliate offers in a dedicated **Member Offers** section.

## Placement (approved option "contextual, limited")

Non-personalized, contextual; allowed on Dashboard and Exercise Library browsing; never during
workouts, pain flows, onboarding or nutrition logging.

## Permitted categories (adults, after review)

Protein powders and bars · creatine · electrolytes and hydration · reviewed vitamins and sports
nutrition supplements · reviewed pre-workout products · sports clothing, footwear, equipment.

## Prohibited categories

Fat burners and diet pills · steroids, SARMs, unsafe or unauthorized supplements · misleading
medical or body-transformation claims · gambling, alcohol, tobacco.

## Future monetization forms

Affiliate links · partner discount codes · brand partnerships · Member Offers · adult-only
supplement offers · commission-based referrals. Owner-named example of a potential partner:
sports nutrition retailers such as Popeye's Supplements (no agreement recorded in the repo).

## Integrity rules

1. Commercial partnerships **never influence** AI Coach recommendations, nutrition guidance,
   training plans or safety decisions.
2. **Never** use personal health, pain, body, nutrition or workout data for ad or affiliate
   targeting.
3. Sponsored content and affiliate commissions are **clearly disclosed**.

Minors with Premium still get no ads, affiliate offers or supplement recommendations
([ADR 0024](0024-minor-premium-purchases.md)).

## Relation to existing code

- `commerce_events` table and the "Member Offers — Optional savings, separate from nutrition
  guidance" card already exist (`nutrition_home_screen.dart`); Member Offers is outside v1
  ([ADR 0012](0012-canada-v1-mvp-scope.md)).
- In-app supplement *recommendations* remain v1.x, adults only, pending professional review
  ([ADR 0013](0013-basic-nutrition-scope.md)) — separate from ads.
