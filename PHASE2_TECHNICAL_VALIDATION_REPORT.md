# Phase 2 Final Technical Validation and Security Review

Date: 2026-12-17
Branch: `phase1-audit-20261217`
Status: **Review complete; no migration or live database change**

## 1. SQL File-wise Review

### `migrations/20261217_001_phase2_foundation.sql`

- All 29 Phase 2 tables passed PostgreSQL 16 parsing and creation in a disposable database.
- Foreign-key, unique, check and index declarations parsed successfully.
- The migration is additive and does not contain `DROP TABLE`, `DELETE`, `TRUNCATE` or legacy-table recreation for existing records.
- Foreign key `voting_entitlements.authorized_device_id` is added after both required tables exist.
- Live Supabase role `auth.users` was represented with an isolated `auth.users` stub.
- Live Supabase roles were represented with disposable `anon`, `authenticated` and `service_role` roles.
- The migration assumes `pgcrypto` is available and creates it with `CREATE EXTENSION IF NOT EXISTS`.
- `organization_settings.timezone`, election, schedule and seat constraints passed.

Risk:

- `elections.starts_at/ends_at` has no database check ensuring both are populated or ordered.
- Seat limits permit values other than approved 15/2. The voting function separately requires the 15/2 category counts, but `elections.male_seat_limit`/`female_seat_limit` are not used to enforce the submission rules.
- Counting tables lack JSON, range and row-total consistency constraints.

### `migrations/20261217_002_phase2_voting_validation.sql`

- Parsed and executed successfully in PostgreSQL 16.
- Valid 15-male/2-female test completed: 17 selections inserted and entitlement changed to `submitted`.
- Duplicate submission was rejected.
- Submitted ballot update was rejected by trigger.
- No NOTA data is inserted because the function validates only approved candidate roster entries.
- The function is a single PL/pgSQL transaction and locks the entitlement row with `FOR UPDATE`.
- `SECURITY DEFINER` uses `SET search_path = public, pg_temp`.
- EXECUTE is revoked from `PUBLIC` and `anon`, while `authenticated` and `service_role` retain access.

Risks:

- An authenticated caller can submit for `offline` without device or polling authorization checks.
- The function does not verify election status or active schedule windows.
- In `auth.uid() IS NULL` contexts, entitlement ownership cannot be verified. A direct RPC caller must be an authenticated role in Supabase, but server-side service-role calls also need explicit entitlement validation.
- `array_length(p_candidate_ids,1) <> v_distinct_count` detects duplicates and cardinality mismatch.
- The function currently returns the anonymous ballot UUID, which is not member identity but may become sensitive if correlated externally.

### `migrations/20261217_003_phase2_rls.sql`

- Parsed and executed successfully with disposable Supabase roles.
- RLS was enabled on all new Phase 2 tables.
- Direct anonymous-ballot table access was revoked from `anon` and `authenticated`.
- Public result publication, election catalog and organization policies are explicit.
- Most administrative and counting tables have RLS enabled with no public/authenticated policy. This denies direct authenticated access except service APIs or future explicit policies, which is safe but not immediately compatible until API roles are implemented.
- Legacy tables were not altered.

Risk:

- `has_app_role` only matches `auth_user_id`; legacy username role records do not resolve through this helper.
- `app_user_roles` itself permits only self-read for authenticated users, so Super Admin/Trust Admin direct role management is not defined.
- The migration is a foundation and not a complete operational policy set.

### `migrations/20261217_004_phase2_legacy_password_migration.sql`

- Parsed and executed successfully.
- The migration inventories only legacy usernames when `public.users` exists.
- It stores no password or password hash.
- Existing authentication and password reset behavior are not modified.
- RLS is enabled and account self-read is limited to the mapped auth UID.

Risk:

- Legacy role and login fallback remain unverified until Supabase Auth or a secure backend session replacement is tested.

### `migrations/20261217_999_phase2_rollback.sql`

- The SQL file is structurally scoped to new Phase 2 objects only.
- It does not name `users`, `voters`, `votes`, `ballots`, `candidates`, or historical migration objects.
- Disposable PostgreSQL testing showed a dependency failure:
  - rollback attempts to drop `prevent_anonymous_ballot_changes()` and `prevent_submitted_ballot_selection_changes()` before dropping their triggers.
  - PostgreSQL 16 returned `cannot drop function ... because other objects depend on it`.
- Because rollback stopped at the first trigger-dependent function, it did not reach legacy or Phase 2 table removal.

This file requires correction before use. It was not corrected or executed against live data.

## 2. Identified SQL and Security Risks

| Severity | Finding | Evidence | Recommended Review Action |
|---|---|---|---|
| HIGH | Voting schedule and election status are not checked | Submission function validates only entitlement and candidates | Add election and active schedule checks |
| HIGH | Offline submission has no device/polling authorization | Function accepts `offline` unconditionally | Require active assigned device and offline authorization record |
| MEDIUM | Counting totals and ranges are weakly constrained | JSON object and independent `row_total` only | Validate JSON values, serial ranges and candidate roster |
| MEDIUM | Counting status transitions are not enforced | Status checks allow direct transitions | Add state-transition functions/triggers |
| MEDIUM | Rollback drops trigger functions too early | Disposable PostgreSQL dependency failure | Drop triggers before trigger functions |
| MEDIUM | Legacy role helper does not cover legacy username rows | `has_app_role` only checks `auth_user_id` | Add verified migration binding/server-side role resolution |
| LOW | Election date fields are not internally ordered | No constraint on `starts_at/ends_at` | Add ordered nullable constraint |
| LOW | Public organization settings are fully public | No sensitive field is currently declared | Reconfirm branding/configuration contains no private data |

## 3. PostgreSQL Validation Results

Environment:

- Local Docker daemon available.
- Disposable PostgreSQL 16 Alpine container.
- Supabase `auth.users` and `auth.uid()` stubs.
- Disposable `anon`, `authenticated`, and `service_role` roles.
- No live Supabase connection used.
- No live migration executed.

Validated:

- Foundation migration created all 29 Phase 2 tables.
- Candidate category seed created Male limit 15 and Female limit 2.
- Role permission seed created 21 rows.
- Voting migration parsed and installed all triggers/functions.
- RLS migration parsed and installed 29 RLS-enabled tables/policies.
- Legacy password migration parsed and executed.
- Valid submission test passed.
- 17-selection submission passed.
- Duplicate/repeated entitlement submission rejected.
- Submitted ballot update rejected.
- Rollback test reproduced trigger dependency failure.

No live row-count, live schema or live RLS test was available.

## 4. Ballot Secrecy Review

Confirmed:

- `anonymous_ballots` has no member ID, username, auth UID or voter identifier column.
- `anonymous_ballot_selections` contains only ballot UUID and legacy candidate ID.
- Direct `anon`/`authenticated` access to both anonymous tables is revoked.
- Audit log submission entry stores only election UUID, action, ballot UUID and voting method.
- Service-role access remains backend-only and must not be exposed to frontend code.
- The submission function returns only the anonymous ballot UUID.
- Admin and Polling Officer roles receive no direct RLS read policy for individual selections.

Risks:

- Adding future API joins must avoid exposing entitlement-to-ballot mappings.
- `offline_voting_records` contains entitlement and ballot UUID and must remain restricted.
- Service-role backend endpoints must not log function input arrays or entitlement IDs.
- Existing legacy `ballot_entry_log.entered_by` must never be copied into the new anonymous ballot tables.

## 5. RLS Role-wise Access Matrix

| Role | Organization/config | Elections/schedules | Members/docs | Candidates | Entitlements | Individual ballots | Counting | Results |
|---|---|---|---|---|---|---|---|---|
| Super Admin | Service API only | Service API only | Service API only | Service API only | Service API only | No direct access | Service API only | Service API/publish |
| Trust Admin | Service API only | Service API only | Service API only | Service API only | Service API only | No direct access | Approve only | Approve/publish |
| Election Committee | Public/read only unless policy | Read/review | Eligibility review | Candidate review | No direct access | No direct access | Review | Tie decision/read |
| Election Officer | Read/no public configuration | Manage via API | Manage/verify | Manage/approve | Eligibility/authorization via API | No direct access | Limited | No publish |
| Polling Officer | Read | Read schedule | Read assigned list | Read | Offline authorization only | No direct access | No access | No access |
| Counting Operator | Read | Read | No access | Read | No access | No direct access | Draft/submit | Read aggregated only |
| Counting Supervisor | Read | Read | No access | Read | No access | No direct access | Verify | Read aggregated only |
| Result Approver | Read | Read | No access | Read | No access | No direct access | Read/approval | Approve/publish |
| Member/Voter | Public | Public schedule | Own self-read | Approved public roster | Own entitlement | No direct read/write except RPC | No access | Public aggregate/published |
| Anonymous public user | Public organization/elections | Public schedule/election | No access | No approved roster policy: roster policy is authenticated only | No access | No access | No access | Published snapshot only |

The matrix is a review target; these operational policies are not yet fully implemented and must be added only after authenticated API testing.

## 6. Voting Validation Review

Validated:

- Exactly 17 distinct IDs are required.
- 15 male category entries are required.
- 2 female category entries are required.
- Duplicate IDs are rejected.
- NOTA is not accepted because no roster entry will validate under male/female categories.
- Entitlement uniqueness is defined per election and legacy member reference.
- Submission is locked with `FOR UPDATE`.
- The ballot and selections are inserted before the entitlement is changed to submitted.
- Submitted ballot and selections are immutable by triggers.

Additional required controls:

- Election status and schedule.
- Online/offline device authorization.
- One authenticated identity per entitlement after migration.
- Candidate `election_id` and `approved` status consistency.
- Race-safe exactly-once transaction behavior was confirmed for duplicate status, with lock.

## 7. Authentication Migration Risks

- Existing passwords remain in the legacy `users.password` column until a separate approved migration.
- Plain-text legacy values must not be copied into `app_auth_accounts`.
- Supabase Auth migration should use invite/reset flows and require new credentials.
- Legacy username fallback must verify ownership and never use `X-Username` as authorization.
- Session expiration, MFA and logout require application tests in a later phase.
- RLS role binding must use `auth.uid()` only after a legacy-to-auth identity mapping is verified.

## 8. Legacy Compatibility

No existing application module or Express route was changed.

The following remain unchanged:

- `users`
- `voters`
- `votes`
- `ballots`
- `candidates`
- `candidate_logos`
- `user_roles`
- `user_pages`
- `ballot_entry_log`
- Historical migration files

Legacy RLS remains unchanged. No restrictive legacy RLS was enabled.

## 9. Rollback Safety Report

The rollback file's object scope excludes legacy tables, but the file is not currently executable without correction because of trigger dependencies.

Objects it is intended to remove:

- `app_auth_accounts`
- Audit and role tables
- Result, tie and counting tables
- Invalid ballots, ballot ranges, villages and devices
- Offline and online vote entitlement/ballot objects
- Candidate roster/category tables
- Eligibility/document tables
- Election/schedule/configuration tables
- The three Phase 2 functions

It does not drop:

- `users`
- `voters`
- `votes`
- `ballots`
- `candidates`
- candidate logos
- role/page legacy tables
- ballot entry log
- historical migration records

## 10. Final Migration Execution Checklist

Do not execute until explicit approval.

1. Correct rollback trigger/function drop order.
2. Add election status/schedule checks.
3. Add offline device authorization checks.
4. Complete election seat/range and counting integrity constraints.
5. Define complete role RLS policies or confirm service-role API-only access.
6. Define legacy Supabase Auth cutover, session and MFA testing.
7. Take a Supabase backup/PITR baseline.
8. Record row counts for legacy tables.
9. Apply migration 001 to staging.
10. Apply migration 002 to staging.
11. Apply migration 003 to staging.
12. Apply migration 004 to staging.
13. Test existing login/member/candidate/ballot/result APIs.
14. Test anonymous table denial for `anon` and `authenticated`.
15. Test valid and invalid 17-candidate submissions.
16. Test no-NOTA and duplicate prevention.
17. Verify legacy row counts unchanged.
18. Execute rollback only in a disposable/staging environment after correction.
19. Obtain explicit production approval.

## 11. Highest-Severity Follow-up Corrections

The selected HIGH findings were addressed with an additive corrected migration:

- `migrations/20261217_005_phase2_voting_validation_corrections.sql`

This file replaces the submission function only and leaves all original migration files unchanged. It adds:

- Election status and voting-window enforcement.
- Active `election_schedules` or election start/end window validation.
- Offline active-device validation.
- Offline entitlement reconciliation-record validation.
- Online rejection when an offline device is assigned.

No live database or Supabase migration was performed.

## 12. Remaining Corrections and Staging Readiness

Additional review migrations prepared:

- `migrations/20261217_006_phase2_database_constraints.sql`
- `migrations/20261217_007_phase2_role_rls_policies.sql`
- `migrations/20261217_999_phase2_rollback.sql` corrected

### Corrected constraint coverage

- Election start/end order and both-or-neither dates.
- Approved seat limits fixed at 15 male and 2 female.
- Ballot serial ranges require a non-negative start and ordered end.
- Invalid-ballot reasons reject empty or whitespace-only values.
- Counting serial keys must contain digits only.
- Counting values must be non-negative integers.
- Candidate row totals must equal the sum of serialized ballot values.
- Counting entries must reference an approved candidate for the batch election.
- Counting entries must remain within the batch serial range.
- Counting batches reject invalid status transitions and cannot change after lock.
- Invalid-ballot records cannot be added to locked batches.

### Complete migration order

1. `20261217_001_phase2_foundation.sql`
2. `20261217_002_phase2_voting_validation.sql`
3. `20261217_003_phase2_rls.sql`
4. `20261217_004_phase2_legacy_password_migration.sql`
5. `20261217_005_phase2_voting_validation_corrections.sql`
6. `20261217_006_phase2_database_constraints.sql`
7. `20261217_007_phase2_role_rls_policies.sql`
8. `20261217_999_phase2_rollback.sql` only for authorized rollback

### Final RLS test matrix

| Role | Individual ballot selections | Counting records | Published results | Sensitive admin tables |
|---|---|---|---|---|
| Super Admin | No direct policy/revoke | Authorized service/API | Approved API access | Authorized role policy |
| Trust Admin | No direct policy/revoke | Approve/review via API | Approve/publish | Authorized role policy |
| Election Committee | No direct policy/revoke | Review aggregate | Review/tie | Limited role policy |
| Election Officer | No direct policy/revoke | Limited read | No publish | Authorized role policy |
| Polling Officer | No direct policy/revoke | No counting access | No access | Offline-only policy |
| Counting Operator | No direct policy/revoke | Draft/submit | No publish | Counting policy |
| Counting Supervisor | No direct policy/revoke | Verify | Aggregate read | Counting policy |
| Result Approver | No direct policy/revoke | Approval/read | Approve/publish | Result policy |
| Member/Voter | Submission RPC only | No access | Published public only | Own entitlement policy |
| Anonymous public | No access | No access | Published snapshot only | No access |

`has_app_role` remains dependent on verified `auth.uid()` role bindings. Legacy username rows are not trusted directly until migration to Supabase Auth or an equivalent verified session is completed.
