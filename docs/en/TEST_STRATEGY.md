# Test Strategy

> **Turkish Version / Türkçe Versiyon:** [Test Stratejisi (TEST_STRATEGY.md)](../tr/TEST_STRATEGY.md)

> **Contract Alignment:** `INTENT.md`, `DECISIONS.md` (`D01`–`D20`), `DATA_DICTIONARY.md`, `docs/ACCEPTANCE_CRITERIA.md`, `REQUIREMENTS_TRACEABILITY.md` (`R01`–`R25`).  
> **Verification Status Policy:** Never claim runtime verification based on static review alone, and **never** mark concurrency safety verified based on sequential tests.

---

## 1. Test Layers

1. **Static Inspection:** Object naming, schema qualification (`dbo.*`), `SET XACT_ABORT ON`, explicit `INSERT` column lists, SQL Server 2019 (`150+`) syntax compliance, and zero `NOLOCK` usage in correctness-sensitive logic.
2. **Schema & Constraint Verification (`tests/00_schema_assertions.sql`):** Engine/compatibility version, 20-table inventory, `DECIMAL`/`DATETIME2(7)` precision contracts, `PERSISTED` computed columns, PKs, all 28 FKs (`NO ACTION` + composite ownership FKs), UNIQUE/filtered indexes, CHECK/DEFAULT constraints (`UTC+3`), useful indexes, recursive cycle detection, and rollback-isolated DML constraint probes.
3. **Seed Data Integrity & Coverage (`tests/01_seed_assertions.sql`):** Non-empty counts across all 20 tables, `>= 200` orders, zero orphans across all 28 FKs, `Stoklar` vs `StokHareketleri` reconciliation, order header/detail algebraic reconciliation, return quota compliance, and report/workflow fixture coverage.
4. **Stored Procedure Verification (`tests/02_order_procedure_tests.sql`):** Happy-path multi-item order creation, price/discount/KDV math, `@SiparisID` OUTPUT, snapshot isolation after master updates, duplicate TVP `UrunID` aggregation, zero-stock row retention, all-or-nothing rollback with multi-product error list (`THROW 50010`), address ownership/active validation, invalid/empty/inactive parameter rejection, and ledger reconciliation.
5. **Trigger Verification (`tests/03_price_trigger_tests.sql`, `tests/04_return_trigger_tests.sql`):**
   - Price audit trigger: single-row, no-op ignored, non-price column update ignored, mixed multi-row updates (increase/decrease/zero/no-op), sequential audit trail, 0-row update safety, historical order snapshot isolation.
   - Return stock trigger: `'BEKLEMEDE'` vs `'ONAYLANDI'` lifecycle, `'BEKLEMEDE' -> 'ONAYLANDI'` approval transition, `'REDDEDILDI'` quota release, cumulative cap enforcement across `'BEKLEMEDE' + 'ONAYLANDI'`, multi-row valid insert, multi-row atomic rollback on combined cap breach, multi-row approval `UPDATE`, alternative active warehouse auto-row creation, `'IPTAL'` order block, approved return immutability, inactive warehouse rejection, and ledger reconciliation.
6. **Genuine Two-Session Concurrency Verification (`tests/06_concurrency_test_instructions.md`):** Real concurrent contention across two independent SQL Server sessions (plus Session C DMV lock monitor) testing stock oversell races (`sp_SiparisOlustur`), cumulative return races (`trg_Iadeler_StokIade`), simultaneous `WAITFOR TIME` final-unit bursts, and reverse-order multi-item deadlock prevention.
7. **Analytical Reporting & Reconciliation (`tests/05_reporting_reconciliation.sql`):** Independent ground-truth control totals (read-only against live data) and rollback-isolated adversarial edge scenario suite verifying recursive category roll-up, 12-month UTC+3 calendar completeness, `LAG` zero-prior protection, top product per root category, anti-fan-out unpaid/unshipped proportional allocations, top 3 employees per department with manager self-join, and 1:1 diff outputs for `sql/05_query.sql`.
8. **Compatibility & Performance Review (`PERFORMANCE_NOTES.md`):** SQL Server 2019 (`ProductMajorVersion >= 15`, compatibility `>= 150`) verification, actual execution plans, `STATISTICS IO/TIME`, and index trade-off validation.

---

## 2. Test Suite Inventory, Scope & Expected Results (`tests/00`–`06`)

All SQL verification scripts (`00`–`05`) record structured pass/fail rows into `#TestResults (TestSeq, TestID, Area, Scenario, Status, Expected, Actual)` and raise `THROW 59000` if any test reports `Status = 'FAIL'`.

### 2.1 `tests/00_schema_assertions.sql` (`T00.01`–`T00.13`)
- **When to run:** Immediately after `sql/01_schema.sql` (empty schema) and again as regression after `sql/02_data.sql`–`sql/04_triggers.sql`.
- **Isolation:** Non-destructive; `T00.13` executes inside an explicit transaction that always executes `ROLLBACK TRANSACTION`.

| Test ID | Scope | Expected Result |
|---|---|---|
| `T00.01` | Engine & compat level (`R23`) | `ProductMajorVersion >= 15` and `compatibility_level >= 150` |
| `T00.02` | Table inventory (`R01`) | Exactly 20 required business tables in `dbo`, 0 missing, 0 extra |
| `T00.03` | Sequence object | `dbo.Seq_SiparisNo` (`SO`) exists |
| `T00.04` | Precision & timestamp types (`D01`, `D20`) | Money=`DECIMAL(19,4)`, Qty=`DECIMAL(18,2)`, Rates=`DECIMAL(5,2)`, Timestamps=`DATETIME2(7)`; 0 `FLOAT`/`MONEY`/`DATETIME` |
| `T00.05` | Computed columns (`D02`) | All 5 `SiparisDetaylari` line subtotal columns are `PERSISTED` |
| `T00.06` | Primary keys (`R02`) | 20 PKs; `Stoklar PK=(DepoID,UrunID)`, `UrunTedarikci PK=(UrunID,TedarikciID)` |
| `T00.07` | Foreign keys (`R02`, `D05`) | All 28 FKs (incl. composite `Siparisler(MusteriID,AdresID)` & `Iadeler(SiparisID,SiparisDetayID)`) enabled, trusted, `NO ACTION` |
| `T00.08` | Uniqueness (`R02`) | All 28 UNIQUE constraints and filtered unique indexes exist |
| `T00.09` | CHECK constraints (`R02`) | All 20 tables have active, trusted CHECK constraints (`0` untrusted/disabled) |
| `T00.10` | DEFAULT constraints (`D20`) | All documented defaults exist; all `datetime2` defaults enforce `DATEADD(HOUR, 3, SYSUTCDATETIME())` |
| `T00.11` | Index coverage (`R03`) | Leading-column indexes present on all 13 documented FK/reporting access paths |
| `T00.12` | Cycle detection (`D15`, `R21`) | Recursive CTE from all nodes finds `0` multi-step cycles and `0` unreachable roots in `Kategoriler` and `Calisanlar` |
| `T00.13` | Behavioral DML probes (`R02`) | All 9 invalid writes (self-cat, self-emp, `IndirimOrani=30.01`, negative stock, `'USD'` currency, `'CIKIS'`+`Yon=1`, no-op `FiyatGecmisi`, cross-customer address FK, cross-order return FK) fail with `547`; defaults populate; rolled back cleanly |

### 2.2 `tests/01_seed_assertions.sql` (`T01.01`–`T01.08`)
- **When to run:** Immediately after `sql/02_data.sql`.
- **Isolation:** 100% read-only (temp tables `#TestResults` and `#SeedRowCounts` only).

| Test ID | Scope | Expected Result |
|---|---|---|
| `T01.01` | Table population (`R04`) | All 20 tables contain `>= 1` row (`EmptyTables = NONE`) |
| `T01.02` | Order volume (`R05`) | `Siparisler >= 200`, active `>= 190`, `'IPTAL' >= 1` |
| `T01.03` | FK referential integrity (`R04`) | `0` orphan rows across all 28 FK relationships |
| `T01.04` | Stock vs ledger reconciliation (`D07`, `D08`) | `Stoklar.Miktar = SUM(StokHareketleri.Miktar * Yon)` (`0` diffs), `0` negative balances, `0` invalid `HareketTipi`/`Yon` pairs |
| `T01.05` | Order algebraic reconciliation (`D02`, `D03`) | Every order has details; header `AraToplam`/`ToplamIndirim`/`ToplamKDV`/`GenelToplam` match `SUM(SiparisDetaylari)` with `0` mismatches |
| `T01.06` | Seeded return integrity (`D10`, `D11`) | `0` lines exceed sold qty across `'BEKLEMEDE'+'ONAYLANDI'`; `0` returns on `'IPTAL'` orders |
| `T01.07` | Dimension coverage (`R04`, `D15`, `D16`) | `>= 6` months in 12-month window, `>= 3` cities, `>= 2` warehouses, `>= 2` root categories, depth `>= 2`, child-category sales `>= 1`, multi-category orders `>= 1` |
| `T01.08` | Workflow fixture coverage (`D13`, `D14`, `D18`, `D19`) | Full/partial/unpaid/non-success payments, shipped/unshipped (`no-row` + `HAZIRLANIYOR`), multi-shipment, approved & pending/rejected returns, `>= 2` depts, `>= 4` active reps in a dept, `NULL` & non-`NULL` managers |

### 2.3 `tests/02_order_procedure_tests.sql` (`T02.00`–`T02.11`)
- **When to run:** After `sql/03_sp.sql` (uses isolated `QA02_*` fixtures and cleans up at start and end).

| Test ID | Scope | Expected Result |
|---|---|---|
| `T02.00` | Object inventory | `dbo.SiparisKalemType` TVP and `dbo.sp_SiparisOlustur` exist |
| `T02.01` | Happy path & math (`R06`, `R08`, `R09`, `R10`) | 2-item order with `15%` customer discount & mixed `20%`/`10%` KDV commits: `Ara=951.5000`, `Ind=142.7250`, `KDV=97.8775`, `Gen=906.6525`; stock decrements; 2 `'CIKIS'` (`Yon=-1`) rows; `@SiparisID > 0`; UTC+3 date; `@@TRANCOUNT=0` |
| `T02.02` | Snapshot isolation (`D06`, `R09`) | Updating `Urunler.BirimFiyat` and `Musteriler.IndirimOrani` leaves past `SiparisDetaylari` & `Siparisler` unchanged |
| `T02.03` | Duplicate TVP `UrunID` (`D04`, `R06`) | Valid duplicate lines `(3.00 + 4.00)` merge into 1 detail row (`7.00`); combined overrun `(2.00 + 2.00 > 3.00)` rejects cleanly |
| `T02.04` | Exact zero boundary (`D08`) | Consuming remaining `3.00` leaves `Stoklar` row intact with `Miktar = 0.00` |
| `T02.05` | All-or-nothing rollback (`D04`, `R07`, `R10`) | Mixed sufficient (`UrunE`) + insufficient/missing (`UrunA`, `UrunB`, `UrunD`) rolls back all writes, resets `@SiparisID = NULL`, lists all 3 failing SKUs in `THROW` |
| `T02.06` | Address ownership (`D05`) | Cross-customer `AdresID` rejected; `@SiparisID = NULL`; 0 writes |
| `T02.07` | Address active flag (`D05`) | Inactive (`AktifMi = 0`) `AdresID` rejected; `@SiparisID = NULL`; 0 writes |
| `T02.08` | Quantity validation (`D04`) | `0.00`, `-2.00`, and mixed-sign `(5.00, -2.00)` rows all rejected with `@SiparisID = NULL` |
| `T02.09` | Empty TVP (`R06`) | Empty `@Kalemler` rejected without creating header |
| `T02.10` | Master validation (`R07`) | Inactive/missing customer, warehouse, employee, and product IDs all rejected (`6/6`) with `@SiparisID = NULL` |
| `T02.11` | Ledger & lock hygiene (`D08`, `D09`) | `Stoklar = SUM(Miktar * Yon)` (`0` diffs); SP definition contains `UPDLOCK`, `HOLDLOCK`, `XACT_ABORT ON`, and `0` `NOLOCK` (concurrency proof explicitly deferred to `06`) |

### 2.4 `tests/03_price_trigger_tests.sql` (`T03.00`–`T03.07`)
- **When to run:** After `sql/04_triggers.sql` (uses isolated `QA03_*` fixtures and cleans up at start and end).

| Test ID | Scope | Expected Result |
|---|---|---|
| `T03.00` | Trigger inventory | `dbo.trg_Urunler_FiyatDegisim` exists on `dbo.Urunler`, enabled, `AFTER UPDATE` |
| `T03.01` | Single-row price update (`R12`, `R13`, `D20`) | Logs 1 `FiyatGecmisi` row (`100.0000 -> 125.5000`), `SUSER_SNAME()`, UTC+3 timestamp |
| `T03.02` | No-op price update (`R13`) | Updating `BirimFiyat` to exact same value writes `0` rows |
| `T03.03` | Non-price update (`R13`) | Updating `UrunAdi`/`KDVOrani` without `BirimFiyat` writes `0` rows |
| `T03.04` | Multi-row mixed update (`R12`, `R13`) | Single 4-row `UPDATE` (increase, no-op, decrease, `0.0000`) logs exactly `3` rows; no-op `P2` remains `0` |
| `T03.05` | Sequential history | Two consecutive updates (`500 -> 550 -> 525`) log 2 distinct chronological audit rows |
| `T03.06` | Empty set update | 0-row `UPDATE` executes without error and logs `0` rows |
| `T03.07` | Order snapshot isolation (`D06`) | Existing `SiparisDetaylari.BirimFiyat` stays `100.0000` after price trigger runs |

### 2.5 `tests/04_return_trigger_tests.sql` (`T04.00`–`T04.15`)
- **When to run:** After `sql/03_sp.sql` and `sql/04_triggers.sql` (uses isolated `QA04_*` fixtures and cleans up at start and end).

| Test ID | Scope | Expected Result |
|---|---|---|
| `T04.00` | Trigger inventory | `dbo.trg_Iadeler_StokIade` exists on `dbo.Iadeler`, enabled, `AFTER INSERT, UPDATE` |
| `T04.01` | Pending default insert (`D10`) | Default `'BEKLEMEDE'` return leaves stock & movements unchanged (`Delta = 0`) |
| `T04.02` | Approval transition (`D10`, `R14`) | `UPDATE` `'BEKLEMEDE' -> 'ONAYLANDI'` increments stock by `+3.00` and writes 1 `'IADE'` (`Yon=1`) row |
| `T04.03` | Direct approved insert (`R14`) | Direct `'ONAYLANDI'` partial return (`4.00`) increments stock and logs movement |
| `T04.04` | Rejected quota release (`D10`, `D11`) | `'REDDEDILDI'` return adds `0` stock and frees quota so full `10.00/10.00` succeeds |
| `T04.05` | Cumulative overrun (`D11`, `R15`) | Returning `+0.01` beyond `10.00/10.00` rejected for both `'BEKLEMEDE'` and `'ONAYLANDI'` |
| `T04.06` | Pending quota reservation (`D11`) | Existing `'BEKLEMEDE'` (`4/5`) blocks second return (`2/5`) exceeding sold quantity |
| `T04.07` | Multi-row valid insert (`R14`) | Single 2-row `'ONAYLANDI'` insert across `L2` & `L3` updates both stocks and writes 2 `'IADE'` rows |
| `T04.08` | Multi-row atomic failure (`R14`, `R15`) | Single insert combining valid `L5` + two `L3` rows exceeding cap rolls back **all** rows (`0` side effects) |
| `T04.09` | Multi-row approval update (`R14`) | Single `UPDATE` approving 2 `'BEKLEMEDE'` rows on same product adds full `+2.00` and writes 2 `'IADE'` movement rows |
| `T04.10` | Alternative warehouse (`D12`) | Return to active warehouse without prior `Stoklar` row auto-creates row (`0.50`) and `'IADE'` movement |
| `T04.11` | Cancelled order guard (`D10`, `R15`) | Return against `'IPTAL'` order rejected via `THROW` |
| `T04.12` | Approved immutability (`D10`) | Updating `IadeMiktari` or `IadeDurumu` on already-`'ONAYLANDI'` return rejected with `THROW 50030` |
| `T04.13` | Warehouse & ledger hygiene (`D08`, `D09`, `D12`) | Inactive warehouse blocked; `Stoklar = SUM(Miktar * Yon)`; trigger has `UPDLOCK+HOLDLOCK` and `0` `NOLOCK` |
| `T04.14` | Terminal state transitions (`D10`) | Updating from `'REDDEDILDI'` or `'IPTAL'` to any status rejected with `THROW 50030` |
| `T04.15` | Zero-row DML safety | 0-row `INSERT` and 0-row `UPDATE` succeed with zero side effects and ledger balance preserved |

### 2.6 `tests/05_reporting_reconciliation.sql` (`T05.01`–`T05.09`)
- **When to run:** After `sql/02_data.sql` (and reconciled 1:1 against `sql/05_query.sql` output).
- **Isolation:** Part A (`T05.01`–`T05.07`, `T05.09`) is 100% read-only; Part B (`T05.08`) executes inside a transaction that always rolls back.

| Test ID | Scope | Expected Result |
|---|---|---|
| `T05.01` | Recursive category map (`D15`, `R21`) | All `Kategoriler` rows map to root `AnaKategoriID` with `0` cycles and `0` unmapped rows |
| `T05.02` | 12-month calendar completeness (`D16`, `R16`) | Every active `(AnaKategori × Sehir)` pair has exactly `12` contiguous months |
| `T05.03` | Revenue reconciliation (`D17`, `R17`) | Grain `BrutCiro`/`IndirimTutari`/`IadeTutari`/`NetCiro` sums equal native-table ground truths to `0.0000 TRY`; `0 <= NetCiro <= BrutCiro` |
| `T05.04` | `LAG` zero protection (`D16`, `R18`) | Rows with zero/NULL prior month emit `MoMNetCiroDegisimYuzdesi IS NULL` (`0` divide-by-zero errors) |
| `T05.05` | Top product per root cat (`D15`, `R19`) | Every active root category has 1 ranked top product (with child-category sales included) |
| `T05.06` | Unpaid/unshipped & anti-fan-out (`D13`, `D14`, `D17`, `R20`) | Proportional category unpaid/unshipped sums reconcile to global totals (`<= 0.0500 TRY` rounding); `TekilMusteriSayisi <= SiparisSayisi`; `OrtalamaSepetTutari` exact |
| `T05.07` | Employee dept top 3 + manager (`D18`, `D19`, `R22`) | All-employee `NetCiro` equals global `NetCiro`; `<= 3` rows per dept; `LEFT JOIN` preserves `NULL` top manager |
| `T05.08` | Adversarial edge cases (rolled back) | Verifies 3-level subcategory, `-1s` vs `0s` UTC+3 window boundary, zero-prior `LAG`, multi-return rounding (`3 × 0.01`), anti-fan-out bomb, and `'IPTAL'` exclusion |
| `T05.09` | Unified report schema (`D16`–`D19`) | Verifies 31-column `UNION ALL` contract schema, types, scale, column order, section isolation, and `YoneticiAdSoyad = NULL` for root employees |
| *Diff Outputs* | 1:1 Control Tables | Emits Global Totals, `#TopProdControl`, `#EmpRankControl` (`DeptSira <= 3`), and `#UnifiedReportControl` to diff directly against `sql/05_query.sql` |

### 2.7 `tests/06_concurrency_test_instructions.md` (Two-Session Concurrency Suite)
- **When to run:** After `sql/01`–`04` on a disposable DB using **two independent SQL sessions + Session C lock monitor**.

| Scenario | Target & Mode | Expected Result |
|---|---|---|
| **1A** | `sp_SiparisOlustur` oversell (`5.00` stock, `3.00 + 3.00`), Session A `COMMIT`s | Session B blocks (`LCK_M_U`/`LCK_M_X`), then fails with `50010` (`@SiparisID = NULL`); final stock `2.00`; 1 order committed |
| **1B** | `sp_SiparisOlustur` oversell, Session A `ROLLBACK`s | Session B blocks, then unblocks and **succeeds** (`2.00` remaining stock); 1 order committed |
| **1C** | Simultaneous unwrapped `WAITFOR TIME` / parallel `sqlcmd` burst on final `1.00` unit | Exactly 1 winner (`OrderID > 0`) and 1 clean rejection (`50010`); `Stoklar.Miktar = 0.00` preserved |
| **2A** | `trg_Iadeler_StokIade` cumulative cap (`5.00` sold, `3.00 + 3.00`), Session A `COMMIT`s | Session B blocks on `SiparisDetaylari`, then rejects (`3.00` active returned, stock `+3.00` once) |
| **2B** | `trg_Iadeler_StokIade` race, Session A `ROLLBACK`s | Session B blocks, then **succeeds** (`3.00` active returned, stock `+3.00` once) |
| **2C** | Cross-status return race: Session A `'BEKLEMEDE'` (`3.00`) vs Session B `'ONAYLANDI'` (`3.00`) | Session B still rejected (`D11`); stock unchanged (`15.00`), 0 `'IADE'` ledger rows |
| **3** | Reverse-order TVP deadlock test: `(DL1, DL2)` vs `(DL2, DL1)` | Deterministic `UrunID ASC` locking prevents `1205` deadlocks; both orders succeed cleanly |

---

## 3. Requirement-to-Test Traceability Matrix

| Requirement(s) | Primary Script / Test IDs | Verification Focus |
|---|---|---|
| `R01`, `R02`, `R03`, `R23` | `00_schema_assertions.sql` (`T00.01`–`T00.13`) | 20 tables, PK/FK/CHECK/DEFAULT/UNIQUE, indexes, cycle scan, SQL 2019+ |
| `R04`, `R05` | `01_seed_assertions.sql` (`T01.01`–`T01.08`) | All 20 tables populated, `>= 200` orders, 0 orphans, fixture diversity |
| `R06`, `R07`, `R08`, `R09`, `R10` | `02_order_procedure_tests.sql` (`T02.00`–`T02.11`) | TVP contract, duplicate `UrunID` aggregation, all-or-nothing multi-SKU error, price/discount snapshot, rollback, `@SiparisID` OUTPUT |
| `R11` | `02` (`T02.11` static) + `06_concurrency_test_instructions.md` (1A/1B/1C, 3) | Genuine 2-session oversell protection & deadlock-free lock order |
| `R12`, `R13` | `03_price_trigger_tests.sql` (`T03.00`–`T03.07`) | Multi-row price audit, no-op ignored, non-price ignored, snapshot isolation |
| `R14`, `R15` | `04_return_trigger_tests.sql` (`T04.00`–`T04.13`) + `06` (2A/2B/2C) | Status lifecycle, multi-row atomicity, alt warehouse, cumulative cap, 2-session return race |
| `R16`–`R22` | `05_reporting_reconciliation.sql` (`T05.01`–`T05.08`) + `05_query.sql` diff | Recursive roll-up, 12-month grid, net revenue, `LAG`, top product, unpaid/unshipped anti-fan-out, top 3 employees |
| `R24`, `R25` | `README.md`, `tests/README.md`, `PERFORMANCE_NOTES.md` | Clean-room execution order, plan/IO/time review |

---

## 4. Concurrency Verification Principles

1. **Sequential Execution Is Not Concurrency Proof:** Running two transactions one after another in a single connection never exercises lock waits (`LCK_M_*`) or race windows. Every concurrency claim requires genuine multi-session execution (`tests/06_concurrency_test_instructions.md`).
2. **Real Blocking Evidence Required:** During Scenarios 1A, 1B, 2A, 2B, 2C, and 3, an independent Session C must query `sys.dm_exec_requests` and `sys.dm_tran_locks` to verify `blocking_session_id` and `GRANT` vs `WAIT` states on `dbo.Stoklar` / `dbo.SiparisDetaylari`.
3. **Isolation & RCSI Resilience (`UPDLOCK, HOLDLOCK`):** Under `READ_COMMITTED_SNAPSHOT = ON` (RCSI), plain `SELECT` statements read row versions without blocking and cause classic lost-update oversells. Using `WITH (UPDLOCK, HOLDLOCK)` forces SQL Server to acquire update/range locks on the latest committed rows, serializing competing writers even when RCSI is enabled. Test 2A/2C specifically verifies that `trg_Iadeler_StokIade` locks `SiparisDetaylari` before reading cumulative `Iadeler` totals so RCSI statement snapshots cannot mask concurrent uncommitted/just-committed returns.
4. **Deterministic Lock Ordering (`D09`):** Both `sp_SiparisOlustur` (`UrunID ASC`) and `trg_Iadeler_StokIade` (`SiparisDetayID ASC`, `(DepoID ASC, UrunID ASC)`) must acquire locks in sorted key order to eliminate cyclic lock-order deadlocks (`1205`).
5. **Clean Business Errors Over Constraint Crashes:** Under stock/return races, the losing session must fail gracefully via application `THROW` (`50010` / trigger `THROW`) with `@@TRANCOUNT = 0` and `@SiparisID IS NULL`—never leaking raw Msg `547` CHECK failures or partial writes. `CK_Stoklar_Miktar_NonNeg` serves strictly as a defense-in-depth last line of defense.
6. **Zero `NOLOCK` Policy:** `WITH (NOLOCK)` / `READ UNCOMMITTED` is prohibited across inventory, order, payment, return, and revenue queries.

---

## 5. Minimum Scenario Matrix (Summary)

| Area | Scenario | Script / ID | Expected Result |
|---|---|---|---|
| Schema | All 20 tables, 28 FKs, precision, cycles, probes | `00` (`T00.01`–`T00.13`) | All assertions `PASS`; 0 cycles; 9 invalid probes blocked |
| Seed | Row counts, `>= 200` orders, ledger & fixtures | `01` (`T01.01`–`T01.08`) | All 20 tables `>= 1`; `>= 200` orders; 0 ledger/FK diffs |
| Order SP | Valid multi-item order + tax/discount + OUTPUT | `02` (`T02.01`, `T02.02`) | Header/details/stock/`CIKIS` committed; snapshot isolated |
| Order SP | One/multiple insufficient items | `02` (`T02.05`) | Full rollback; `@SiparisID = NULL`; all failing SKUs in `THROW` |
| Order SP | Invalid/inactive address, qty `<= 0`, empty TVP | `02` (`T02.06`–`T02.10`) | Rejected with `@SiparisID = NULL`; 0 writes |
| Order SP | Duplicate `UrunID` in TVP | `02` (`T02.03`) | Deterministic aggregation (`SUM(Miktar)`) before stock check |
| Order SP | Two sessions order competing/final stock | `06` (1A, 1B, 1C, 3) | Real `LCK_M_*` wait; at most 1 succeeds; stock `>= 0`; 0 deadlocks |
| Price trigger | Multi-row mixed price update | `03` (`T03.04`, `T03.05`) | 1 history row per changed product (`Eski <> Yeni`) |
| Price trigger | No-op or non-price update | `03` (`T03.02`, `T03.03`, `T03.06`) | 0 history rows written |
| Return trigger | Pending vs Approved & alternative warehouse | `04` (`T04.01`–`T04.03`, `T04.10`) | Only `'ONAYLANDI'` increments stock + logs `'IADE'` (`Yon=1`) |
| Return trigger | Cumulative cap exceeded (single / multi-row / `'IPTAL'`) | `04` (`T04.04`–`T04.08`, `T04.11`–`T04.12`) | Entire statement rejected; 0 partial writes; `'REDDEDILDI'` frees quota |
| Return trigger | Multi-row valid returns (`INSERT` & `UPDATE`) | `04` (`T04.07`, `T04.09`) | All rows posted accurately (`SUM` preserved) |
| Return trigger | Two sessions race over cumulative cap | `06` (2A, 2B, 2C) | Real blocking on `SiparisDetaylari`; cumulative cap `<= Miktar` preserved |
| Report | Subcategory roll-up, `LAG`, unpaid/unshipped, Top 3 emp | `05` (`T05.01`–`T05.08`) | Exact 12-month grid; zero fan-out; 1:1 diff match with `05_query.sql` |

---

## 6. Test Execution & Evidence Policy

- Run **only** against a disposable SQL Server 2019+ test database (`compatibility_level >= 150`).
- All scripts must either be 100% read-only (`01`, `05 Part A`), wrap probes in unconditional `ROLLBACK` (`T00.13`, `T05.08`), or deterministically clean up isolated `QA02_*` / `QA03_*` / `QA04_*` / `QA06_*` fixtures.
- Never commit connection strings, passwords, or sensitive PII.
- Record SQL Server version, `compatibility_level`, `is_read_committed_snapshot_on`, exact executed commands, pass/fail outputs from `#TestResults`, and Section 7 of `tests/06_concurrency_test_instructions.md`. Clearly separate **executed runtime evidence** from **unexecuted / static verification**.