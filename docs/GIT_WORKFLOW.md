# Git Branching Workflow (Simplified Git Flow)

All three repositories (`kuota-supabase`, `kuota-web`, `kuota-android`) follow this branch structure:

- **`main`**: Stable production branch. Receives merges from `dev` (or `hotfix/*`) only after an approving review and passing CI checks.
- **`dev`**: Continuous integration branch. Receives Pull Requests from `feat/*` branches and runs the full CI verification suite on pushes and pull requests without deploying to production.
- **`feat/<short-name>`**: Feature-specific branches (e.g., `feat/ui-prototypes`, `feat/auth-supabase`, `feat/payment-split`).

## Confirmation Rule

Before creating or merging code for a new feature into `dev` or `main`, present the summary, prototype, or diff for Product Owner approval.
