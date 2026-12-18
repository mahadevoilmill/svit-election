# Phase 2 Voting Security Test Report

Date: 2026-12-17

## Status Summary

| Status | Count |
|---|---:|
| Passed | 16 |
| Failed | 1 |
| Not Tested | 1 |
| Blocked | 0 |

## Executed Database Tests

| Case | Result | Evidence |
|---|---|---|
| Exactly 15 Male + 2 Female | Passed | Ballot submitted successfully. |
| 14 Male + 2 Female | Passed rejection | Rejected as fewer than 17 distinct candidates. |
| 15 Male + 1 Female | Passed rejection | Rejected as fewer than 17 distinct candidates. |
| 16 Male + 2 Female | Passed rejection | Rejected as not exactly 17 distinct candidates. |
| Duplicate candidate | Passed rejection | Rejected before ballot creation. |
| NOTA | Passed rejection | Rejected due to missing approved Female candidate. |
| Unapproved candidate | Passed rejection | Rejected due to missing approved Male candidate. |
| Candidate from another election | Passed rejection | Rejected due to missing approved roster candidate. |
| Inactive election | Passed rejection | `Election is not currently open for voting`. |
| Before start | Passed rejection | `Voting window is not currently open`. |
| After end | Passed rejection | `Voting window is not currently open`. |
| Duplicate entitlement submission | Passed rejection | Second call: entitlement unavailable. |
| Submitted ballot modification | Passed rejection | Ballot update rejected by immutability trigger. |
| Online with offline device assigned | Passed rejection | Device assignment rejected. |
| Inactive/revoked offline device | Passed rejection | Device active-status check rejected. |
| Offline without reconciliation record | Passed rejection | Authorization-record check rejected. |
| Unauthorized entitlement status | Passed rejection | Entitlement status check rejected. |

## Concurrency

Twelve concurrent submissions were issued for one entitlement. Exactly one call returned a ballot UUID and eleven calls were rejected because the entitlement became unavailable. This confirms database serialization/duplicate protection under the test.

## Failed/Remaining Risk

- **Failed: schedule-window bypass risk.** In migration `005`, if no active voting schedule exists but the election's `starts_at`/`ends_at` are open, the function permits voting. If an election schedule is present but inactive/outside its window, `schedule_valid=false` falls back to election dates rather than using the schedule as an exclusive window. This needs explicit schedule tests and correction if schedules are intended to control voting.
- Live API submissions and live authenticated entitlement ownership were not tested against Supabase Auth.
