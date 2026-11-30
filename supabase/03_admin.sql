-- =====================================================================
-- Clever Project POS — STEP 3: software owners (developer admins)
-- Replace admin1@example.com / admin2@example.com below with the real
-- developer emails before running (lower case). These emails become developers: they can sign in to the developer
-- dashboard and add / extend trials, activate and block salons.
-- Works whether the login is created before or after this script runs.
-- Passwords are NOT set here: create the login in
-- Authentication > Users > Add user (tick "Auto Confirm User").
-- =====================================================================

create or replace function public.cp_auto_developer()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if lower(new.email) in ('admin1@example.com', 'admin2@example.com') then
    insert into developers (user_id) values (new.id) on conflict do nothing;
  end if;
  return new;
end $$;
revoke all on function public.cp_auto_developer() from public, anon, authenticated;

drop trigger if exists cp_auto_developer on auth.users;
create trigger cp_auto_developer after insert on auth.users
  for each row execute function public.cp_auto_developer();

insert into developers (user_id)
select id from auth.users
where lower(email) in ('admin1@example.com', 'admin2@example.com')
on conflict do nothing;

select u.email, d.created_at as developer_since
from developers d join auth.users u on u.id = d.user_id;
