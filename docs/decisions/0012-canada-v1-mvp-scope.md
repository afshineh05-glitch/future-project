# ADR 0012: Canada v1 MVP scope

Status: Accepted by owner (2026-11-26). **Do not expand the MVP without explicit owner approval.**

## In v1

My Foundation · Dashboard · Today's Coach · personal Training Plan · Exercise Library ·
Workout Logging and History · Basic Nutrition · My Why · Body Progress · pain management
and all mandatory safety features · Weekly AI Coach (Premium, [ADR 0010](0010-freemium-membership.md)).

## Launch conditions

- **My Why** must pass encryption, privacy, voice recording, recovery key and data-deletion
  reviews. If not ready, it moves to v1.x; it does not delay the launch.
- **Body Progress** enforces age-appropriate safeguards and avoids unhealthy body-image pressure.
- All teen safety, parental consent ([ADR 0009](0009-age-and-consent-model.md)), privacy and
  membership rules apply.
- **Exercise videos** are not published without confirmed commercial licensing.

## Outside v1

My Vision · Journey · Future Self · Grocery Deals · Member Offers · wearable integrations.

Age-restricted features (e.g. Calorie Magnifier) follow [LAUNCH_SCOPE.md](../LAUNCH_SCOPE.md).

## Implementation rules

- Keep existing code for deferred features; hide them with feature flags **and** backend
  access restrictions (not UI-only), following the wearables pattern
  ([ADR 0006](0006-wearables-feature-flag.md)).
- Backend, security, medical, licensing and legal launch blockers stay open until resolved.

## Follow-up

"Basic Nutrition" contents decided in [ADR 0013](0013-basic-nutrition-scope.md).
