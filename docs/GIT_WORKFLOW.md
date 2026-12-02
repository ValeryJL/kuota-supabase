# Flujo de Ramas Git (Git Flow Simplificado)

Los 3 repositorios (`kuota-supabase`, `kuota-web`, `kuota-android`) siguen esta estructura de ramas:

- **`main`**: Producción estable. Solo recibe merges desde `dev` (o `hotfix/*`) tras aprobación explícita y CI en verde.
- **`dev`**: Rama de integración continua. Recibe Pull Requests desde ramas `feat/*`.
- **`feat/<nombre-corto>`**: Ramas de funcionalidades específicas (ej. `feat/ui-prototypes`, `feat/auth-supabase`, `feat/payment-split`).

## Regla de Confirmación
Antes de crear o mergear código de una nueva feature hacia `dev` o `main`, se presenta el resumen / prototipo / diff para aprobación del Product Owner.
