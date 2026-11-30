# VS Code & MS SQL Server Setup and Execution Guide
## Sales and Inventory Management Database System

> **Turkish Version / Türkçe Versiyon:** [VS Code & MS SQL Kurulum Kılavuzu (VSCODE_MSSQL_KILAVUZU.md)](../tr/VSCODE_MSSQL_KILAVUZU.md)  
> **Related Guides:** [Task Requirements & Live Outputs](TASK_REQUIREMENTS_AND_RESULTS.md) | [Requirements & Usage Guide](REQUIREMENTS_AND_USAGE_GUIDE.md) | [Data Dictionary](DATA_DICTIONARY.md)

This step-by-step guide explains how to set up, deploy, execute, and verify the multi-warehouse **Sales and Inventory Management Database System** using **Visual Studio Code** and the official **SQL Server (mssql)** extension.

---

## 📋 Prerequisites & Environment Setup

1. **Visual Studio Code:** Download and install from [code.visualstudio.com](https://code.visualstudio.com/) if not already installed.
2. **A Running SQL Server 2019+ Instance:**
   - **macOS (Docker):** The recommended way to run SQL Server on macOS is via Docker:
     ```bash
     # SQL Server 2022 container for Apple Silicon (M1/M2/M3) or Intel Mac:
     docker run -e "ACCEPT_EULA=Y" -e "MSSQL_SA_PASSWORD=SatisStok2026!" \
       -p 1433:1433 --name sqlserver -d \
       mcr.microsoft.com/azure-sql-edge
     ```
     *(For Intel Macs, `mcr.microsoft.com/mssql/server:2022-latest` is also fully supported).*
   - **Windows:** Local SQL Server 2019/2022 Developer or Express Edition, or Docker.
   - **Remote Server / Azure SQL:** Any reachable SQL Server 2019+ endpoint.

---

## 🛠️ Step 1: Install the "SQL Server (mssql)" Extension in VS Code

1. Open VS Code.
2. Click the **Extensions** icon in the Activity Bar on the side (Shortcut: `Cmd + Shift + X` on Mac, `Ctrl + Shift + X` on Windows).
3. Search for **`SQL Server (mssql)`**.
4. Locate the extension published by **Microsoft** and click **Install**.

*(Once installed, a new SQL Server icon will appear in the Activity Bar).*

---

## 🔌 Step 2: Connect to SQL Server (Add Connection Profile)

1. Click the **SQL Server** icon on the left Activity Bar.
2. Click the **`+` (Add Connection)** button next to **CONNECTIONS** (or press `Cmd + Shift + P` and type `MS SQL: Connect`).
3. Follow the prompts in the Command Palette:
   - **Server name:** `localhost` *(or remote server hostname/IP)*
   - **Database name:** Leave blank and press `Enter` (will default to `master`)
   - **Authentication Type:** `SQL Login`
   - **User name:** `sa`
   - **Password:** Your SA password *(e.g. `SatisStok2026!`)*
   - **Save Password:** `Yes`
   - **Profile Name:** `SatisStok-Local` *(or any preferred label)*
   - **Trust Server Certificate:** `True` *(or `Yes`)*

Once connected, your server node will appear in the Connections tree with a green status indicator.

---

## 🗄️ Step 3: Create the `SatisStokDB` Database

1. Open a new query file in VS Code (`Cmd + N` or `Ctrl + N`).
2. Set the language mode in the bottom-right corner to **SQL**.
3. Paste the following setup script:
   ```sql
   -- 1. Create Database
   IF DB_ID('SatisStokDB') IS NULL
   BEGIN
       CREATE DATABASE SatisStokDB COLLATE Turkish_CI_AS;
   END;
   GO

   USE SatisStokDB;
   GO

   -- 2. Enable Read Committed Snapshot Isolation (RCSI)
   ALTER DATABASE SatisStokDB SET READ_COMMITTED_SNAPSHOT ON WITH ROLLBACK IMMEDIATE;
   GO
   ```
4. Execute the query:
   - macOS: `Cmd + Shift + E` (or right-click and select **Execute Query**)
   - Windows: `Ctrl + Shift + E`
5. Verify in the **Results** and **Messages** pane that `Commands completed successfully.` is returned.

---

## 🚀 Step 4: Execute SQL Production Scripts in Order

> [!IMPORTANT]
> To satisfy foreign key dependencies and data integrity constraints, execute the scripts in the **exact sequential order** below:

Open your project workspace in VS Code and execute each file using **Execute Query** (`Cmd + Shift + E`):

### 1. Relational Schema (`sql/en/01_schema.sql` or `sql/01_schema.sql`)
- **Scope:** 20 tables, PK, FK, CHECK, DEFAULT, and UNIQUE constraints, TVP type (`dbo.SiparisKalemType`), sequence (`dbo.Seq_SiparisNo`), and covering indexes.
- **Execution:** Open file -> Ensure active database is `SatisStokDB` -> Press `Cmd + Shift + E`.
- **Expected Result:** `Commands completed successfully.`

### 2. Deterministic Seed Data (`sql/en/02_data.sql` or `sql/02_data.sql`)
- **Scope:** Populates all 20 tables, generates **220 orders** across 12 calendar months, 432 order detail lines, and reconciles the inventory ledger 100%.
- **Execution:** Open file -> Press `Cmd + Shift + E`.
- **Expected Result:** `(X rows affected)` and `Commands completed successfully.`

### 3. Order Placement Stored Procedure (`sql/en/03_sp.sql` or `sql/03_sp.sql`)
- **Scope:** Creates `dbo.sp_SiparisOlustur` (TVP parameter, ascending `UrunID` lock ordering, TOCTOU guard, and all-or-nothing rollback).
- **Execution:** Open file -> Press `Cmd + Shift + E`.
- **Expected Result:** `Commands completed successfully.`

### 4. Business Rule Triggers (`sql/en/04_triggers.sql` or `sql/04_triggers.sql`)
- **Scope:** Creates `dbo.trg_Urunler_FiyatDegisim` (price change audit trail) and `dbo.trg_Iadeler_StokIade` (stock restoration and over-return prevention).
- **Execution:** Open file -> Press `Cmd + Shift + E`.
- **Expected Result:** `Commands completed successfully.`

### 5. Analytical Reporting Query (`sql/en/05_query.sql` or `sql/05_query.sql`)
- **Scope:** Executes the unified 31-column canonical reporting query across Category × City × Month with recursive roll-up and LAG MoM %.
- **Execution:** Open file -> Press `Cmd + Shift + E`.
- **Expected Result:** A 31-column canonical result grid appears in the VS Code Results pane!

---

## 🧪 Step 5: Run Automated Verification Tests

To verify end-to-end correctness directly inside VS Code, open and execute the assertion scripts from the `tests/` folder:

1. **`tests/00_schema_assertions.sql`:**
   - Validates that all 20 tables, 28 FKs, constraints, and indexes strictly match architectural contracts. All assertions should return `PASS`.
2. **`tests/01_seed_assertions.sql`:**
   - Verifies 220 orders and confirms zero discrepancy between `Stoklar` and `StokHareketleri` (`NonReconciledDepoProductCount = 0`).
3. **`tests/02_order_procedure_tests.sql`:**
   - Verifies successful order placement, shortage error throwing (`THROW 50010`), and atomic transaction rollback.
4. **`tests/03_price_trigger_tests.sql` & `tests/04_return_trigger_tests.sql`:**
   - Tests no-op price update suppression, return quota cap enforcement (`THROW 50020`), and terminal state protection (`THROW 50030`).
5. **`tests/05_reporting_reconciliation.sql`:**
   - Compares the reporting query output against independent mathematical control totals.

---

## 💡 Productivity Tips for VS Code MS SQL

- **Switch Active Database:** Click the database name in the bottom status bar or press `Cmd + Shift + P` -> `MS SQL: Use Database` to toggle to `SatisStokDB`.
- **Execute Selected Text:** Select any highlighted block of SQL and press `Cmd + Shift + E` to execute only that fragment.
- **Export Result Sets:** Use the action icons on the top-right of the Results pane to export output directly to **CSV**, **JSON**, or **Excel**.

---

## ❓ Troubleshooting Common Connection Issues

| Issue | Root Cause | Resolution |
|---|---|---|
| **Cannot connect to localhost** | Docker container or SQL Server service is stopped | Run `docker ps` in terminal and start container (`docker start sqlserver`). |
| **Login failed for user 'sa'** | Incorrect password | Delete connection profile and re-enter correct SA password. |
| **Certificate chain not trusted** | Strict SSL certificate validation | Enable `Trust Server Certificate: True` in connection settings. |
| **Invalid object name 'dbo.Stoklar'** | Context set to `master` instead of `SatisStokDB` | Add `USE SatisStokDB; GO` at top of file or select `SatisStokDB` in bottom toolbar. |
