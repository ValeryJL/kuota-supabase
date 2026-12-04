# Kuota Supabase (Backend)

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg?style=flat-square)](./LICENSE)
[![Web App](https://img.shields.io/badge/Web-kuota.valkery.com.ar-10B981?style=flat-square)](https://kuota.valkery.com.ar)

Backend PostgreSQL, Row Level Security (RLS), funciones/triggers, Edge Functions (Deno) y pruebas de seguridad pgTAP para el ecosistema **Kuota**.

## Ecosistema Kuota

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

## Comandos principales

```bash
npx supabase db push --remote --yes
npx supabase functions deploy invite-space-member --yes
npx supabase functions deploy export-user-data --yes
npx supabase functions deploy delete-user-account --yes
```

## Licencia

Distribuido bajo licencia [MIT](./LICENSE).
