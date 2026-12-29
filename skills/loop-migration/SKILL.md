---
name: loop-migration
description: Safe database schema changes in any stack - new migration only, forward and back, local database only. Load when the task touches schema, table, column, index or data migration.
---

# loop-migration

## Hard rules
- Never edit or delete a migration that was already applied. Create a new one.
- Never apply a migration outside the local database. Confirm the target before any command.
- Never read a connection string to find the target. Ask the PO.

## Procedure
1. Find the migration tool and folder that the project already uses. Read the last two migrations as the pattern.
2. Change the model, then generate the migration with the tool of the project.
3. Read the generated file. Forward and back must match. Say so when the way back loses data.
4. Existing data: what happens to rows that already exist? Define default, backfill or two steps (add, fill, then restrict).
5. Large table: avoid a long lock. Prefer online index creation and small batches when the database supports it.
6. A script that may run twice must be safe to run twice.

## Output
Migration name, what changes, effect on existing rows, how to go back, and what the human must run and where.
