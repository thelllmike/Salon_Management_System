# 1. System overview

## Goal

One connected system with one central database that the owner and authorised staff update every day. It replaces separate sheets and notebooks.

The key automation: confirming a completed service updates customer history, staff commission, product usage, stock, payment and reports in one step.

## Users and devices

| User | Main device | Daily work |
|---|---|---|
| Owner / Director | Phone, computer | Dashboard, profit, payroll approval, settings |
| Manager | Computer, tablet | Bookings, staff, stock, promotions |
| Receptionist | Salon computer | Register, book, take payment |
| Hairdresser / Therapist | iPad, phone | My day, consultations, product usage |

## Recommended build

| Layer | Choice | Reason |
|---|---|---|
| Web app | Next.js (React, TypeScript), responsive, installable on tablet and phone | One code base for all devices |
| Database | PostgreSQL on Supabase | Linked records, transactions, row-level permissions |
| Sign-in | Supabase Auth, one account per person | Role-based access, no shared passwords |
| Files | Private storage bucket | Photos, signatures, receipts |
| Business rules | Database functions or server actions | Calculations cannot be changed from a browser |
| Scheduled jobs | Hourly and daily jobs | Reminders, birthdays, promotion expiry |
| Messaging | WhatsApp Business provider and a local SMS gateway | Provider still to be chosen |
| Backups | Automatic daily, plus a separate export copy | Test a restore every month |

This stack is a recommendation. The design works with any relational database. Confirm that the chosen hosting plan includes daily backups before launch.

## Structure

See **ArchitectureDiagram** in the component list.

| Module | Reads | Writes |
|---|---|---|
| Customers | History from all modules | customers, consents |
| Consultations | customers, employees | consultations, attachments |
| Appointments | customers, services, staff | appointments, assignments |
| Service completion and payment | recipes, stock, rules | usage, stock movements, commission, invoices, payments |
| Staff and attendance | employees | attendance, leave |
| Payroll | attendance, commission | payroll periods and lines |
| Services and costing | products | services, recipes |
| Stock | usage, purchases | products, batches, movements |
| Promotions | services | packages, redemptions |
| Messages | customers, consent, appointments | message log |
| Reports and dashboard | all transactions | daily closing |

## Quality targets

- Customer search by phone, ID or name answers in about 1 second.
- Works on desktop, tablet and phone.
- Currency Sri Lankan Rupees; date and time format adjustable; time zone Asia/Colombo.
- Needs an internet connection. Offline working is not in this scope.
- Every record carries a branch ID so a second branch can be added later.
- Selected reports export to PDF and Excel.
