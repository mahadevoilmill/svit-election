# Phase 2 Rollback Test Report

Date: 2026-12-17

## Status Summary

| Status | Count |
|---|---:|
| Passed | 7 |
| Failed | 0 |
| Not Tested | 0 |
| Blocked | 0 |

## Separate Disposable PostgreSQL 16 Test

The rollback was tested in a separate `postgres:16-alpine` database.

1. Applied migrations `001` through `007`.
2. Executed `20261217_999_phase2_rollback.sql`.
3. Migration output contained no trigger dependency errors.
4. All Phase 2 tables were dropped.

After rollback:

| Object/legacy table | Count |
|---|---:|
| Remaining public tables | 6 |
| `users` | 1 |
| `voters` | 1 |
| `votes` | 1 |
| `ballots` | 1 |
| `candidates` | 1 |
| `schema_migrations` | 1 |

The remaining public tables are the legacy fixture tables plus the two PostgreSQL/auth-support tables used to make the disposable database Supabase-compatible.

## Corrected Rollback Execution

- Both ballot triggers were dropped before their trigger functions.
- Both counting triggers were dropped before their counting functions.
- No trigger dependency errors occurred.
- No legacy or historical migration row was deleted.
