# Kuota Supabase (Backend)

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg?style=flat-square)](./LICENSE)
[![CI/CD Supabase](https://github.com/ValeryJL/kuota-supabase/actions/workflows/ci-supabase.yml/badge.svg)](https://github.com/ValeryJL/kuota-supabase/actions/workflows/ci-supabase.yml)
[![Web App](https://img.shields.io/badge/Web-kuota.valkery.com.ar-10B981?style=flat-square)](https://kuota.valkery.com.ar)

[![Create Supabase Project](https://img.shields.io/badge/Supabase-Crear_Proyecto-3ECF8E?style=for-the-badge&logo=supabase&logoColor=white)](https://supabase.com/dashboard/new)

Backend PostgreSQL, Row Level Security (RLS), funciones/triggers, Edge Functions (Deno) y pruebas de seguridad pgTAP para el ecosistema **Kuota**.

## Arquitectura del Ecosistema

```mermaid
flowchart LR
  Web["kuota-web (React + Vite)"] -->|Auth + PostgREST| SB["Supabase API Gateway"]
  Android["kuota-android (Kotlin)"] -->|Auth + PostgREST| SB
  SB --> RLS["PostgreSQL + RLS + Triggers"]
  SB --> EF["Edge Functions (Deno)"]
```

| Repositorio | Rol | Enlace |
|---|---|---|
| **`kuota-web`** | Frontend React + Vite en Cloudflare Workers | [ValeryJL/kuota-web](https://github.com/ValeryJL/kuota-web) |
| **`kuota-supabase`** | Base de datos, RLS y Edge Functions | [ValeryJL/kuota-supabase](https://github.com/ValeryJL/kuota-supabase) |
| **`kuota-android`** | App nativa Android (Kotlin + Jetpack Compose) | [ValeryJL/kuota-android](https://github.com/ValeryJL/kuota-android) |

## Estructura

- `supabase/migrations/` (`0001` – `0021`): Esquema completo de perfiles, tarjetas, fechas de cobro, planes/cuotas, gastos fijos, índices, sueldo mensual (`salary_month_states`), trabajos aparte, espacios compartidos e historial de auditoría.
- `supabase/functions/`:
  - `invite-space-member`: Envío autenticado y autorizado de invitaciones a espacios compartidos.
  - `export-user-data`: Exportación integral en JSON (portabilidad IRAM-ISO/IEC 27701).
  - `delete-user-account`: Eliminación permanente de cuenta, Storage (`avatars`) y PII residual.
- `supabase/tests/rls_security.test.sql`: Verificaciones pgTAP de RLS, funciones `SECURITY DEFINER` y vistas.

## Seguridad y Cumplimiento (IRAM-ISO/IEC 27001 / 27002 / 27701)

- **Aislamiento multiusuario (RLS):** Todas las tablas en `public` tienen RLS habilitado, validación de claves foráneas en `WITH CHECK` y control de roles (`owner`, `editor`, `viewer`) en espacios compartidos.
- **Auditoría inmutable:** Triggers en tablas críticas registrando eventos en `audit_logs` sin permisos de escritura directa para clientes.
- **Portabilidad y supresión:** Endpoints dedicados conforme a ISO/IEC 27701 y Ley 25.326.

## Despliegue rápido en tu propio Supabase

```bash
npx supabase link --project-ref <TU_PROJECT_REF>
npx supabase db push --remote --yes
npx supabase functions deploy invite-space-member --yes
npx supabase functions deploy export-user-data --yes
npx supabase functions deploy delete-user-account --yes
```

## Contribuir y Seguridad

- Leé [CONTRIBUTING.md](./CONTRIBUTING.md) para enviar migraciones o mejoras.
- Reportá vulnerabilidades siguiendo [SECURITY.md](./SECURITY.md).
- Distribuido bajo licencia [MIT](./LICENSE).
