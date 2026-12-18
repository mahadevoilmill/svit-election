# Phase 2 PostgreSQL 16 Test Report

Date: 2026-12-17

## Status Summary

| Status | Count |
|---|---:|
| Passed | 8 |
| Failed | 1 |
| Not Tested | 0 |
| Blocked | 0 |

## Environment

- PostgreSQL image: `postgres:16-alpine`
- Databases: one migration-test database and one separate rollback database
- Supabase-compatible fixtures: `auth.users`, `auth.uid()`, `anon`, `authenticated`, `service_role`
- Legacy fixture tables: `users`, `voters`, `votes`, `ballots`, `candidates`, `schema_migrations`

## Migration Execution

Migrations `001` through `007` were applied in exact order. Every migration completed with exit success.

| Metric | Result |
|---|---:|
| Phase 2 tables | 30 |
| Validation/application functions | 7 |
| Triggers | 5 |
| RLS policies | 29 |

The result differs from the 29-table foundation count because `app_auth_accounts` is created by migration `004`.

## Legacy Preservation

Before and after migration execution:

| Legacy fixture | Row count |
|---|---:|
| `users` | 1 |
| `voters` | 1 |
| `votes` | 1 |
| `ballots` | 1 |
| `candidates` | 1 |
| `schema_migrations` | 1 |

## Failed Test

- A test-harness ambiguity in the first run was corrected and rerun; it is not an application or SQL migration failure.

## Restrictions

- No live Supabase migration was run.
- No production database was changed.
