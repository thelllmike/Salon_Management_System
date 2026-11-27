\set ON_ERROR_STOP 1
\set QUIET 1
-- users (as superuser, like Supabase Auth would)
insert into auth.users (id, email) values
 ('00000000-0000-0000-0000-00000000000a','owner@a.lk'),
 ('00000000-0000-0000-0000-00000000000b','owner@b.lk'),
 ('00000000-0000-0000-0000-0000000000de','dev@clever.lk');
insert into developers values ('00000000-0000-0000-0000-0000000000de');

create or replace function pg_temp.ok(c boolean, m text) returns void language plpgsql as $$
begin if not coalesce(c,false) then raise exception 'TEST FAILED: %', m; end if; raise notice 'PASS: %', m; end $$;
create or replace function pg_temp.fails(q text, expect text) returns void language plpgsql as $$
begin
  begin execute q; exception when others then
    if sqlerrm ilike '%'||expect||'%' then raise notice 'PASS (blocked): % -> %', expect, sqlerrm; return; end if;
    raise exception 'TEST FAILED: expected "%" but got "%"', expect, sqlerrm;
  end;
  raise exception 'TEST FAILED: expected error "%" but query succeeded: %', expect, q;
end $$;
grant execute on function pg_temp.ok(boolean,text), pg_temp.fails(text,text) to authenticated;

set role authenticated;
-- ===== Owner A starts trial
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-00000000000a',false) \g /dev/null
select cp_start_trial('Salon Marian','0771234567','Marian Perera') as biz_a \gset
select pg_temp.ok((cp_my_session()->>'license')='trial' and (cp_my_session()->>'days_left')::int=14, 'trial session 14 days');
select pg_temp.fails($$select cp_start_trial('x','1','y')$$, 'already belongs');

insert into employees (full_name, position, basic_salary, commission_rate) values ('Nadeesha','Hairdresser',45000,null),('Kumari','Therapist',40000,null);
select id as e1 from employees where full_name='Nadeesha' \gset
select id as e2 from employees where full_name='Kumari' \gset
select pg_temp.ok((select code from employees where id=:'e1')='E001','employee code E001');
insert into customers (full_name, phone, birthday, marketing_consent) values ('Dilini Silva','+94 77 555 1234', current_date + 3, true);
select id as c1, code as ccode, phone_norm from customers \gset
select pg_temp.ok(:'ccode'='C00001' and :'phone_norm'='0775551234','customer code and phone normalised');
select pg_temp.fails($$insert into customers (full_name, phone) values ('x','12')$$, 'valid phone');

insert into products (name, usage_unit, min_stock) values ('Keratin product','ml',150),('Shampoo','ml',100);
select id as p1 from products where name='Keratin product' \gset
select id as p2 from products where name='Shampoo' \gset
select cp_receive_stock(:'p1', 200, 10) \g /dev/null
select cp_receive_stock(:'p1', 200, 12) \g /dev/null
select pg_temp.ok((select avg_cost from products where id=:'p1')=11 and (select qty_on_hand from products where id=:'p1')=400, 'weighted average cost 11, qty 400');
select cp_receive_stock(:'p2', 1000, 5) \g /dev/null
insert into services (name, price, minutes, other_cost) values ('Keratin treatment', 10000, 120, 150) returning id as s1 \gset
insert into services (name, price, minutes) values ('Haircut', 2000, 30) returning id as s2 \gset
insert into service_products (service_id, product_id, expected_qty) values (:'s1', :'p1', 100), (:'s1', :'p2', 50);

-- ===== invite receptionist, she signs up
insert into invites (business_id, email, full_name, role) values (:'biz_a','rec@a.lk','Ruwani','receptionist');
reset role;
insert into auth.users (id, email) values ('00000000-0000-0000-0000-0000000000a2','REC@a.lk');
set role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-0000000000a2',false) \g /dev/null
select pg_temp.ok(cp_my_role()='receptionist','invite linked receptionist');

-- ===== booking with two staff 60/40
select cp_save_appointment(jsonb_build_object('customer_id',:'c1','starts_at', (current_date + time '10:00') at time zone 'Asia/Colombo',
  'services', jsonb_build_array(jsonb_build_object('service_id',:'s1','staff', jsonb_build_array(
     jsonb_build_object('employee_id',:'e1','share',60), jsonb_build_object('employee_id',:'e2','share',40)))))) as a1 \gset
select pg_temp.ok((select extract(epoch from ends_at-starts_at)/60 from appointments where id=:'a1')=120, 'appointment 2h, code '||(select code from appointments where id=:'a1'));
select pg_temp.fails(format($$select cp_save_appointment('{"customer_id":"%s","starts_at":"%s","services":[{"service_id":"%s","staff":[{"employee_id":"%s"}]}]}')$$,
   :'c1', ((current_date + time '11:00') at time zone 'Asia/Colombo'), :'s2', :'e1'), 'CONFLICT: Nadeesha already has a booking between 10:00 and 12:00');
select pg_temp.fails(format($$select cp_save_appointment('{"customer_id":"%s","starts_at":"%s","override_reason":"vip","services":[{"service_id":"%s","staff":[{"employee_id":"%s"}]}]}')$$,
   :'c1', ((current_date + time '11:00') at time zone 'Asia/Colombo'), :'s2', :'e1'), 'role (receptionist) cannot');
select pg_temp.fails(format($$select cp_save_appointment('{"customer_id":"%s","starts_at":"%s","services":[{"service_id":"%s","staff":[{"employee_id":"%s","share":50}]}]}')$$,
   :'c1', ((current_date + time '15:00') at time zone 'Asia/Colombo'), :'s2', :'e2'), 'must add up to 100');
-- second, non-clashing booking (haircut 12:00 with Nadeesha)
select cp_save_appointment(jsonb_build_object('customer_id',:'c1','starts_at', (current_date + time '12:00') at time zone 'Asia/Colombo',
  'services', jsonb_build_array(jsonb_build_object('service_id',:'s2','staff', jsonb_build_array(jsonb_build_object('employee_id',:'e1')))))) as a2 \gset
select cp_record_advance(:'a1','cash',3000) \g /dev/null
select pg_temp.fails(format($$select cp_set_appointment_status('%s','completed')$$, :'a1'), 'cannot be changed');
select pg_temp.fails(format($$select cp_set_appointment_status('%s','cancelled')$$, :'a2'), 'reason');
select cp_set_appointment_status(:'a1','confirmed') \g /dev/null
select pg_temp.fails(format($$select cp_complete_service((select id from appointment_services where appointment_id='%s'))$$, :'a1'), 'arrived');
select cp_set_appointment_status(:'a1','arrived') \g /dev/null
select id as as1 from appointment_services where appointment_id=:'a1' \gset
select pg_temp.fails(format($$select cp_complete_service('%s', '[{"product_id":"%s","quantity":9999}]')$$, :'as1', :'p1'), 'NOT_ENOUGH_STOCK');
select cp_complete_service(:'as1', jsonb_build_array(jsonb_build_object('product_id',:'p1','quantity',100), jsonb_build_object('product_id',:'p2','quantity',50))) as res \gset
\echo complete result: :res
select pg_temp.ok((:'res'::jsonb->>'commission')::numeric=1000 and (:'res'::jsonb->>'product_cost')::numeric=100*11+50*5+150, 'commission 1000, cost 1500');
select pg_temp.fails(format($$select cp_complete_service('%s')$$, :'as1'), 'already completed');
select pg_temp.ok((select qty_on_hand from products where id=:'p1')=300, 'stock deducted once (300 left)');
select pg_temp.ok((select status from appointments where id=:'a1')='completed', 'appointment completed');
select pg_temp.ok((select count(*) from messages)=1, 'aftercare message queued');
select pg_temp.ok((select count(*) from commission_entries)=0, 'receptionist cannot see commission');
select cp_create_invoice(:'a1', 500) as inv \gset
select pg_temp.ok((select total=9500 and paid=3000 and status='open' from invoices where id=:'inv'), 'invoice 9500 with 3000 advance');
select pg_temp.fails(format($$select cp_record_payment('%s','cash',99999)$$, :'inv'), 'balance is Rs. 6,500.00');
select cp_record_payment(:'inv','card',6500,'auth123') \g /dev/null
select pg_temp.ok((select status from invoices where id=:'inv')='paid', 'invoice paid');
select pg_temp.fails(format($$select cp_create_invoice('%s')$$, :'a1'), 'already paid');
select pg_temp.fails($$select cp_generate_payroll(current_date)$$, 'cannot do this');
select pg_temp.fails($$select cp_daily_report(current_date)$$, 'cannot do this');
select pg_temp.ok((cp_dashboard()->>'sales_today')::numeric=10000 and cp_dashboard()->'month' is null, 'receptionist dashboard, no month money');
delete from stock_movements;
select pg_temp.ok((select count(*) from stock_movements)=5, 'receptionist cannot delete stock (rows intact by RLS)');

-- ===== owner: dashboard, reports, payroll
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-00000000000a',false) \g /dev/null
select cp_dashboard() as dash \gset
\echo dashboard: :dash
select pg_temp.ok((:'dash'::jsonb->'month'->>'net_profit')::numeric = 10000-1500-1000-85000, 'owner month net profit');
select pg_temp.ok(jsonb_array_length(:'dash'::jsonb->'birthdays')=1 and jsonb_array_length(:'dash'::jsonb->'schedule')=2, 'birthdays and schedule');
select pg_temp.ok((cp_daily_report(cp_today())->'received'->>'card')::numeric=6500, 'daily report by method');
select pg_temp.ok((cp_sales_report(cp_today()-1, cp_today())->'by_employee'->0->>'commission')::numeric=600, 'employee report 600');
select cp_generate_payroll(cp_today()) as per \gset
select pg_temp.ok((select net from payroll_lines l join employees e on e.id=l.employee_id where e.full_name='Nadeesha')=45600, 'Nadeesha net 45,600');
select cp_generate_payroll(cp_today()) \g /dev/null
select pg_temp.ok((select commission from payroll_lines l join employees e on e.id=l.employee_id where e.full_name='Kumari')=400, 'regenerate keeps commission 400');
select cp_set_payroll_status(:'per','approved') \g /dev/null
select pg_temp.fails($$update payroll_lines set net=1$$, 'locked');
select pg_temp.fails($$select cp_generate_payroll(cp_today())$$, 'locked');
-- owner cannot change own license
update businesses set status='active', paid_until = now()+interval '10 years', name='Salon Marian Colombo';
select pg_temp.ok((select status='trial' and paid_until is null and name='Salon Marian Colombo' from businesses), 'owner edits name but not license');
-- reversal on a fresh service
select cp_set_appointment_status(:'a2','arrived') \g /dev/null
select id as as2 from appointment_services where appointment_id=:'a2' \gset
select cp_complete_service(:'as2', '[]') \g /dev/null
select cp_reverse_service(:'as2','wrong customer') \g /dev/null
select pg_temp.ok((select coalesce(sum(amount),0) from commission_entries where appointment_service_id=:'as2')=0, 'reversal nets commission to 0');
-- consultation lock
insert into consultations (customer_id, type, answers, consent, signed_at) values (:'c1','hair','{"hair_type":"wavy"}',true,now()) returning id as con \gset
select pg_temp.fails(format($$update consultations set answers='{}' where id='%s'$$, :'con'), 'locked');

-- ===== salon B isolation
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-00000000000b',false) \g /dev/null
select cp_start_trial('Other Salon','0711111111','B Owner') \g /dev/null
select pg_temp.ok((select count(*) from customers)=0 and (select count(*) from businesses)=1, 'salon B sees only its own data');
select pg_temp.fails(format($$select cp_complete_service('%s')$$, :'as1'), 'not found');

-- ===== developer: block A
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-0000000000de',false) \g /dev/null
select pg_temp.ok(jsonb_array_length(cp_dev_businesses())=2, 'developer sees all salons');
select pg_temp.ok(jsonb_array_length(cp_dev_users(:'biz_a'))=2, 'developer sees users of A');
select cp_dev_update_business(:'biz_a','blocked',null,null,'Payment overdue') \g /dev/null
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-00000000000a',false) \g /dev/null
select pg_temp.ok(cp_my_session()->>'license'='blocked' and cp_my_session()->'business'->>'blocked_reason'='Payment overdue', 'owner sees blocked');
select pg_temp.ok((select count(*) from customers)=0, 'blocked salon reads nothing');
select pg_temp.fails($$insert into customers (full_name, phone) values ('x','0771112223')$$, 'row-level security');
select pg_temp.fails($$select cp_dashboard()$$, 'blocked');
-- expired trial
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-0000000000de',false) \g /dev/null
select cp_dev_update_business(:'biz_a','trial',now()-interval '1 day',null) \g /dev/null
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-00000000000a',false) \g /dev/null
select pg_temp.ok(cp_my_session()->>'license'='expired', 'trial expired');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-0000000000de',false) \g /dev/null
select cp_dev_update_business(:'biz_a','active',null,now()+interval '1 year') \g /dev/null
select cp_dev_set_user_active('00000000-0000-0000-0000-0000000000a2', false) \g /dev/null
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-00000000000a',false) \g /dev/null
select pg_temp.ok(cp_my_session()->>'license'='active' and (select count(*) from customers)=1, 'activated, data back');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-0000000000a2',false) \g /dev/null
select pg_temp.ok((cp_my_session()->>'user_active')::boolean = false and (select count(*) from customers)=0, 'blocked user sees nothing');
select pg_temp.fails($$select cp_dev_businesses()$$, 'Developer access only');
\echo ALL_TESTS_PASSED
