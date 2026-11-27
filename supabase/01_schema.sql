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
