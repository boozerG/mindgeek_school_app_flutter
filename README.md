# Mindgeek School App (Flutter)

Cross-platform Flutter client (Android, iOS, Web, Desktop) for the **Mindgeek School ERP & LMS** platform (`/api/v1`).

## Features Covered

### Authentication & Multi-Portal Shell
- **Cookie-Aware Session & Token Rotation**: Supports `Bearer` JWT access tokens + `mg_rt` HTTP-only refresh cookie persistence and silent 401 rotation (including 400ms concurrent-refresh retry).
- **Two-Factor Authentication (TOTP MFA)**: 6-digit login challenge, secret setup, enable, and disable.
- **Account Recovery & Invitations**: Forgot password, reset password with token, accept invitation token, SSO check, and 4-step School Onboarding preview wizard.
- **5 Role Portals**: `Admin` (`/dashboard`), `Teacher` (`/teacher`), `Parent` (`/parent`), `Student` (`/student`), and `Platform Superadmin` (`/saas`), with live role switcher for multi-role accounts (e.g. Teacher + Parent), Campus & Academic Year selectors, global student search, notifications, and 4 base palettes × 4 brand accents (Light/Dark/System).

### Complete Module Suite
1. **Dashboards**: Admin live KPIs & 14-day attendance trend (`/analytics/overview`), Teacher schedule & student leave approvals, Parent child switcher & online UPI fee payment, Student schedule & study planner.
2. **Students (`/students`, `/students/:id`)**: Paginated directory, status/class filters, CSV export, Admit Student with guardians, 5-tab Student Profile (Overview, Academics, Attendance, Fees, Documents), parent portal invite, and ID card preview.
3. **Admissions (`/admissions`)**: Pipeline stats, stage filters (`enquiry` → `offer` → `enrolled`), new enquiry, assessment scores/notes, document checklist, and one-click student enrolment.
4. **Academics (`/academics`)**: Grades & sections management, section subject-teacher allocations, subjects catalogue with hex colors, and teacher weekly workload aggregation.
5. **Timetable (`/timetable`)**: Class view & Teacher view weekly grids + interactive slot assignment editor (`PUT /timetable/sections/:id`).
6. **Attendance (`/attendance`)**: Daily roll marking (`P`/`A`/`L`/`H`/`E`, mark all present, draft preservation, parent notification toggle), section summary reports (`<90%` filter), and attendance trend chart.
7. **Examinations (`/exams`)**: Exam scheduling & publishing, paper timetable & hall tickets, interactive marks sheet editor (live CBSE 8-point grading `A1`–`E`, draft/submit/approve/reopen), and subject analytics.
8. **Learning / LMS (`/learning`)**: Section-scoped courses, modules & reading/link lessons (with student completion tracking), assignments, student work submission, and teacher grading roster.
9. **Finance & Fees (`/finance`)**: Family portal with simulated online UPI payment & receipts; Staff 4-tab console (Fee collection, idempotent payment recording, refunds, invoices, batch reminders, concessions, fee heads/grade items, invoice generation, and class balance charts).
10. **HR & Payroll (`/hr`) & Staff Self-Service (`/me`)**: Employee directory, staff leave approvals, daily staff attendance, monthly payroll runs with adjustments & finalization, payslip breakdowns, recruitment vacancies, and personal leave/payslips.
11. **Library (`/library`)**: Book catalogue, student loan issuance, renewals, and returns with condition penalties & live `libraryFine` calculation.
12. **Transport (`/transport`)**: Bus routes & stop timelines, fleet vehicles & drivers with document expiry alerts, and student route/stop allocations.
13. **Hostel (`/hostel`)**: Building rooms & occupancy, resident check-in/check-out, and gate pass workflow (`requested` → `approved` → `out` → `returned`).
14. **Inventory (`/inventory`)**: Stock levels with low-stock alerts, receive/issue movements ledger, and purchase requests & approvals.
15. **Communication (`/communication`)**: School/grade/section announcements (with emergency flag & read tracking), direct messaging threads, and delivery summary.
16. **Action Centre (`/workflow`) & Reports (`/reports`)**: Unified approvals inbox, proactive operational alerts, and 10 permission-filtered analytical reports with CSV export.
17. **Events (`/events`) & Mindgeek AI (`/ai`)**: School calendar with parent RSVP & consent toggles, and role-scoped AI Tutor / Parent Helper / Staff Workspace.
18. **Settings (`/settings`) & Platform Admin (`/saas`)**: School profile, branding themes, campuses & academic years, user invitations, 17×5 RBAC permission matrix, active device sessions, audit logs, and multi-tenant SaaS provisioning & feature flags.

## Quick Start

1. **Start the Mindgeek API** (default `http://localhost:3000/api/v1`):
   ```bash
   npm run db:up
   npm run db:setup
   npm run start:api
   ```
2. **Run the Flutter App**:
   ```bash
   flutter create .   # optional: generates iOS/Windows/macOS/Linux runners if needed
   flutter pub get
   flutter run
   ```
   - On Android emulator, the API URL defaults to `http://10.0.2.2:3000/api/v1`.
   - Tap the **Server icon** on the Sign-in screen (or **Settings → Branding & Theme**) to point to any custom LAN/cloud Mindgeek API URL.
   - Tap any **Quick Demo Account** chip on the Sign-in screen to prefill seeded credentials (`Greenwood2026`).
