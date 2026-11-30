-- =====================================================================
-- Clever Project POS: STEP 8: bill PDF links for WhatsApp
-- A private storage folder for bill PDFs. Each salon can only add and read
-- its own bills. Customers open a bill only through the private link the
-- app puts in the WhatsApp message (valid for 1 year).
-- Safe to run on an existing salon. Paste into Supabase > SQL Editor and Run.
-- =====================================================================

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('bills', 'bills', false, 2097152, array['application/pdf'])
on conflict (id) do update set public = false, file_size_limit = 2097152, allowed_mime_types = array['application/pdf'];

-- Files are stored as <salon id>/<random id>/<bill>.pdf
drop policy if exists cp_bills_insert on storage.objects;
create policy cp_bills_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'bills' and (storage.foldername(name))[1] = public.cp_my_business()::text);

drop policy if exists cp_bills_read on storage.objects;
create policy cp_bills_read on storage.objects for select to authenticated
  using (bucket_id = 'bills' and (storage.foldername(name))[1] = public.cp_my_business()::text);
