-- =====================================================================
-- Clever Project POS: STEP 6: salon logo (printed on bills and PDFs)
-- Safe to run on an existing salon: it only adds a column.
-- Paste into Supabase > SQL Editor and click Run.
-- =====================================================================

-- The logo is stored as a small PNG (base64, the app shrinks it to 256 px first).
alter table public.businesses add column if not exists logo text;
do $$ begin
  alter table public.businesses add constraint businesses_logo_size check (logo is null or length(logo) < 400000);
exception when duplicate_object then null; end $$;

notify pgrst, 'reload schema';
