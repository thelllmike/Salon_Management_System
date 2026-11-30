-- =====================================================================
-- Clever Project POS: STEP 5: attendance with NFC / RFID cards
-- Safe to run on an existing salon: it only adds things, nothing is deleted.
-- Paste into Supabase > SQL Editor and click Run.
-- =====================================================================

-- Each staff member can have one card. The same card cannot belong to two people.
alter table public.employees add column if not exists card_id text;
create unique index if not exists employees_card_idx on public.employees (business_id, card_id) where card_id is not null;

-- A card tap: first tap of the day checks in, the next tap checks out.
-- Returns {name, action: 'in' | 'out' | 'already_in' | 'done', at, late_min, overtime_min}.
create or replace function public.cp_card_tap(p_card text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  biz uuid := cp_my_business();
  card text := upper(regexp_replace(coalesce(p_card, ''), '[^0-9A-Za-z]', '', 'g'));
  e employees%rowtype; a attendance%rowtype;
begin
  perform cp_require_role('owner','manager','receptionist');
  perform cp_require(length(card) >= 4, 'The card could not be read. Tap it again.');
  select * into e from employees where business_id = biz and card_id = card;
  perform cp_require(found, 'This card is not given to anyone. Add it to a staff member in Staff > Staff.');
  perform cp_require(e.status = 'active', format('%s is marked inactive.', e.full_name));

  select * into a from attendance where employee_id = e.id and work_date = cp_today();
  if a.check_in is null then
    perform cp_check_in(e.id);
    select * into a from attendance where employee_id = e.id and work_date = cp_today();
    return jsonb_build_object('name', e.full_name, 'action', 'in', 'at', a.check_in, 'late_min', a.late_min);
  elsif a.check_out is null then
    -- A double tap right after checking in is ignored, so nobody is checked out by mistake.
    if now() - a.check_in < interval '2 minutes' then
      return jsonb_build_object('name', e.full_name, 'action', 'already_in', 'at', a.check_in, 'late_min', a.late_min);
    end if;
    perform cp_check_out(e.id);
    select * into a from attendance where employee_id = e.id and work_date = cp_today();
    return jsonb_build_object('name', e.full_name, 'action', 'out', 'at', a.check_out, 'overtime_min', a.overtime_min);
  else
    return jsonb_build_object('name', e.full_name, 'action', 'done', 'at', a.check_out);
  end if;
end $$;

revoke all on function public.cp_card_tap(text) from public, anon;
grant execute on function public.cp_card_tap(text) to authenticated;

-- Ask the API to see the new column and function straight away.
notify pgrst, 'reload schema';
