# Salon_Management_System

Clever Project POS – Salon Management System (Flutter desktop + Supabase). See [SETUP.md](SETUP.md).

Salon Marian is one web system for a hairdressing and beauty therapy salon: customers, consultations, appointments, staff, pay, costing, stock, promotions, messages and finance. This file sets the look and wording. The numbered pages below it are the system design.

**Status:** proposed design for discussion. All names, phone numbers, prices and figures on screens are sample data.

**Assumptions:** no Salon Marian logo or brand colours were supplied, so the name is set in plain type and the plum palette is a proposal. Layout and controls follow the supplied Computer Care POS mockup (title bar, icon rail, stat tiles, cards, tables, chips, dialogs).

## Content

- Use plain English and short labels: "Complete service", "Record purchase", "Approve and lock".
- Name a button after its action. Do not use "OK" or "Submit".
- Use sentence case.
- Write money as `Rs. 10,000` and dates as `27 Nov 2026`. Use 24-hour times.
- Call people "Customer" and staff by name and position.
- Errors say what happened and what to do: "Nadeesha already has a booking between 16:00 and 17:30."
- Promotional messages always carry an opt-out line.

## Colour

- Put the page on `bg`, cards and tables on `surface`, table headers and hover rows on `subtle`.
- Use `ink` for text and `ink-muted` for secondary details.
- Use `primary` with `on-primary` for one main action per area. Use `accent` for coloured text and icons.
- Use `select` for the open menu item, focus lines and switches.
- Keep `champagne` for the login rule and brand shapes.
- Status: `success` done or paid; `info` booked or confirmed; `violet` in progress; `warning` low, late or draft; `error` conflict, cancelled or failed. Pair each with its `-soft` ground and always show the word.
- Three themes: Light (default), Dark and Plum night.

## Type, spacing and shape

- One family, `sans` (Segoe UI with system fallbacks).
- `page-title` once per screen, `section-title` for blocks, `body` for everything else, `caption` for details.
- Screen padding `space-6`, gaps between cards `space-4`.
- Controls `radius-control`, cards `radius-card`, chips `radius-pill`.
- Cards use a `line` border and `shadow-card`. Only dialogs use `shadow-dialog`.

## Layout

- Desktop and tablet: title bar, 52 px icon rail, content. Four stat tiles across, then two columns.
- Under 1000 px: two stat tiles, one column. Under 560 px: the rail becomes a scrolling icon bar under the title bar.
- Right-align figures in tables and add a total row.

## Iconography

Simple 16 px line icons, 1.5 px stroke, drawn in the current text colour. No emoji. Icon-only buttons need a text label for screen readers.
