# 6. Roles and security

| Module | Owner | Manager | Receptionist | Hairdresser / Therapist |
|---|---|---|---|---|
| Dashboard | Full | Operations | Limited | Own day |
| Customers | Full | Full | Full | Assigned |
| Consultations | Full | Full | Allergy alerts only | Assigned |
| Appointments | Full | Full | Full | Assigned |
| Payments | Full | Full | Record | No |
| Staff and attendance | Full | Full, no salary | Own | Own |
| Payroll and salary | Full | No | No | Own sheet |
| Services and stock | Full | Full | No | Record usage |
| Profit reports | Full | No | No | No |
| Promotions and messages | Full | Full | No | No |
| Users and settings | Full | No | No | No |

The owner can grant a manager the monthly payroll summary. In the clickable prototype, switch "Signed in as" to see the menu change. The prototype shows the main limits only; the "own record" views are to be built.

## Security

- One login per person, strong passwords, automatic sign-out on shared devices.
- Permissions checked on the server and database, not only hidden in the menu.
- Encrypted connection; encrypted backups; automatic daily backup with a tested restore.
- Activity log: who changed what, when, old and new value.
- Photos, signatures and sensitivity notes in private storage with expiring links.
- Consent recorded for photos and marketing; opt-out honoured.
- Export limited to authorised users and logged.
- Written retention policy. Check duties under Sri Lanka's Personal Data Protection Act before launch.
