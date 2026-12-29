---
name: loop-database
description: Efficient queries and safe access to data - no N+1, evidence before an index, rollback in every write script. Load when the task creates or changes a query, index or data script.
---

# loop-database

## Queries
- Reuse an existing query before writing a new one.
- Read only the columns and rows you need. Filter, sort and page in the database.
- No query inside a loop. Load related data in one query or in one batch.
- Always use parameters. Never build a query by joining text with user input.

## Indexes
Propose one only with evidence: the query, its filter and its sort. State the cost for writes.

## Local data only
- Diagnosis runs on the local database, read only. It may be out of date: say so.
- A script that changes data opens a transaction, rolls back on error and commits only on success. It says how many rows it expects to change.
- No customer data in plan, log or vault.

## Output
The query, why it is efficient, and the rollback of any write.
