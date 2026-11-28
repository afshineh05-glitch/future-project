# ADR 0022: Web offline workout queue — IndexedDB + WebCrypto

Status: Accepted by owner (2026-11-26). Extends [ADR 0008](0008-workout-event-log-online-first.md)
for the Web platform. Documentation only. Basic offline workout logging is **free**.

## Architecture

- Pending workout events in **IndexedDB**, encrypted with **WebCrypto AES-GCM** and unique nonces.
- **Non-extractable** keys isolated per authenticated user and session; a defined key lifecycle
  that survives page reloads without exposing another user's data.
- HTTPS and supported browser capabilities required.
- **Never** plaintext queue data in LocalStorage or SessionStorage.
- Browser encryption is **not** claimed to equal mobile secure storage.

## Synchronization

Same idempotent `event_id` contract as mobile; retry on reconnect; no duplicate sessions, sets
or performance records; ordering preserved where required; delete local events only after
server acknowledgment; ownership and authorization validated server-side; expired sessions
handled without losing events or bypassing authentication.

## Privacy and security

Minimum data needed for sync; queues and keys isolated between accounts; **never** meal photos,
body photos, My Why content or unrelated sensitive data in this queue; review XSS, Content
Security Policy, third-party scripts and storage limits; retention: see below.

## User experience

States: Online, Offline, Pending Sync, Synced, Sync Failed. Warn before sign-out with unsynced
events; offer sync or explicit discard; clear queue and keys after completed sign-out; never
silently discard; handle storage failures and unsupported browsers; explicit **online-only
fallback** when secure offline storage is unavailable.

## Safety

The "Something hurts" choices (lighter / replace / skip / next / end) and the minimal
emergency-symptom advice work offline without waiting for a server or AI; area limitations are
preserved through sync; offline mode never bypasses restrictions. (Severe-pain auto-end was
removed on 2026-11-27, [ADR 0027](0027-simple-discomfort-adaptation.md).)

## Retention (owner, 2026-11-26) — applies to iOS, Android and Web

- Normal retention **14 days**, the same for Free/Premium and adult/teen accounts (subject to
  privacy and legal review), counted from **each event's creation time**. Restarts, reloads,
  failed syncs and auth refreshes never reset the timer.
- Days 0–6: normal logging and automatic sync. Days 7–13: clear, non-intrusive "connect to
  sync" reminder. Day 14: expired events marked **requires resolution**. No repeated
  notifications, guilt messaging or interruptions during active workouts.
- **Never silently delete** unsynced events because they expired; require a successful sync or
  an explicit, user-confirmed discard, with a warning before any irreversible deletion.
- If sync is unavailable, expired events wait in encrypted **resolution-only** storage; queues
  must not grow without bound. The **bounded exception period and final deletion policy stay
  open** until privacy/legal review — kept distinct from the 14-day normal period.
- Never claim unsynced data was saved to the server; never classify pending or lost events as
  completed workouts.
- Account deletion and privacy deletion requirements take precedence over offline retention.
- Tell users that browser storage eviction, device loss or key loss may prevent recovery.
- Expiry never disables the "Something hurts" choices or safety guidance; area limitations
  survive sync; Premium is never needed to recover or sync data; no destructive expiry flow
  during an active workout.
- Integrity: idempotent `event_id`, original timestamps preserved, server-side ownership checks,
  handling of expired auth, partial sync, server failures and clock inconsistencies.

## Tests

Connection loss/reconnect · page reload and browser restart · duplicate prevention · multiple
tabs · account switching · expired auth · key loss · storage eviction and quota · sign-out with
unsynced events · offline pain reporting · cross-user access prevention · 7-day reminder ·
14-day expiry · mixed-age events in one queue · prolonged offline periods · device clock
changes · failed and partial sync · explicit discard confirmation · account deletion.
