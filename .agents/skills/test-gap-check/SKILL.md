---
name: test-gap-check
description: Evaluate a proposed new contract, integration, fuzz, or invariant test for a real gap in this repository's existing coverage before adding it.
---

# Test gap check

Read the proposed behavior, the affected contract code, and nearby unit, integration, fuzz, and invariant tests. Reuse `test/utils/BaseTest.sol` helpers when implementing a justified test.

Identify a concrete plausible regression. Temporarily break the relevant line in `src/`, run the existing tests to confirm they still pass, then run the proposed test to confirm it fails. Restore the source line and verify the test passes. If no such mutation exists, narrow or drop the proposed test. Never leave the mutation in the final diff.

Choose a unit test for one behavior or boundary, a fuzz test when varied inputs may expose a missed case, or an invariant test when action ordering and state transitions matter. Use the smallest test type that catches the demonstrated regression.

Check that the proposed assertions actually fail for that regression, rather than merely replaying a successful call or checking state already guaranteed by a revert. If existing tests already catch it, report that and narrow or drop the proposed test. Do not invent a coverage gap to justify more tests.

Summarize the mutation, the existing and new test commands and results, and why this test type fits. State clearly when a proposed regression could not be reproduced.
