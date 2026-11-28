# ADR 0006: Hide Wearables behind a compile-time flag without deleting it

Status: Accepted in working tree (uncommitted)

## Decision

`FeatureFlags.enableWearables = false` hides the Wearables entry points on the Dashboard
(`dashboard_screen.dart`). Code, migrations and backend stay in place.

## Evidence

`lib/config/feature_flags.dart` † doc comment: "Wearables stays compiled and its backend remains
untouched so it can be re-enabled without restoring deleted code or migrations."

## Open questions

Why it was hidden and when it should return are UNKNOWN. Recovery/coach engines still read
`wearable_daily_records` when data exists.
