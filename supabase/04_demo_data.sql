-- =====================================================================
-- Clever Project POS (Salon) — DEMO DATA for one salon
-- Paste into Supabase SQL Editor and click Run.
-- It acts as the owner login below and goes through the real flow:
-- staff, customers, stock, services with recipes, attendance, bookings,
-- advance, service completion (stock + commission), bills and payments,
-- expenses, a consultation and a promotion.
-- Put the salon owner's login email on the owner_email line below. Run it only once per salon.
-- =====================================================================
do $$
declare
  owner_email text := 'owner@example.com';
  uid uuid; biz uuid; today date; tz text := 'Asia/Colombo';
  c_hair uuid; c_skin uuid; c_body uuid; c_nails uuid;
  e1 uuid; e2 uuid; e3 uuid; e4 uuid;
  k1 uuid; k2 uuid; k3 uuid; k4 uuid; k5 uuid; k6 uuid; k7 uuid; k8 uuid;
  sp1 uuid; sp2 uuid;
  p_ker uuid; p_sha uuid; p_col uuid; p_cre uuid; p_wax uuid; p_pol uuid;
  s_cut uuid; s_col uuid; s_ker uuid; s_fac uuid; s_wax uuid; s_man uuid; s_gen uuid;
  a1 uuid; a2 uuid; a3 uuid; a4 uuid; a5 uuid; a6 uuid; a7 uuid; a8 uuid; a9 uuid;
  inv uuid; promo uuid; x uuid;
begin
  select id into uid from auth.users where lower(email) = lower(owner_email);
  if uid is null then
    raise exception 'No login % yet. Sign up in the app first (New salon? Start free trial).', owner_email;
  end if;
  -- act as that owner (what the app does when the owner is signed in)
  perform set_config('request.jwt.claim.sub', uid::text, true);
  perform set_config('cp.allow_past_bookings', 'on', true); -- demo history includes past visits
  perform set_config('request.jwt.claims', json_build_object('sub', uid, 'role', 'authenticated')::text, true);
  update auth.users set email_confirmed_at = coalesce(email_confirmed_at, now()) where id = uid;

  if not exists (select 1 from profiles where id = uid) then
    perform cp_start_trial('Salon Marian', '0771234567', 'Sachin Harshitha');
  end if;
  biz := cp_my_business();
  if exists (select 1 from customers where business_id = biz) then
    raise exception 'This salon already has customers, so demo data was not added again.';
  end if;
  today := cp_today();

  update businesses set address = '42 Galle Road, Colombo 03', phone = '0112 345 678',
    receipt_footer = 'Thank you for visiting Salon Marian. See you again!' where id = biz;

  select id into c_hair from service_categories where business_id = biz and name = 'Hair';
  select id into c_skin from service_categories where business_id = biz and name = 'Skin';
  select id into c_body from service_categories where business_id = biz and name = 'Body';
  select id into c_nails from service_categories where business_id = biz and name = 'Nails';

  -- ---------- staff
  insert into employees (full_name, phone, position, basic_salary, allowances, commission_rate, joined_on)
    values ('Nadeesha Perera', '0771112233', 'Senior Hairdresser', 45000, 5000, 10, today - 400) returning id into e1;
  insert into employees (full_name, phone, position, basic_salary, commission_rate, joined_on)
    values ('Kumari Silva', '0772223344', 'Beauty Therapist', 40000, 12, today - 250) returning id into e2;
  insert into employees (full_name, phone, position, basic_salary, joined_on)
    values ('Sanduni Fernando', '0773334455', 'Nail & Beauty Artist', 38000, today - 120) returning id into e3;
  insert into employees (full_name, phone, position, basic_salary, commission_rate, joined_on)
    values ('Ruwan Jayasinghe', '0774445566', 'Barber', 35000, 8, today - 60) returning id into e4;

  -- ---------- customers
  insert into customers (full_name, phone, birthday, allergies, notes, marketing_consent, photo_consent)
    values ('Dilini Fernando', '0775551234', (today + 2) - interval '29 years', 'Ammonia (hair colour)', 'Prefers Nadeesha. Sensitive scalp.', true, true) returning id into k1;
  insert into customers (full_name, phone, birthday, marketing_consent)
    values ('Amaya Jayasuriya', '0719998888', '1994-03-12', true) returning id into k2;
  insert into customers (full_name, phone, birthday, marketing_consent)
    values ('Tharushi Gunawardena', '0761237890', (today + 5) - interval '24 years', true) returning id into k3;
  insert into customers (full_name, phone, notes) values ('Nimali Rajapaksa', '0702345678', 'Bride - wedding next month') returning id into k4;
  insert into customers (full_name, phone, marketing_consent) values ('Kasun Perera', '0784567123', false) returning id into k5;
  insert into customers (full_name, phone, birthday, marketing_consent) values ('Shehani de Silva', '0753456789', '1990-08-21', true) returning id into k6;
  insert into customers (full_name, phone) values ('Ishara Wickramasinghe', '0778889990') returning id into k7;
  insert into customers (full_name, phone, marketing_consent) values ('Malsha Herath', '0717776665', true) returning id into k8;

  -- ---------- suppliers and stock
  insert into suppliers (name, phone, notes) values ('Hair World Lanka', '0112 998 877', 'Keratin, colour, shampoo') returning id into sp1;
  insert into suppliers (name, phone) values ('Beauty Pro Distributors', '0114 556 677') returning id into sp2;

  insert into products (name, brand, category, supplier_id, usage_unit, min_stock, sale_price)
    values ('Keratin treatment cream', 'Brazil Pro', 'Hair', sp1, 'ml', 300, 0) returning id into p_ker;
  insert into products (name, brand, category, supplier_id, usage_unit, min_stock, sale_price)
    values ('Salon shampoo', 'L''Oreal', 'Hair', sp1, 'ml', 1000, 0) returning id into p_sha;
  insert into products (name, brand, category, supplier_id, usage_unit, min_stock)
    values ('Hair colour (ammonia free)', 'Inoa', 'Hair', sp1, 'g', 300) returning id into p_col;
  insert into products (name, brand, category, supplier_id, usage_unit, min_stock)
    values ('Facial cream', 'Dermalogica', 'Skin', sp2, 'g', 100) returning id into p_cre;
  insert into products (name, brand, category, supplier_id, usage_unit, min_stock)
    values ('Hot wax', 'Rica', 'Body', sp2, 'g', 300) returning id into p_wax;
  insert into products (name, brand, category, supplier_id, usage_unit, min_stock, sale_price)
    values ('Gel nail polish', 'OPI', 'Nails', sp2, 'ml', 50, 2500) returning id into p_pol;

  perform cp_receive_stock(p_ker, 600, 10);
  perform cp_receive_stock(p_ker, 400, 12.5);          -- average cost becomes 11
  perform cp_receive_stock(p_sha, 5000, 2.5);
  perform cp_receive_stock(p_col, 250, 18);            -- will run low after today's colour
  perform cp_receive_stock(p_cre, 500, 6);
  perform cp_receive_stock(p_wax, 2000, 1.5);
  perform cp_receive_stock(p_pol, 300, 8);

  -- ---------- services and their product recipes
  insert into services (category_id, name, price, minutes) values (c_hair, 'Ladies haircut', 1800, 45) returning id into s_cut;
  insert into services (category_id, name, price, minutes, other_cost) values (c_hair, 'Hair colour', 6500, 90, 100) returning id into s_col;
  insert into services (category_id, name, price, minutes, other_cost, description)
    values (c_hair, 'Keratin treatment', 18000, 150, 300, 'Smoothing treatment, lasts about 4 months') returning id into s_ker;
  insert into services (category_id, name, price, minutes) values (c_skin, 'Clean-up facial', 4500, 60) returning id into s_fac;
  insert into services (category_id, name, price, minutes) values (c_body, 'Full body waxing', 7000, 75) returning id into s_wax;
  insert into services (category_id, name, price, minutes) values (c_nails, 'Gel manicure', 3000, 45) returning id into s_man;
  insert into services (category_id, name, price, minutes, commission_rate) values (c_hair, 'Gents cut & beard', 1200, 30, 15) returning id into s_gen;

  insert into service_products (service_id, product_id, expected_qty) values
    (s_col, p_col, 60), (s_col, p_sha, 30),
    (s_ker, p_ker, 120), (s_ker, p_sha, 40),
    (s_cut, p_sha, 20), (s_gen, p_sha, 15),
    (s_fac, p_cre, 30), (s_wax, p_wax, 150), (s_man, p_pol, 8);

  -- ---------- today's attendance
  perform cp_check_in(e1); perform cp_check_in(e2); perform cp_check_in(e3); perform cp_check_in(e4);

  -- ---------- consultation (signed and locked)
  insert into consultations (customer_id, type, employee_id, answers, consent, signed_at)
  values (k1, 'hair', e1, '{"hair_type":"Wavy","scalp":"Sensitive","previous_chemical":"Colour 3 months ago","goal":"Smooth, frizz free"}', true, now());

  -- ---------- yesterday: a cancelled booking
  a9 := cp_save_appointment(jsonb_build_object('customer_id', k8, 'starts_at', ((today - 1) + time '15:00') at time zone tz,
        'services', jsonb_build_array(jsonb_build_object('service_id', s_cut, 'staff', jsonb_build_array(jsonb_build_object('employee_id', e1))))));
  perform cp_set_appointment_status(a9, 'cancelled', 'Customer called to move it to next week');

  -- ---------- today 09:30 Dilini, keratin, two staff 60/40, advance, completed, billed, paid
  a1 := cp_save_appointment(jsonb_build_object('customer_id', k1, 'starts_at', (today + time '09:30') at time zone tz,
        'instructions', 'Allergy: ammonia. Use ammonia-free products only.',
        'services', jsonb_build_array(jsonb_build_object('service_id', s_ker, 'staff', jsonb_build_array(
            jsonb_build_object('employee_id', e1, 'share', 60), jsonb_build_object('employee_id', e3, 'share', 40))))));
  perform cp_record_advance(a1, 'bank', 5000, 'Bank transfer ref 88412');
  perform cp_set_appointment_status(a1, 'confirmed');
  perform cp_set_appointment_status(a1, 'arrived');
  select id into x from appointment_services where appointment_id = a1;
  perform cp_complete_service(x, jsonb_build_array(
      jsonb_build_object('product_id', p_ker, 'quantity', 130), jsonb_build_object('product_id', p_sha, 'quantity', 40)));
  inv := cp_create_invoice(a1, 1000);
  perform cp_record_payment(inv, 'card', 12000, 'Visa 4521');

  -- ---------- today 10:00 Kasun, gents cut with Ruwan, paid cash
  a2 := cp_save_appointment(jsonb_build_object('customer_id', k5, 'starts_at', (today + time '10:00') at time zone tz,
        'services', jsonb_build_array(jsonb_build_object('service_id', s_gen, 'staff', jsonb_build_array(jsonb_build_object('employee_id', e4))))));
  perform cp_set_appointment_status(a2, 'arrived');
  select id into x from appointment_services where appointment_id = a2;
  perform cp_complete_service(x, jsonb_build_array(jsonb_build_object('product_id', p_sha, 'quantity', 15)));
  inv := cp_create_invoice(a2, 0);
  perform cp_record_payment(inv, 'cash', 1200);

  -- ---------- today 11:00 Amaya, facial + hair colour: facial done, colour still in progress (open in Billing)
  a3 := cp_save_appointment(jsonb_build_object('customer_id', k2, 'starts_at', (today + time '11:00') at time zone tz,
        'services', jsonb_build_array(
          jsonb_build_object('service_id', s_fac, 'staff', jsonb_build_array(jsonb_build_object('employee_id', e2))),
          jsonb_build_object('service_id', s_col, 'staff', jsonb_build_array(jsonb_build_object('employee_id', e2))))));
  perform cp_set_appointment_status(a3, 'arrived');
  perform cp_set_appointment_status(a3, 'in_progress');
  select aps.id into x from appointment_services aps where aps.appointment_id = a3 and aps.service_id = s_fac;
  perform cp_complete_service(x, jsonb_build_array(jsonb_build_object('product_id', p_cre, 'quantity', 30)));

  -- ---------- today 13:00 Nimali, bridal trial colour, confirmed with advance
  a4 := cp_save_appointment(jsonb_build_object('customer_id', k4, 'starts_at', (today + time '13:00') at time zone tz,
        'instructions', 'Bridal trial - take photos with consent',
        'services', jsonb_build_array(jsonb_build_object('service_id', s_col, 'staff', jsonb_build_array(jsonb_build_object('employee_id', e1))))));
  perform cp_record_advance(a4, 'cash', 2000);
  perform cp_set_appointment_status(a4, 'confirmed');

  -- ---------- today, later bookings
  a5 := cp_save_appointment(jsonb_build_object('customer_id', k6, 'starts_at', (today + time '14:30') at time zone tz,
        'services', jsonb_build_array(jsonb_build_object('service_id', s_man, 'staff', jsonb_build_array(jsonb_build_object('employee_id', e3))))));
  a6 := cp_save_appointment(jsonb_build_object('customer_id', k3, 'starts_at', (today + time '16:00') at time zone tz,
        'services', jsonb_build_array(jsonb_build_object('service_id', s_cut, 'staff', jsonb_build_array(jsonb_build_object('employee_id', e1))))));
  perform cp_set_appointment_status(a6, 'confirmed');

  -- ---------- tomorrow
  a7 := cp_save_appointment(jsonb_build_object('customer_id', k7, 'starts_at', ((today + 1) + time '10:00') at time zone tz,
        'services', jsonb_build_array(jsonb_build_object('service_id', s_ker, 'staff', jsonb_build_array(jsonb_build_object('employee_id', e1))))));
  a8 := cp_save_appointment(jsonb_build_object('customer_id', k8, 'starts_at', ((today + 1) + time '11:30') at time zone tz,
        'services', jsonb_build_array(jsonb_build_object('service_id', s_wax, 'staff', jsonb_build_array(jsonb_build_object('employee_id', e2))))));

  -- ---------- expenses this month
  insert into expenses (spent_on, category, amount, method, note) values
    (date_trunc('month', today)::date, 'Rent', 85000, 'bank', 'Shop rent'),
    (greatest(date_trunc('month', today)::date, today - 3), 'Electricity', 18500, 'bank', 'CEB bill'),
    (greatest(date_trunc('month', today)::date, today - 2), 'Water', 3200, 'cash', null),
    (today, 'Refreshments', 2500, 'cash', 'Tea and biscuits for customers');

  -- ---------- promotion package
  insert into promotions (name, description, price, starts_on, ends_on, usage_limit)
    values ('Bridal Glow Package', 'Keratin, facial and gel manicure before the wedding', 22000, today, today + 60, 20)
    returning id into promo;
  insert into promotion_services (promotion_id, service_id) values (promo, s_ker), (promo, s_fac), (promo, s_man);

  raise notice 'Demo data added to salon %', (select name from businesses where id = biz);
end $$;

select 'customers' as what, count(*) from customers
union all select 'appointments', count(*) from appointments
union all select 'bills', count(*) from invoices
union all select 'payments', count(*) from payments
union all select 'low stock products', count(*) from products where qty_on_hand <= min_stock;
