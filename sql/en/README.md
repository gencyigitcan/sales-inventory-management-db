# SQL Production Scripts & Deployment Guide
## Master T-SQL Deployment Artifacts (English)

This directory contains the five core production-ready T-SQL scripts for the **Sales & Inventory Management Database System (Microsoft SQL Server 2019+)**.

All scripts are strictly **idempotent (re-runnable)**, fully ANSI-compliant (`SET ANSI_NULLS ON`, `SET QUOTED_IDENTIFIER ON`), and validated through independent automated test suites.

> **Turkish Version / Türkçe Versiyon:** [Dağıtım Kılavuzu (../tr/README.md)](../tr/README.md)

---

## 🚀 Execution Order

Scripts **must be executed in the exact sequential order** shown below:

```
01_schema.sql ──► 02_data.sql ──► 03_sp.sql ──► 04_triggers.sql ──► 05_query.sql
```

| # | File Name | Purpose | Specification | Verifying Test |
|---|---|---|---|---|
| **01** | **[01_schema.sql](01_schema.sql)** | Sequence, TVP type, 20 relational tables, 28 FKs (`NO ACTION`), 28 UQs, CHECK constraints, 5 PERSISTED NOT NULL computed columns, and covering indexes. | [DECISIONS.md](../../docs/en/DECISIONS.md) (D01–D05), [DATA_DICTIONARY.md](../../docs/en/DATA_DICTIONARY.md) | `../../tests/en/00_schema_assertions.sql` |
| **02** | **[02_data.sql](02_data.sql)** | Deterministic seed data across all 20 tables, 220 orders (210 active, 10 cancelled; across 12 calendar months), and 100% stock-to-ledger reconciliation. | [DECISIONS.md](../../docs/en/DECISIONS.md) (D07, D16, D20) | `../../tests/en/01_seed_assertions.sql` |
| **03** | **[03_sp.sql](03_sp.sql)** | `dbo.sp_SiparisOlustur` stored procedure. TVP input, TOCTOU race safety, deterministic ascending stock locking (`UrunID ASC`), and atomic rollback (`THROW 50010`). | [DECISIONS.md](../../docs/en/DECISIONS.md) (D01–D09, D20) | `../../tests/en/02_order_procedure_tests.sql`, `../../tests/en/06_concurrency_test_instructions.md` |
| **04** | **[04_triggers.sql](04_triggers.sql)** | `dbo.trg_Urunler_FiyatDegisim` (set-based price audit logging) and `dbo.trg_Iadeler_StokIade` (terminal record guard, RCSI-safe 2-statement locking, and inventory restoration). | [DECISIONS.md](../../docs/en/DECISIONS.md) (D06, D08–D12) | `../../tests/en/03_price_trigger_tests.sql`, `../../tests/en/04_return_trigger_tests.sql` |
| **05** | **[05_query.sql](05_query.sql)** | Canonical 31-column unified analytical report in a single `WITH ... SELECT ... UNION ALL` statement (Recursive category tree, 12-month continuous grid, LAG MoM %, Top products, and Top 3 employees). | [DECISIONS.md](../../docs/en/DECISIONS.md) (D13–D20) | `../../tests/en/05_reporting_reconciliation.sql` |

---

## 🛡️ Core Engineering Invariants
1. **Zero Dirty Reads (Strict Zero-NOLOCK):** Neither `NOLOCK` nor `READ UNCOMMITTED` is used anywhere in the codebase; all read and write queries strictly adhere to ACID principles and Snapshot / RCSI compatibility.
2. **Deterministic Deadlock Prevention:** Both the stored procedure and triggers acquire locks strictly in primary key ascending order (`UrunID ASC`, `SiparisDetayID ASC`), making cyclic lock deadlocks impossible.
3. **Exact Mathematical Reconciliation:** Header totals match detail sums (`Siparisler = SUM(SiparisDetaylari)`), and on-hand stock matches ledger movements (`Stoklar = SUM(StokHareketleri)`) to the penny at all times.
