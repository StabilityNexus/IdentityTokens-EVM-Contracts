---
name: fresh-diff-review
description: Review a proposed repository change from a fresh session or independent reviewer before asking the maintainer to review it.
---

# Fresh diff review

Use a separate session or reviewer that did not write the change. Read the issue and maintainer discussion first, then compare the complete diff with the intended base branch. Inspect affected source, tests, documentation, and CI configuration as needed; do not rely on the author's PR summary alone.

Look for missed requirements, incorrect claims, duplicate coverage, and checks whose failure path cannot trigger, as in #126. Confirm each new test can fail for a distinct regression. Compare the PR title and body with the final code; stale descriptions affected #122 and #126. Check for unrelated changes and unintended ABI, storage, gas, deployment, or frontend effects.

Run `git fetch upstream main`, `git diff --check upstream/main...HEAD`, and `git diff upstream/main...HEAD` to inspect the complete change. Run `make test`, `make fmt-check`, and `make lint` for code changes; run focused tests with `forge test --match-path 'test/unit/Profile.t.sol'` or the relevant path when needed. Run `make gas-check` to detect an old `.gas-snapshot`; if intended gas changed, follow the [README gas snapshot instructions](../../../README.md#gas-snapshot-checks) and inspect `git diff -- .gas-snapshot`. Record actual commands and results, including any that cannot run.

Report actionable findings with file and line references, ordered by impact. Distinguish verified facts from hypotheses. If no issue is found, say what was inspected and what remains unverified. The author should resolve findings and inspect the final diff again before requesting maintainer review.
