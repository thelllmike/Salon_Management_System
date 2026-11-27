# 5. Database

PostgreSQL. Every table has `id`, `branch_id`, `created_at`, `created_by`, `updated_at`. Money is `numeric(12,2)`; stock quantity is `numeric(12,3)`. Core links are drawn in **DataModelDiagram**.

## People

| Table | Main fields |
|---|---|
| users | auth_id, employee_id, role, active |
| employees | code, full_name, phone, position, joined_on, status |
| salary_history | employee_id, basic, allowances, effective_from |
| commission_rules | employee_id?, service_id?, category_id?, type, value, effective_from |
| attendance | employee_id, work_date, check_in, check_out, status, late_min, overtime_min |
| leave_requests | employee_id, from, to, type, paid, approved_by |
| attendance_corrections | attendance_id, old, new, reason, approved_by |

## Customers

| Table | Main fields |
|---|---|
| customers | code, full_name, phone, birthday, notes, registered_on |
| customer_consents | customer_id, type (marketing, photo, treatment), given, source, at |
| consultation_templates | type (hair, skin), version, fields |
| consultations | customer_id, template_id, employee_id, visit_date, answers (jsonb), signature_file, signed_at |
| attachments | owner_type, owner_id, file_path, kind, consent_id |
| feedback | customer_id, appointment_id, rating, comment |

## Services and bookings

| Table | Main fields |
|---|---|
| service_categories | name |
| services | category_id, name, description, price, promo_price, promo_from, promo_to, minutes, other_cost, active |
| service_products | service_id, product_id, expected_qty |
| appointments | customer_id, starts_at, ends_at, status, instructions, cancel_reason |
| appointment_services | appointment_id, service_id, starts_at, ends_at, price, discount, status, completed_at |
| service_staff | appointment_service_id, employee_id, role, rule_type, share, rate |
| service_usage | appointment_service_id, product_id, batch_id, quantity, unit_cost |
| commission_entries | service_staff_id or package_sale_id, employee_id, base, rate, amount, payroll_line_id, reverses_id |

## Stock

| Table | Main fields |
|---|---|
| suppliers | name, phone, notes |
| products | name, brand, category, code, usage_unit, pack_size, avg_cost, sale_price, min_stock |
| product_batches | product_id, batch_no, expires_on |
| purchases, purchase_lines | supplier_id, invoice_no, date; product_id, batch_id, qty, cost |
| stock_movements | product_id, batch_id, type, qty (+/−), unit_cost, ref_type, ref_id, reason |
| reorders | product_id, status (needed, ordered, received) |

Movement types: purchase, usage, sale, supplier return, adjustment, damaged, expired, reversal.

## Money and payroll

| Table | Main fields |
|---|---|
| invoices, invoice_lines | customer_id, status, discount; type, ref_id, price, amount |
| payments | invoice_id or appointment_id, kind (advance, payment, refund), method, amount, reference |
| expenses | date, category, amount, method, note, receipt_file |
| daily_closings | date, totals, cash_counted, closed_by |
| payroll_periods | month, status (draft, approved, paid), approved_by |
| payroll_lines | period_id, employee_id, basic, commission, allowances, overtime, deductions, net |
| payroll_adjustments | line_id, amount, reason |

## Offers, messages, system

| Table | Main fields |
|---|---|
| promotions | name, description, image, price, starts_on, ends_on, days, group, usage_limit, commission_rule |
| promotion_services | promotion_id, service_id, visits |
| package_sales, redemptions | customer_id, promotion_id, price; appointment_service_id |
| message_templates | occasion, channel, body, approval_status |
| messages | customer_id, template_id, channel, body, status, provider_ref, sent_at |
| settings | key, value |
| audit_log | user_id, action, table_name, record_id, old, new, at |

## Rules the database enforces

- `customers.phone` unique after normalising (07x and +947x are the same). Decide how family members sharing a number are handled.
- `ends_at > starts_at`. Staff overlap is checked when saving.
- Stock on hand equals the sum of movements.
- Prices, rates and unit costs are copied onto transactions when they happen.
- No hard delete of financial, payroll, stock or consultation records.
- Approved payroll periods reject edits.
- The audit log can be added to, never changed.

## Main server actions

| Action | Purpose |
|---|---|
| customer.search, customer.create | Find or register |
| consultation.save | New signed record |
| appointment.save, appointment.setStatus | Booking with overlap check |
| service.complete, service.reverse | The single transaction |
| payment.record, payment.refund | Money |
| purchase.receive, stock.adjust | Stock |
| payroll.generate, payroll.approve | Pay |
| message.send, consent.update | Messaging |
| report.daily, report.profitLoss | Reports |
