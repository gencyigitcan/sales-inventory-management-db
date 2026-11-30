# SQL Production Scripts & Deployment Guide
## Sales and Inventory Management Database System (Microsoft SQL Server 2019+)

> **Turkish Version / Türkçe Versiyon:** [Dağıtım Kılavuzu (README_TR.md)](README_TR.md)

This directory contains the five core production-ready T-SQL scripts. For maximum accessibility, scripts are organized into dedicated **English (`sql/en/`)** and **Turkish (`sql/tr/`)** folders:

- 🇬🇧 **[English Commented SQL Scripts (sql/en/)](en/README.md)**: Production scripts with comprehensive English comments and architecture notes.
- 🇹🇷 **[Türkçe Açıklamalı SQL Kodları (sql/tr/)](tr/README.md)**: Production scripts with rich Turkish inline comments explaining every operation.

---

## 🚀 Execution Order

Scripts **must be executed in the exact sequential order** shown below:

| Order | File (English) | File (Turkish) | Description |
|:---:|---|---|---|
| **1** | [`sql/en/01_schema.sql`](en/01_schema.sql) | [`sql/tr/01_schema.sql`](tr/01_schema.sql) | 20 Tables, TVP Type, Sequence, PKs, 28 FKs, CHECK, DEFAULT, UNIQUE, and Indexes. |
| **2** | [`sql/en/02_data.sql`](en/02_data.sql) | [`sql/tr/02_data.sql`](tr/02_data.sql) | Deterministic seed data across 20 tables, 220 orders, 100% ledger reconciliation. |
| **3** | [`sql/en/03_sp.sql`](en/03_sp.sql) | [`sql/tr/03_sp.sql`](tr/03_sp.sql) | `dbo.sp_SiparisOlustur`: TVP, ordered locking, TOCTOU guard, atomic rollback. |
| **4** | [`sql/en/04_triggers.sql`](en/04_triggers.sql) | [`sql/tr/04_triggers.sql`](tr/04_triggers.sql) | `trg_Urunler_FiyatDegisim` and `trg_Iadeler_StokIade` business triggers. |
| **5** | [`sql/en/05_query.sql`](en/05_query.sql) | [`sql/tr/05_query.sql`](tr/05_query.sql) | Single canonical 31-column reporting query with recursive roll-up and LAG MoM %. |
