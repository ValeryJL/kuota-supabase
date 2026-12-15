# Contributing to Kuota Supabase

Thank you for contributing to **Kuota**! This repository contains the PostgreSQL migrations, Row Level Security (RLS) policies, Deno Edge Functions, and pgTAP tests.

## Workflow

1. Fork the repository and create a branch from `dev`:
   ```bash
   git checkout -b feat/my-migration dev
   ```
2. Add new sequentially numbered migrations in `supabase/migrations/`.
3. Validate locally with the Supabase CLI:
   ```bash
   npx supabase start
   npx supabase db lint
   npx supabase test db
   ```
4. Open a Pull Request targeting `dev` (or `main` when promoting validated changes) describing the schema and RLS impact. Pushes to `dev` and pull requests targeting `dev` or `main` run the CI pipeline (`supabase db lint` and `supabase test db`) without deploying to production; `main` requires an approving review before merge.
5. Never commit secrets, service-role keys, or database passwords.
