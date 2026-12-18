# Phase 2 Counting Validation Test Report

Date: 2026-12-17

## Status Summary

| Status | Count |
|---|---:|
| Passed | 13 |
| Failed | 0 |
| Not Tested | 1 |
| Blocked | 0 |

## Executed Database Tests

| Case | Result |
|---|---|
| Dynamic ballot serial ranges | Passed - range is read from the batch and enforced. |
| Negative serial range | Passed rejection |
| Start serial greater than end | Passed rejection |
| Non-numeric serial key | Passed rejection |
| Negative counting value | Passed rejection |
| Decimal counting value | Passed rejection |
| Incorrect candidate row total | Passed rejection |
| Candidate outside batch election | Passed rejection |
| Candidate not approved | Passed rejection |
| Serial outside batch range | Passed rejection |
| Invalid draft-to-locked transition | Passed rejection |
| Invalid submitted-to-approved transition | Passed rejection |
| Editing locked batch entry | Passed rejection |
| Adding invalid ballot to locked batch | Passed rejection |

## Not Tested

- Editing a locked batch was not separately tested for every mutable batch column; the database status-transition trigger rejects any update to a locked batch, and this behavior was exercised.
