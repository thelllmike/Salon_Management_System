# Salon_Management_System

**Clever Project POS – Salon Management System.** Flutter desktop app (Windows, macOS) on Supabase.

Appointments, customers and consultations, billing with advances, staff attendance and commission,
payroll, services and costing, stock, promotions, messages and reports, with role-based access
and trial or blocked account handling. Bills print *Powered by Clever Project*.

## Run

```bash
cp supabase.example.json supabase.json   # add your Supabase URL and anon/publishable key
flutter pub get
flutter run -d windows --dart-define-from-file=supabase.json   # or -d macos
```

Windows release, either:
- **GitHub Actions (no Windows PC needed):** every push to a `feature/…` or `release/…` branch runs **Actions → Windows build**. Download **CleverProjectPOS_Windows** from the run's Summary page, unzip, run `clever_salon_pos.exe` (keep the folder's files together). Needs repository secrets `SUPABASE_URL` and `SUPABASE_ANON_KEY` (optional `SUPPORT_PHONE`).
- **On a Windows PC:** double-click `build_windows.bat` (output in `dist/`).

The Supabase database scripts (schema, rules, licensing) and the developer dashboard are kept separately.

Powered by Clever Project · cleverproject.lk
