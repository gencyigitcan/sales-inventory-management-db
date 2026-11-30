# Verification Suite (`tests/`)

Repeatable T-SQL verification scripts and concurrency test instructions for the Sales & Inventory Management database (**SQL Server 2019+**, compatibility level `150+`).

> **Turkish Version / Türkçe Versiyon:** [Test Paketi Rehberi (README_TR.md)](README_TR.md)

Testing documentation is organized into dedicated **English (`tests/en/`)** and **Turkish (`tests/tr/`)** folders:
- 🇬🇧 **[English Testing Guide (tests/en/)](en/README.md)**: Automated suite inventory and two-session concurrency walkthroughs.
- 🇹🇷 **[Türkçe Test Dokümantasyonu (tests/tr/)](tr/README.md)**: Test çalıştırma rehberi ve iki oturumlu eşzamanlılık talimatları.

> **Critical Rules**
> - Execute **only** on a **disposable test database**.
> - Ensure `sql/01_schema.sql` through `sql/05_query.sql` are implemented (no longer `-- IMPLEMENTATION PENDING` placeholders) before running verification scripts.
> - **Concurrency tests must use two independent SQL Server sessions.** A sequential script is never acceptable evidence of race-condition safety.
> - Never commit credentials, tokens, or local connection strings.

---

## 1. Test Inventory

| File | Phase / Target | Execution Mode | Side Effects / Isolation |
|---|---|---|---|
| `00_schema_assertions.sql` | `sql/01_schema.sql` (Schema, 20 tables, 28 FKs, types, indexes, cycles) | Single session | Non-destructive; `T00.13` probes always `ROLLBACK` |
| `01_seed_assertions.sql` | `sql/02_data.sql` (Row counts, `>= 200` orders, FK/ledger/fixture coverage) | Single session | 100% read-only (`#TestResults`, `#SeedRowCounts`) |
| `02_order_procedure_tests.sql` | `sql/03_sp.sql` (`dbo.SiparisKalemType`, `dbo.sp_SiparisOlustur`) | Single session | Isolated `QA02_*` fixtures cleaned up at start & end |
| `03_price_trigger_tests.sql` | `sql/04_triggers.sql` (`dbo.trg_Urunler_FiyatDegisim`) | Single session | Isolated `QA03_*` fixtures cleaned up at start & end |
| `04_return_trigger_tests.sql` | `sql/04_triggers.sql` (`dbo.trg_Iadeler_StokIade`) | Single session | Requires `03_sp.sql` + `04_triggers.sql`; cleans `QA04_*` |
| `05_reporting_reconciliation.sql` | `sql/05_query.sql` (Control totals + adversarial edge scenario suite) | Single session | Part A read-only; Part B (`T05.08`) always `ROLLBACK`s |
| [`tests/en/06_concurrency_test_instructions.md`](en/06_concurrency_test_instructions.md) | `sp_SiparisOlustur` & `trg_Iadeler_StokIade` under real races | **Two+ sessions** (`Session A`, `Session B`, `Session C`) | Isolated `QA06_*` fixtures with dedicated Setup & Cleanup |

---

## 2. Recommended Clean-Room Execution Order

### Phase-by-Phase Interleaved Order (During Build / Validation)

1. Run `sql/01_schema.sql` -> verify with `tests/00_schema_assertions.sql`.
2. Run `sql/02_data.sql` -> verify with `tests/01_seed_assertions.sql`.
3. Run `sql/03_sp.sql` -> verify with `tests/02_order_procedure_tests.sql`.
4. Run `sql/04_triggers.sql` -> verify with `tests/03_price_trigger_tests.sql` and `tests/04_return_trigger_tests.sql`.
5. Run `sql/05_query.sql` and `tests/05_reporting_reconciliation.sql` -> compare report totals against emitted control sets (`Global Totals`, `#TopProdControl`, `#EmpRankControl`).
6. Re-run `tests/00_schema_assertions.sql` as a post-build regression check.
7. Execute **all** scenarios in `tests/06_concurrency_test_instructions.md` using **two independent SQL Server sessions** + **Session C** lock monitor.

### Full Post-Build Regression Order

If `sql/01_schema.sql` through `sql/04_triggers.sql` are already deployed on a fresh test database, run:

1. `00_schema_assertions.sql`
2. `01_seed_assertions.sql`
3. `02_order_procedure_tests.sql`
4. `03_price_trigger_tests.sql`
5. `04_return_trigger_tests.sql`
6. `05_reporting_reconciliation.sql` (and diff against `sql/05_query.sql`)
7. `06_concurrency_test_instructions.md` (interactive two-tab or parallel `sqlcmd` execution)

---

## 3. Execution Methods

### Method A — SSMS or Azure Data Studio (Recommended for Interactive & Concurrency Tests)

1. Connect to your disposable SQL Server 2019+ test database (`USE SatisStokTest;`).
2. Open and execute `00_schema_assertions.sql` through `05_reporting_reconciliation.sql` in order.
3. Inspect the `#TestResults` grid returned by each script:
   - Every row must show `Status = 'PASS'`.
   - Any `FAIL` raises `THROW 59000` with failing `TestID` diagnostics; on success, the Messages tab prints `... ALL ASSERTIONS PASSED.`.
4. For `05_reporting_reconciliation.sql`, compare its 4 emitted control tables (`Expected_Global_*`, Top Product per Root Category, Top 3 Employees per Department, and the 31-column `#UnifiedReportControl` `UNION ALL` output) against the output of `sql/05_query.sql`.
5. For `06_concurrency_test_instructions.md`, open **three separate query tabs** (`Session A`, `Session B`, `Session C`) connected to the same test database and follow Sections 1–7 step by step.

### Method B — `sqlcmd` CLI (Automated Sequential Regression)

Configure connection variables in your shell session (use Windows/Kerberos Integrated Auth `-E` or export `SQLCMDUSER` / `SQLCMDPASSWORD` in your environment rather than placing secrets in scripts or history):

```bash
# Example (macOS/Linux zsh/bash) — adjust server/auth options for your environment
export SQLCMDSERVER="localhost,1433"
export SQLCMDDBNAME="SatisStokTest"

# Deploy production scripts first (only after implementation is complete)
for f in sql/01_schema.sql sql/02_data.sql sql/03_sp.sql sql/04_triggers.sql; do
  sqlcmd -S "$SQLCMDSERVER" -d "$SQLCMDDBNAME" -C -I -b -i "$f" || exit 1
done

# Run sequential verification suite (00..05); -b aborts immediately on THROW 59000
for t in \
  tests/00_schema_assertions.sql \
  tests/01_seed_assertions.sql \
  tests/02_order_procedure_tests.sql \
  tests/03_price_trigger_tests.sql \
  tests/04_return_trigger_tests.sql \
  tests/05_reporting_reconciliation.sql; do
  echo "=== Running $t ==="
  sqlcmd -S "$SQLCMDSERVER" -d "$SQLCMDDBNAME" -C -I -b -i "$t" || exit 1
done

# Execute report query for control-total comparison
sqlcmd -S "$SQLCMDSERVER" -d "$SQLCMDDBNAME" -C -I -b -i sql/05_query.sql
```

> **Note:** `-I` enables `QUOTED_IDENTIFIER ON` in `sqlcmd` (mandatory per `docs/DATA_DICTIONARY.md` §1.4 to avoid `Msg 1934` on filtered indexes and `PERSISTED` computed columns). `-b` instructs `sqlcmd` to exit with a non-zero status code when a script raises `THROW 59000` (meaning one or more assertions in `#TestResults` failed). Remove `-C` if using a trusted TLS certificate; add `-E` when using Windows/Integrated Authentication.

### Method C — Concurrency Execution (`06_concurrency_test_instructions.md`)

Do **not** append `06` into a sequential `for` loop. Open two independent terminals/tabs (`Session A` and `Session B`) plus a monitoring tab (`Session C`), or launch two concurrent background `sqlcmd` jobs synchronized via `WAITFOR TIME` as shown in Section 3 (Test 1C) of `tests/06_concurrency_test_instructions.md`.

---

## 4. Interpreting Results & Pass Criteria

- **Pass Condition:** Zero rows with `Status = 'FAIL'` in `#TestResults`, exit code `0`, `PostCleanupLedgerMismatches = 0`, and all two-session scenarios in `06` verified with live DMV blocking proof (`sys.dm_exec_requests` / `sys.dm_tran_locks`) and non-negative stock / cumulative return invariants.
- **Failure Handling:** Do **not** weaken assertions or skip failing tests. Record the failing `TestID`, `Expected`, `Actual`, SQL Server version, and reproduction steps, and report the defect to the Orchestrator / SQL Developer.

See `docs/TEST_STRATEGY.md` for full test-layer definitions, detailed scenario matrices, and concurrency verification principles.
