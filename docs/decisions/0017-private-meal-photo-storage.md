# ADR 0017: Private meal-photo storage with short-lived signed URLs

Status: Accepted by owner (2026-11-26). Documentation only; nothing changed in code, storage,
schema or policies. Current bucket state is **unverified**
([BACKEND_AUDIT_2026-11-26.md](../BACKEND_AUDIT_2026-11-26.md) §2).

## Storage architecture

- `meal-images` bucket is **private**; owner-only RLS storage policies; per-user paths.
- Replace `getPublicUrl` (`lib/services/meal_service.dart`) with authorized, short-lived
  **signed URLs** (proposed expiry: **5 minutes**).
- Store **object paths** in the database — never permanent public URLs or signed URLs.
- Review browser and CDN caching behavior.

## Privacy requirements

- Strip EXIF, GPS and unnecessary metadata before upload; validate image type and size.
- Never expose service-role credentials to the client.
- Never put meal photos or signed URLs in analytics, ads, affiliate targeting or app logs.
- Review external AI providers' image processing and retention policies (`analyze-meal`
  source is not yet in the repo).
- No use of meal photos for AI model training without separate valid consent and legal review.

## User controls

- Users choose whether to keep meal photos in their nutrition history.
- Users can delete individual photos while keeping the nutrition results.
- If retention is off, temporary images are deleted after analysis, including after failures.
- Account deletion removes associated photos.
- A documented retention and backup-deletion policy is required.
- Teen privacy and consent rules apply ([ADR 0009](0009-age-and-consent-model.md)).

## Migration and verification

1. Verify the real production bucket configuration first (no assumptions).
2. Audit existing storage policies and stored public URLs (`meal_scans`).
3. Plan a secure migration of existing images and database references.
4. Verify old public URLs no longer give access.
5. Test anonymous access denial and cross-user access denial.
6. Review cached copies and possible historical exposure.

## Launch rule

- **Photo-based meal logging stays disabled** until storage security, privacy, consent and
  deletion workflows are verified. This blocks the photo feature, not necessarily all of v1.
- **Manual meal logging stays available.**
