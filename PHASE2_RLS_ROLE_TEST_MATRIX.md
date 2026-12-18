# Phase 2 RLS and Role Test Matrix

Date: 2026-12-17

## Status Summary

| Status | Count |
|---|---:|
| Passed | 11 |
| Failed | 2 |
| Not Tested | 10 |
| Blocked | 2 |

## Executed Database Evidence

- 29 RLS policies exist.
- `anon` and `authenticated` have no direct table privileges for ballot selections.
- `anonymous_ballots` also has no direct privileges for `anon` or `authenticated`.
- Direct role elevation insert was denied with `permission denied for table app_user_roles`.
- Legacy username migration does not create passwords or replace legacy authentication.
- All nine application roles resolved through the `auth.uid()`/`app_user_roles` fixture.

## Role Matrix

| Role | Direct Database Policy Surface | Direct API Test | Result |
|---|---|---|---|
| Super Admin | Admin/manage policies | Not Tested | Passed database-policy presence |
| Trust Admin | Admin/manage policies | Not Tested | Passed database-policy presence |
| Election Committee | Election/result/tie policies | Not Tested | Passed database-policy presence |
| Election Officer | Election/member/document policies | Not Tested | Passed database-policy presence |
| Polling Officer | Offline/entitlement policies | Not Tested | Passed database-policy presence |
| Counting Operator | Counting entry/batch policies | Not Tested | Passed database-policy presence |
| Counting Supervisor | Counting verification/batch policies | Not Tested | Passed database-policy presence |
| Result Approver | Counting/result policies | Not Tested | Passed database-policy presence |
| Member/Voter | Self entitlement and voting function access | Not Tested | Passed role resolution only |
| Anonymous public user | Published results/public catalog policies | Not Tested | Passed public-policy presence |

## Critical Findings

1. **Failed: Member role is not enforced by `submit_anonymous_ballot`.** The function grants execute to all `authenticated` users and verifies entitlement/auth UID, but does not verify `member_voter` application role. Staging approval requires a database-level role check or a backend-enforced member role check that is verified in disposable tests.
2. **Failed: Backend API authorization was not tested against live authenticated sessions.** Direct Supabase access and backend API access require staging or a staged fixture environment.

## Ballot Secrecy

- Anonymous ballot tables contain only ballot/election/submission fields and candidate IDs; no voter ID, username, member ID or auth UID columns.
- `anon` and `authenticated` direct selection privileges: denied.
- No frontend `VITE_*` service-role credential reference or frontend service-role key was found.
- Phase 2 selection/entitlement values were not found in backend log statements in the static scan.
