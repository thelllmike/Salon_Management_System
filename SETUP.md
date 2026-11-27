# Clever Project POS — Salon edition: setup

Three parts:

| Folder | What it is |
|---|---|
| `supabase/` | Database: tables, security, licensing (trial / block) and all business rules |
| `app/` | Flutter desktop app (Windows, macOS). Branded **Clever Project POS**, animated Clever logo on the login screen, bills print **Powered by Clever Project** |
| `developer-dashboard/` | One-page web console for Clever Project: extend trials, activate, block salons or single users |

## 1. Database (Supabase)

1. Create a Supabase project. In **Authentication → Providers → Email**, choose whether email confirmation is on (both work).
2. Open **SQL Editor** and run, in this order:
   1. `supabase/00_reset.sql`: **clears storage first** (removes any earlier Clever Salon tables and data; Auth users stay).
   2. `supabase/01_schema.sql`
   3. `supabase/02_functions.sql`
3. Make yourself the developer: sign up once (in the app or in Authentication → Add user), then run:
   ```sql
   insert into developers (user_id) select id from auth.users where email = 'you@cleverproject.lk';
   ```

## 2. Desktop app

```bash
cd app
cp supabase.example.json supabase.json   # fill in Project URL and anon/publishable key
flutter pub get
flutter run -d macos --dart-define-from-file=supabase.json     # or -d windows
```

Windows release: double-click `app/build_windows.bat` (output in `app/dist/`).
macOS release: `flutter build macos --release --dart-define-from-file=supabase.json` (needs about 5 GB free disk).

On first start of a new version the app **clears saved logins and settings on that computer** (bump `storageVersion` in `lib/core/config.dart` to do it again). Settings → This computer also has a "Clear storage" button.

### Accounts

- **New salon**: on the login screen choose *New salon? Start free trial*. That creates the salon and the owner login with a 14-day trial (change the default in the developer dashboard).
- **Staff**: the owner adds them in Settings → Users and logins → *Invite a login*. The person then chooses *Invited by your salon? Create your login* with the same email and joins with that role.
- Roles: Owner, Manager, Receptionist, Hairdresser / Therapist (06-roles-security.md). The database enforces them as well as the menu.

### Licence behaviour

| State | What the salon sees |
|---|---|
| trial | Everything, plus a "Free trial: N days left" bar |
| active | Everything (optional *paid until* date) |
| expired | "Your free trial has ended" screen, no access to data |
| blocked | "Account blocked" with your reason, no access to data |
| user blocked | "This login is blocked" for that one person |

Data is never deleted by a block or expiry. The app re-checks every 15 minutes, and the database refuses every read and write at once.

## 3. Developer dashboard

Open `developer-dashboard/index.html` in a browser, or host it anywhere static (Netlify, Vercel, Hostinger). Enter the project URL, the anon key, and your developer login. You can:

- see every salon with owner, status, trial end or paid-until date, users, customers and last activity,
- extend a trial (+7 / +14 / +30 days or a date), activate (1 month, 1 year, or no end), block with a reason, unblock,
- block or unblock single users,
- set the default trial length for new salons.

## Tests

- `supabase/tests/e2e_test.sql`: 53 checks on a local Postgres (trial, blocking, roles, isolation between salons, booking conflicts, stock, commission 60/40, billing with advance, payroll lock, reversal, reports).
  ```bash
  psql -d test -f supabase/tests/local_mock_auth.sql   # stand-in for Supabase auth on plain Postgres
  psql -d test -f supabase/00_reset.sql -f supabase/01_schema.sql -f supabase/02_functions.sql -f supabase/tests/e2e_test.sql
  ```
- `supabase/tests/check_app_queries.py app/lib "psql -d test"`: checks every table, column, embed, filter, insert key and RPC parameter used by the app against the database.
- `app/test/`: Flutter tests. Every screen for every role at 3 window widths, plus the booking, checkout, payment, stock, payroll and settings flows, and the printed bill text. Run `flutter test`.

Not connected yet: the WhatsApp/SMS provider (messages are queued and can be copied and marked sent), card terminals, photos and signature upload.
