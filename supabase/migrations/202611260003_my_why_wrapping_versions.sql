-- Allow versioned key-encryption keys for My Why recovery envelopes, so the
-- server KEK can be rotated later without making existing envelopes unreadable.
-- Existing rows stay wrapping_version = 1 and keep working unchanged.
-- LOCAL ONLY: not applied to production.

alter table public.my_why_key_envelopes
  drop constraint if exists my_why_key_envelopes_wrapping_version_check;

alter table public.my_why_key_envelopes
  add constraint my_why_key_envelopes_wrapping_version_check
  check (wrapping_version between 1 and 100);

comment on column public.my_why_key_envelopes.wrapping_version is
  'KEK version used to wrap this key. Version N is read from MY_WHY_RECOVERY_KEKS_JSON (v1 also from MY_WHY_RECOVERY_KEK_BASE64).';
