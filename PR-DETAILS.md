# Development branch: Energy-based task ranking

## Summary

This pull request introduces two Clarity smart contracts for an energy-aware task scheduling system:

- `energy-model-trainer`: learns a compact energy profile per user from simple feedback during different day segments.
- `task-fit-scoring`: lets users register tasks with metadata and computes a fit score based on the users current energy and segment.

The design keeps contracts independent (no cross-contract calls or traits) so that off-chain schedulers can combine their views.

## Changes

- Added `energy-model-trainer` contract to aggregate per-user energy levels for morning, afternoon, and evening.
- Added `task-fit-scoring` contract to register tasks and score them against a provided energy level and segment.
- Updated `Clarinet.toml` to register both contracts.
- Generated baseline TypeScript test files for each contract (ready to extend with scenario-specific tests).

## Implementation notes

- Energy levels are stored as small integers in the range [-10, 10] to keep scoring simple and predictable.
- Each user profile is stored in a single map row keyed by principal to minimize on-chain state.
- Task scoring starts from a maximum score of 100, then subtracts:
  - 10 points per unit of absolute difference between required and current energy.
  - 20 additional points if the preferred segment does not match the current segment.
- All validation is done with public function guards instead of cross-contract calls.

## Testing and verification

- `clarinet check` passes with both contracts registered.
- TypeScript test scaffolds exist in `tests/energy-model-trainer.test.ts` and `tests/task-fit-scoring.test.ts` for future behavioral tests.

## Deployment considerations

- Because there are no cross-contract calls, deployment order is flexible.
- Off-chain services should:
  - Persist user feedback flows into `energy-model-trainer`.
  - Use `task-fit-scoring` to register tasks and compute scores.
  - Combine these results into user-facing task queues and calendars.
