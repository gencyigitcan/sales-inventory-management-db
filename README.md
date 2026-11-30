# Sales & Inventory Management Database System
## Enterprise Multi-Warehouse Relational Database Architecture (Microsoft SQL Server 2019+)

[![SQL Server](https://img.shields.io/badge/MS%20SQL%20Server-2019%2B%20%28Compat%20150%2B%29-blue.svg?logo=microsoftsqlserver)](https://www.microsoft.com/sql-server)
[![T-SQL](https://img.shields.io/badge/Language-T--SQL-blue.svg)](https://learn.microsoft.com/sql/t-sql/)
[![ACID Compliant](https://img.shields.io/badge/ACID-Strict%20%26%20Zero--NOLOCK-success.svg)]()
[![Schema](https://img.shields.io/badge/Tables-20%20Normalized-orange.svg)]()
[![Ledger Reconciliation](https://img.shields.io/badge/Ledger%20Reconciliation-100%25%20Verified-brightgreen.svg)]()
[![Test Suite](https://img.shields.io/badge/Tests-100%25%20Automated%20Assertions-green.svg)]()

> **Languages / Diller:** [English Overview (README.md)](README.md) | [Türkçe Kılavuz (README_TR.md)](README_TR.md) | [Requirements & Usage Guide](docs/en/REQUIREMENTS_AND_USAGE_GUIDE.md) | [Documentation Index](docs/README.md)

This repository contains a production-grade, highly concurrent, auditable Microsoft SQL Server 2019+ relational database architecture designed for an enterprise distribution company operating across multiple fulfillment warehouses.

The system enforces strict transactional integrity, zero dirty reads (Zero-NOLOCK), double-entry stock movement ledger reconciliation, deterministic deadlock avoidance, and comprehensive 12-month analytical reporting powered by recursive CTEs and window functions.

---

## 🧭 Repository Navigation Map

The repository is organized cleanly so that engineers, architects, and evaluators can immediately locate any artifact:

```
├── sql/                                 # Production SQL Deployment Scripts
│   ├── en/                              # English Commented SQL Scripts (01..05)
│   ├── tr/                              # Türkçe Açıklamalı SQL Kodları (01..05)
│   ├── 01_schema.sql                    # Phase 1: 20 Tables, PK, FK, CHECK, DEFAULT, UQ & Indexes
│   ├── 02_data.sql                      # Phase 2: Seed Data, 220 Orders, 100% Stock Ledger Match
│   ├── 03_sp.sql                        # Phase 3: dbo.sp_SiparisOlustur (TVP, Atomic Lock, Rollback)
│   ├── 04_triggers.sql                  # Phase 4: Price Change Audit & Return Stock Triggers
│   ├── 05_query.sql                     # Phase 5: Canonical 31-Column Unified Analytical Report
│   └── README.md                        # Deployment Guide & Language Navigator
│
├── docs/                                # Technical Specifications & Architecture Documents
│   ├── en/                              # 🇬🇧 ENGLISH DOCUMENTATION SUITE (15 Documents)
│   │   ├── README.md                    # Documentation Index & Catalog
│   │   ├── LIVE_TEST_AND_VERIFICATION_GUIDE.md # Live Test Queries, Scenarios & Verification Playbook
│   │   ├── TASK_REQUIREMENTS_AND_RESULTS.md # Task Requirements, Queries & Live Outputs
│   │   ├── REQUIREMENTS_AND_USAGE_GUIDE.md  # Comprehensive Operational Guide
│   │   ├── VSCODE_MSSQL_GUIDE.md        # VS Code & MS SQL Setup and Execution Guide
│   │   ├── DATA_DICTIONARY.md           # 20-Table Data Dictionary & Type Contracts
│   │   ├── DECISIONS.md                 # Architectural Decision Records (D01 – D20)
│   │   ├── PERFORMANCE_NOTES.md         # Indexing, Sargability & Execution Plan Review
│   │   ├── REQUIREMENTS_TRACEABILITY.md # Functional Requirements Traceability Matrix
│   │   ├── TEST_STRATEGY.md             # Automated Test Harness & Concurrency Strategy
│   │   ├── ACCEPTANCE_CRITERIA.md       # Acceptance Criteria Verification Evidence
│   │   ├── DELIVERY_CHECKLIST.md        # Independent Audit Sign-off Checklist
│   │   ├── WORKFLOW.md                  # Development Phases Review Log
│   │   ├── ARCHITECTURE.md              # Multi-tier Relational Architecture Model
│   │   └── PROJECT_OVERVIEW.md          # Multi-warehouse Business Context & Domain
│   ├── tr/                              # 🇹🇷 TÜRKÇE DOKÜMANTASYON SETİ (15 Doküman)
│   └── README.md                        # Bilingual Documentation Portal
│
├── tests/                               # Automated Verification & Assertion Suite
│   ├── en/                              # 🇬🇧 English Testing Guides & Concurrency Walkthroughs
│   ├── tr/                              # 🇹🇷 Türkçe Test Kılavuzları & Eşzamanlılık Senaryoları
│   ├── run_all_tests.sh                 # One-Click Automated Bash Test Runner
│   ├── 00_schema_assertions.sql         # Schema, Table, FK, CHECK and Index Assertions (13 Tests)
│   ├── 01_seed_assertions.sql           # Seed Data & Ledger Reconciliation Assertions (8 Tests)
│   ├── 02_order_procedure_tests.sql     # Order Procedure & Rollback Assertions (12 Tests)
│   ├── 03_price_trigger_tests.sql       # Price Change Trigger & No-Op Audit Tests (8 Tests)
│   ├── 04_return_trigger_tests.sql      # Return Trigger, Overrun Cap & Terminal Tests (16 Tests)
│   ├── 05_reporting_reconciliation.sql  # Mathematical Reconciliation Control Suite (9 Tests)
│   └── README.md                        # Verification Guide & Language Portal
│
├── README.md                            # English Master README (This File)
├── README_TR.md                         # Turkish Master README
└── .gitignore                           # Git Ignore Rules
```

---

## ⚡ Quickstart (Deploy & Verify in 3 Steps)

### 1. Create the Database & Enable RCSI
```sql
CREATE DATABASE SatisStokDB COLLATE Turkish_CI_AS;
GO
ALTER DATABASE SatisStokDB SET READ_COMMITTED_SNAPSHOT ON WITH ROLLBACK IMMEDIATE;
GO
```

### 2. Deploy the Production Scripts in Order
Using `sqlcmd` CLI or SQL Server Management Studio (SSMS) / Azure Data Studio / VS Code:
```bash
sqlcmd -S localhost -d SatisStokDB -U sa -P 'YourStrongPassword!' -I -i sql/01_schema.sql
sqlcmd -S localhost -d SatisStokDB -U sa -P 'YourStrongPassword!' -I -i sql/02_data.sql
sqlcmd -S localhost -d SatisStokDB -U sa -P 'YourStrongPassword!' -I -i sql/03_sp.sql
sqlcmd -S localhost -d SatisStokDB -U sa -P 'YourStrongPassword!' -I -i sql/04_triggers.sql
sqlcmd -S localhost -d SatisStokDB -U sa -P 'YourStrongPassword!' -I -i sql/05_query.sql
```

> 💡 **Visual Studio Code User?** Check our step-by-step [VS Code & MS SQL Execution Guide (docs/en/VSCODE_MSSQL_GUIDE.md)](docs/en/VSCODE_MSSQL_GUIDE.md) covering macOS Docker setup, VS Code extension configuration, and query execution.

### 3. Run the Automated Test Suite
```bash
./tests/run_all_tests.sh
```

---

## 🏛️ Domain Architecture & Relational Model

The 20 tables span 6 core operational domains:

```mermaid
graph TD
    subgraph Geo_And_Customer ["1. Geographic & Customer Domain"]
        Ulkeler --> Sehirler
        Sehirler --> MusteriAdresleri
        Musteriler --> MusteriAdresleri
    end

    subgraph Product_And_Catalog ["2. Product & Supplier Catalog"]
        Kategoriler -->|Recursive UstKategoriID| Kategoriler
        Kategoriler --> Urunler
        Markalar --> Urunler
        Tedarikciler --> UrunTedarikci
        Urunler --> UrunTedarikci
        Urunler --> FiyatGecmisi
    end

    subgraph Inventory_Ledger ["3. Multi-Warehouse Inventory & Ledger"]
        Sehirler --> Depolar
        Depolar --> Stoklar
        Urunler --> Stoklar
        Stoklar -->|Authoritative Audit| StokHareketleri
    end

    subgraph Organization ["4. Org Hierarchy & Sales Team"]
        Departmanlar --> Calisanlar
        Calisanlar -->|Self-Referencing YoneticiID| Calisanlar
    end

    subgraph Order_Processing ["5. Order Entry & Details"]
        MusteriAdresleri -->|Address Ownership| Siparisler
        Depolar --> Siparisler
        Calisanlar --> Siparisler
        Siparisler --> SiparisDetaylari
        Urunler --> SiparisDetaylari
    end

    subgraph Settlement_And_Returns ["6. Settlement, Shipping & Returns"]
        Siparisler --> Odemeler
        Siparisler --> Kargolar
        SiparisDetaylari --> Iadeler
        Depolar --> Iadeler
    end
```

---

## 🛡️ Key Architectural Invariants

| Invariant | Implementation Mechanism | Technical Guarantee |
|---|---|---|
| **Zero Dirty Reads** | Strict ACID compliance; no `NOLOCK` or `READ UNCOMMITTED` across all files. | Prevents reading uncommitted or torn pages; guarantees transactional correctness. |
| **Deterministic Locking** | `sp_SiparisOlustur` and triggers lock rows strictly in `UrunID ASC` and `SiparisDetayID ASC` order. | Eliminates reverse-order deadlocks (`Msg 1205`) under high concurrent traffic. |
| **All-or-Nothing Rollback** | `SET XACT_ABORT ON` and `TRY...CATCH`; insufficient stock throws `50010` and rolls back. | Guarantees zero partial order insertion or orphaned stock ledger changes (0 side effects). |
| **100% Ledger Match** | Double-entry `StokHareketleri` with constrained `Yon IN (1, -1)` and `HareketTipi`. | `Stoklar.Miktar == SUM(StokHareketleri.Miktar * Yon)` is mathematically verified. |
| **Snapshot Pricing** | `SiparisDetaylari` records unit price and customer discount at the exact moment of order placement. | Future price revisions or discount policy updates will never mutate historical order records. |
| **Persisted Calculations** | 5 computed columns (`SatirBrutTutar`, `IndirimTutari`, `SatirNetTutar`, `KDVTutari`, `SatirToplami`) are `PERSISTED NOT NULL`. | Evaluated at write time; eliminates repeated runtime arithmetic CPU overhead. |
| **Anti-Fanout Reporting** | Payments and shipments pre-aggregated by `SiparisID` before joining order lines. | Eliminates Cartesian product explosion, prevents inflated metrics, and minimizes memory grants. |

---

## 📚 Complete Documentation Suite

Detailed guides with runnable SQL examples, error codes, and live outputs:

1. **[Task Requirements, Queries & Live Outputs](docs/en/TASK_REQUIREMENTS_AND_RESULTS.md) / [Türkçe Versiyon](docs/tr/TASK_GEREKSINIMLERI_VE_SONUCLAR.md):**
   - Direct item-by-item mapping of every specification requirement to executable SQL verification scripts and actual returned database output tables.
2. **[Requirements, Queries & Output Analysis Guide](docs/en/REQUIREMENTS_AND_USAGE_GUIDE.md) / [Türkçe Versiyon](docs/tr/GEREKSINIMLER_VE_KULLANIM_KILAVUZU.md):**
   - Step-by-step breakdown of all required features, verification queries, expected results, and output interpretations.
3. **[Data Dictionary](docs/en/DATA_DICTIONARY.md) / [Türkçe Versiyon](docs/tr/DATA_DICTIONARY.md):**
   - Column-level definitions, datatypes, default constraints, check constraints, and computed column formulas for all 20 tables.
4. **[Architectural Decision Records (ADR)](docs/en/DECISIONS.md) / [Türkçe Versiyon](docs/tr/DECISIONS.md):**
   - Decisions D01 through D20 covering currency, discount precedence, locking, return lifecycles, and window boundaries.
5. **[Performance & Execution Plan Notes](docs/en/PERFORMANCE_NOTES.md) / [Türkçe Versiyon](docs/tr/PERFORMANCE_NOTES.md):**
   - Covering indexes, sargability, anti-fanout memory optimization, and SQL Server 2019 execution plan analysis.
6. **[Two-Session Concurrency Verification](tests/en/06_concurrency_test_instructions.md) / [Türkçe Versiyon](tests/tr/06_concurrency_test_instructions.md):**
   - Real multi-session terminal walkthrough for oversell prevention and concurrent return quota isolation.

---

## 📄 License & Attribution

This project is an open-source reference implementation of enterprise SQL Server database design, data integrity, and high-concurrency architecture. Free to explore, test, and use under the standard MIT terms.
