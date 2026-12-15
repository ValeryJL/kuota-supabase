# Kuota Supabase (Backend)

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg?style=flat-square)](./LICENSE)
[![CI/CD Supabase](https://github.com/ValeryJL/kuota-supabase/actions/workflows/ci-supabase.yml/badge.svg)](https://github.com/ValeryJL/kuota-supabase/actions/workflows/ci-supabase.yml)
[![Web App](https://img.shields.io/badge/Web-kuota.valkery.com.ar-10B981?style=flat-square)](https://kuota.valkery.com.ar)

[![Create Supabase Project](https://img.shields.io/badge/Supabase-Create_Project-3ECF8E?style=for-the-badge&logo=supabase&logoColor=white)](https://supabase.com/dashboard/new)

PostgreSQL backend, Row Level Security (RLS), database functions/triggers, Deno Edge Functions, and pgTAP security tests for the **Kuota** ecosystem.

## Ecosystem Architecture

```mermaid
flowchart LR
  Web["kuota-web (React + Vite)"] -->|Auth + PostgREST| SB["Supabase API Gateway"]
  Android["kuota-android (Kotlin)"] -->|Auth + PostgREST| SB
  SB --> RLS["PostgreSQL + RLS + Triggers"]
  SB --> EF["Edge Functions (Deno)"]
```

| Repository | Role | Link |
|---|---|---|
| **`kuota-web`** | React + Vite frontend on Cloudflare Workers | [ValeryJL/kuota-web](https://github.com/ValeryJL/kuota-web) |
| **`kuota-supabase`** | Database schema, RLS policies, and Edge Functions | [ValeryJL/kuota-supabase](https://github.com/ValeryJL/kuota-supabase) |
| **`kuota-android`** | Native Android app (Kotlin + Jetpack Compose) | [ValeryJL/kuota-android](https://github.com/ValeryJL/kuota-android) |

## Repository Structure

- `supabase/migrations/` (`0001` – `0024`): Complete schema for user profiles, payment cards, pay dates, installment/fixed expense plans, inflation indices, monthly salary states (`salary_month_states`), side jobs, shared spaces, and immutable audit logs.
- `supabase/functions/`:
  - `invite-space-member`: Authenticated and authorized email invitations for shared spaces.
  - `export-user-data`: Complete JSON user data export (IRAM-ISO/IEC 27701 data portability).
  - `delete-user-account`: Permanent account deletion, including Storage (`avatars`) and residual PII.
- `supabase/tests/rls_security.test.sql`: pgTAP assertions verifying RLS policies, `SECURITY DEFINER` functions, and views.

## Security and Compliance (IRAM-ISO/IEC 27001 / 27002 / 27701)

- **Multi-tenant isolation (RLS):** Every table in `public` has RLS enabled, foreign-key ownership checks in `WITH CHECK`, and role-based access control (`owner`, `editor`, `viewer`) for shared spaces.
- **Immutable audit trail:** Triggers on critical tables record events in `audit_logs` with no direct client write permissions.
- **Portability and erasure:** Dedicated endpoints compliant with ISO/IEC 27701 and Argentina Law 25.326.

## Quick Deploy to Your Own Supabase Project

```bash
npx supabase link --project-ref <YOUR_PROJECT_REF>
npx supabase db push --remote --yes
npx supabase functions deploy invite-space-member --yes
npx supabase functions deploy export-user-data --yes
npx supabase functions deploy delete-user-account --yes
```

## Contributing and Security

- Read [CONTRIBUTING.md](./CONTRIBUTING.md) before submitting migrations or improvements.
- Report vulnerabilities privately following [SECURITY.md](./SECURITY.md).
- Distributed under the [MIT](./LICENSE) license.
