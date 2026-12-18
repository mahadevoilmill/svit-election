# Phase 1 Audit Report

Date: 2026-12-17
Repository: `mahadevoilmill/svit-election`
Branch: `phase1-audit-20261217`
Baseline commit: `945123d`

## 1. Backup and Preservation

- Repository started on a clean `main` branch.
- Created and switched to backup branch `phase1-audit-20261217`.
- Baseline commit is `945123d`.
- The existing working tree remained unchanged by the audit and baseline build.
- No existing database records or migration history were changed.
- No excluded implementation file was inspected or modified.

## 2. Architecture

The project is an Express 4 backend with a React 18/Vite frontend and Supabase PostgreSQL storage. It is also structured for Vercel serverless deployment.

- Backend entry point: `server.js`
- Serverless wrapper: `api/index.js`
- Frontend entry point: `frontend/src/main.jsx`
- Frontend root: `frontend/src/App.jsx`
- Static deployment output: `public/`
- Supabase integration: service-role or configured public-key environment variables
- Spreadsheet support: `xlsx`
- File uploads: `multer`
- Storage bucket: `election-assets`

## 3. Existing Frontend Modules

| Page/module | File | Existing functionality |
|---|---|---|
| Login | `frontend/src/components/Login.jsx` | Username/password login |
| Reset password | `frontend/src/components/ResetPassword.jsx` | Direct password reset flow |
| Dashboard | `frontend/src/components/Dashboard.jsx` | Voter selection, candidate selection, NOTA, manual ballot entry |
| Results | `frontend/src/components/Results.jsx` | Candidate totals, online/offline/unknown ballot totals, result reset |
| Manual vote/counting | `frontend/src/components/ManualVote.jsx` | Manual ballot modes, batch entry, random/grid entry, vote editing |
| Candidates | `frontend/src/components/Candidates.jsx` | Candidate registration, editing, logo/photo handling, ordering |
| Voter/member list | `frontend/src/components/VoterList.jsx` | Search/filter, create/edit/cancel/restore, import/export, duplicate handling, photos |
| User management | `frontend/src/components/UserManagement.jsx` | Create/edit/delete users, assign roles/pages |
| Navigation/theme | `frontend/src/components/Navbar.jsx` | Role-aware navigation and configurable background color |
| Application shell | `frontend/src/App.jsx` | Session storage, tab routing, page authorization |

## 4. Existing Backend Routes

Major route groups in `server.js`:

- Authentication: `/login`, `/register`, `/reset-password`
- User administration: `/users`, `/users/:id`
- Excel import/export: `/upload-excel`, `/member-template`, `/voter-template`
- Member/voter management: `/voters-list` and related create, edit, delete, cancel, restore, duplicate and bulk routes
- Assets: `/upload-logo`, `/upload-voter-photo`, `/upload-voter-photos-bulk`, `/candidate-logo`
- Candidate management: `/admin/add-to-candidate-list`, `/candidates/:id`
- Ballots: `/ballots`, `/ballots/new-empty`, `/ballots/:id`, `/ballots/:id/batch`
- Voting: `/voters-list/by-sr/vote`, `/voters-list/by-sr/votes`, `/voters-list/by-sr/random-votes`, `/voters-list/by-sr/grid-vote`, `/voters-list/:id/vote`
- Results and counting: `/election-results`, `/vote-stats`, `/cast-votes`, `/vote-calculator`
- Health: `/api/health`

The serverless route wrapper forwards all paths to `server.js` through `api/index.js`.

## 5. Existing Roles and Authorization

The current role model contains:

- `admin`
- `data-entry`
- `member`
- `observer`
- `dashboard`

Authorization is partly enforced in Express middleware using an `X-Username` header, request body or query parameter. User pages are stored in `user_pages`, and role defaults are held in frontend/backend code.

Current constraints:

- Not a complete approved election role model.
- No signed session or bearer token is used.
- Passwords are checked as plain database values.
- Reset-password is not protected by a verified identity or OTP.
- Several mutating/read routes do not use middleware consistently.
- RLS is disabled on key SQL setup scripts.
- Voter entitlement is not separated safely from anonymous ballot selections.

## 6. Database and Data Inventory

Identified Supabase/PostgreSQL tables:

- `users`
- `votes`
- `ballots`
- `voters`
- `candidates`
- `candidate_logos`
- `user_roles`
- `user_pages`
- `ballot_entry_log`

The base SQL definitions and migrations are:

- `CREATE_USERS_TABLE.sql`
- `CREATE_BALLOTS_TABLE.sql`
- `ADD_VOTES_COLUMNS.sql`
- `ADD_EXTRA_COLUMNS.sql`
- `migrations/001_add_ballots_entered_by.sql`
- `migrations/2026_08_07_supabase_store.sql`

The migration preserves existing tables and is incremental for the additions it contains. However, the existing setup scripts explicitly disable RLS for `users` and `ballots`. These policies must be replaced rather than deleting or recreating existing tables.

Supabase environment configuration is present locally; secret values were not displayed or recorded.

## 7. Existing Workflows

- Member/voter records can be managed individually or through Excel.
- Candidate records can be managed and linked to member records.
- Ballots store candidate SR-number selections in `ballots.sr_numbers`.
- `ballots.entered_by` and `ballot_entry_log` distinguish entry context in some flows.
- Candidate vote totals are maintained separately in `votes.total_votes`.
- Existing result screens combine candidate totals and online/offline/unknown ballot counts.
- Manual counting supports several entry modes, including batch, random and grid operations.

## 8. Approved Design Gaps

The existing system does not yet implement the approved full design:

- English/Gujarati member and address fields exist partially, but eligibility and female residence rules are absent.
- Dynamic document types and document verification history are absent.
- Election, schedule and configurable approval workflows are absent.
- Candidate gender/category and category limits are absent.
- Exactly 15 male plus 2 female selections is not currently enforced.
- NOTA is currently present and must be removed in a later approval-controlled implementation phase.
- One-time entitlement is not enforced server-side for a single trusted voter identity.
- OTP/MFA is absent.
- Ballot anonymity and RLS are not implemented.
- Offline authorized-voter, local entitlement, device and reconciliation workflows are absent.
- The Excel workbook counting design is not implemented as a dynamic counting module.
- Counting status, supervisors, final approval, rejection reasons and change history are absent.
- Public result publication and authorized final publication are absent.
- The approved role set is not fully represented.
- Centralized organization, election and notification configuration is absent.

## 9. File-Wise Modification Plan

### Preserve without initial modification

- `frontend/src/components/` existing modules
- `frontend/src/App.jsx`
- `frontend/src/index.css`
- `server.js`
- `api/index.js`
- `public/`
- `CREATE_*`, `ADD_*` and `migrations/*.sql`
- Existing JSON stores and Excel/csv assets
- Existing member, candidate and vote records

### Phase 2 and later candidates for surgical extension

- `server.js`: add authenticated identity, role policy, entitlement, counting and publication APIs
- `frontend/src/App.jsx`: integrate the approved role model and navigation without replacing existing modules
- `frontend/src/components/UserManagement.jsx`: expand approved roles and configurable permissions
- `frontend/src/components/VoterList.jsx`: extend member fields, eligibility metadata and document links
- `frontend/src/components/Candidates.jsx`: add election/category/status/document fields
- `frontend/src/components/Dashboard.jsx`: replace NOTA/manual-voting behavior with approved secret-ballot workflow
- `frontend/src/components/ManualVote.jsx`: convert to approved offline/verification/counting workflow rather than duplicate totals
- `frontend/src/components/Results.jsx`: add approval and public-publication states
- `frontend/src/index.css`: add approved navy/white responsive design tokens
- `migrations/`: add only new incremental migration files; do not edit old migration semantics

New modules should be created only when the existing phase surfaces cannot safely host them. Existing routes and page names must remain available for backward compatibility.

## 10. Baseline Validation

- `npm run build:frontend`: passed.
- Vite transformed 1,480 modules.
- No tracked files changed after the build.
- Supabase environment variables are configured in the local environment, but credentials were not inspected or printed.
- Existing automated test scripts are present, but no package-level test suite is currently configured.

## 11. Risks Requiring Confirmation

1. Plain-text passwords and default credentials exist and must migrate to secure hashing or Supabase Auth.
2. Header-based authorization is not a secure session boundary.
3. RLS is disabled in existing SQL setup.
4. Current `/election-results` and `/cast-votes` expose aggregate and ballot-derived data without approved publication controls.
5. The existing NOTA workflow conflicts with the approved final decision.
6. Existing counting and balloting flows mutate candidate counters and ballots concurrently, creating race and reconciliation risks.
7. Legacy JSON stores duplicate database state and require a documented migration/backward-compatibility strategy.

## 12. Phase 1 Completion

Phase 1 is complete. It includes the existing-project audit, backup branch creation, database/schema inventory and file-wise modification plan. No implementation or major database changes were made.

**Approval is required before Phase 2 database migrations or any architectural change.**
