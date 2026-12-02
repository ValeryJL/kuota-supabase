# gastos-supabase

Backend en **Supabase** (PostgreSQL, Auth, Row Level Security, Views y Edge Functions) para la gestión de gastos, tarjetas de crédito, cuotas, planificación de pagos por fecha de cobro y cálculo de sueldo por horas.

## GitHub Secrets requeridos
Configurar en **Settings → Secrets and variables → Actions** (y en el Environment `production`):
- `SUPABASE_ACCESS_TOKEN`: Personal Access Token de Supabase.
- `SUPABASE_PROJECT_REF`: ID del proyecto en Supabase Cloud.
- `SUPABASE_DB_PASSWORD`: Contraseña de la base PostgreSQL.

## Controles ISO/IEC 27001 y 27701
- **Aislamiento estricto**: RLS habilitado en todas las tablas (`auth.uid() = user_id`), verificado automáticamente por `pgTAP` en CI.
- **Auditoría**: tabla `audit_logs` append-only sin permisos de modificación/borrado desde clientes.
- **Derechos ARCO / Portabilidad y Borrado**: Edge Functions `export-user-data` y `delete-user-account`.
