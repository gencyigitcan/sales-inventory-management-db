---
trigger: glob
globs: "**/*.sql"
description: "T-SQL standards and correctness invariants for this SQL Server 2019+ case."
---

# SQL Server Rules
- Target SQL Server 2019+; do not use features introduced after SQL Server 2019.
- Use schema-qualified object names and explicit INSERT column lists.
- Use DECIMAL for money; never FLOAT/REAL for financial values.
- Use set-based logic; triggers must support multi-row `inserted` and `deleted`.
- Use THROW for errors; transactional code must roll back safely.
- Protect stock and cumulative-return invariants under concurrency.
- Do not use NOLOCK in inventory, payments, returns or revenue logic.
- Keep historical order prices independent of current product price.
- Add indexes only with a documented access-path rationale.
