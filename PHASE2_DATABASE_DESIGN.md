# Phase 2 Database Design and Security Foundation

Date: 2026-12-17
Baseline: `945123d`
Backup branch: `phase1-audit-20261217`
Status: **Review only - migrations prepared, not applied**

## 1. Proposed Architecture

Phase 2 adds a separate, additive schema for Trust election operations while retaining all existing legacy tables and records.

### Core domains

1. **Organization and configuration**
   - `organization_settings`
   - `dynamic_config`
2. **Election lifecycle**
   - `elections`
   - `election_schedules`
   - `member_eligibility`
3. **Documents**
   - `document_types`
   - `member_documents`
   - `document_verification_history`
4. **Candidates**
   - `candidate_categories`
   - `candidate_election_roster`
5. **Voting**
   - `voting_entitlements`
   - `anonymous_ballots`
   - `anonymous_ballot_selections`
   - `offline_polling_devices`
   - `offline_voting_records`
6. **Counting**
   - `counting_villages`
   - `counting_tables`
   - `ballot_serial_ranges`
   - `counting_batches`
   - `counting_entries`
   - `invalid_ballot_records`
   - `counting_verifications`
   - `counting_approvals`
   - `counting_change_history`
7. **Results**
   - `tie_management`
   - `result_publications`
8. **Security and audit**
   - `app_user_roles`
   - `app_role_permissions`
   - `app_auth_accounts`
   - `audit_logs`

Legacy identity linking is intentionally explicit:

- `legacy_member_table` identifies `voters` or `votes`.
- `legacy_member_id` stores the legacy member/SR reference as text.
- `legacy_candidate_id` stores the existing candidate ID as bigint.

No historical record is rewritten or merged automatically.

## 2. Entity Relationship Diagram

```mermaid
erDiagram
  ELECTIONS ||--o{ ELECTION_SCHEDULES : has
  ELECTIONS ||--o{ MEMBER_ELIGIBILITY : evaluates
  ELECTIONS ||--o{ CANDIDATE_ELECTION_ROSTER : registers
  CANDIDATE_CATEGORIES ||--o{ CANDIDATE_ELECTION_ROSTER : categorizes
  ELECTIONS ||--o{ VOTING_ENTITLEMENTS : grants
  ELECTIONS ||--o{ ANONYMOUS_BALLOTS : receives
  ANONYMOUS_BALLOTS ||--o{ ANONYMOUS_BALLOT_SELECTIONS : contains
  VOTING_ENTITLEMENTS o|--|| OFFLINE_POLLING_DEVICES : uses
  VOTING_ENTITLEMENTS ||--o{ OFFLINE_VOTING_RECORDS : tracks
  OFFLINE_POLLING_DEVICES ||--o{ OFFLINE_VOTING_RECORDS : creates
  ELECTIONS ||--o{ COUNTING_VILLAGES : defines
  COUNTING_VILLAGES ||--o{ COUNTING_TABLES : contains
  ELECTIONS ||--o{ BALLOT_SERIAL_RANGES : defines
  ELECTIONS ||--o{ COUNTING_BATCHES : contains
  COUNTING_BATCHES ||--o{ COUNTING_ENTRIES : records
  COUNTING_BATCHES ||--o{ INVALID_BALLOT_RECORDS : rejects
  COUNTING_BATCHES ||--o{ COUNTING_VERIFICATIONS : verifies
  COUNTING_BATCHES ||--o{ COUNTING_APPROVALS : approves
  COUNTING_BATCHES ||--o{ COUNTING_CHANGE_HISTORY : changes
  ELECTIONS ||--o{ TIE_MANAGEMENT : manages
  ELECTIONS ||--|| RESULT_PUBLICATIONS : publishes
  AUTH_USERS ||--o{ APP_USER_ROLES : assigned
```

## 3. Incremental Migration Files

| File | Purpose | State |
|---|---|---|
| `migrations/20261217_001_phase2_foundation.sql` | Additive organization, election, member, document, candidate, entitlement, offline, counting, result, role and audit tables | Prepared |
| `migrations/20261217_002_phase2_voting_validation.sql` | Submission function, vote limits, distinct candidates, immutability and audit | Prepared |
| `migrations/20261217_003_phase2_rls.sql` | RLS foundation and public-read/secret-ballot restrictions | Prepared |
| `migrations/20261217_004_phase2_legacy_password_migration.sql` | Password migration tracking and legacy username inventory | Prepared |
| `migrations/20261217_999_phase2_rollback.sql` | Authorized rollback of only Phase 2 objects | Prepared |

No historical migration file was edited.

## 4. Authentication Migration Plan

The existing login system is preserved until replacement is verified.

1. Inventory the existing `users.username` records into `app_auth_accounts`.
2. Create equivalent Supabase Auth identities or a future password-hasher migration outside this file.
3. Link only the successful account in `app_auth_accounts.auth_user_id`.
4. Issue reset/invite links; never copy or decrypt legacy plain-text passwords.
5. Verify password reset, session expiry, MFA enrollment and logout.
6. Test existing API access using a Supabase session or signed backend session.
7. Add server-side role resolution.
8. Switch login only after an explicit cutover approval.
9. Retain legacy login as a fallback only for accounts not yet migrated.
10. Disable legacy password comparison after migration verification.

Supabase Auth is the preferred target. Existing passwords must not be stored in a password column or plain-text migration table.

## 5. Session and API Authorization

Approved target:

- Signed Supabase Auth session or signed backend session.
- Server validates the session signature and resolved role.
- `X-Username` must not grant authorization.
- Legacy username can remain only for backward compatibility during migration.
- Sensitive mutations require explicit permissions and service-role operations after authorization.

## 6. Role-Permission Matrix

| Permission | Super Admin | Trust Admin | Election Committee | Election Officer | Polling Officer | Counting Operator | Counting Supervisor | Result Approver | Member/Voter |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Organization/configuration | Yes | Yes | No | Limited | No | No | No | No | No |
| Election schedule | Yes | Yes | Review | Yes | Read | No | No | Review | Read |
| Member eligibility | Yes | Yes | Review | Yes | Read | No | No | No | Self |
| Documents | Yes | Yes | Review | Verify | Read | No | No | No | Own |
| Candidate approval | Yes | Yes | Review | Yes | Read | No | No | No | Read |
| Online voting | System | No | No | No | No | No | No | No | Yes |
| Offline authorization | Yes | Yes | Review | Yes | Yes | No | No | No | No |
| Offline reconciliation | Yes | Yes | Review | Yes | Limited | No | No | No | No |
| Counting draft | Yes | Limited | Review | Limited | No | Yes | Read | Read | No |
| Counting verification | Yes | Yes | Review | Review | No | No | Yes | Read | No |
| Counting final approval | Yes | Yes | No | No | No | No | No | Yes | No |
| Tie decision | Yes | Yes | Yes | No | No | No | No | Review | No |
| Result approval/publish | Yes | Yes | Review | No | No | No | No | Yes | No |
| Public result | Published only | Published only | Published only | Published only | Published only | Published only | Published only | Published only | Published only |

Permissions are stored in `app_role_permissions` and remain configurable; the matrix is the policy baseline.

## 7. Ballot Secrecy Architecture

The voter entitlement and ballot record domains are deliberately separate:

- `voting_entitlements` contains election/member identity, voting status, method and device.
- `anonymous_ballots` contains only election ID, validity, timestamp and immutability state.
- `anonymous_ballot_selections` contains only ballot ID and candidate reference.

The new submission function:

- Locks one entitlement row.
- Rejects missing, cancelled or already submitted entitlements.
- Accepts exactly 17 distinct candidates.
- Requires exactly 15 approved male and 2 approved female roster entries.
- Inserts no member identity or username into an anonymous ballot.
- Updates the separate entitlement as submitted.
- Prevents updates/deletes after submission.
- Uses one PostgreSQL transaction.

Direct anonymous ballot access is revoked from `anon` and `authenticated`; no RLS policy grants those roles individual choices. Only the service role has direct access, and application APIs must expose only approved aggregates or published results.

Offline reconciliation must link entitlement to anonymous ballot in `offline_voting_records`; that table is sensitive and must not be exposed to public or result APIs.

## 8. Existing Data Preservation and Mapping

### Existing-to-new mapping

| Existing data | New field or treatment |
|---|---|
| `users.username` | `app_auth_accounts.legacy_username` and future `auth.users` mapping |
| `users.password` | Must remain legacy until migrated; never copied to an approved migration table |
| `voters.id/member_id/sr_number` | `member_eligibility`, `member_documents` and `voting_entitlements` legacy references |
| `votes.id/member_id/sr_number` | Legacy member fallback/candidate vote counters; new entitlements reference only after explicit mapping |
| `candidates.id/sr_number` | `candidate_election_roster.legacy_candidate_id` |
| `ballots.id/sr_numbers/entered_by` | Historical legacy data only; do not convert into new anonymous ballots automatically |
| `ballot_entry_log` | Historical audit context; identity associations remain historical and excluded from the anonymous model |
| `candidate_logos` | Existing asset remains unchanged |

### Historical review

Existing ballots must not be converted automatically because their anonymity cannot be verified. Records where:

- a ballot can be linked to a voter,
- `entered_by` exists,
- candidate selections may reveal identity,
- no election is identified,
- or duplicate-vote reconciliation is unresolved

must remain under manual review.

## 9. RLS and API Compatibility

### Existing tables

No existing table is recreated or dropped. Existing setup scripts that disable RLS remain historical and are not modified in this migration. They are not assumed to be compatible with newly added policies. A later, approved compatibility phase must define policies and backend service-role behavior before RLS is enabled on legacy tables.

### Backend compatibility

Existing Express routes continue during the foundation stage:

- `/login`, `/register`, `/reset-password`
- `/users`, `/users/:id`
- `/voters-list`
- `/candidates`
- `/ballots`
- `/election-results`
- `/vote-stats`
- `/cast-votes`

No route changes are included in Phase 2. The migration must be applied only after a staging database copy is used to verify hydration and writes.

### Public APIs

No individual ballot choices are exposed. Only approved result snapshots may become public. The public result policy is constrained to `publication_status = 'published'`.

## 10. Migration Validation Queries

Run after applying migrations in staging:

```sql
SELECT table_name
FROM information_schema.tables
WHERE table_schema = 'public'
  AND table_name IN (
    'organization_settings','elections','member_eligibility','document_types',
    'member_documents','candidate_categories','candidate_election_roster',
    'voting_entitlements','anonymous_ballots','anonymous_ballot_selections',
    'offline_polling_devices','offline_voting_records','counting_villages',
    'counting_tables','ballot_serial_ranges','counting_batches','counting_entries',
    'invalid_ballot_records','counting_verifications','counting_approvals',
    'tie_management','result_publications','audit_logs','app_auth_accounts'
  )
ORDER BY table_name;
```

```sql
SELECT count(*) AS voters_before_and_after
FROM public.voters;
SELECT count(*) AS candidates_before_and_after
FROM public.candidates;
SELECT count(*) AS ballots_before_and_after
FROM public.ballots;
SELECT count(*) AS users_before_and_after
FROM public.users;
SELECT count(*) AS votes_before_and_after
FROM public.votes;
```

```sql
SELECT code, voting_limit
FROM public.candidate_categories
WHERE code IN ('male','female')
ORDER BY code;
```

```sql
SELECT ent.id AS entitlement_id,
       ent.legacy_member_id,
       ent.voting_status,
       ent.submission_status
FROM public.voting_entitlements ent
LIMIT 20;
```

```sql
SELECT count(*) AS anonymous_ballots_without_member_columns
FROM information_schema.columns
WHERE table_schema = 'public'
  AND table_name = 'anonymous_ballots'
  AND column_name IN ('member_id','legacy_member_id','username','entered_by','auth_user_id');
```

## 11. Rollback Plan

Before applying:

1. Back up the Supabase database or take a point-in-time restore snapshot.
2. Export counts of legacy tables.
3. Apply migrations to staging first.
4. Run validation and API compatibility tests.
5. Approve an explicit production deployment window.
6. Execute migrations in number order.

Rollback:

1. Stop writes to new Phase 2 tables.
2. Run `migrations/20261217_999_phase2_rollback.sql`.
3. Verify legacy table counts are unchanged.
4. Restore from database snapshot if data or constraints indicate a broader issue.

The rollback file removes only Phase 2 objects and does not delete legacy records.

## 12. Test Matrix

Required after explicit migration approval:

- Existing login and reset password.
- Existing user and role management.
- Existing member/candidate import and editing.
- Existing historical ballot list and results.
- Build/type check.
- Male-only, female-only and mixed 17-candidate validation.
- Duplicate candidate rejection.
- 14 male + 2 female rejection.
- 15 male + 1 female rejection.
- NOTA candidate rejection.
- Entitlement double-submission rejection.
- Anonymous ballot update/delete rejection.
- RLS direct access denial for `anon` and `authenticated`.
- API aggregate-only result checks.
- Offline duplicate/reconciliation behavior in a later implementation phase.
- Legacy table row-count preservation.
