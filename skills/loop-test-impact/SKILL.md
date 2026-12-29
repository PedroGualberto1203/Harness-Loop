---
name: loop-test-impact
description: Test Impact Analysis for the Verifier - map the diff to the tests that cover it and run only those. Mandatory before any test command.
---

# loop-test-impact

Prove the change with the smallest set of tests that covers its reach. The full suite is the exception.

## 1. Scope (from the diff, never from the report of the Executor)
`git diff --name-only <base_sha>` plus untracked files. For each file: layer, changed symbols, kind of change (logic, signature, markup, style, text, config, migration, test).

## 2. Map
- **Who uses it:** search the changed symbol in the source, going up to a boundary that has tests.
- **Who tests it:** search the same symbols in the test folders.
- Tests created or edited in the diff always enter the set.

## 3. Decide
| Scope | When | Evidence |
|---|---|---|
| `NENHUM` | No behaviour changed: text, docs, style, markup without logic | syntax, build when it applies, `git diff --check` |
| `SELETIVO` | Default: users and tests are mapped | the selected tests, 0 failures |
| `COMPLETO` | An exception below | full suite, 0 failures |

Exceptions: startup, dependency injection or global config; base classes and shared packages; test infrastructure; dependency versions or build files; schema of a table used in many places; three or more layers or 15 or more code files; reach that step 2 could not limit; the human asked for the full suite in the goal of the task.

Doubt widens the scope. It never skips it.

## 4. Run
- Use `comandos.teste_seletivo` of `.loop/perfil.json`, with `{filtro}` replaced. Filter by class or file, not by a single case.
- **"0 tests" is not green.** The filter is wrong: fix it.
- Logic changed and no test covers it: widen to the folder or module. Still nothing: run the full suite and open the blocker "code changed without coverage".
- Never write an expected number of tests by hand.

## 5. Widen during the run
A failure in shared code, or outside the mapped scope, moves the run to `COMPLETO`.

## Output
`test_scope`, files and symbols, mapped users, exact filter, result (`N passed, 0 failed`) and the reason.
