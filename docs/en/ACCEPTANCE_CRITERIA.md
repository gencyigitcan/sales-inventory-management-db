# Acceptance Criteria / Definition of Done

> **Turkish Version / Türkçe Versiyon:** [Kabul Kriterleri (../tr/ACCEPTANCE_CRITERIA.md)](../tr/ACCEPTANCE_CRITERIA.md)

All criteria below have been fully implemented, independently reviewed, and verified with automated test suites on Microsoft SQL Server 2019+ (Compatibility Level 150+).

## Schema (`sql/01_schema.sql`)
- [x] Exactly all 20 required business tables exist.
- [x] Every table has a primary key (Clustered PK).
- [x] All relationships have appropriate foreign keys (28 FKs, `ON DELETE/UPDATE NO ACTION`).
- [x] CHECK, DEFAULT and UNIQUE constraints are used where meaningful and documented.
- [x] Category and employee self-references are valid; self-parent/self-manager prohibited (`CHECK` constraint).
- [x] Category cycle prevention is addressed (constraint + controlled write logic + `OPTION (MAXRECURSION 100)`).
- [x] Stock unique key `(DepoID, UrunID)` and non-negative balance enforced (`Miktar >= 0.00`).
- [x] Useful covering and filtered indexes exist with rationale documented in `docs/PERFORMANCE_NOTES.md`.

## Data (`sql/02_data.sql`)
- [x] Every table has meaningful test data.
- [x] At least 200 orders exist (exactly 220 orders: 210 active, 10 cancelled).
- [x] All FK relationships are valid and dynamically resolved.
- [x] Fixtures cover multiple months, cities, warehouses, categories and departments.
- [x] Fixtures cover partial payments, unpaid orders, shipped/unshipped orders and returns.
- [x] Deterministic seed data with zero flaky randomness; 100% ledger-to-stock reconciliation.

## Stored Procedure (`sql/03_sp.sql`)
- [x] Accepts customer, address, warehouse, employee and product list (Table-Valued Parameter `dbo.SiparisKalemType`).
- [x] Validates address belongs to customer (`(MusteriID, AdresID)` composited check).
- [x] Validates positive quantities and duplicate product handling (`@NormalizeKalemler` with `UrunID ASC`).
- [x] Checks all stock before order commit (`UPDLOCK, HOLDLOCK, INDEX(PK_Stoklar)` in `UrunID ASC` order).
- [x] Error identifies all insufficient products (`STRING_AGG` list with `THROW 50010`).
- [x] Uses current product price and documented customer discount (snapshot pricing).
- [x] Creates header and details atomically (`BEGIN TRANSACTION ... COMMIT`).
- [x] Decrements stock and writes matching OUT movements (`HareketTipi = 'CIKIS'`, `Yon = -1`).
- [x] Returns OrderID through `@SiparisID OUTPUT`.
- [x] TRY/CATCH, rollback and useful THROW behavior (0 side effects on error).
- [x] Concurrent orders cannot cause negative stock or deadlocks (`UPDLOCK, HOLDLOCK` + deterministic ASC ordering).

## Triggers (`sql/04_triggers.sql`)
- [x] Price trigger handles multi-row updates (set-based `INSERT INTO dbo.FiyatGecmisi ... FROM inserted i JOIN deleted d`).
- [x] Price trigger ignores unchanged prices (no-op check `i.BirimFiyat <> d.BirimFiyat`).
- [x] Price audit captures old/new price, timestamp (UTC+3) and actor (`SUSER_SNAME()`).
- [x] Return trigger handles multi-row inserts and updates.
- [x] Return quantities cannot exceed cumulative sold quantity (2-statement RCSI-safe locking, `THROW 50020`).
- [x] Valid returns increase correct warehouse stock and create IN movements (`HareketTipi = 'IADE'`, `Yon = 1`).
- [x] Failed return statement leaves no partial changes; terminal return status mutations blocked (`THROW 50030`).

## Analytical Report (`sql/05_query.sql`)
- [x] Covers the dynamic 12-month calendar window `[WinStart, WinEnd)` without gaps.
- [x] Output grain is main category × city × month (Section 1: `1_KATEGORI_SEHIR_AY`).
- [x] Gross revenue, net revenue after returns, distinct customers and average basket are correct.
- [x] Month-over-month net revenue percentage uses `LAG()` and handles zero/NULL prior month safely.
- [x] Best-selling product per main category uses `ROW_NUMBER() = 1`.
- [x] Unpaid and unshipped orders are separate columns with proportional category allocation.
- [x] Child categories roll up to root using recursive CTE (`CatHierarchy`).
- [x] Top 3 employees by sales per department and manager name are included (Section 2: `2_DEPARTMAN_TOP3_CALISAN`).
- [x] Anti-fanout pre-aggregation design guarantees no metric inflation or Cartesian explosion.

## Delivery & Quality
- [x] All scripts run in documented order (`01` -> `02` -> `03` -> `04` -> `05`) on SQL Server 2019+.
- [x] README documents setup, execution, architecture, assumptions and important design choices.
- [x] Traceability matrix (`docs/REQUIREMENTS_TRACEABILITY.md`) is 100% complete with passing test mappings.
- [x] All 20 architectural decisions frozen and approved in `docs/DECISIONS.md`.
