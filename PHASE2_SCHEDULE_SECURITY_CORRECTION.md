# Phase 2 Schedule Security Correction

Date: 2026-12-17

## Status

Passed - strict schedule enforcement implemented and tested in disposable PostgreSQL 16.

## Modified Migration

- `migrations/20261217_005_phase2_voting_validation_corrections.sql`

No legacy migration or legacy data file was modified.

## Correction

The replacement `public.submit_anonymous_ballot` function now enforces:

- Election status is `voting`.
- Both election start and end timestamps are present and valid.
- The configured organization timezone exists and is used consistently.
- Current time is within the election's outer start/end boundary.
- At least one applicable schedule exists for the election and voting method.
- Applicable schedule types are: `voting`, `online`/`offline`, or `voting_online`/`voting_offline`.
- Applicable schedules are row-locked with `FOR UPDATE`.
- At least one applicable schedule is active.
- Exactly one applicable active schedule is currently open.
- An active schedule cannot start before or end after the election boundary.
- Multiple schedules are accepted only if exactly one applicable active schedule is currently open.

Election and schedule rows are locked before entitlement lookup and ballot insertion. This prevents deactivation or modification of the locked schedule from racing ahead of an in-flight submission.

Existing safeguards remain:

- Exactly 15 Male + 2 Female candidates.
- Approved candidate roster membership.
- Duplicate and duplicate-entitlement rejection.
- Entitlement auth-user ownership check.
- Online/offline device authorization.
- Anonymous ballot immutability.
- Submitted selection immutability.

## No Live Database Change

No Supabase, staging or production database was accessed or modified.
