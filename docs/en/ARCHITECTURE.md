# Database Architecture

> **Turkish Version / Türkçe Versiyon:** [Veritabanı Mimarisi (../tr/ARCHITECTURE.md)](../tr/ARCHITECTURE.md)

## Schemas
Use `dbo` for all database objects unless a compelling separation is documented. Keep required objects clearly named and avoid unnecessary abstraction.

## Data integrity layers
1. Declarative constraints: PK, FK, UNIQUE, CHECK, DEFAULT.
2. Transactional business logic: order creation procedure.
3. Set-based trigger logic: price audit and return inventory posting.
4. Repeatable tests: positive, negative, multi-row and concurrent scenarios.
5. Reconciliation queries: stock ledger vs stock balance; order totals vs payments/returns.

## Transaction and locking design
The procedure must prevent two concurrent sessions from consuming the same available stock. The selected design must:
- Begin a transaction before reading stock for decision-making.
- Acquire update/serializable locks on the relevant stock rows (e.g. `UPDLOCK, HOLDLOCK`) and keep them until commit/rollback.
- Lock products in a deterministic order to reduce deadlock risk.
- Ensure stock rows exist for requested `(DepoID,UrunID)` pairs or fail clearly.
- Re-check availability under lock, then update stock and insert matching movement records.
- Use a non-negative CHECK constraint as a final invariant, not as the primary concurrency strategy.
- Explain isolation assumptions and deadlock retry responsibility.

Do not assume a single SQL statement is automatically safe under every isolation level. The QA agent must run a two-session oversell test.

## Trigger architecture
- `trg_Urunler_FiyatDegisim`: join `inserted` to `deleted` by PK; log only when old and new price differ; capture execution principal with a documented expression such as `ORIGINAL_LOGIN()` or `SUSER_SNAME()`.
- `trg_Iadeler_StokIade`: handle all rows in `inserted`; validate cumulative returns for each order line under suitable locks; update stock set-wise; insert corresponding IN movements. A failed validation must roll back the entire statement.
- Trigger recursion/nesting and status transition semantics must be explicitly considered.

## Reporting architecture
Build a calendar/month set for the reporting window, map every product category to its root category using recursive CTE, aggregate sales and returns separately to avoid join multiplication, then join aggregates to category × city × month grain. Use `LAG` after producing a complete month series if zero-activity months must be represented. Rank top products per main category and top employees per department with window functions.
