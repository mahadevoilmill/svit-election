# Phase 2 Schedule Security Test Report

Date: 2026-12-17

## Status Summary

| Status | Count |
|---|---:|
| Passed | 16 |
| Failed | 0 |
| Not Tested | 0 |
| Blocked | 0 |
| Total | 16 |

## Environment

- PostgreSQL `16-alpine`
- Fresh disposable database
- Supabase-compatible `auth.users`, `auth.uid()`, `anon`, `authenticated`, `service_role`
- All migrations `001` through `007` applied in exact order
- Legacy fixture row counts remained `1` for users, voters, votes, ballots, candidates and historical migration record

## Test Results

| Case | Result | Actual SQL evidence |
|---|---|---|
| A. Active schedule within election | Passed | `PASS A active schedule within election accepted` |
| B. No schedule | Passed | `Applicable voting schedule not found` |
| C. Only inactive schedule | Passed | `Applicable active voting schedule not found` |
| D. Future schedule | Passed | `Voting schedule is not currently open` |
| E. Expired schedule | Passed | `Voting schedule is not currently open` |
| F. Schedule outside election | Passed | `Applicable voting schedule is outside the election window` |
| G. Election inactive | Passed | `Election is not currently open for voting` |
| H. Election before start | Passed | `Voting window is not currently open` |
| I. Election after end | Passed | `Voting window is not currently open` |
| J. Online without online schedule | Passed | `Applicable voting schedule not found` |
| K. Offline without offline schedule | Passed | `Applicable voting schedule not found` |
| L. Multiple schedules, one current | Passed | Multiple schedule fixture accepted with exactly one current schedule |
| M. Schedule deactivated concurrently | Passed | In-flight submission committed with schedule locked; later submission reported `Applicable active voting schedule not found` |
| N. Schedule modified concurrently | Passed | Modification was serialized; future schedule reported `Voting schedule is not currently open` |
| O. Valid 15 Male + 2 Female | Passed | `PASS A active schedule within election accepted` |
| P. Duplicate entitlement | Passed | Second submission reported `Voter entitlement is not available` |

## Concurrency Evidence

Session 1 executed `submit_anonymous_ballot` inside a transaction and retained the matching schedule lock. Session 2 attempted:

`UPDATE election_schedules SET is_active=false ...`

The update waited until Session 1 committed, then completed. A later submission was rejected because no applicable active schedule remained.

A subsequent schedule modification moved the schedule into the future; a later submission was rejected with `Voting schedule is not currently open`.
