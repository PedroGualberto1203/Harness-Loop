---
name: loop-focused-fix
description: Bug fix protocol - find the root cause, make the smallest change, prove it with a regression test. Load on bug, error, defect or investigation tasks.
---

# loop-focused-fix

## 1. SCOPE
Write expected against actual, and how to reproduce. Limit the layers involved. Do not grow the task.

## 2. TRACE
Follow the data from the entry point to the failure in the real code. Do not guess. Mark the exact line where behaviour diverges.

## 3. DIAGNOSE
Name the cause, not the symptom. Usual suspects: missing null check, duplicate key, wrong rounding, time zone, stale cache, query inside a loop, race between two requests, state not saved, data that does not match the schema.

## 4. FIX
Smallest change that removes the cause. No extra refactor. No swallowed exception.

## 5. VERIFY
One regression test that fails without the fix and passes with it. Add the edge cases of the branch you touched. Only the Verifier runs the tests.

## Output
Defect, reproduction, root cause (`file:line`), fix, regression test.
