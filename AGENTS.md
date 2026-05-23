# Repository Guidelines

## Project Structure & Module Organization
- Monorepo with npm workspaces under `apps/*`.
- API (NestJS + TypeScript): `apps/api/src` (domain/application/infrastructure by feature: e.g., `skus/`, `jobs/`, `returns/`). Public assets: `apps/api/public`. E2E tests: `apps/api/test`.
- Web (React + Vite + TypeScript): `apps/web/src` (pages/components under `src/pages/*`). Static assets: `apps/web/public`.
- Docs and ops notes: `docs/`, root `README.md`.

## Build, Test, and Development Commands
- Run both apps in dev: `npm run dev`
- Build all: `npm run build` (or per app: `npm run build:api`, `npm run build:web`)
- Start API (prod build): `npm run start:api`; Start Web: `npm run start:web`
- Lint all: `npm run lint` (or `lint:api`, `lint:web`)
- API tests: `npm run test:api` (E2E config in `apps/api/test/jest-e2e.json`)

Requirements: Node >= 18, npm >= 10. Install deps once at root: `npm install`.

## Coding Style & Naming Conventions
- TypeScript everywhere; 2-space indent, no semicolons on web (see `apps/web/.prettierrc`).
- ESLint + Prettier enforced: `apps/api/eslint.config.mjs`, `apps/web/eslint.config.js`.
- API files use kebab-case: `*.service.ts`, `*.module.ts`, `*.controller.ts`. Classes/DTOs in PascalCase.
- React components/pages in PascalCase (e.g., `OrderDetails.tsx`). Keep one component per file.

## Testing Guidelines
- API: Jest E2E under `apps/api/test`. Name specs `*.e2e-spec.ts`. Run with `npm run test:api`.
- Web: add tests colocated with source as `*.test.tsx` when introducing new UI logic.
- Aim for focused, deterministic tests; prefer DI/mocks for external services.

## Commit & Pull Request Guidelines
- Use Conventional Commits: `feat(scope): …`, `fix(scope): …`, `refactor(scope): …`, `chore(ci): …`.
- PRs must include: clear description, linked issues (`Closes #123`), screenshots/GIFs for UI, and notes on testing/rollback.
- Keep PRs small and feature-scoped; update docs when behavior changes.

## Security & Configuration Tips
- Do not commit secrets. Use environment files (`apps/web/.env.*`) and API config in `apps/api/src/config/*`.
- Validate inputs with `class-validator`; prefer parameterized queries via TypeORM.


<claude-mem-context>
# Memory Context

# [wg-order-processor_refactor] recent context, 2026-05-23 6:16pm EDT

No previous sessions found.
</claude-mem-context>