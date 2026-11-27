# Salon_Management_System_developer_dashboard

Developer console for **Clever Project POS – Salon Management System**.

One static page (`index.html`, no build step) for Clever Project staff to manage every salon account:

- see each salon's owner, status (trial, active, ended, blocked), trial end or paid-until date, users, customers and last activity
- extend a trial (+7 / +14 / +30 days or a chosen date)
- activate the full version (1 month, 1 year, or no end date)
- block a salon with a reason, or unblock it
- block or unblock single user logins
- set the default trial length for new salons

## Use

Open `index.html` in a browser, or host it on any static host (Netlify, Vercel, GitHub Pages, Hostinger).
Enter the Supabase project URL, the anon or publishable key, and a developer login.

A login is a developer when it is in the `developers` table:

```sql
insert into developers (user_id) select id from auth.users where email = 'you@cleverproject.lk';
```

All actions go through database functions (`cp_dev_*`) that check developer access on the server.
The URL and key are saved only in your own browser.

Powered by Clever Project · cleverproject.lk
