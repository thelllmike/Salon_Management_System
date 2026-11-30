-- Clever Project POS (Salon): ALL-IN-ONE setup. Paste everything into Supabase SQL Editor and click Run.


-- ===== 00_reset.sql =====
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


-- ===== 01_schema.sql =====
-- =====================================================================
-- Clever Project POS (Salon) — STEP 1: TABLES, SECURITY, LICENSING
-- Run after 00_reset.sql. Then run 02_functions.sql.
-- Multi-business: every row carries business_id, filled automatically from
-- the signed-in user. Row level security keeps each salon's data separate
-- and stops all access when the account is blocked or the trial has ended.
-- =====================================================================

create extension if not exists pgcrypto;

-- ---------------------------------------------------------------- config
create table public.app_config (
  key   text primary key,
  value text not null
);
insert into public.app_config values ('trial_days', '14');

-- Per-salon running numbers for customer, booking and bill codes.
-- (created below, after businesses)
-- ---------------------------------------------------------- businesses
create table public.businesses (
  id             uuid primary key default gen_random_uuid(),
  name           text not null,
  phone          text,
  address        text,
  email          text,
  receipt_footer text default 'Thank you. See you again!',
  commission_default numeric(6,2) not null default 10,
  work_starts    time not null default '09:00',
  work_ends      time not null default '18:00',
  status         text not null default 'trial' check (status in ('trial','active','blocked')),
  trial_ends_at  timestamptz not null default now() + interval '14 days',
  paid_until     timestamptz,
  blocked_reason text,
  dev_notes      text,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now()
);

create table public.counters (
  business_id uuid not null references public.businesses(id) on delete cascade,
  name        text not null,
  value       bigint not null default 0,
  primary key (business_id, name)
);
alter table public.counters enable row level security;  -- only used by functions

create table public.developers (
  user_id uuid primary key references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);

create table public.profiles (
  id          uuid primary key references auth.users(id) on delete cascade,
  business_id uuid not null references public.businesses(id) on delete cascade,
  full_name   text not null,
  email       text,
  role        text not null default 'receptionist'
              check (role in ('owner','manager','receptionist','staff')),
  employee_id uuid,
  active      boolean not null default true,
  created_at  timestamptz not null default now()
);

create table public.invites (
  id          uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses(id) on delete cascade,
  email       text not null,
  full_name   text not null,
  role        text not null check (role in ('manager','receptionist','staff')),
  employee_id uuid,
  created_at  timestamptz not null default now(),
  unique (business_id, email)
);

-- ------------------------------------------------- session helpers
create or replace function public.cp_my_business() returns uuid
language sql stable security definer set search_path = public as $$
  select business_id from profiles where id = auth.uid() and active
$$;

create or replace function public.cp_my_role() returns text
language sql stable security definer set search_path = public as $$
  select role from profiles where id = auth.uid() and active
$$;

create or replace function public.cp_is_developer() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from developers where user_id = auth.uid())
$$;

-- License check: active (and paid_until not passed) or trial still running.
create or replace function public.cp_license_state(b public.businesses) returns text
language sql stable as $$
  select case
    when b.status = 'blocked' then 'blocked'
    when b.status = 'active' and (b.paid_until is null or b.paid_until > now()) then 'active'
    when b.status = 'active' then 'expired'
    when b.trial_ends_at > now() then 'trial'
    else 'expired' end
$$;

create or replace function public.cp_business_ok() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select cp_license_state(b) in ('trial','active')
                   from businesses b where b.id = cp_my_business()), false)
$$;

create or replace function public.cp_has_role(variadic roles text[]) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(cp_my_role() = any(roles), false) and cp_business_ok()
$$;

-- ------------------------------------------------------------- people
create table public.employees (
  id           uuid primary key default gen_random_uuid(),
  business_id  uuid not null default public.cp_my_business() references public.businesses(id) on delete cascade,
  code         text not null,
  full_name    text not null,
  phone        text,
  position     text not null default 'Hairdresser',
  joined_on    date not null default current_date,
  status       text not null default 'active' check (status in ('active','inactive')),
  basic_salary numeric(12,2) not null default 0,
  allowances   numeric(12,2) not null default 0,
  commission_rate numeric(6,2),          -- null = salon default
  overtime_rate numeric(12,2) not null default 0, -- per hour
  created_at   timestamptz not null default now(),
  created_by   uuid default auth.uid(),
  updated_at   timestamptz not null default now(),
  unique (business_id, code)
);
alter table public.profiles add constraint profiles_employee_fk
  foreign key (employee_id) references public.employees(id) on delete set null;

create table public.attendance (
  id           uuid primary key default gen_random_uuid(),
  business_id  uuid not null default public.cp_my_business() references public.businesses(id) on delete cascade,
  employee_id  uuid not null references public.employees(id),
  work_date    date not null default current_date,
  check_in     timestamptz,
  check_out    timestamptz,
  status       text not null default 'present' check (status in ('present','late','absent','leave','half_day')),
  paid_leave   boolean not null default false,
  late_min     int not null default 0,
  overtime_min int not null default 0,
  note         text,
  created_at   timestamptz not null default now(),
  created_by   uuid default auth.uid(),
  updated_at   timestamptz not null default now(),
  unique (employee_id, work_date)
);

-- ----------------------------------------------------------- customers
create table public.customers (
  id           uuid primary key default gen_random_uuid(),
  business_id  uuid not null default public.cp_my_business() references public.businesses(id) on delete cascade,
  code         text not null,
  full_name    text not null,
  phone        text not null,
  phone_norm   text not null,
  birthday     date,
  notes        text,
  allergies    text,
  marketing_consent boolean not null default false,
  photo_consent boolean not null default false,
  registered_on date not null default current_date,
  created_at   timestamptz not null default now(),
  created_by   uuid default auth.uid(),
  updated_at   timestamptz not null default now(),
  unique (business_id, code)
);
-- Shared family numbers are allowed (decision 14), so phone_norm is indexed, not unique.
create index customers_phone_idx on public.customers (business_id, phone_norm);
create index customers_name_idx on public.customers (business_id, lower(full_name));

create table public.consultations (
  id           uuid primary key default gen_random_uuid(),
  business_id  uuid not null default public.cp_my_business() references public.businesses(id) on delete cascade,
  customer_id  uuid not null references public.customers(id),
  type         text not null check (type in ('hair','skin')),
  employee_id  uuid references public.employees(id),
  visit_date   date not null default current_date,
  answers      jsonb not null default '{}',
  consent      boolean not null default false,
  signed_at    timestamptz,
  created_at   timestamptz not null default now(),
  created_by   uuid default auth.uid(),
  updated_at   timestamptz not null default now()
);

-- ------------------------------------------------------------- stock
create table public.suppliers (
  id           uuid primary key default gen_random_uuid(),
  business_id  uuid not null default public.cp_my_business() references public.businesses(id) on delete cascade,
  name         text not null,
  phone        text,
  notes        text,
  created_at   timestamptz not null default now(),
  created_by   uuid default auth.uid(),
  updated_at   timestamptz not null default now()
);

create table public.products (
  id           uuid primary key default gen_random_uuid(),
  business_id  uuid not null default public.cp_my_business() references public.businesses(id) on delete cascade,
  code         text,
  name         text not null,
  brand        text,
  category     text,
  supplier_id  uuid references public.suppliers(id),
  usage_unit   text not null default 'ml',
  avg_cost     numeric(12,4) not null default 0,   -- per usage unit
  sale_price   numeric(12,2) not null default 0,
  qty_on_hand  numeric(12,3) not null default 0,   -- kept equal to sum of stock_movements
  min_stock    numeric(12,3) not null default 0,
  expires_on   date,
  active       boolean not null default true,
  created_at   timestamptz not null default now(),
  created_by   uuid default auth.uid(),
  updated_at   timestamptz not null default now()
);

create table public.stock_movements (
  id           uuid primary key default gen_random_uuid(),
  business_id  uuid not null default public.cp_my_business() references public.businesses(id) on delete cascade,
  product_id   uuid not null references public.products(id),
  type         text not null check (type in ('purchase','usage','sale','supplier_return','adjustment','damaged','expired','reversal')),
  qty          numeric(12,3) not null,  -- + in, - out
  unit_cost    numeric(12,4) not null default 0,
  ref_type     text,
  ref_id       uuid,
  reason       text,
  created_at   timestamptz not null default now(),
  created_by   uuid default auth.uid()
);
create index stock_movements_product_idx on public.stock_movements (product_id);

-- ---------------------------------------------------------- services
create table public.service_categories (
  id           uuid primary key default gen_random_uuid(),
  business_id  uuid not null default public.cp_my_business() references public.businesses(id) on delete cascade,
  name         text not null,
  created_at   timestamptz not null default now(),
  unique (business_id, name)
);

create table public.services (
  id           uuid primary key default gen_random_uuid(),
  business_id  uuid not null default public.cp_my_business() references public.businesses(id) on delete cascade,
  category_id  uuid references public.service_categories(id) on delete set null,
  name         text not null,
  description  text,
  price        numeric(12,2) not null default 0,
  promo_price  numeric(12,2),
  promo_from   date,
  promo_to     date,
  minutes      int not null default 60 check (minutes > 0),
  other_cost   numeric(12,2) not null default 0,
  commission_rate numeric(6,2),            -- null = employee / salon default
  active       boolean not null default true,
  created_at   timestamptz not null default now(),
  created_by   uuid default auth.uid(),
  updated_at   timestamptz not null default now()
);

create table public.service_products (
  id           uuid primary key default gen_random_uuid(),
  business_id  uuid not null default public.cp_my_business() references public.businesses(id) on delete cascade,
  service_id   uuid not null references public.services(id) on delete cascade,
  product_id   uuid not null references public.products(id),
  expected_qty numeric(12,3) not null check (expected_qty >= 0),
  unique (service_id, product_id)
);

-- -------------------------------------------------------- appointments
create table public.appointments (
  id           uuid primary key default gen_random_uuid(),
  business_id  uuid not null default public.cp_my_business() references public.businesses(id) on delete cascade,
  code         text not null,
  customer_id  uuid not null references public.customers(id),
  starts_at    timestamptz not null,
  ends_at      timestamptz not null,
  status       text not null default 'booked'
               check (status in ('booked','confirmed','arrived','in_progress','completed','cancelled','no_show')),
  instructions text,
  cancel_reason text,
  override_reason text,
  created_at   timestamptz not null default now(),
  created_by   uuid default auth.uid(),
  updated_at   timestamptz not null default now(),
  check (ends_at > starts_at),
  unique (business_id, code)
);
create index appointments_day_idx on public.appointments (business_id, starts_at);

create table public.appointment_services (
  id           uuid primary key default gen_random_uuid(),
  business_id  uuid not null default public.cp_my_business() references public.businesses(id) on delete cascade,
  appointment_id uuid not null references public.appointments(id) on delete cascade,
  service_id   uuid not null references public.services(id),
  starts_at    timestamptz not null,
  ends_at      timestamptz not null,
  price        numeric(12,2) not null,
  discount     numeric(12,2) not null default 0,
  status       text not null default 'pending' check (status in ('pending','completed','reversed')),
  completed_at timestamptz,
  product_cost numeric(12,2) not null default 0,
  check (ends_at > starts_at)
);

create table public.service_staff (
  id           uuid primary key default gen_random_uuid(),
  business_id  uuid not null default public.cp_my_business() references public.businesses(id) on delete cascade,
  appointment_service_id uuid not null references public.appointment_services(id) on delete cascade,
  employee_id  uuid not null references public.employees(id),
  role         text not null default 'performed' check (role in ('performed','assisted','supervised')),
  share        numeric(6,2) not null default 100,   -- % of the commission pool
  unique (appointment_service_id, employee_id)
);

create table public.service_usage (
  id           uuid primary key default gen_random_uuid(),
  business_id  uuid not null default public.cp_my_business() references public.businesses(id) on delete cascade,
  appointment_service_id uuid not null references public.appointment_services(id),
  product_id   uuid not null references public.products(id),
  quantity     numeric(12,3) not null,
  unit_cost    numeric(12,4) not null,
  created_at   timestamptz not null default now()
);

create table public.commission_entries (
  id           uuid primary key default gen_random_uuid(),
  business_id  uuid not null default public.cp_my_business() references public.businesses(id) on delete cascade,
  appointment_service_id uuid references public.appointment_services(id),
  employee_id  uuid not null references public.employees(id),
  work_date    date not null default current_date,
  base         numeric(12,2) not null,
  rate         numeric(6,2) not null,
  share        numeric(6,2) not null,
  amount       numeric(12,2) not null,
  reverses_id  uuid references public.commission_entries(id),
  payroll_line_id uuid,
  created_at   timestamptz not null default now()
);

-- ------------------------------------------------------------- money
create table public.invoices (
  id           uuid primary key default gen_random_uuid(),
  business_id  uuid not null default public.cp_my_business() references public.businesses(id) on delete cascade,
  code         text not null,
  appointment_id uuid references public.appointments(id),
  customer_id  uuid references public.customers(id),
  subtotal     numeric(12,2) not null default 0,
  discount     numeric(12,2) not null default 0,
  total        numeric(12,2) not null default 0,
  paid         numeric(12,2) not null default 0,
  status       text not null default 'open' check (status in ('open','paid','void')),
  created_at   timestamptz not null default now(),
  created_by   uuid default auth.uid(),
  updated_at   timestamptz not null default now(),
  unique (business_id, code)
);
create unique index invoices_one_per_appt on public.invoices (appointment_id) where status <> 'void';

create table public.invoice_lines (
  id           uuid primary key default gen_random_uuid(),
  business_id  uuid not null default public.cp_my_business() references public.businesses(id) on delete cascade,
  invoice_id   uuid not null references public.invoices(id) on delete cascade,
  description  text not null,
  qty          numeric(12,3) not null default 1,
  price        numeric(12,2) not null,
  discount     numeric(12,2) not null default 0,
  amount       numeric(12,2) not null,
  ref_type     text,
  ref_id       uuid
);

create table public.payments (
  id           uuid primary key default gen_random_uuid(),
  business_id  uuid not null default public.cp_my_business() references public.businesses(id) on delete cascade,
  invoice_id   uuid references public.invoices(id),
  appointment_id uuid references public.appointments(id),
  kind         text not null default 'payment' check (kind in ('advance','payment','refund')),
  method       text not null check (method in ('cash','card','bank','other')),
  amount       numeric(12,2) not null check (amount > 0),
  reference    text,
  created_at   timestamptz not null default now(),
  created_by   uuid default auth.uid()
);

create table public.expenses (
  id           uuid primary key default gen_random_uuid(),
  business_id  uuid not null default public.cp_my_business() references public.businesses(id) on delete cascade,
  spent_on     date not null default current_date,
  category     text not null,
  amount       numeric(12,2) not null check (amount > 0),
  method       text not null default 'cash',
  note         text,
  created_at   timestamptz not null default now(),
  created_by   uuid default auth.uid()
);

create table public.payroll_periods (
  id           uuid primary key default gen_random_uuid(),
  business_id  uuid not null default public.cp_my_business() references public.businesses(id) on delete cascade,
  month        date not null,   -- first day of month
  status       text not null default 'draft' check (status in ('draft','approved','paid')),
  approved_by  uuid,
  approved_at  timestamptz,
  created_at   timestamptz not null default now(),
  unique (business_id, month)
);

create table public.payroll_lines (
  id           uuid primary key default gen_random_uuid(),
  business_id  uuid not null default public.cp_my_business() references public.businesses(id) on delete cascade,
  period_id    uuid not null references public.payroll_periods(id) on delete cascade,
  employee_id  uuid not null references public.employees(id),
  basic        numeric(12,2) not null default 0,
  commission   numeric(12,2) not null default 0,
  allowances   numeric(12,2) not null default 0,
  overtime     numeric(12,2) not null default 0,
  deductions   numeric(12,2) not null default 0,
  unpaid_days  numeric(5,1) not null default 0,
  net          numeric(12,2) not null default 0,
  unique (period_id, employee_id)
);
alter table public.commission_entries add constraint commission_payroll_fk
  foreign key (payroll_line_id) references public.payroll_lines(id) on delete set null;

-- ------------------------------------------------- offers & messages
create table public.promotions (
  id           uuid primary key default gen_random_uuid(),
  business_id  uuid not null default public.cp_my_business() references public.businesses(id) on delete cascade,
  name         text not null,
  description  text,
  price        numeric(12,2) not null default 0,
  starts_on    date not null default current_date,
  ends_on      date,
  usage_limit  int,
  sold         int not null default 0,
  active       boolean not null default true,
  created_at   timestamptz not null default now(),
  created_by   uuid default auth.uid(),
  updated_at   timestamptz not null default now()
);

create table public.promotion_services (
  id           uuid primary key default gen_random_uuid(),
  business_id  uuid not null default public.cp_my_business() references public.businesses(id) on delete cascade,
  promotion_id uuid not null references public.promotions(id) on delete cascade,
  service_id   uuid not null references public.services(id),
  visits       int not null default 1,
  unique (promotion_id, service_id)
);

create table public.message_templates (
  id           uuid primary key default gen_random_uuid(),
  business_id  uuid not null default public.cp_my_business() references public.businesses(id) on delete cascade,
  occasion     text not null check (occasion in ('confirmation','reminder','promotion','birthday','aftercare','return')),
  channel      text not null default 'whatsapp' check (channel in ('whatsapp','sms')),
  body         text not null,
  approved     boolean not null default false,
  created_at   timestamptz not null default now()
);

create table public.messages (
  id           uuid primary key default gen_random_uuid(),
  business_id  uuid not null default public.cp_my_business() references public.businesses(id) on delete cascade,
  customer_id  uuid not null references public.customers(id),
  template_id  uuid references public.message_templates(id) on delete set null,
  channel      text not null,
  body         text not null,
  status       text not null default 'queued' check (status in ('queued','sent','delivered','failed')),
  sent_at      timestamptz,
  created_at   timestamptz not null default now(),
  created_by   uuid default auth.uid()
);

create table public.audit_log (
  id           bigserial primary key,
  business_id  uuid,
  user_id      uuid default auth.uid(),
  action       text not null,
  table_name   text not null,
  record_id    text,
  old          jsonb,
  new          jsonb,
  at           timestamptz not null default now()
);

-- ============================================================ RLS
alter table public.app_config enable row level security;
alter table public.businesses enable row level security;
alter table public.developers enable row level security;
alter table public.profiles enable row level security;
alter table public.invites enable row level security;
alter table public.audit_log enable row level security;

create policy app_config_read on public.app_config for select using (true);

create policy businesses_read on public.businesses for select
  using (id = public.cp_my_business() or public.cp_is_developer());
-- Owners edit their salon details; license columns are protected by a trigger.
create policy businesses_owner_update on public.businesses for update
  using (id = public.cp_my_business() and public.cp_has_role('owner'))
  with check (id = public.cp_my_business());
create policy businesses_dev_all on public.businesses for all
  using (public.cp_is_developer()) with check (public.cp_is_developer());

create policy developers_self on public.developers for select using (user_id = auth.uid());

create policy profiles_read on public.profiles for select
  using (id = auth.uid() or business_id = public.cp_my_business() or public.cp_is_developer());
create policy profiles_owner_update on public.profiles for update
  using (business_id = public.cp_my_business() and public.cp_has_role('owner') and id <> auth.uid())
  with check (business_id = public.cp_my_business());

create policy invites_owner on public.invites for all
  using (business_id = public.cp_my_business() and public.cp_has_role('owner'))
  with check (business_id = public.cp_my_business() and public.cp_has_role('owner'));

create policy audit_owner_read on public.audit_log for select
  using (business_id = public.cp_my_business() and public.cp_has_role('owner'));

-- Business-wide tables: everyone in the salon may read; writes by role.
do $$
declare
  t text;
  spec record;
begin
  for spec in select * from (values
    -- table,                 who may write
    ('customers',            array['owner','manager','receptionist','staff']),
    ('consultations',        array['owner','manager','staff']),
    ('appointments',         array['owner','manager','receptionist','staff']),
    ('appointment_services', array['owner','manager','receptionist','staff']),
    ('service_staff',        array['owner','manager','receptionist','staff']),
    ('service_usage',        array['owner','manager','staff']),
    ('commission_entries',   array['owner']),
    ('employees',            array['owner','manager']),
    ('attendance',           array['owner','manager','receptionist']),
    ('suppliers',            array['owner','manager']),
    ('products',             array['owner','manager']),
    ('stock_movements',      array['owner','manager']),
    ('service_categories',   array['owner','manager']),
    ('services',             array['owner','manager']),
    ('service_products',     array['owner','manager']),
    ('invoices',             array['owner','manager','receptionist']),
    ('invoice_lines',        array['owner','manager','receptionist']),
    ('payments',             array['owner','manager','receptionist']),
    ('expenses',             array['owner','manager']),
    ('payroll_periods',      array['owner']),
    ('payroll_lines',        array['owner']),
    ('promotions',           array['owner','manager']),
    ('promotion_services',   array['owner','manager']),
    ('message_templates',    array['owner','manager']),
    ('messages',             array['owner','manager','receptionist'])
  ) as v(tbl, writers)
  loop
    t := spec.tbl;
    execute format('alter table public.%I enable row level security', t);
    execute format($p$create policy %I on public.%I for select
      using (business_id = public.cp_my_business() and public.cp_business_ok())$p$,
      t || '_read', t);
    execute format($p$create policy %I on public.%I for insert
      with check (business_id = public.cp_my_business() and public.cp_has_role(variadic %L::text[]))$p$,
      t || '_insert', t, spec.writers);
    execute format($p$create policy %I on public.%I for update
      using (business_id = public.cp_my_business() and public.cp_has_role(variadic %L::text[]))
      with check (business_id = public.cp_my_business())$p$,
      t || '_update', t, spec.writers);
  end loop;
end $$;

-- Salary and pay are owner-only (staff see their own sheet through cp_my_payslip).
drop policy payroll_lines_read on public.payroll_lines;
create policy payroll_lines_read on public.payroll_lines for select
  using (business_id = public.cp_my_business() and public.cp_has_role('owner'));
drop policy commission_entries_read on public.commission_entries;
create policy commission_entries_read on public.commission_entries for select
  using (business_id = public.cp_my_business() and public.cp_has_role('owner','manager'));
drop policy expenses_read on public.expenses;
create policy expenses_read on public.expenses for select
  using (business_id = public.cp_my_business() and public.cp_has_role('owner','manager'));

-- Deletes allowed only on harmless master data (no financial, stock, payroll
-- or consultation records are ever hard-deleted).
create policy service_products_delete on public.service_products for delete
  using (business_id = public.cp_my_business() and public.cp_has_role('owner','manager'));
create policy promotion_services_delete on public.promotion_services for delete
  using (business_id = public.cp_my_business() and public.cp_has_role('owner','manager'));
create policy message_templates_delete on public.message_templates for delete
  using (business_id = public.cp_my_business() and public.cp_has_role('owner','manager'));
create policy service_staff_delete on public.service_staff for delete
  using (business_id = public.cp_my_business() and public.cp_has_role('owner','manager','receptionist','staff'));
create policy appointment_services_delete on public.appointment_services for delete
  using (business_id = public.cp_my_business() and status = 'pending'
         and public.cp_has_role('owner','manager','receptionist','staff'));


-- ===== 02_functions.sql =====
-- =====================================================================
-- Clever Project POS (Salon) — STEP 2: BUSINESS RULES
-- All money and stock changes happen here, inside single transactions,
-- so they cannot be changed or half-saved from the app.
-- =====================================================================

-- ------------------------------------------------------------ helpers
create or replace function public.cp_today() returns date
language sql stable as $$ select (now() at time zone 'Asia/Colombo')::date $$;

create or replace function public.cp_local_date(ts timestamptz) returns date
language sql immutable as $$ select (ts at time zone 'Asia/Colombo')::date $$;

create or replace function public.cp_norm_phone(p text) returns text
language plpgsql immutable as $$
declare d text := regexp_replace(coalesce(p, ''), '\D', '', 'g');
begin
  if d like '94%' and length(d) = 11 then d := '0' || substr(d, 3);
  elsif length(d) = 9 and d not like '0%' then d := '0' || d;
  end if;
  return d;
end $$;

create or replace function public.cp_next_code(p_business uuid, p_name text, p_prefix text, p_width int default 5)
returns text language plpgsql security definer set search_path = public as $$
declare v bigint;
begin
  insert into counters (business_id, name, value) values (p_business, p_name, 1)
  on conflict (business_id, name) do update set value = counters.value + 1
  returning value into v;
  return p_prefix || lpad(v::text, p_width, '0');
end $$;

create or replace function public.cp_require(p_ok boolean, p_message text) returns void
language plpgsql as $$
begin
  if not coalesce(p_ok, false) then raise exception '%', p_message using errcode = 'P0001'; end if;
end $$;

create or replace function public.cp_require_role(variadic roles text[]) returns void
language plpgsql security definer set search_path = public as $$
begin
  if cp_my_business() is null then
    raise exception 'Your login is not linked to a salon, or it has been blocked.' using errcode = 'P0001';
  end if;
  if not cp_business_ok() then
    raise exception 'This account is blocked or the trial has ended. Contact Clever Project.' using errcode = 'P0001';
  end if;
  if not (cp_my_role() = any(roles)) then
    raise exception 'Your role (%) cannot do this.', cp_my_role() using errcode = 'P0001';
  end if;
end $$;

-- ---------------------------------------------------------- triggers
create or replace function public.cp_touch() returns trigger language plpgsql as $$
begin new.updated_at := now(); return new; end $$;

do $$
declare t text;
begin
  foreach t in array array['businesses','employees','attendance','customers','consultations','suppliers',
    'products','services','appointments','invoices','promotions'] loop
    execute format('create trigger %I before update on public.%I for each row execute function public.cp_touch()', t || '_touch', t);
  end loop;
end $$;

-- Only the developer can change license fields.
create or replace function public.cp_protect_license() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if not cp_is_developer() then
    new.status := old.status;
    new.trial_ends_at := old.trial_ends_at;
    new.paid_until := old.paid_until;
    new.blocked_reason := old.blocked_reason;
    new.dev_notes := old.dev_notes;
  end if;
  return new;
end $$;
create trigger businesses_protect_license before update on public.businesses
  for each row execute function public.cp_protect_license();

-- Profiles: an owner cannot be demoted or moved by another user; nobody changes business_id.
create or replace function public.cp_protect_profile() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if not cp_is_developer() then
    new.business_id := old.business_id;
    new.id := old.id;
    if old.role = 'owner' then new.role := 'owner'; new.active := old.active; end if;
    if new.role = 'owner' and old.role <> 'owner' then new.role := old.role; end if;
  end if;
  return new;
end $$;
create trigger profiles_protect before update on public.profiles
  for each row execute function public.cp_protect_profile();

-- Codes and phone normalising.
create or replace function public.cp_customer_before() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  new.phone_norm := cp_norm_phone(new.phone);
  if length(new.phone_norm) < 9 then
    raise exception 'Enter a valid phone number, for example 077 123 4567.' using errcode = 'P0001';
  end if;
  if tg_op = 'INSERT' and coalesce(new.code, '') = '' then
    new.code := cp_next_code(new.business_id, 'customer', 'C');
  end if;
  if tg_op = 'UPDATE' then new.code := old.code; end if;
  return new;
end $$;
alter table public.customers alter column code drop not null;
alter table public.customers alter column phone_norm drop not null;
create trigger customers_before before insert or update on public.customers
  for each row execute function public.cp_customer_before();

create or replace function public.cp_employee_before() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if coalesce(new.code, '') = '' then new.code := cp_next_code(new.business_id, 'employee', 'E', 3); end if;
  return new;
end $$;
alter table public.employees alter column code drop not null;
create trigger employees_before before insert on public.employees
  for each row execute function public.cp_employee_before();

create or replace function public.cp_appointment_before() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if coalesce(new.code, '') = '' then new.code := cp_next_code(new.business_id, 'appointment', 'A'); end if;
  return new;
end $$;
alter table public.appointments alter column code drop not null;
create trigger appointments_before before insert on public.appointments
  for each row execute function public.cp_appointment_before();

-- Stock on hand always equals the sum of movements.
create or replace function public.cp_stock_apply() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  update products set qty_on_hand = qty_on_hand + new.qty, updated_at = now() where id = new.product_id;
  return new;
end $$;
create trigger stock_movements_apply after insert on public.stock_movements
  for each row execute function public.cp_stock_apply();
-- Movements are never edited.
create or replace function public.cp_no_change() returns trigger language plpgsql as $$
begin raise exception 'These records cannot be changed. Add a correcting entry instead.' using errcode = 'P0001'; end $$;
create trigger stock_movements_locked before update or delete on public.stock_movements
  for each row execute function public.cp_no_change();
create trigger audit_log_locked before update or delete on public.audit_log
  for each row execute function public.cp_no_change();

-- Signed consultations are locked.
create or replace function public.cp_consultation_lock() returns trigger language plpgsql as $$
begin
  if old.signed_at is not null then
    raise exception 'This consultation is signed and locked. Start a new consultation instead.' using errcode = 'P0001';
  end if;
  return new;
end $$;
create trigger consultations_lock before update on public.consultations
  for each row execute function public.cp_consultation_lock();

-- Approved payroll rejects edits.
create or replace function public.cp_payroll_lock() returns trigger language plpgsql as $$
declare st text;
begin
  select status into st from public.payroll_periods where id = coalesce(new.period_id, old.period_id);
  if st is distinct from 'draft' then
    raise exception 'This payroll month is approved and locked. Add an adjustment in the next month.' using errcode = 'P0001';
  end if;
  return coalesce(new, old);
end $$;
create trigger payroll_lines_lock before update or delete on public.payroll_lines
  for each row execute function public.cp_payroll_lock();

-- Activity log.
create or replace function public.cp_audit() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into audit_log (business_id, user_id, action, table_name, record_id, old, new)
  values (coalesce(new.business_id, old.business_id), auth.uid(), lower(tg_op), tg_table_name,
          coalesce(new.id, old.id)::text,
          case when tg_op <> 'INSERT' then to_jsonb(old) end,
          case when tg_op <> 'DELETE' then to_jsonb(new) end);
  return coalesce(new, old);
end $$;
do $$
declare t text;
begin
  foreach t in array array['customers','employees','attendance','services','products','appointments',
    'invoices','payments','expenses','payroll_periods','promotions','profiles','consultations'] loop
    execute format('create trigger %I after insert or update or delete on public.%I for each row execute function public.cp_audit()', t || '_audit', t);
  end loop;
end $$;

-- New sign-ups: if the owner invited this email, link the login to that salon.
create or replace function public.cp_handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare inv invites%rowtype;
begin
  select * into inv from invites where lower(email) = lower(new.email) order by created_at desc limit 1;
  if found then
    insert into profiles (id, business_id, full_name, email, role, employee_id)
    values (new.id, inv.business_id, inv.full_name, new.email, inv.role, inv.employee_id)
    on conflict (id) do nothing;
    delete from invites where id = inv.id;
  end if;
  return new;
end $$;
create trigger cp_on_auth_user_created after insert on auth.users
  for each row execute function public.cp_handle_new_user();

-- ===================================================== session & trial
-- Called right after a new owner signs up: creates their salon on a free trial.
create or replace function public.cp_start_trial(p_business_name text, p_phone text, p_full_name text)
returns uuid language plpgsql security definer set search_path = public as $$
declare b uuid; days int; em text;
begin
  perform cp_require(auth.uid() is not null, 'Please sign in first.');
  perform cp_require(not exists (select 1 from profiles where id = auth.uid()), 'This login already belongs to a salon.');
  perform cp_require(length(trim(coalesce(p_business_name, ''))) > 1, 'Enter the business name.');
  select coalesce((select value::int from app_config where key = 'trial_days'), 14) into days;
  select email into em from auth.users where id = auth.uid();
  insert into businesses (name, phone, email, status, trial_ends_at)
  values (trim(p_business_name), p_phone, em, 'trial', now() + make_interval(days => days))
  returning id into b;
  insert into profiles (id, business_id, full_name, email, role)
  values (auth.uid(), b, coalesce(nullif(trim(p_full_name), ''), em), em, 'owner');
  insert into service_categories (business_id, name) values (b, 'Hair'), (b, 'Skin'), (b, 'Body'), (b, 'Nails');
  insert into message_templates (business_id, occasion, channel, body, approved) values
    (b, 'confirmation', 'whatsapp', 'Hi {name}, your booking at {salon} is confirmed for {date} at {time}.', true),
    (b, 'reminder', 'whatsapp', 'Hi {name}, a reminder of your visit to {salon} tomorrow at {time}.', true),
    (b, 'birthday', 'whatsapp', 'Happy birthday {name}! Enjoy a treat from {salon} this month. Reply STOP to opt out.', true),
    (b, 'aftercare', 'whatsapp', 'Hi {name}, thank you for visiting {salon} today. Follow your aftercare advice and call us with any questions.', true);
  return b;
end $$;

-- Everything the app needs at sign-in, including when the account is blocked.
create or replace function public.cp_my_session() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare p profiles%rowtype; b businesses%rowtype; st text;
begin
  if auth.uid() is null then return null; end if;
  select * into p from profiles where id = auth.uid();
  if not found then
    return jsonb_build_object('has_profile', false, 'is_developer', cp_is_developer());
  end if;
  select * into b from businesses where id = p.business_id;
  st := cp_license_state(b);
  return jsonb_build_object(
    'has_profile', true,
    'is_developer', cp_is_developer(),
    'user_active', p.active,
    'profile', to_jsonb(p),
    'business', to_jsonb(b) - 'dev_notes',
    'license', st,
    'days_left', case when st = 'trial' then greatest(0, ceil(extract(epoch from b.trial_ends_at - now()) / 86400))::int
                      when st = 'active' and b.paid_until is not null then greatest(0, ceil(extract(epoch from b.paid_until - now()) / 86400))::int
                      else null end);
end $$;

-- ======================================================== appointments
-- p = {id?, customer_id, starts_at, instructions?, override_reason?,
--      services: [{service_id, price?, discount?, staff: [{employee_id, role?, share?}]}]}
create or replace function public.cp_save_appointment(p jsonb) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  biz uuid := cp_my_business();
  appt_id uuid := nullif(p->>'id', '')::uuid;
  cur_status text;
  t timestamptz := (p->>'starts_at')::timestamptz;
  s jsonb; st jsonb; svc services%rowtype;
  as_id uuid; s_end timestamptz; total_share numeric;
  clash record; ov text := nullif(trim(coalesce(p->>'override_reason', '')), '');
  n int := 0;
begin
  perform cp_require_role('owner','manager','receptionist','staff');
  perform cp_require((p->>'customer_id') is not null, 'Choose a customer.');
  perform cp_require(t is not null, 'Choose a date and start time.');
  perform cp_require(jsonb_array_length(coalesce(p->'services', '[]')) > 0, 'Add at least one service.');
  perform cp_require(exists (select 1 from customers where id = (p->>'customer_id')::uuid and business_id = biz), 'Customer not found.');
  if ov is not null then perform cp_require_role('owner','manager'); end if;

  if appt_id is null then
    insert into appointments (business_id, customer_id, starts_at, ends_at, instructions, override_reason)
    values (biz, (p->>'customer_id')::uuid, t, t + interval '1 minute', p->>'instructions', ov)
    returning id into appt_id;
  else
    select status into cur_status from appointments where id = appt_id and business_id = biz for update;
    perform cp_require(cur_status is not null, 'Appointment not found.');
    perform cp_require(cur_status in ('booked','confirmed'), 'Only booked or confirmed appointments can be changed.');
    delete from appointment_services where appointment_id = appt_id;   -- all still pending
    update appointments set customer_id = (p->>'customer_id')::uuid, starts_at = t,
      instructions = p->>'instructions', override_reason = ov where id = appt_id;
  end if;

  for s in select * from jsonb_array_elements(p->'services') loop
    select * into svc from services where id = (s->>'service_id')::uuid and business_id = biz;
    perform cp_require(found, 'Service not found.');
    s_end := t + make_interval(mins => svc.minutes);
    insert into appointment_services (business_id, appointment_id, service_id, starts_at, ends_at, price, discount)
    values (biz, appt_id, svc.id, t, s_end,
      coalesce(nullif(s->>'price', '')::numeric,
        case when svc.promo_price is not null and cp_today() between coalesce(svc.promo_from, cp_today()) and coalesce(svc.promo_to, cp_today())
             then svc.promo_price else svc.price end),
      coalesce(nullif(s->>'discount', '')::numeric, 0))
    returning id into as_id;

    total_share := 0;
    for st in select * from jsonb_array_elements(coalesce(s->'staff', '[]')) loop
      perform cp_require(exists (select 1 from employees where id = (st->>'employee_id')::uuid and business_id = biz and status = 'active'), 'Staff member not found or inactive.');
      -- overlap check
      select e.full_name, a2.starts_at, a2.ends_at into clash
      from service_staff ss
      join appointment_services a2 on a2.id = ss.appointment_service_id
      join appointments ap on ap.id = a2.appointment_id
      join employees e on e.id = ss.employee_id
      where ss.employee_id = (st->>'employee_id')::uuid
        and ap.id <> appt_id and ap.business_id = biz
        and ap.status not in ('cancelled','no_show') and a2.status <> 'reversed'
        and a2.starts_at < s_end and a2.ends_at > t
      limit 1;
      if found and ov is null then
        raise exception 'CONFLICT: % already has a booking between % and %.', clash.full_name,
          to_char(clash.starts_at at time zone 'Asia/Colombo', 'HH24:MI'),
          to_char(clash.ends_at at time zone 'Asia/Colombo', 'HH24:MI') using errcode = 'P0001';
      end if;
      insert into service_staff (business_id, appointment_service_id, employee_id, role, share)
      values (biz, as_id, (st->>'employee_id')::uuid, coalesce(st->>'role', 'performed'),
              coalesce(nullif(st->>'share', '')::numeric, 100));
      total_share := total_share + coalesce(nullif(st->>'share', '')::numeric, 100);
      n := n + 1;
    end loop;
    if total_share <> 0 then
      perform cp_require(total_share = 100, format('Staff shares for %s must add up to 100%% (now %s%%).', svc.name, total_share));
    end if;
    t := s_end;
  end loop;

  update appointments set ends_at = t where id = appt_id;
  return appt_id;
end $$;

create or replace function public.cp_set_appointment_status(p_id uuid, p_status text, p_reason text default null)
returns void language plpgsql security definer set search_path = public as $$
declare cur text; ok boolean;
begin
  perform cp_require_role('owner','manager','receptionist','staff');
  select status into cur from appointments where id = p_id and business_id = cp_my_business() for update;
  perform cp_require(cur is not null, 'Appointment not found.');
  ok := case cur
    when 'booked' then p_status in ('confirmed','arrived','cancelled','no_show')
    when 'confirmed' then p_status in ('arrived','cancelled','no_show')
    when 'arrived' then p_status in ('in_progress','cancelled')
    when 'in_progress' then false   -- finished by completing every service
    else false end;
  perform cp_require(ok, format('An appointment that is %s cannot be changed to %s.', replace(cur, '_', ' '), replace(p_status, '_', ' ')));
  if p_status = 'cancelled' then
    perform cp_require(length(trim(coalesce(p_reason, ''))) > 0, 'Give a reason for cancelling.');
  end if;
  update appointments set status = p_status,
    cancel_reason = case when p_status = 'cancelled' then p_reason else cancel_reason end
  where id = p_id;
end $$;

-- ======================================================== completion
-- The single all-or-nothing transaction.
-- p_usage = [{product_id, quantity}], p_staff = [{employee_id, role, share}] (optional; replaces booked staff)
create or replace function public.cp_complete_service(p_as_id uuid, p_usage jsonb default '[]',
  p_staff jsonb default null, p_stock_override_reason text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  biz uuid := cp_my_business();
  a appointment_services%rowtype; ap appointments%rowtype; svc services%rowtype; b businesses%rowtype;
  u jsonb; pr products%rowtype; q numeric; cost numeric := 0;
  st record; total_share numeric; base numeric; rate numeric; comm numeric := 0; amt numeric;
  tmpl message_templates%rowtype; cust customers%rowtype;
begin
  perform cp_require_role('owner','manager','receptionist','staff');
  select * into a from appointment_services where id = p_as_id and business_id = biz for update;
  perform cp_require(found, 'Service not found.');
  perform cp_require(a.status = 'pending', 'This service is already completed.');
  select * into ap from appointments where id = a.appointment_id for update;
  perform cp_require(ap.status in ('arrived','in_progress'), 'Mark the customer as arrived before completing the service.');
  select * into svc from services where id = a.service_id;
  select * into b from businesses where id = biz;
  if ap.status = 'arrived' then update appointments set status = 'in_progress' where id = ap.id; end if;

  if p_staff is not null then
    delete from service_staff where appointment_service_id = p_as_id;
    insert into service_staff (business_id, appointment_service_id, employee_id, role, share)
    select biz, p_as_id, (x->>'employee_id')::uuid, coalesce(x->>'role', 'performed'), coalesce(nullif(x->>'share', '')::numeric, 100)
    from jsonb_array_elements(p_staff) x;
  end if;
  select coalesce(sum(share), 0) into total_share from service_staff where appointment_service_id = p_as_id;
  perform cp_require(total_share > 0, 'Choose who performed the service.');
  perform cp_require(total_share = 100, format('Staff shares must add up to 100%% (now %s%%).', total_share));

  if p_stock_override_reason is not null then perform cp_require_role('owner','manager'); end if;
  for u in select * from jsonb_array_elements(coalesce(p_usage, '[]')) loop
    q := coalesce(nullif(u->>'quantity', '')::numeric, 0);
    continue when q <= 0;
    select * into pr from products where id = (u->>'product_id')::uuid and business_id = biz for update;
    perform cp_require(found, 'Product not found.');
    if pr.qty_on_hand < q and p_stock_override_reason is null then
      raise exception 'NOT_ENOUGH_STOCK: Only % % of % left. A manager can confirm with a reason.',
        trim(to_char(pr.qty_on_hand, 'FM999999990.###')), pr.usage_unit, pr.name using errcode = 'P0001';
    end if;
    insert into service_usage (business_id, appointment_service_id, product_id, quantity, unit_cost)
    values (biz, p_as_id, pr.id, q, pr.avg_cost);
    insert into stock_movements (business_id, product_id, type, qty, unit_cost, ref_type, ref_id, reason)
    values (biz, pr.id, 'usage', -q, pr.avg_cost, 'appointment_service', p_as_id,
            case when pr.qty_on_hand < q then 'Override: ' || p_stock_override_reason end);
    cost := cost + round(q * pr.avg_cost, 2);
  end loop;

  base := greatest(a.price - a.discount, 0);       -- decision 3: after discount
  for st in select ss.*, e.commission_rate as emp_rate from service_staff ss
            join employees e on e.id = ss.employee_id where ss.appointment_service_id = p_as_id loop
    rate := coalesce(st.emp_rate, svc.commission_rate, b.commission_default);
    amt := round(base * rate / 100 * st.share / 100, 2);
    insert into commission_entries (business_id, appointment_service_id, employee_id, work_date, base, rate, share, amount)
    values (biz, p_as_id, st.employee_id, cp_today(), base, rate, st.share, amt);
    comm := comm + amt;
  end loop;

  update appointment_services set status = 'completed', completed_at = now(), product_cost = cost + svc.other_cost
  where id = p_as_id;

  if not exists (select 1 from appointment_services where appointment_id = ap.id and status = 'pending') then
    update appointments set status = 'completed' where id = ap.id;
    select * into cust from customers where id = ap.customer_id;
    select * into tmpl from message_templates where business_id = biz and occasion = 'aftercare' and approved limit 1;
    if tmpl.id is not null then
      insert into messages (business_id, customer_id, template_id, channel, body)
      values (biz, cust.id, tmpl.id, tmpl.channel,
              replace(replace(tmpl.body, '{name}', split_part(cust.full_name, ' ', 1)), '{salon}', b.name));
    end if;
  end if;

  return jsonb_build_object('product_cost', cost + svc.other_cost, 'commission', comm, 'revenue', base,
    'gross_profit', base - cost - svc.other_cost - comm);
end $$;

-- Reversal writes opposite entries; originals stay.
create or replace function public.cp_reverse_service(p_as_id uuid, p_reason text)
returns void language plpgsql security definer set search_path = public as $$
declare biz uuid := cp_my_business(); a appointment_services%rowtype; r record;
begin
  perform cp_require_role('owner','manager');
  perform cp_require(length(trim(coalesce(p_reason, ''))) > 0, 'Give a reason for the reversal.');
  select * into a from appointment_services where id = p_as_id and business_id = biz for update;
  perform cp_require(found and a.status = 'completed', 'Only a completed service can be reversed.');
  perform cp_require(not exists (select 1 from invoice_lines il join invoices i on i.id = il.invoice_id
    where il.ref_id = p_as_id and i.status <> 'void' and i.paid > 0), 'This service is on a paid bill. Refund the bill first.');
  for r in select * from service_usage where appointment_service_id = p_as_id loop
    insert into stock_movements (business_id, product_id, type, qty, unit_cost, ref_type, ref_id, reason)
    values (biz, r.product_id, 'reversal', r.quantity, r.unit_cost, 'appointment_service', p_as_id, p_reason);
  end loop;
  insert into commission_entries (business_id, appointment_service_id, employee_id, work_date, base, rate, share, amount, reverses_id)
  select biz, p_as_id, employee_id, cp_today(), -base, rate, share, -amount, id
  from commission_entries where appointment_service_id = p_as_id and reverses_id is null;
  update appointment_services set status = 'reversed' where id = p_as_id;
  update appointments set status = 'in_progress' where id = a.appointment_id and status = 'completed';
  update invoices set status = 'void' where appointment_id = a.appointment_id and status = 'open' and paid = 0;
end $$;

-- ============================================================ billing
create or replace function public.cp_refresh_invoice(p_invoice uuid) returns void
language plpgsql security definer set search_path = public as $$
declare paid_sum numeric; tot numeric;
begin
  select coalesce(sum(case when kind = 'refund' then -amount else amount end), 0) into paid_sum
  from payments where invoice_id = p_invoice;
  select greatest(subtotal - discount, 0) into tot from invoices where id = p_invoice;
  update invoices set total = tot, paid = paid_sum,
    status = case when status = 'void' then 'void' when paid_sum >= tot and tot >= 0 then 'paid' else 'open' end
  where id = p_invoice;
end $$;

-- Builds (or rebuilds) the bill for an appointment from its completed services.
create or replace function public.cp_create_invoice(p_appointment_id uuid, p_discount numeric default 0)
returns uuid language plpgsql security definer set search_path = public as $$
declare biz uuid := cp_my_business(); ap appointments%rowtype; inv invoices%rowtype; sub numeric;
begin
  perform cp_require_role('owner','manager','receptionist');
  select * into ap from appointments where id = p_appointment_id and business_id = biz;
  perform cp_require(found, 'Appointment not found.');
  perform cp_require(exists (select 1 from appointment_services where appointment_id = ap.id and status = 'completed'),
    'Complete at least one service before making the bill.');
  perform cp_require(coalesce(p_discount, 0) >= 0, 'Discount cannot be negative.');
  select * into inv from invoices where appointment_id = ap.id and status <> 'void' for update;
  if not found then
    insert into invoices (business_id, code, appointment_id, customer_id)
    values (biz, cp_next_code(biz, 'invoice', 'INV-', 6), ap.id, ap.customer_id) returning * into inv;
  else
    perform cp_require(inv.status = 'open', 'This bill is already paid.');
  end if;
  delete from invoice_lines where invoice_id = inv.id;
  insert into invoice_lines (business_id, invoice_id, description, qty, price, discount, amount, ref_type, ref_id)
  select biz, inv.id, s.name, 1, x.price, x.discount, greatest(x.price - x.discount, 0), 'appointment_service', x.id
  from appointment_services x join services s on s.id = x.service_id
  where x.appointment_id = ap.id and x.status = 'completed';
  select coalesce(sum(amount), 0) into sub from invoice_lines where invoice_id = inv.id;
  perform cp_require(coalesce(p_discount, 0) <= sub, 'The bill discount is larger than the bill.');
  update invoices set subtotal = sub, discount = coalesce(p_discount, 0) where id = inv.id;
  -- move advances to the bill
  update payments set invoice_id = inv.id where appointment_id = ap.id and invoice_id is null and business_id = biz;
  perform cp_refresh_invoice(inv.id);
  return inv.id;
end $$;

create or replace function public.cp_record_payment(p_invoice_id uuid, p_method text, p_amount numeric,
  p_reference text default null, p_kind text default 'payment')
returns jsonb language plpgsql security definer set search_path = public as $$
declare biz uuid := cp_my_business(); inv invoices%rowtype;
begin
  perform cp_require_role('owner','manager','receptionist');
  perform cp_require(p_kind in ('payment','refund'), 'Unknown payment type.');
  if p_kind = 'refund' then perform cp_require_role('owner','manager'); end if;
  perform cp_require(coalesce(p_amount, 0) > 0, 'Enter an amount above zero.');
  select * into inv from invoices where id = p_invoice_id and business_id = biz for update;
  perform cp_require(found, 'Bill not found.');
  perform cp_require(inv.status <> 'void', 'This bill is void.');
  if p_kind = 'payment' then
    perform cp_require(p_amount <= inv.total - inv.paid + 0.001,
      format('The balance is Rs. %s. Enter that amount or less.', to_char(inv.total - inv.paid, 'FM999,999,990.00')));
  else
    perform cp_require(p_amount <= inv.paid, 'You cannot refund more than was paid.');
  end if;
  insert into payments (business_id, invoice_id, appointment_id, kind, method, amount, reference)
  values (biz, inv.id, inv.appointment_id, p_kind, p_method, p_amount, p_reference);
  perform cp_refresh_invoice(inv.id);
  select * into inv from invoices where id = p_invoice_id;
  return jsonb_build_object('total', inv.total, 'paid', inv.paid, 'balance', inv.total - inv.paid, 'status', inv.status);
end $$;

create or replace function public.cp_record_advance(p_appointment_id uuid, p_method text, p_amount numeric, p_reference text default null)
returns void language plpgsql security definer set search_path = public as $$
declare biz uuid := cp_my_business(); st text;
begin
  perform cp_require_role('owner','manager','receptionist');
  perform cp_require(coalesce(p_amount, 0) > 0, 'Enter an amount above zero.');
  select status into st from appointments where id = p_appointment_id and business_id = biz;
  perform cp_require(st is not null, 'Appointment not found.');
  perform cp_require(st not in ('cancelled','no_show','completed'), 'Advances can only be taken for upcoming appointments.');
  insert into payments (business_id, appointment_id, kind, method, amount, reference)
  values (biz, p_appointment_id, 'advance', p_method, p_amount, p_reference);
end $$;

-- ============================================================== stock
create or replace function public.cp_receive_stock(p_product_id uuid, p_qty numeric, p_unit_cost numeric,
  p_reason text default null, p_expires_on date default null)
returns void language plpgsql security definer set search_path = public as $$
declare biz uuid := cp_my_business(); pr products%rowtype; new_avg numeric;
begin
  perform cp_require_role('owner','manager');
  perform cp_require(coalesce(p_qty, 0) > 0, 'Enter a quantity above zero.');
  perform cp_require(coalesce(p_unit_cost, -1) >= 0, 'Enter the cost per unit.');
  select * into pr from products where id = p_product_id and business_id = biz for update;
  perform cp_require(found, 'Product not found.');
  new_avg := case when greatest(pr.qty_on_hand, 0) + p_qty = 0 then p_unit_cost
    else (greatest(pr.qty_on_hand, 0) * pr.avg_cost + p_qty * p_unit_cost) / (greatest(pr.qty_on_hand, 0) + p_qty) end;
  update products set avg_cost = round(new_avg, 4), expires_on = coalesce(p_expires_on, expires_on) where id = pr.id;
  insert into stock_movements (business_id, product_id, type, qty, unit_cost, ref_type, reason)
  values (biz, pr.id, 'purchase', p_qty, p_unit_cost, 'purchase', p_reason);
end $$;

create or replace function public.cp_adjust_stock(p_product_id uuid, p_qty numeric, p_type text, p_reason text)
returns void language plpgsql security definer set search_path = public as $$
declare biz uuid := cp_my_business(); pr products%rowtype;
begin
  perform cp_require_role('owner','manager');
  perform cp_require(p_type in ('adjustment','damaged','expired','supplier_return','sale'), 'Unknown adjustment type.');
  perform cp_require(coalesce(p_qty, 0) <> 0, 'Enter a quantity.');
  perform cp_require(length(trim(coalesce(p_reason, ''))) > 0, 'Give a reason.');
  select * into pr from products where id = p_product_id and business_id = biz for update;
  perform cp_require(found, 'Product not found.');
  if p_type <> 'adjustment' then p_qty := -abs(p_qty); end if;
  perform cp_require(pr.qty_on_hand + p_qty >= 0, 'Stock cannot go below zero.');
  insert into stock_movements (business_id, product_id, type, qty, unit_cost, ref_type, reason)
  values (biz, pr.id, p_type, p_qty, pr.avg_cost, 'adjustment', p_reason);
end $$;

-- ========================================================= attendance
create or replace function public.cp_check_in(p_employee_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare biz uuid := cp_my_business(); b businesses%rowtype; late int; local_now timestamp := now() at time zone 'Asia/Colombo';
begin
  perform cp_require_role('owner','manager','receptionist');
  perform cp_require(exists (select 1 from employees where id = p_employee_id and business_id = biz), 'Staff member not found.');
  select * into b from businesses where id = biz;
  late := greatest(0, floor(extract(epoch from (local_now::time - b.work_starts)) / 60))::int;
  insert into attendance (business_id, employee_id, work_date, check_in, status, late_min)
  values (biz, p_employee_id, cp_today(), now(), case when late > 10 then 'late' else 'present' end, late)
  on conflict (employee_id, work_date) do update set check_in = coalesce(attendance.check_in, excluded.check_in),
    status = case when attendance.status in ('absent','leave') then excluded.status else attendance.status end,
    late_min = case when attendance.check_in is null then excluded.late_min else attendance.late_min end;
end $$;

create or replace function public.cp_check_out(p_employee_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare biz uuid := cp_my_business(); b businesses%rowtype; ot int; local_now timestamp := now() at time zone 'Asia/Colombo';
begin
  perform cp_require_role('owner','manager','receptionist');
  select * into b from businesses where id = biz;
  ot := greatest(0, floor(extract(epoch from (local_now::time - b.work_ends)) / 60))::int;
  update attendance set check_out = now(), overtime_min = ot
  where employee_id = p_employee_id and work_date = cp_today() and business_id = biz and check_in is not null;
  perform cp_require(found, 'Check in first.');
end $$;

-- ============================================================ payroll
create or replace function public.cp_working_days(p_month date) returns int
language sql immutable as $$
  select count(*)::int from generate_series(p_month, (p_month + interval '1 month - 1 day')::date, interval '1 day') d
  where extract(isodow from d) < 7
$$;

create or replace function public.cp_generate_payroll(p_month date) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  biz uuid := cp_my_business(); m date := date_trunc('month', p_month)::date; m_end date;
  per payroll_periods%rowtype; e employees%rowtype; line_id uuid;
  comm numeric; ot numeric; unpaid numeric; ded numeric; wd int;
begin
  perform cp_require_role('owner');
  m_end := (m + interval '1 month - 1 day')::date;
  wd := cp_working_days(m);
  select * into per from payroll_periods where business_id = biz and month = m for update;
  if not found then
    insert into payroll_periods (business_id, month) values (biz, m) returning * into per;
  else
    perform cp_require(per.status = 'draft', 'This payroll month is approved and locked.');
    update commission_entries set payroll_line_id = null
      where payroll_line_id in (select id from payroll_lines where period_id = per.id);
    delete from payroll_lines where period_id = per.id;
  end if;

  for e in select * from employees where business_id = biz and status = 'active' order by code loop
    select coalesce(sum(amount), 0) into comm from commission_entries
      where employee_id = e.id and work_date between m and m_end and payroll_line_id is null;
    select coalesce(sum(overtime_min), 0) / 60.0 * e.overtime_rate,
           coalesce(sum(case when status = 'absent' then 1 when status = 'leave' and not paid_leave then 1
                             when status = 'half_day' then 0.5 else 0 end), 0)
      into ot, unpaid
      from attendance where employee_id = e.id and work_date between m and m_end;
    ded := case when wd > 0 then round(e.basic_salary / wd * unpaid, 2) else 0 end;
    insert into payroll_lines (business_id, period_id, employee_id, basic, commission, allowances, overtime, deductions, unpaid_days, net)
    values (biz, per.id, e.id, e.basic_salary, comm, e.allowances, round(ot, 2), ded, unpaid,
            round(e.basic_salary + comm + e.allowances + ot - ded, 2))
    returning id into line_id;
    update commission_entries set payroll_line_id = line_id
      where employee_id = e.id and work_date between m and m_end and payroll_line_id is null;
  end loop;
  return per.id;
end $$;

create or replace function public.cp_set_payroll_status(p_period_id uuid, p_status text) returns void
language plpgsql security definer set search_path = public as $$
declare cur text;
begin
  perform cp_require_role('owner');
  select status into cur from payroll_periods where id = p_period_id and business_id = cp_my_business() for update;
  perform cp_require(cur is not null, 'Payroll month not found.');
  perform cp_require((cur = 'draft' and p_status = 'approved') or (cur = 'approved' and p_status = 'paid'),
    format('Payroll that is %s cannot be marked %s.', cur, p_status));
  update payroll_periods set status = p_status,
    approved_by = case when p_status = 'approved' then auth.uid() else approved_by end,
    approved_at = case when p_status = 'approved' then now() else approved_at end
  where id = p_period_id;
end $$;

-- Staff see only their own salary sheet.
create or replace function public.cp_my_payslip(p_month date) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare emp uuid;
begin
  select employee_id into emp from profiles where id = auth.uid() and active;
  if emp is null or not cp_business_ok() then return null; end if;
  return (select to_jsonb(l) || jsonb_build_object('status', p.status)
          from payroll_lines l join payroll_periods p on p.id = l.period_id
          where l.employee_id = emp and p.month = date_trunc('month', p_month)::date and p.status <> 'draft');
end $$;

-- ========================================================= dashboard
create or replace function public.cp_dashboard() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  biz uuid := cp_my_business(); d date := cp_today(); m date := date_trunc('month', cp_today())::date;
  r jsonb; is_owner boolean := cp_my_role() = 'owner';
  v_rev numeric; v_cost numeric; v_comm numeric; v_sal numeric; v_exp numeric;
begin
  perform cp_require_role('owner','manager','receptionist','staff');
  r := jsonb_build_object(
    'sales_today', (select coalesce(sum(x.price - x.discount), 0) from appointment_services x
                    where x.business_id = biz and x.status = 'completed' and cp_local_date(x.completed_at) = d),
    'services_today', (select count(*) from appointment_services x
                    where x.business_id = biz and x.status = 'completed' and cp_local_date(x.completed_at) = d),
    'received_today', (select coalesce(sum(case when kind = 'refund' then -amount else amount end), 0) from payments
                    where business_id = biz and cp_local_date(created_at) = d),
    'outstanding', (select coalesce(sum(total - paid), 0) from invoices where business_id = biz and status = 'open'),
    'expenses_today', (select coalesce(sum(amount), 0) from expenses where business_id = biz and spent_on = d),
    'appointments', (select jsonb_build_object(
        'total', count(*), 'completed', count(*) filter (where status = 'completed'),
        'upcoming', count(*) filter (where status in ('booked','confirmed','arrived','in_progress')),
        'cancelled', count(*) filter (where status in ('cancelled','no_show')))
        from appointments where business_id = biz and cp_local_date(starts_at) = d),
    'schedule', (select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'starts_at', a.starts_at, 'ends_at', a.ends_at,
        'status', a.status, 'customer', c.full_name,
        'services', (select string_agg(s.name, ', ') from appointment_services x join services s on s.id = x.service_id where x.appointment_id = a.id),
        'staff', (select string_agg(distinct e.full_name, ' + ') from appointment_services x join service_staff ss on ss.appointment_service_id = x.id join employees e on e.id = ss.employee_id where x.appointment_id = a.id))
        order by a.starts_at), '[]') from appointments a join customers c on c.id = a.customer_id
        where a.business_id = biz and cp_local_date(a.starts_at) = d),
    'low_stock', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'name', name, 'qty', qty_on_hand, 'min', min_stock, 'unit', usage_unit) order by name), '[]')
        from products where business_id = biz and active and qty_on_hand <= min_stock),
    'expiring', (select count(*) from products where business_id = biz and active and expires_on is not null and expires_on <= d + 30),
    'customers', (select count(*) from customers where business_id = biz),
    'new_customers_month', (select count(*) from customers where business_id = biz and registered_on >= m),
    'birthdays', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'name', full_name, 'phone', phone, 'birthday', birthday) order by nb), '[]')
        from (select *, ((birthday + ((extract(year from d) - extract(year from birthday))::int * interval '1 year'))::date) as nb
              from customers where business_id = biz and birthday is not null) c
        where (nb between d and d + 7) or (nb + interval '1 year' between d and d + 7)),
    'attendance', (select jsonb_build_object('present', count(*) filter (where status in ('present','late')),
        'late', count(*) filter (where status = 'late'), 'leave', count(*) filter (where status in ('leave','absent')))
        from attendance where business_id = biz and work_date = d),
    'staff_count', (select count(*) from employees where business_id = biz and status = 'active'),
    'active_promotions', (select count(*) from promotions where business_id = biz and active
        and starts_on <= d and (ends_on is null or ends_on >= d)));
  if is_owner then
    select coalesce(sum(price - discount), 0), coalesce(sum(product_cost), 0) into v_rev, v_cost
      from appointment_services where business_id = biz and status = 'completed' and cp_local_date(completed_at) >= m;
    select coalesce(sum(amount), 0) into v_comm from commission_entries where business_id = biz and work_date >= m;
    select coalesce(sum(basic_salary + allowances), 0) into v_sal from employees where business_id = biz and status = 'active';
    select coalesce(sum(amount), 0) into v_exp from expenses where business_id = biz and spent_on >= m;
    r := r || jsonb_build_object('month', jsonb_build_object('revenue', v_rev, 'product_cost', v_cost, 'commission', v_comm,
      'salaries', v_sal, 'expenses', v_exp, 'net_profit', v_rev - v_cost - v_comm - v_sal - v_exp,
      'sales_count', (select count(*) from appointment_services where business_id = biz and status = 'completed' and cp_local_date(completed_at) >= m)));
  end if;
  return r;
end $$;

-- ============================================================ reports
create or replace function public.cp_daily_report(p_date date) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare biz uuid := cp_my_business();
begin
  perform cp_require_role('owner','manager');
  return jsonb_build_object(
    'date', p_date,
    'sales', (select coalesce(sum(price - discount), 0) from appointment_services where business_id = biz and status = 'completed' and cp_local_date(completed_at) = p_date),
    'services', (select coalesce(jsonb_agg(jsonb_build_object('service', s.name, 'count', n, 'revenue', rev, 'cost', cost) order by rev desc), '[]')
       from (select service_id, count(*) n, sum(price - discount) rev, sum(product_cost) cost from appointment_services
             where business_id = biz and status = 'completed' and cp_local_date(completed_at) = p_date group by service_id) x
       join services s on s.id = x.service_id),
    'received', (select coalesce(jsonb_object_agg(method, amt), '{}') from (select method, sum(case when kind = 'refund' then -amount else amount end) amt
       from payments where business_id = biz and cp_local_date(created_at) = p_date group by method) x),
    'advances', (select coalesce(sum(amount), 0) from payments where business_id = biz and kind = 'advance' and cp_local_date(created_at) = p_date),
    'outstanding_today', (select coalesce(sum(total - paid), 0) from invoices where business_id = biz and status = 'open' and cp_local_date(created_at) = p_date),
    'expenses', (select coalesce(sum(amount), 0) from expenses where business_id = biz and spent_on = p_date),
    'stock_used', (select coalesce(jsonb_agg(jsonb_build_object('product', p.name, 'qty', -x.q, 'unit', p.usage_unit, 'cost', x.c) order by p.name), '[]')
       from (select product_id, sum(qty) q, sum(-qty * unit_cost) c from stock_movements where business_id = biz and type = 'usage' and cp_local_date(created_at) = p_date group by product_id) x
       join products p on p.id = x.product_id),
    'attendance', (select coalesce(jsonb_agg(jsonb_build_object('name', e.full_name, 'status', a.status, 'check_in', a.check_in, 'check_out', a.check_out, 'late_min', a.late_min) order by e.full_name), '[]')
       from attendance a join employees e on e.id = a.employee_id where a.business_id = biz and a.work_date = p_date));
end $$;

create or replace function public.cp_sales_report(p_from date, p_to date) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare biz uuid := cp_my_business(); is_owner boolean := cp_my_role() = 'owner'; r jsonb;
  v_rev numeric; v_cost numeric; v_comm numeric; v_exp numeric; v_sal numeric;
begin
  perform cp_require_role('owner','manager');
  r := jsonb_build_object(
    'by_day', (select coalesce(jsonb_agg(jsonb_build_object('day', dd, 'revenue', rev, 'count', n) order by dd), '[]') from
       (select cp_local_date(completed_at) dd, sum(price - discount) rev, count(*) n from appointment_services
        where business_id = biz and status = 'completed' and cp_local_date(completed_at) between p_from and p_to group by 1) x),
    'by_service', (select coalesce(jsonb_agg(jsonb_build_object('service', s.name, 'count', n, 'revenue', rev, 'discount', dis, 'cost', cost) order by rev desc), '[]') from
       (select service_id, count(*) n, sum(price - discount) rev, sum(discount) dis, sum(product_cost) cost from appointment_services
        where business_id = biz and status = 'completed' and cp_local_date(completed_at) between p_from and p_to group by 1) x
       join services s on s.id = x.service_id),
    -- revenue split by commission share so shared services are not counted twice
    'by_employee', (select coalesce(jsonb_agg(jsonb_build_object('employee', e.full_name, 'services', n, 'revenue', rev, 'commission', comm) order by rev desc), '[]') from
       (select employee_id, count(*) filter (where amount >= 0) - count(*) filter (where amount < 0) n,
               sum(base * share / 100) rev, sum(amount) comm from commission_entries
        where business_id = biz and work_date between p_from and p_to group by 1) x
       join employees e on e.id = x.employee_id));
  if is_owner then
    select coalesce(sum(price - discount), 0), coalesce(sum(product_cost), 0) into v_rev, v_cost from appointment_services
      where business_id = biz and status = 'completed' and cp_local_date(completed_at) between p_from and p_to;
    select coalesce(sum(amount), 0) into v_comm from commission_entries where business_id = biz and work_date between p_from and p_to;
    select coalesce(sum(amount), 0) into v_exp from expenses where business_id = biz and spent_on between p_from and p_to;
    select coalesce(sum(l.basic + l.allowances + l.overtime - l.deductions), 0) into v_sal from payroll_lines l
      join payroll_periods p on p.id = l.period_id where p.business_id = biz and p.month between date_trunc('month', p_from)::date and p_to;
    r := r || jsonb_build_object('profit_loss', jsonb_build_object('revenue', v_rev, 'product_cost', v_cost, 'commission', v_comm,
      'salaries', v_sal, 'expenses', v_exp, 'net_profit', v_rev - v_cost - v_comm - v_sal - v_exp));
  end if;
  return r;
end $$;

-- ============================================== developer dashboard
create or replace function public.cp_dev_businesses() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform cp_require(cp_is_developer(), 'Developer access only.');
  return (select coalesce(jsonb_agg(to_jsonb(b) || jsonb_build_object(
      'license', cp_license_state(b),
      'owner_email', (select email from profiles where business_id = b.id and role = 'owner' limit 1),
      'users', (select count(*) from profiles where business_id = b.id),
      'customers', (select count(*) from customers where business_id = b.id),
      'last_activity', (select max(at) from audit_log where business_id = b.id))
    order by b.created_at desc), '[]') from businesses b);
end $$;

create or replace function public.cp_dev_update_business(p_id uuid, p_status text, p_trial_ends_at timestamptz,
  p_paid_until timestamptz, p_blocked_reason text default null, p_notes text default null)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform cp_require(cp_is_developer(), 'Developer access only.');
  perform cp_require(p_status in ('trial','active','blocked'), 'Unknown status.');
  update businesses set status = p_status, trial_ends_at = coalesce(p_trial_ends_at, trial_ends_at),
    paid_until = p_paid_until, blocked_reason = case when p_status = 'blocked' then p_blocked_reason end,
    dev_notes = p_notes
  where id = p_id;
  perform cp_require(found, 'Business not found.');
end $$;

create or replace function public.cp_dev_users(p_business uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform cp_require(cp_is_developer(), 'Developer access only.');
  return (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'full_name', p.full_name, 'email', p.email,
      'role', p.role, 'active', p.active, 'created_at', p.created_at,
      'last_sign_in_at', u.last_sign_in_at) order by p.created_at), '[]')
    from profiles p left join auth.users u on u.id = p.id where p.business_id = p_business);
end $$;

create or replace function public.cp_dev_set_user_active(p_user uuid, p_active boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform cp_require(cp_is_developer(), 'Developer access only.');
  update profiles set active = p_active where id = p_user;
  perform cp_require(found, 'User not found.');
end $$;

create or replace function public.cp_dev_set_trial_days(p_days int) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform cp_require(cp_is_developer(), 'Developer access only.');
  perform cp_require(p_days between 1 and 365, 'Trial days must be between 1 and 365.');
  insert into app_config values ('trial_days', p_days::text) on conflict (key) do update set value = excluded.value;
end $$;

-- ------------------------------------------------------------ grants
revoke all on all functions in schema public from public, anon;
grant execute on all functions in schema public to authenticated;
grant usage on schema public to authenticated;
grant select, insert, update, delete on all tables in schema public to authenticated;
grant usage, select on all sequences in schema public to authenticated;


-- ===== 03_admin.sql =====
-- =====================================================================
-- Clever Project POS — STEP 3: software owners (developer admins)
-- These emails become developers: they can sign in to the developer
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


-- ===== 05_nfc_cards.sql =====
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


-- ===== 06_salon_logo.sql =====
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


-- ===== 07_no_past_bookings.sql =====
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


-- ===== 08_bill_links.sql =====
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
