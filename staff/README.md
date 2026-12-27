# Hyper Matarya — Staff Operations

Entry point: `staff/index.html`. The production store files are unchanged. This standalone Arabic RTL module uses the existing Supabase project, with six new `hm_staff_*` tables, row-level security, least-privilege grants and server-side attendance/task transitions. The original HTML was a local prototype; no fabricated staff or attendance is imported.

## First launch

1. Sign in with the existing store administrator's email/password (the existing `store_admins` member is seeded as staff admin).
2. Employees create an Auth account and confirm their email, if required by current Auth settings. Then they sign in and submit a name for approval. An admin verifies their identity before activating the pending profile.
3. Configure each employee's starting time and grace period. Roles: admin (activation and role assignment), manager (operations and review), employee (own work only).
4. Test with one real employee before broad rollout. Existing project email configuration and confirmation/redirect settings have not been changed; if confirmation redirects to the storefront, reopen the staff link.

## Features and limits

- Attendance is server-timestamped in Africa/Cairo. One open shift and one attendance row per work date; a shift starting at or after 18:00 and checked in before 08:00 is attributed to the preceding date. No GPS/kiosk verification, automatic absence detection, payroll, or commission calculation.
- Employees submit task and cleaning proof; managers review other users' work. Photos are compressed to ≤400,000-character JPEG data URLs and remain protected by RLS.
- Operational inventory count is append-only and separate from actual store stock; latest visible count identifies low stock.
- Ideas and marketing drafts/offers are tracked. Social publication is manual and store delivery management links to the existing `admin.html`. AI and voice integrations from the prototype were Claude-specific and are not active.
- Session scoped to browser tab. An internet connection is required. The staff page is publicly reachable, but all records require valid authentication and role-based access.
- The existing project reports leaked-password protection disabled; consider enabling where available before company-wide rollout.

## Verification

- SQL migration applied with six RLS-protected tables and one existing administrator, with anonymous read/punch access denied.
- Rollback-only DB test verified registration, pending-account punch rejection, administrator activation, employee row isolation, server attendance, duplicate prevention, required-proof submission, review authorization and approval. No test records remained.
- JavaScript syntax and rendered view logic verified. Full authenticated browser acceptance requires the owner and pilot employee; no real passwords were used.
