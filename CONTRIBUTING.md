# Cómo contribuir a Kuota Supabase

¡Gracias por colaborar con **Kuota**! Este repositorio contiene las migraciones PostgreSQL, políticas RLS, Edge Functions (Deno) y tests pgTAP.

## Flujo de trabajo

1. Creá una rama desde `dev`:
   ```bash
   git checkout -b feat/mi-migracion dev
   ```
2. Agregá nuevas migraciones numeradas secuencialmente en `supabase/migrations/`.
3. Validá localmente con Supabase CLI:
   ```bash
   npx supabase start
   npx supabase db lint
   npx supabase test db
   ```
4. Abrí un Pull Request a `dev` describiendo el impacto en esquema y políticas RLS.
