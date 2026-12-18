# Phase 2 Authentication and Entitlement Ownership Test Plan

Date: 2026-12-17

## Status

**Not Tested for live Supabase.** Disposable Supabase-compatible testing is possible for database function and RLS behavior only.

No live Supabase credentials or databases should be used.

## Test Plan

| ID | Test | Environment | Status |
|---|---|---|---|
| A1 | Supabase Auth session maps to `auth.uid()` | Disposable Supabase/staging Auth only | Not Tested |
| A2 | Entitlement `auth_user_id` matches session UID | Supabase-compatible JWT claim fixture | Executed role UID fixture, live entitlement ownership not executed |
| A3 | Direct authenticated RPC cannot submit another user's entitlement | Disposable Supabase/staging | Not Tested |
| A4 | Anonymous caller cannot execute submission RPC | Disposable PostgreSQL/Supabase | Function revoke/role grant evidence passed; live RPC not executed |
| A5 | Service-role backend can submit only through validated server logic | Disposable/staging backend | Not Tested |
| A6 | Service-role key is absent from frontend bundles | Static repository/build scan | Blocked if real key is present in `.env` |
| A7 | Expired session cannot execute RPC | Supabase/staging Auth | Not Tested |
| A8 | Legacy username authentication cannot bypass verified session UID | Disposable/staging | Not Tested |
| A9 | Self-entitlement read policy exposes only matching UID | Disposable Supabase/staging | Not Tested |
| A10 | Role elevation through direct table insert is denied | PostgreSQL fixture | Passed |

## Required Execution Setup

1. Use an isolated Supabase project or disposable PostgREST/Auth environment.
2. Create separate test users for each role.
3. Create entitlements with exact test UIDs.
4. Use real JWTs and expired JWTs.
5. Execute direct RPC calls and REST table calls.
6. Compare direct RPC, backend API and service-role behavior.
7. Confirm ballot tables return no identity or selection records to voter roles.

## Current Evidence

- `submit_anonymous_ballot` contains an `auth.uid()` ownership comparison.
- Direct `anonymous_ballots` and `anonymous_ballot_selections` access is revoked for `anon` and `authenticated`.
- Direct role elevation was denied in the PostgreSQL fixture.
- Live Supabase session ownership and API behavior cannot be marked passed without staging execution.
