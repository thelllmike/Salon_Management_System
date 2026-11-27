# 2. Modules and features

## Dashboard (DashboardScreen)

Calculated from recorded transactions, never typed in.

- Customers and new registrations.
- Today's appointments, completed, cancelled and no-show.
- Sales, money received, expenses, outstanding balances.
- Attendance, late arrivals, leave.
- Monthly revenue, salary and commission, profit (authorised roles only).
- Low stock, upcoming birthdays, active promotions, package sales.

## Customers (CustomersScreen)

- Fields: automatic customer ID, full name, phone (checked, no duplicates), birthday, registration date, notes.
- Search by phone, customer ID or name.
- One permanent profile: appointments, hair and skin services, consultations, products used, prices, staff, payments, balances, packages, feedback, before and after photos with consent, messages.
- Changing a phone number never removes history.

## Consultations (ConsultationScreen)

Separate templates. Every visit creates a new record; earlier ones stay. Signed records are locked.

| Hair form | Skin form |
|---|---|
| Hair type and texture | Skin type |
| Scalp condition | Skin condition |
| Chemical treatment history | Concerns and goals |
| Colour history | Allergy and sensitivity history |
| Damage and condition | Previous facial treatments |
| Goals and expectations | Current skincare routine |
| Allergies and sensitivities | Recommended treatment |
| Recommended treatment | Products used |
| Products used | Aftercare instructions |
| Home-care advice | Therapist's notes |
| Stylist's notes | Consent and signature |
| Consent and signature | |

Each record also stores date, practitioner, attachments and consent status. It does not replace professional assessment or medical advice.

## Appointments (AppointmentsScreen)

- Customer and phone, date, start and finish, service, staff, estimated price, status, advance, balance, instructions.
- Create, reschedule, cancel.
- Calendar by day, week, employee and room or chair. The mockup shows the day view by employee.
- Several services per appointment. One employee on many services; many employees on one service.
- Overlap check before saving. A manager may override with a reason.

## Service completion and payment (CheckoutScreen)

- Record actual products and quantities (pre-filled from the recipe).
- Record who performed, assisted or supervised.
- Split commission by pool share, own rate, or a manager's amount.
- Take cash, card, bank transfer or split payments; deposits, refunds, balances, receipts.

## Staff and attendance (StaffScreen)

- Profile: ID, name, contact, position, joining date, status, basic salary with effective date, commission rules, allowances, deductions, access role.
- Check-in, check-out, late, absent, leave, overtime.
- Corrections need manager approval and are logged.

## Payroll (PayrollScreen)

- Monthly draft from attendance and commission, review, approve, lock.
- Individual salary sheet with a traceable commission list.
- Later fixes are adjustment entries.

## Services and costing (ServicesScreen)

- Name, category, description, active flag.
- Standard price, promotional price, effective dates.
- Product recipe: quantity and unit cost; other direct costs; commission.
- Total service cost and gross profit.

## Stock (InventoryScreen)

- Name, brand, category, supplier, code or barcode, unit, purchase and selling price, quantity, minimum, expiry, batch.
- Purchases, supplier returns, adjustments, wastage, damaged and expired stock, usage.
- Low-stock alert, reorder list, mark ordered and received.
- Reports: valuation, daily usage, monthly stock, usage by service and employee, purchases by supplier.

## Promotions (PromotionsScreen)

- Name, description, image, services, price, start and end, eligible days, customer groups, usage limits.
- Add and remove services; cost, margin and commission check.
- Track sales, redemptions and remaining visits; expire automatically.
- Seasonal offers: Christmas, New Year, Mother's Day and others.

## Messages (MessagesScreen)

- Confirmation, reminder, new promotion, birthday, aftercare, return reminder.
- Customer groups or single customers; approved templates; preview.
- Consent and opt-out; sent, delivered and failed status; history on the profile.

## Settings (SettingsScreen)

Users and roles, commission and payroll rules, templates, payment methods, activity log, backups, data export.
