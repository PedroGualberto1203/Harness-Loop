---
name: loop-pr
description: Open a pull request with a consistent description, on GitHub or Azure DevOps. Only when the human asks for it in explicit words.
---

# loop-pr

Push and PR need an explicit request from the human. Never merge a PR.

## Before
1. The loop closed the task: Verifier `PASS`, visual result known.
2. Check conflicts with the target branch: `git fetch`, then `git merge-tree --write-tree <target> <X>`. Conflict: tell the human and stop.
3. Read the whole diff that will be sent. No secret, customer data, vault file or screenshot.

## Description
If the project has a PR template, use it. Otherwise:

```markdown
## Type of change
- [ ] Feature  - [ ] Bugfix  - [ ] Refactoring  - [ ] Tests  - [ ] Other

## Context
Task or bug, and the reason.

## Changes
What changed, by area.

## Validation
Test scope, command and result. Visual check. What was NOT tested.

## Focus for reviewers
Risks and open decisions.

Rules-Applied: <IDs or none>
```

## After
Confirm on the server: description saved, task linked, target branch right, mergeable state. Give the link to the human.
