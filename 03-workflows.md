# 3. Workflows

## Daily salon flow

1. Customer arrives: search by phone or register.
2. Complete or review the hair or skin consultation.
3. Create the appointment and assign one or more employees.
4. Do the service; record actual products and quantities.
5. Confirm completion.
6. Record payment, deposit, discount and balance.
7. History is saved on the profile.
8. Daily closing: sales, payments, expenses, attendance, stock usage, low stock, exceptions.

## Appointment status

| From | To | Who |
|---|---|---|
| Booked | Confirmed, Cancelled | Reception, manager |
| Confirmed | Arrived, Cancelled, No-show | Reception |
| Arrived | In progress, Cancelled | Staff, reception |
| In progress | Completed | Assigned staff, manager |
| Completed | Reversed (manager only, with reason) | Manager |

## Service completion (all or nothing)

The server does these in one database transaction:

1. Check the service is In progress and not already completed.
2. Check staff shares total 100% for a shared pool.
3. Save actual usage with today's unit cost.
4. Write one stock movement per product, oldest expiry first.
5. Save one commission entry per employee, with the rate used.
6. Update the invoice and mark the service Completed.
7. Raise low-stock alerts.
8. Queue the aftercare and return messages if the customer agreed.
9. Write the activity log.

If any step fails, nothing is saved. Pressing the button twice must not deduct twice.

Payment is recorded separately, so a failed card payment never loses the service record. An unpaid amount stays as a balance.

**Not enough stock:** warn and let a manager confirm with a reason, then flag the product for a stock count.

**Reversal:** write opposite entries. Never delete the originals.

## Advance, cancel, refund

- An advance is linked to the appointment and moves to the invoice at checkout.
- On cancellation the manager chooses: keep as credit, refund, or forfeit under the salon's policy.

## Payroll month

1. Close attendance and approve corrections.
2. Generate the draft.
3. Review commission traces and deductions.
4. Approve and lock.
5. Mark paid; give salary sheets.
6. Fix mistakes with adjustments in the next open period.

## Purchase

Record purchase, receive stock with batch and expiry, update the average cost, record the supplier payment.

## Messaging

Event, then consent check, then template, then queue, then provider, then status saved. Booking messages are service messages; offers need marketing consent. "STOP" turns marketing consent off at once.
