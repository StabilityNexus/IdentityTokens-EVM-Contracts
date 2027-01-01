---
name: fresh-diff-review
description: Review a proposed repository change from a fresh session or independent reviewer before asking the maintainer to review it.
---

# Fresh diff review

Use a separate session or reviewer that did not write the change. Read the issue and maintainer discussion first, then compare the complete diff with the intended base branch. Inspect affected source, tests, documentation, and CI configuration as needed; do not rely on the author's PR summary alone.

Look for missed requirements, incorrect claims, duplicate coverage, tests that cannot fail for the claimed regression, unrelated changes, and unintended ABI, storage, gas, deployment, or frontend effects. Check the reported validation against actual commands and results. Run focused checks when they resolve a concrete uncertainty.

Report actionable findings with file and line references, ordered by impact. Distinguish verified facts from hypotheses. If no issue is found, say what was inspected and what remains unverified. The author should resolve findings and inspect the final diff again before requesting maintainer review.
