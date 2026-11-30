# Documentation Guide & Architecture Catalog
## Master Technical Specifications & Operational Guides Index

This directory contains the complete technical specifications, architectural decision records (ADRs), data dictionary, test strategy, and operational usage guides for the **Sales & Inventory Management Database System (Microsoft SQL Server 2019+)**.

All documents are categorized below to provide immediate clarity for software engineers, database architects, and evaluators.

> **Turkish Version / Türkçe Versiyon:** [Dokümantasyon Rehberi (README.md)](../tr/README.md)

---

## 📌 Quick Access & Primary Guides

| Document | Lang | Purpose |
|---|---|---|
| **[LIVE_TEST_AND_VERIFICATION_GUIDE.md](LIVE_TEST_AND_VERIFICATION_GUIDE.md)** | ENG | **Live Test & Verification Guide:** Ready-to-execute copy-paste scripts for `sp_SiparisOlustur`, triggers, and analytical reports with dynamic entity binding and error handling. |
| **[TASK_REQUIREMENTS_AND_RESULTS.md](TASK_REQUIREMENTS_AND_RESULTS.md)** | ENG | **Task Requirements & Results:** Item-by-item breakdown of task specifications, executable verification queries, actual returned live data tables, and architectural analysis. |
| **[REQUIREMENTS_AND_USAGE_GUIDE.md](REQUIREMENTS_AND_USAGE_GUIDE.md)** | ENG | **Usage Guide:** Full requirement breakdown, executable verification queries, parameter examples, expected vs. live returned outputs, and business logic analysis. |
| **[VSCODE_MSSQL_GUIDE.md](VSCODE_MSSQL_GUIDE.md)** | ENG | **VS Code Setup & Execution Guide:** SQL Server setup on macOS (Docker) and Windows, VS Code mssql extension configuration, and step-by-step query execution manual. |
| **[DATA_DICTIONARY.md](DATA_DICTIONARY.md)** | ENG/TR | **Data Dictionary:** Complete specifications for all 20 tables: column types, PK/FK relationships, CHECK constraints, 5 PERSISTED computed columns, and indexes. |
| **[DECISIONS.md](DECISIONS.md)** | ENG/TR | **Architectural Decisions (D01–D20):** Frozen design decisions covering currency, ledger reconciliation, deterministic locking order, return rules, and revenue formulation. |
| **[PERFORMANCE_NOTES.md](PERFORMANCE_NOTES.md)** | ENG | **Performance & Execution Plan:** Sargability analysis, covering range index seek designs, anti-fanout memory optimization, and query execution plan reviews. |

---

## 📂 Catalog Directory Map

### 1. System Design & Data Model
- **[DATA_DICTIONARY.md](DATA_DICTIONARY.md):**
  - Full relational schema covering Ulkeler, Sehirler, Musteriler, MusteriAdresleri, Kategoriler, Markalar, Urunler, Tedarikciler, UrunTedarikci, Depolar, Stoklar, StokHareketleri, Departmanlar, Calisanlar, Siparisler, SiparisDetaylari, Odemeler, Kargolar, Iadeler, and FiyatGecmisi.
- **[ARCHITECTURE.md](ARCHITECTURE.md):**
  - Multi-tier data integrity model (Declarative Constraints -> Procedural Concurrency -> Set-based Triggers -> Reconciliation).
- **[PROJECT_OVERVIEW.md](PROJECT_OVERVIEW.md):**
  - Multi-warehouse enterprise distribution business context and domain boundaries.

### 2. Architectural Decisions & Business Rules
- **[DECISIONS.md](DECISIONS.md):**
  - `D01`–`D05`: Currency definition, precision, customer discount rates (0%–30%), address validation, and order header totals.
  - `D06`–`D12`: Price snapshotting, double-entry stock ledger, deterministic `UPDLOCK, HOLDLOCK` ordering, return lifecycle, and cumulative caps.
  - `D13`–`D20`: Payment completion, shipment tracking, recursive category roll-up, 12-month calendar continuity, `LAG()` MoM % change, and employee sales ranking.

### 3. Usage, Verification Queries & Output Analysis
- **[REQUIREMENTS_AND_USAGE_GUIDE.md](REQUIREMENTS_AND_USAGE_GUIDE.md):**
  - **Requirement 1 (DDL & Seed Data):** 20 tables and 220 order verification queries, 100% ledger-to-stock match output.
  - **Requirement 2 (`sp_SiparisOlustur`):** TVP call syntax, insufficient stock (`THROW 50010`) error output, atomic rollback, and deadlock avoidance.
  - **Requirement 3 (Triggers):** `trg_Urunler_FiyatDegisim` no-op audit tests; `trg_Iadeler_StokIade` stock restoration and excessive return (`THROW 50020`) error output.
  - **Requirement 4 (Reporting Query):** Single 31-column `UNION ALL` query output, Category × City × Month analytics, and Top 3 sales employees per department.
  - **Requirement 5 (Bonus Indexing & Plan):** Covering index seek strategy and execution plan analysis.

### 4. Quality Assurance, Test Harness & Traceability
- **[REQUIREMENTS_TRACEABILITY.md](REQUIREMENTS_TRACEABILITY.md):**
  - Mapping of all requirements (R01–R25) to exact code files (`../sql/*.sql`) and automated test files (`../tests/*.sql`).
- **[TEST_STRATEGY.md](TEST_STRATEGY.md):**
  - Schema assertions, seed reconciliation, stored procedure tests, trigger lifecycle, reporting reconciliation, and two-session concurrency test instructions.
- **[ACCEPTANCE_CRITERIA.md](ACCEPTANCE_CRITERIA.md):**
  - Complete checklist of all acceptance criteria and Definition of Done verification evidence (`[x]`).
- **[DELIVERY_CHECKLIST.md](DELIVERY_CHECKLIST.md):**
  - Final delivery audit checklist and independent review sign-offs.
- **[WORKFLOW.md](WORKFLOW.md):**
  - Development phase logs, revisions, and approval audit records from Phase 0 to Phase 6.

---

## 🛠️ Code and Test Mappings

| SQL Script | Specification Document | Verification Test Script |
|---|---|---|
| **[sql/en/01_schema.sql](../../sql/en/01_schema.sql)** | [DATA_DICTIONARY.md](DATA_DICTIONARY.md) | `tests/00_schema_assertions.sql` |
| **[sql/en/02_data.sql](../../sql/en/02_data.sql)** | [REQUIREMENTS_AND_USAGE_GUIDE.md](REQUIREMENTS_AND_USAGE_GUIDE.md) §2 | `tests/01_seed_assertions.sql` |
| **[sql/en/03_sp.sql](../../sql/en/03_sp.sql)** | [REQUIREMENTS_AND_USAGE_GUIDE.md](REQUIREMENTS_AND_USAGE_GUIDE.md) §3 | `tests/02_order_procedure_tests.sql`, `tests/en/06_concurrency_test_instructions.md` |
| **[sql/en/04_triggers.sql](../../sql/en/04_triggers.sql)** | [REQUIREMENTS_AND_USAGE_GUIDE.md](REQUIREMENTS_AND_USAGE_GUIDE.md) §4 | `tests/03_price_trigger_tests.sql`, `tests/04_return_trigger_tests.sql` |
| **[sql/en/05_query.sql](../../sql/en/05_query.sql)** | [REQUIREMENTS_AND_USAGE_GUIDE.md](REQUIREMENTS_AND_USAGE_GUIDE.md) §5 | `tests/05_reporting_reconciliation.sql` |
