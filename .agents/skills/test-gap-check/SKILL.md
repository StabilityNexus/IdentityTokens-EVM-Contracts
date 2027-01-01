---
name: test-gap-check
description: Evaluate a proposed new contract, integration, fuzz, or invariant test for a real gap in this repository's existing coverage before adding it.
---

# Test gap check

Read the proposed behavior, the affected contract code, and nearby unit, integration, fuzz, and invariant tests. Reuse `test/utils/BaseTest.sol` helpers when implementing a justified test.

Identify a concrete plausible regression: the smallest code change or faulty behavior that the proposed test would fail on. Explain why the current suite would still pass. Use a temporary mutation or focused experiment when uncertainty matters; do not leave a mutation in the final diff.

Check that the proposed assertions actually fail for that regression, rather than merely replaying a successful call or checking state already guaranteed by a revert. If existing tests already catch it, report that and narrow or drop the proposed test. Do not invent a coverage gap to justify more tests.

Summarize the distinct regression, the existing tests compared, and the command used to verify the new test. State clearly when the example is hypothetical rather than a reproduced bug.
