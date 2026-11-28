-- Private meal-photo storage (ADR 0017).
-- LOCAL ONLY. Production state of the `meal-images` bucket is UNVERIFIED
-- (docs/BACKEND_AUDIT_2026-11-26.md §2). Run the read-only SQL in
-- docs/SUPABASE_READONLY_AUDIT_GUIDE.md first and review existing policies;
-- this migration makes the bucket private, which breaks every legacy public URL.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'meal-images',
  'meal-images',
  false,
  8388608,
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do update
set
  public = false,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

-- Owner-only access. Objects live at uploads/<auth.uid()>/<file>.
drop policy if exists "Meal images: owners read" on storage.objects;
drop policy if exists "Meal images: owners upload" on storage.objects;
drop policy if exists "Meal images: owners delete" on storage.objects;

create policy "Meal images: owners read"
on storage.objects for select to authenticated
using (
  bucket_id = 'meal-images'
  and (storage.foldername(name))[1] = 'uploads'
  and (storage.foldername(name))[2] = (select auth.uid())::text
);

create policy "Meal images: owners upload"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'meal-images'
  and (storage.foldername(name))[1] = 'uploads'
  and (storage.foldername(name))[2] = (select auth.uid())::text
);

create policy "Meal images: owners delete"
on storage.objects for delete to authenticated
using (
  bucket_id = 'meal-images'
  and (storage.foldername(name))[1] = 'uploads'
  and (storage.foldername(name))[2] = (select auth.uid())::text
);

-- No update policy: photos are immutable; replace = delete + upload.
-- Any pre-existing permissive policies on meal-images must be reviewed and
-- removed manually after inspection (names are unknown until verified).
