-- =====================================================================
-- Clever Project POS: STEP 7: no bookings in the past
-- New bookings, and moving a booking to another time, must start now or later
-- (15 minutes of grace, so a walk-in or a slow save still works).
-- Safe to run on an existing salon. Paste into Supabase > SQL Editor and Run.
-- =====================================================================

create or replace function public.cp_no_past_booking() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  -- Scripts run by the salon owner in the SQL Editor (e.g. demo data) may set this.
  if current_setting('cp.allow_past_bookings', true) = 'on' then return new; end if;
  if (tg_op = 'INSERT' or new.starts_at is distinct from old.starts_at)
     and new.starts_at < now() - interval '15 minutes' then
    raise exception 'That time has already passed (now %). Choose a later time.',
      to_char(now() at time zone 'Asia/Colombo', 'HH24:MI') using errcode = 'P0001';
  end if;
  return new;
end $$;

drop trigger if exists appointments_no_past on public.appointments;
create trigger appointments_no_past before insert or update of starts_at on public.appointments
  for each row execute function public.cp_no_past_booking();

revoke all on function public.cp_no_past_booking() from public, anon;
