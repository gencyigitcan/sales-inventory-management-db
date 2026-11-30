# Execution Plan — Agentic Delivery

## Phase 0 — Bootstrap and clarify
Owner: Orchestrator + Database Architect
- Read all project documents.
- Resolve OPEN decisions in `docs/DECISIONS.md`.
- Complete ERD/relationship matrix and `docs/DATA_DICTIONARY.md`.
- Update traceability if any requirement interpretation changes.
Gate: no unresolved schema ambiguity that would cause incompatible SQL files.

## Phase 1 — Schema
Owner: SQL Developer; Architect reviews
- Implement all 20 tables, constraints and indexes in `sql/01_schema.sql`.
- Add schema verification queries to `tests/`.
Gate: clean database schema creation; catalog assertions pass.

## Phase 2 — Seed data
Owner: Data Engineer
- Seed parent/master entities before dependent rows.
- Ensure every table has meaningful records.
- Create at least 200 orders and related realistic details.
- Include deliberate report fixtures: multiple months, cities, root/subcategories, multiple warehouses, returns, partial/unpaid payments, shipped/unshipped orders, multiple employees/departments.
Gate: scripts execute; row counts, FK checks and business fixture assertions pass.

## Phase 3 — Stored procedure
Owner: SQL Developer; Concurrency Engineer challenges
- Define TVP type or JSON contract.
- Implement validation, discount, current-price snapshot, stock locking, order writes, stock decrement and ledger.
- Add positive, insufficient stock, invalid address, invalid customer/depot/employee/product, duplicate product line and rollback tests.
Gate: all procedure tests pass, including concurrent oversell test.

## Phase 4 — Triggers
Owner: SQL Developer; QA Engineer reviews
- Implement multi-row-safe price audit.
- Implement multi-row-safe return stock posting and cumulative return guard.
- Test no-op price updates, multi-row price updates, valid returns, over-returns and concurrent return attempts.
Gate: all trigger tests pass without duplicate movements or partial updates.

## Phase 5 — Reporting
Owner: Reporting Engineer
- Implement one final report query in `sql/05_query.sql`.
- Ensure exact requested grain and measures.
- Avoid fan-out caused by joining multiple one-to-many facts before aggregation.
- Include recursive root category mapping, LAG, ROW_NUMBER/RANK and employee top 3.
Gate: output reconciles to independently calculated control totals.

## Phase 6 — Performance and review
Owner: Performance Reviewer + Independent Reviewer
- Review indexes against joins, predicates, grouping and ordering.
- Capture actual execution plan if environment permits.
- Check sargability, cardinality, spills, scans/seeks and key lookups.
- Run security, integrity, maintainability and SQL Server 2019 compatibility review.
Gate: no unresolved critical/high findings.

## Phase 7 — Delivery
Owner: Orchestrator
- Ensure exact five SQL files and README exist.
- Test clean-room run order.
- Update traceability and decision log.
- Create ZIP only after verified final state.
- Report tested environment, commands, results and limitations.
