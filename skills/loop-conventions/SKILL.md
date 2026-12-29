---
name: loop-conventions
description: How to find and follow the real conventions of the project (layers, names, errors, tests, commits) before planning or writing code. Load in every plan and implementation.
---

# loop-conventions

The harness does not know your stack. The repository does. Read it before deciding.

## Where the truth is (in this order)
1. `AGENTS.md` at the repository root and in the folder you touch.
2. `knowledge/` (rules > modules > decisions).
3. `.loop/perfil.json`: commands, screen folders, logic extensions, protected branches, risk areas.
4. The code next to the change. Two or three neighbour files show the pattern better than any document.

## Discover before you write
| Question | Where to look |
|---|---|
| Which layer owns this? | Who calls the neighbour code, and what the neighbour imports |
| How are names built? | Files and symbols in the same folder |
| How are errors handled? | The nearest handler, service or component |
| How is data read and written? | An existing repository, query or client module |
| How are tests written? | The test of the neighbour file: folder, name, fixtures |
| How is text shown to the user? | Existing messages, translation files, number and date format |

## Rules that hold in any stack
- Follow the existing pattern. A better pattern is a separate task.
- Dependencies point one way. Do not import an outer layer from an inner one.
- No new dependency without an explicit request.
- Check for null or missing before use. Never swallow an exception.
- Money and decimals: use the exact type and the rounding that the project already uses.
- Dates: keep the time zone rule of the project. Never mix local time and UTC.
- No secret, URL of a real environment or customer data in code, test or comment.
- Comments explain why, not what.

## Output
In the plan or result, name the file you used as the pattern for each new file.
