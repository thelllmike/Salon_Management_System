-- =====================================================================
-- Clever Project POS (Salon) — STEP 0: CLEAR STORAGE
-- Run this FIRST in the Supabase SQL editor when you want a clean start.
-- It removes every Clever Salon table, function and trigger and all data.
-- It does NOT delete Supabase Auth users (delete them in Authentication > Users
-- if you also want to remove logins).
-- =====================================================================

drop trigger if exists cp_on_auth_user_created on auth.users;

drop schema if exists salon_private cascade;

do $$
declare t text;
begin
  foreach t in array array[
    'audit_log','messages','message_templates','promotion_services','promotions',
    'payroll_lines','payroll_periods','expenses','payments','invoice_lines','invoices',
    'commission_entries','service_usage','service_staff','appointment_services','appointments',
    'stock_movements','service_products','products','suppliers','services','service_categories',
    'attendance','consultations','customers','employees','invites','profiles','developers',
    'counters','businesses','app_config'
  ] loop
    execute format('drop table if exists public.%I cascade', t);
  end loop;
end $$;

do $$
declare r record;
begin
  for r in
    select p.oid::regprocedure as sig
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.proname like 'cp\_%'
  loop
    execute 'drop function if exists ' || r.sig || ' cascade';
  end loop;
end $$;
