# Two-Session Concurrency Verification Instructions (`tests/en/06_concurrency_test_instructions.md`)

> **Turkish Version / Türkçe Versiyon:** [Eşzamanlılık Test Talimatları (../tr/06_concurrency_test_instructions.md)](../tr/06_concurrency_test_instructions.md)

> **Mandatory Rule:** Sequential tests (`02_order_procedure_tests.sql` and `04_return_trigger_tests.sql`) **do not** prove concurrency safety. You must execute every scenario below using **at least two genuine, independent SQL Server sessions** (e.g., two separate SSMS / Azure Data Studio query tabs or two separate `sqlcmd` connections) plus an optional third monitoring tab (`Session C`).
>
> **Safety Warning:** Run only on a **disposable test database** after `sql/01_schema.sql`, `sql/02_data.sql`, `sql/03_sp.sql`, and `sql/04_triggers.sql` have been applied. Never commit passwords or local connection strings.

---

## 0. Scope, Contracts & Environment Baseline

| Area | Target Objects | Approved Decisions & Requirements | Concurrency Guarantee Under Test |
|---|---|---|---|
| **Scenario 1 (1A / 1B / 1C)** | `dbo.sp_SiparisOlustur`, `dbo.Stoklar`, `dbo.StokHareketleri` | `D04`, `D08`, `D09`, `R11` | `UPDLOCK, HOLDLOCK` on `Stoklar` prevents oversell and negative stock across competing sessions (even when `READ_COMMITTED_SNAPSHOT` is `ON`). |
| **Scenario 2 (2A / 2B / 2C)** | `dbo.trg_Iadeler_StokIade`, `dbo.SiparisDetaylari`, `dbo.Iadeler`, `dbo.Stoklar` | `D08`, `D09`, `D10`, `D11`, `R15` | `UPDLOCK, HOLDLOCK` on `SiparisDetaylari` serializes concurrent returns for the same line so cumulative `'BEKLEMEDE' + 'ONAYLANDI'` never exceeds `SiparisDetaylari.Miktar`. |
| **Scenario 3** | `dbo.sp_SiparisOlustur` | `D09`, `R11` | Deterministic `(DepoID, UrunID ASC)` lock ordering prevents lock-inversion deadlocks (`1205`) when competing orders pass products in opposite TVP order. |

### Pre-Flight Environment Check (Run Once in Any Tab)

Record the output in the **Evidence Log** (Section 7) before starting:

```sql
SET NOCOUNT ON;

SELECT
    DB_NAME()                                          AS TargetDatabase,
    SERVERPROPERTY('ProductVersion')                   AS ProductVersion,
    SERVERPROPERTY('ProductMajorVersion')              AS MajorVersion,
    SERVERPROPERTY('Edition')                          AS Edition,
    d.compatibility_level                              AS CompatibilityLevel,
    d.is_read_committed_snapshot_on                    AS IsRCSIEnabled,
    d.snapshot_isolation_state_desc                    AS SnapshotIsolationState,
    CASE
        WHEN TYPE_ID(N'dbo.SiparisKalemType') IS NOT NULL
         AND OBJECT_ID(N'dbo.sp_SiparisOlustur', N'P') IS NOT NULL
         AND OBJECT_ID(N'dbo.trg_Iadeler_StokIade') IS NOT NULL
        THEN 'READY'
        ELSE 'MISSING_OBJECTS'
    END                                                AS PreFlightStatus
FROM sys.databases d
WHERE d.name = DB_NAME();
```

---

## 1. Setup: Create Isolated `QA06_*` Fixtures (Run Once Before Tests)

This script is idempotent: it removes any leftover `QA06_*` fixtures first, then creates isolated master data, inventory rows (`BASLANGIC` ledger-balanced), and one active order (`QA06_RET_ORDER`) for return-race tests.

> **Why business-key lookups?** Each session script resolves IDs dynamically using deterministic `QA06_*` codes so Session A and Session B work cleanly across separate connections without brittle hardcoded `IDENTITY` values.

```sql
/* ============================================================================
   QA06 SETUP (Run in Setup / Session A tab BEFORE opening concurrent race)
============================================================================ */
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET NOCOUNT ON;
SET XACT_ABORT ON;

IF TYPE_ID(N'dbo.SiparisKalemType') IS NULL
    THROW 59060, N'Precondition failed: dbo.SiparisKalemType does not exist.', 1;
IF OBJECT_ID(N'dbo.sp_SiparisOlustur', N'P') IS NULL
    THROW 59061, N'Precondition failed: dbo.sp_SiparisOlustur does not exist.', 1;
IF OBJECT_ID(N'dbo.trg_Iadeler_StokIade') IS NULL
    THROW 59062, N'Precondition failed: dbo.trg_Iadeler_StokIade does not exist.', 1;

IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

-- 1. Idempotent pre-cleanup of any prior QA06_* fixtures (FK child -> parent order)
DELETE sh FROM dbo.StokHareketleri sh INNER JOIN dbo.Depolar d ON sh.DepoID = d.DepoID WHERE d.DepoKodu LIKE N'QA06_%';
DELETE fg FROM dbo.FiyatGecmisi fg INNER JOIN dbo.Urunler u ON fg.UrunID = u.UrunID WHERE u.StokKodu LIKE N'QA06_%';
DELETE i  FROM dbo.Iadeler i INNER JOIN dbo.Siparisler s ON i.SiparisID = s.SiparisID INNER JOIN dbo.Musteriler m ON s.MusteriID = m.MusteriID WHERE m.MusteriKodu LIKE N'QA06_%';
DELETE k  FROM dbo.Kargolar k INNER JOIN dbo.Siparisler s ON k.SiparisID = s.SiparisID INNER JOIN dbo.Musteriler m ON s.MusteriID = m.MusteriID WHERE m.MusteriKodu LIKE N'QA06_%';
DELETE o  FROM dbo.Odemeler o INNER JOIN dbo.Siparisler s ON o.SiparisID = s.SiparisID INNER JOIN dbo.Musteriler m ON s.MusteriID = m.MusteriID WHERE m.MusteriKodu LIKE N'QA06_%';
DELETE sd FROM dbo.SiparisDetaylari sd INNER JOIN dbo.Siparisler s ON sd.SiparisID = s.SiparisID INNER JOIN dbo.Musteriler m ON s.MusteriID = m.MusteriID WHERE m.MusteriKodu LIKE N'QA06_%';
DELETE s  FROM dbo.Siparisler s INNER JOIN dbo.Musteriler m ON s.MusteriID = m.MusteriID WHERE m.MusteriKodu LIKE N'QA06_%';
DELETE st FROM dbo.Stoklar st INNER JOIN dbo.Depolar d ON st.DepoID = d.DepoID WHERE d.DepoKodu LIKE N'QA06_%';
DELETE ut FROM dbo.UrunTedarikci ut INNER JOIN dbo.Urunler u ON ut.UrunID = u.UrunID WHERE u.StokKodu LIKE N'QA06_%';
DELETE FROM dbo.Urunler WHERE StokKodu LIKE N'QA06_%';
DELETE FROM dbo.Markalar WHERE MarkaKodu LIKE N'QA06_%';
DELETE FROM dbo.Kategoriler WHERE KategoriKodu LIKE N'QA06_%';
DELETE ma FROM dbo.MusteriAdresleri ma INNER JOIN dbo.Musteriler m ON ma.MusteriID = m.MusteriID WHERE m.MusteriKodu LIKE N'QA06_%';
DELETE FROM dbo.Musteriler WHERE MusteriKodu LIKE N'QA06_%';
DELETE FROM dbo.Calisanlar WHERE SicilNo LIKE N'QA06_%';
DELETE FROM dbo.Departmanlar WHERE DepartmanKodu LIKE N'QA06_%';
DELETE FROM dbo.Depolar WHERE DepoKodu LIKE N'QA06_%';
DELETE FROM dbo.Sehirler WHERE SehirAdi LIKE N'QA06_%';
DELETE FROM dbo.Ulkeler WHERE UlkeAdi LIKE N'QA06_%';

-- 2. Create isolated QA06 fixtures
DECLARE @UlkeCode CHAR(2) = 'Q6';
IF EXISTS (SELECT 1 FROM dbo.Ulkeler WHERE UlkeKodu = 'Q6') SET @UlkeCode = 'Z6';
IF EXISTS (SELECT 1 FROM dbo.Ulkeler WHERE UlkeKodu = @UlkeCode) SET @UlkeCode = 'Y6';

DECLARE
    @UlkeID INT, @SehirID INT, @DepoID INT, @DeptID INT, @CalisanID INT,
    @KatID INT, @MarkaID INT,
    @UrunRace INT, @UrunLast1 INT, @UrunRet INT, @UrunDL1 INT, @UrunDL2 INT,
    @CustA INT, @CustB INT, @AddrA INT, @AddrB INT,
    @RetOrderID INT = NULL;

INSERT INTO dbo.Ulkeler (UlkeKodu, UlkeAdi) VALUES (@UlkeCode, N'QA06_Ulke');
SET @UlkeID = SCOPE_IDENTITY();

INSERT INTO dbo.Sehirler (UlkeID, SehirKodu, SehirAdi) VALUES (@UlkeID, N'96', N'QA06_Sehir');
SET @SehirID = SCOPE_IDENTITY();

INSERT INTO dbo.Depolar (DepoKodu, DepoAdi, SehirID, AktifMi) VALUES (N'QA06_DEPO', N'QA06_Depo', @SehirID, 1);
SET @DepoID = SCOPE_IDENTITY();

INSERT INTO dbo.Departmanlar (DepartmanKodu, DepartmanAdi) VALUES (N'QA06_DEPT', N'QA06_Satis');
SET @DeptID = SCOPE_IDENTITY();

INSERT INTO dbo.Calisanlar (SicilNo, Ad, Soyad, Email, DepartmanID, Pozisyon, AktifMi)
VALUES (N'QA06_EMP', N'QA06', N'SatisTemsilcisi', N'qa06_emp@example.com', @DeptID, N'Uzman', 1);
SET @CalisanID = SCOPE_IDENTITY();

INSERT INTO dbo.Kategoriler (KategoriKodu, KategoriAdi) VALUES (N'QA06_KAT', N'QA06_Kategori');
SET @KatID = SCOPE_IDENTITY();

INSERT INTO dbo.Markalar (MarkaKodu, MarkaAdi, UlkeID) VALUES (N'QA06_MRK', N'QA06_Marka', @UlkeID);
SET @MarkaID = SCOPE_IDENTITY();

-- Products for concurrency scenarios
INSERT INTO dbo.Urunler (StokKodu, UrunAdi, KategoriID, MarkaID, BirimFiyat, KDVOrani, AktifMi)
VALUES (N'QA06_SKU_RACE', N'QA06_Yaris_Urunu_5_Adet', @KatID, @MarkaID, 100.0000, 20.00, 1);
SET @UrunRace = SCOPE_IDENTITY();

INSERT INTO dbo.Urunler (StokKodu, UrunAdi, KategoriID, MarkaID, BirimFiyat, KDVOrani, AktifMi)
VALUES (N'QA06_SKU_LAST1', N'QA06_Son_1_Stok_Urunu', @KatID, @MarkaID, 150.0000, 20.00, 1);
SET @UrunLast1 = SCOPE_IDENTITY();

INSERT INTO dbo.Urunler (StokKodu, UrunAdi, KategoriID, MarkaID, BirimFiyat, KDVOrani, AktifMi)
VALUES (N'QA06_SKU_RET', N'QA06_Iade_Yaris_Urunu', @KatID, @MarkaID, 200.0000, 20.00, 1);
SET @UrunRet = SCOPE_IDENTITY();

INSERT INTO dbo.Urunler (StokKodu, UrunAdi, KategoriID, MarkaID, BirimFiyat, KDVOrani, AktifMi)
VALUES (N'QA06_SKU_DL1', N'QA06_Deadlock_Test_1', @KatID, @MarkaID, 50.0000, 20.00, 1);
SET @UrunDL1 = SCOPE_IDENTITY();

INSERT INTO dbo.Urunler (StokKodu, UrunAdi, KategoriID, MarkaID, BirimFiyat, KDVOrani, AktifMi)
VALUES (N'QA06_SKU_DL2', N'QA06_Deadlock_Test_2', @KatID, @MarkaID, 60.0000, 20.00, 1);
SET @UrunDL2 = SCOPE_IDENTITY();

-- Ledger-balanced initial stock
INSERT INTO dbo.Stoklar (DepoID, UrunID, Miktar)
VALUES
    (@DepoID, @UrunRace,   5.00),  -- Scenario 1A/1B: both sessions want 3.00 (3+3 > 5)
    (@DepoID, @UrunLast1,  1.00),  -- Scenario 1C: simultaneous burst for exact final 1.00 unit
    (@DepoID, @UrunRet,   20.00),  -- Scenario 2: 5.00 will be sold below, leaving 15.00
    (@DepoID, @UrunDL1,   20.00),  -- Scenario 3: deadlock prevention
    (@DepoID, @UrunDL2,   20.00);  -- Scenario 3: deadlock prevention

INSERT INTO dbo.StokHareketleri (DepoID, UrunID, HareketTipi, Yon, Miktar, ReferansTipi, Aciklama)
VALUES
    (@DepoID, @UrunRace,  'GIRIS', 1,  5.00, 'BASLANGIC', N'QA06 setup'),
    (@DepoID, @UrunLast1, 'GIRIS', 1,  1.00, 'BASLANGIC', N'QA06 setup'),
    (@DepoID, @UrunRet,   'GIRIS', 1, 20.00, 'BASLANGIC', N'QA06 setup'),
    (@DepoID, @UrunDL1,   'GIRIS', 1, 20.00, 'BASLANGIC', N'QA06 setup'),
    (@DepoID, @UrunDL2,   'GIRIS', 1, 20.00, 'BASLANGIC', N'QA06 setup');

-- Customers & Addresses
INSERT INTO dbo.Musteriler (MusteriKodu, MusteriTipi, Ad, Soyad, Email, IndirimOrani, AktifMi)
VALUES (N'QA06_CUST_A', 'BIREYSEL', N'QA06', N'MusteriA', N'qa06_ca@example.com', 0.00, 1);
SET @CustA = SCOPE_IDENTITY();

INSERT INTO dbo.Musteriler (MusteriKodu, MusteriTipi, Ad, Soyad, Email, IndirimOrani, AktifMi)
VALUES (N'QA06_CUST_B', 'BIREYSEL', N'QA06', N'MusteriB', N'qa06_cb@example.com', 0.00, 1);
SET @CustB = SCOPE_IDENTITY();

INSERT INTO dbo.MusteriAdresleri (MusteriID, SehirID, AdresBasligi, AcikAdres, AktifMi)
VALUES (@CustA, @SehirID, N'Ev', N'QA06_ADDR_A', 1);
SET @AddrA = SCOPE_IDENTITY();

INSERT INTO dbo.MusteriAdresleri (MusteriID, SehirID, AdresBasligi, AcikAdres, AktifMi)
VALUES (@CustB, @SehirID, N'Ev', N'QA06_ADDR_B', 1);
SET @AddrB = SCOPE_IDENTITY();

-- Base order for Scenario 2 (Return Race): sells 5.00 units of QA06_SKU_RET
DECLARE @RetOrderItems dbo.SiparisKalemType;
INSERT INTO @RetOrderItems (UrunID, Miktar) VALUES (@UrunRet, 5.00);

EXEC dbo.sp_SiparisOlustur
    @MusteriID   = @CustA,
    @AdresID     = @AddrA,
    @DepoID      = @DepoID,
    @CalisanID   = @CalisanID,
    @Kalemler    = @RetOrderItems,
    @SiparisNotu = N'QA06_RET_ORDER',
    @SiparisID   = @RetOrderID OUTPUT;

SELECT
    @DepoID     AS QA06_DepoID,
    @UrunRace   AS QA06_UrunRaceID,
    @UrunLast1  AS QA06_UrunLast1ID,
    @UrunRet    AS QA06_UrunRetID,
    @RetOrderID AS QA06_RetOrderID,
    (SELECT SiparisDetayID FROM dbo.SiparisDetaylari WHERE SiparisID = @RetOrderID AND UrunID = @UrunRet) AS QA06_RetDetailID;
```

---

## 2. Session C: Real-Time Lock & Blocking Monitor Script

Open a third connection (**Session C**) and run this query whenever **Session B** is blocked behind **Session A**. Capture the output as proof that genuine lock contention occurred (rather than sequential execution).

```sql
SET NOCOUNT ON;

-- 1. Active blocked requests and wait types (expected: blocking_session_id = Session A SPID, wait_type = LCK_M_U / LCK_M_X / LCK_M_RS_U)
SELECT
    r.session_id,
    r.blocking_session_id,
    r.status,
    r.command,
    r.wait_type,
    r.wait_time            AS WaitTimeMs,
    r.wait_resource,
    DB_NAME(r.database_id) AS DatabaseName,
    t.text                 AS BlockedBatchText
FROM sys.dm_exec_requests r
CROSS APPLY sys.dm_exec_sql_text(r.sql_handle) t
WHERE r.blocking_session_id <> 0
   OR r.session_id IN (SELECT blocking_session_id FROM sys.dm_exec_requests WHERE blocking_session_id <> 0);

-- 2. Lock inventory on QA06 key tables (Stoklar, SiparisDetaylari, Iadeler)
SELECT
    tl.request_session_id                        AS SPID,
    OBJECT_NAME(p.object_id)                     AS TableName,
    tl.resource_type,
    tl.request_mode,
    tl.request_status,                           -- GRANT (Session A) vs WAIT (Session B)
    tl.resource_description
FROM sys.dm_tran_locks tl
LEFT JOIN sys.partitions p
    ON tl.resource_associated_entity_id = p.hobt_id
WHERE tl.resource_database_id = DB_ID()
  AND (
      OBJECT_NAME(p.object_id) IN (N'Stoklar', N'SiparisDetaylari', N'Iadeler', N'Siparisler', N'StokHareketleri')
      OR tl.resource_associated_entity_id IN (
          OBJECT_ID(N'dbo.Stoklar'),
          OBJECT_ID(N'dbo.SiparisDetaylari'),
          OBJECT_ID(N'dbo.Iadeler')
      )
  )
ORDER BY tl.request_session_id, TableName, tl.request_status DESC;
```

---

## 3. Scenario 1: Concurrent Stock Oversell Race (`dbo.sp_SiparisOlustur`)

### Test 1A — Deterministic Blocking + Commit Path (Session A Commits, Session B Must Fail)

**Initial State:** `QA06_SKU_RACE` has `Miktar = 5.00`. Both Session A and Session B attempt to purchase `3.00` units (`3.00 + 3.00 = 6.00 > 5.00`).

#### Step 1A.1 — Run in **Session A** (Acquire Lock & Pause Before Commit)

```sql
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET NOCOUNT ON;
SET XACT_ABORT OFF;

DECLARE
    @DepoID    INT = (SELECT DepoID FROM dbo.Depolar WHERE DepoKodu = N'QA06_DEPO'),
    @CalisanID INT = (SELECT CalisanID FROM dbo.Calisanlar WHERE SicilNo = N'QA06_EMP'),
    @MusteriID INT = (SELECT MusteriID FROM dbo.Musteriler WHERE MusteriKodu = N'QA06_CUST_A'),
    @AdresID   INT,
    @UrunID    INT = (SELECT UrunID FROM dbo.Urunler WHERE StokKodu = N'QA06_SKU_RACE'),
    @SiparisID INT = NULL;

SELECT TOP (1) @AdresID = AdresID
FROM dbo.MusteriAdresleri
WHERE MusteriID = @MusteriID AND AktifMi = 1;

DECLARE @Kalemler dbo.SiparisKalemType;
INSERT INTO @Kalemler (UrunID, Miktar) VALUES (@UrunID, 3.00);

-- Open outer transaction so locks acquired by sp_SiparisOlustur remain held after SP returns
BEGIN TRANSACTION;

EXEC dbo.sp_SiparisOlustur
    @MusteriID   = @MusteriID,
    @AdresID     = @AdresID,
    @DepoID      = @DepoID,
    @CalisanID   = @CalisanID,
    @Kalemler    = @Kalemler,
    @SiparisNotu = N'QA06_SessionA_Order',
    @SiparisID   = @SiparisID OUTPUT;

SELECT
    @@SPID      AS SessionA_SPID,
    @@TRANCOUNT AS SessionA_OpenTranCount,
    @SiparisID  AS SessionA_OrderID,
    s.Miktar    AS UncommittedRemainingStock
FROM dbo.Stoklar s
WHERE s.DepoID = @DepoID AND s.UrunID = @UrunID;

-- DO NOT COMMIT YET! Leave Session A open at @@TRANCOUNT = 1 and proceed to Step 1A.2.
```

**Expected at Step 1A.1:**
- `SessionA_OpenTranCount = 1`, `SessionA_OrderID > 0`, `UncommittedRemainingStock = 2.00`.
- Session A holds `X` / `UPDLOCK, HOLDLOCK` locks on `dbo.Stoklar (DepoID, UrunID)`.

#### Step 1A.2 — Run in **Session B** (Compete for Remaining Stock; Observe Blocking)

```sql
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET NOCOUNT ON;
SET XACT_ABORT OFF;

DECLARE
    @DepoID    INT = (SELECT DepoID FROM dbo.Depolar WHERE DepoKodu = N'QA06_DEPO'),
    @CalisanID INT = (SELECT CalisanID FROM dbo.Calisanlar WHERE SicilNo = N'QA06_EMP'),
    @MusteriID INT = (SELECT MusteriID FROM dbo.Musteriler WHERE MusteriKodu = N'QA06_CUST_B'),
    @AdresID   INT,
    @UrunID    INT = (SELECT UrunID FROM dbo.Urunler WHERE StokKodu = N'QA06_SKU_RACE'),
    @SiparisID INT = 999999, -- sentinel to verify reset to NULL on failure
    @StartUtc  DATETIME2(7) = SYSUTCDATETIME(),
    @ErrNum    INT = NULL,
    @ErrMsg    NVARCHAR(2000) = NULL;

SELECT TOP (1) @AdresID = AdresID
FROM dbo.MusteriAdresleri
WHERE MusteriID = @MusteriID AND AktifMi = 1;

DECLARE @Kalemler dbo.SiparisKalemType;
INSERT INTO @Kalemler (UrunID, Miktar) VALUES (@UrunID, 3.00);

BEGIN TRY
    -- Expected to BLOCK here behind Session A until Session A commits or rolls back
    EXEC dbo.sp_SiparisOlustur
        @MusteriID   = @MusteriID,
        @AdresID     = @AdresID,
        @DepoID      = @DepoID,
        @CalisanID   = @CalisanID,
        @Kalemler    = @Kalemler,
        @SiparisNotu = N'QA06_SessionB_Order',
        @SiparisID   = @SiparisID OUTPUT;
END TRY
BEGIN CATCH
    SET @ErrNum = ERROR_NUMBER();
    SET @ErrMsg = ERROR_MESSAGE();
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
END CATCH;

SELECT
    @@SPID AS SessionB_SPID,
    DATEDIFF(MILLISECOND, @StartUtc, SYSUTCDATETIME()) AS BlockedDurationMs,
    @SiparisID AS SessionB_OrderID,
    @ErrNum AS ErrorNumber,
    @ErrMsg AS ErrorMessage,
    @@TRANCOUNT AS SessionB_OpenTranCount,
    (SELECT Miktar FROM dbo.Stoklar WHERE DepoID = @DepoID AND UrunID = @UrunID) AS ObservedStockAfter;
```

**Expected at Step 1A.2 (while Session A has NOT committed yet):**
- Session B **blocks** (`Executing query...`) and does **not** return immediately.
- Run **Session C** (Section 2): verify `blocking_session_id = SessionA_SPID`, `wait_type` is `LCK_M_U` (or `LCK_M_X`), and `sys.dm_tran_locks` shows `GRANT` for Session A and `WAIT` for Session B on `Stoklar`.

#### Step 1A.3 — Commit in **Session A** and Inspect **Session B**

In **Session A**, execute:

```sql
COMMIT TRANSACTION;
```

**Expected Result in Session B (immediately upon Session A `COMMIT`):**
- `BlockedDurationMs` reflects the real wait time (typically several thousand ms).
- `SessionB_OrderID` is `NULL` (output parameter reset on error).
- `ErrorNumber` is `50010` (clean application stock error from `sp_SiparisOlustur` — **not** an unhandled `547` CHECK constraint crash).
- `ErrorMessage` identifies `QA06_SKU_RACE` (`IstenenMiktar = 3.00`, `MevcutMiktar = 2.00`).
- `SessionB_OpenTranCount = 0`.
- `ObservedStockAfter = 2.00` (never negative!).

#### Step 1A.4 — Verify Integrity & Reconciliation (Run in Any Session)

```sql
SET NOCOUNT ON;

DECLARE
    @DepoID INT = (SELECT DepoID FROM dbo.Depolar WHERE DepoKodu = N'QA06_DEPO'),
    @UrunID INT = (SELECT UrunID FROM dbo.Urunler WHERE StokKodu = N'QA06_SKU_RACE');

SELECT
    s.Miktar AS FinalStoklarMiktar,
    (SELECT SUM(Miktar * CAST(Yon AS DECIMAL(18,2)))
     FROM dbo.StokHareketleri
     WHERE DepoID = @DepoID AND UrunID = @UrunID) AS LedgerNetSum,
    (SELECT COUNT(*)
     FROM dbo.Siparisler
     WHERE SiparisNotu IN (N'QA06_SessionA_Order', N'QA06_SessionB_Order')) AS CommittedOrdersCount,
    (SELECT COUNT(*) FROM dbo.Stoklar WHERE Miktar < 0.00) AS NegativeStockRowsAnywhere;
```

**Pass Criteria (Test 1A):** `FinalStoklarMiktar = 2.00`, `LedgerNetSum = 2.00`, `CommittedOrdersCount = 1` (only Session A), `NegativeStockRowsAnywhere = 0`.

---

### Test 1B — Deterministic Blocking + Rollback Path (Session A Rolls Back, Session B Must Succeed)

> **Precondition:** Re-run **Section 1 (Setup)** so `QA06_SKU_RACE` starts fresh at `5.00`.

1. Run **Step 1A.1** in **Session A** (`3.00` ordered, outer `BEGIN TRANSACTION` left open).
2. Run **Step 1A.2** in **Session B** (`3.00` ordered; confirm Session B blocks via **Session C**).
3. In **Session A**, execute:
   ```sql
   ROLLBACK TRANSACTION;
   ```
4. **Expected Result in Session B:**
   - Session B unblocks, observes restored `5.00` stock, **commits** its order (`SessionB_OrderID > 0`, `ErrorNumber IS NULL`, `ObservedStockAfter = 2.00`).
5. Re-run **Step 1A.4** verification:
   - `FinalStoklarMiktar = 2.00`, `LedgerNetSum = 2.00`, `CommittedOrdersCount = 1` (only Session B), `NegativeStockRowsAnywhere = 0`.

---

### Test 1C — Simultaneous Unwrapped Race on Final `1.00` Unit (`WAITFOR TIME` / Parallel `sqlcmd`)

Tests two sessions firing **without** any manual outer `BEGIN TRANSACTION` at the exact same server clock tick against `QA06_SKU_LAST1` (`Miktar = 1.00`, each session requesting `1.00`).

> **Precondition:** Re-run **Section 1 (Setup)** so `QA06_SKU_LAST1` has `Miktar = 1.00`. Check SQL Server local time first via `SELECT CONVERT(VARCHAR(8), SYSDATETIME(), 108) AS ServerLocalTime;` and set `@TargetTime` in **both** tabs to a time ~25 seconds in the future (e.g. `'14:40:00'`).

#### Option 1 — Two Interactive Tabs (`WAITFOR TIME`)

Run in **Session A** (using `QA06_CUST_A`, `@OrderTag = N'QA06_Last1_A'`) and simultaneously in **Session B** (using `QA06_CUST_B`, `@OrderTag = N'QA06_Last1_B'`):

```sql
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET NOCOUNT ON;
SET XACT_ABORT OFF;

-- CHANGE BOTH SESSIONS TO THE SAME FUTURE SERVER TIME (HH:MM:SS)
DECLARE @TargetTime CHAR(8)      = '14:40:00';
DECLARE @CustCode   NVARCHAR(30) = N'QA06_CUST_A'; -- Use N'QA06_CUST_B' in Session B!
DECLARE @OrderTag   NVARCHAR(50) = N'QA06_Last1_A'; -- Use N'QA06_Last1_B' in Session B!

DECLARE
    @DepoID    INT = (SELECT DepoID FROM dbo.Depolar WHERE DepoKodu = N'QA06_DEPO'),
    @CalisanID INT = (SELECT CalisanID FROM dbo.Calisanlar WHERE SicilNo = N'QA06_EMP'),
    @MusteriID INT = (SELECT MusteriID FROM dbo.Musteriler WHERE MusteriKodu = @CustCode),
    @AdresID   INT,
    @UrunID    INT = (SELECT UrunID FROM dbo.Urunler WHERE StokKodu = N'QA06_SKU_LAST1'),
    @SiparisID INT = NULL,
    @ErrNum    INT = NULL,
    @ErrMsg    NVARCHAR(2000) = NULL;

SELECT TOP (1) @AdresID = AdresID FROM dbo.MusteriAdresleri WHERE MusteriID = @MusteriID AND AktifMi = 1;

DECLARE @Kalemler dbo.SiparisKalemType;
INSERT INTO @Kalemler (UrunID, Miktar) VALUES (@UrunID, 1.00);

WAITFOR TIME @TargetTime;

BEGIN TRY
    EXEC dbo.sp_SiparisOlustur
        @MusteriID   = @MusteriID,
        @AdresID     = @AdresID,
        @DepoID      = @DepoID,
        @CalisanID   = @CalisanID,
        @Kalemler    = @Kalemler,
        @SiparisNotu = @OrderTag,
        @SiparisID   = @SiparisID OUTPUT;
END TRY
BEGIN CATCH
    SET @ErrNum = ERROR_NUMBER();
    SET @ErrMsg = ERROR_MESSAGE();
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
END CATCH;

SELECT @@SPID AS SPID, @OrderTag AS Tag, @SiparisID AS OrderID, @ErrNum AS ErrNum, @ErrMsg AS ErrMsg;
```

#### Option 2 — Parallel Background `sqlcmd` Execution (Shell)

If executing via CLI (`sqlcmd` with integrated auth `-E` or env vars `SQLCMDUSER`/`SQLCMDPASSWORD` — never hardcode passwords in commands), save the **Option 1** script above into `session_a_last1.sql` (using `QA06_CUST_A` / `QA06_Last1_A`) and `session_b_last1.sql` (using `QA06_CUST_B` / `QA06_Last1_B`) with the same `@TargetTime`, then launch two independent OS processes simultaneously:

```bash
# Example (macOS/Linux zsh/bash): export SQLCMDSERVER, SQLCMDDBNAME, and auth vars before running
# -I sets QUOTED_IDENTIFIER ON (required to avoid Msg 1934 on filtered indexes / persisted computed columns)
sqlcmd -S "$SQLCMDSERVER" -d "$SQLCMDDBNAME" -C -I -i session_a_last1.sql -o /tmp/qa06_a.log &
PID_A=$!
sqlcmd -S "$SQLCMDSERVER" -d "$SQLCMDDBNAME" -C -I -i session_b_last1.sql -o /tmp/qa06_b.log &
PID_B=$!
wait $PID_A $PID_B
cat /tmp/qa06_a.log /tmp/qa06_b.log
```

**Pass Criteria (Test 1C):**
- Exactly **1** session succeeds (`OrderID > 0`, `ErrNum IS NULL`).
- Exactly **1** session fails (`OrderID IS NULL`, `ErrNum = 50010`).
- `dbo.Stoklar` row for `QA06_SKU_LAST1` remains present with `Miktar = 0.00` (D08).
- `StokHareketleri` has `BASLANGIC (+1.00)` and 1 `CIKIS (-1.00)` -> net sum = `0.00`.

---

## 4. Scenario 2: Concurrent Cumulative Return Race (`dbo.trg_Iadeler_StokIade`)

**Initial State (from Section 1 Setup):** Order `QA06_RET_ORDER` sold `Miktar = 5.00` of `QA06_SKU_RET` (`Depo = QA06_DEPO`). Current `Stoklar.Miktar = 15.00`, active returned quantity = `0.00`.

### Test 2A — Deterministic Return Blocking + Commit Path (Cumulative Cap Enforced)

Both Session A and Session B attempt to return `3.00` units (`3.00 + 3.00 = 6.00 > 5.00` sold).

#### Step 2A.1 — Run in **Session A** (Insert `3.00` Return & Pause Before Commit)

```sql
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET NOCOUNT ON;
SET XACT_ABORT OFF;

DECLARE
    @DepoID   INT = (SELECT DepoID FROM dbo.Depolar WHERE DepoKodu = N'QA06_DEPO'),
    @OrderID  INT = (SELECT SiparisID FROM dbo.Siparisler WHERE SiparisNotu = N'QA06_RET_ORDER'),
    @UrunID   INT = (SELECT UrunID FROM dbo.Urunler WHERE StokKodu = N'QA06_SKU_RET'),
    @DetailID INT;

SELECT @DetailID = SiparisDetayID
FROM dbo.SiparisDetaylari
WHERE SiparisID = @OrderID AND UrunID = @UrunID;

BEGIN TRANSACTION;

INSERT INTO dbo.Iadeler (SiparisID, SiparisDetayID, DepoID, IadeMiktari, IadeNedeni, IadeDurumu)
VALUES (@OrderID, @DetailID, @DepoID, 3.00, N'QA06_SessionA_Return', 'ONAYLANDI');

SELECT
    @@SPID AS SessionA_SPID,
    @@TRANCOUNT AS SessionA_OpenTranCount,
    SCOPE_IDENTITY() AS SessionA_IadeID,
    (SELECT Miktar FROM dbo.Stoklar WHERE DepoID = @DepoID AND UrunID = @UrunID) AS UncommittedStockAfterReturn;

-- DO NOT COMMIT YET! Keep Session A open at @@TRANCOUNT = 1 and run Step 2A.2 in Session B.
```

**Expected at Step 2A.1:**
- `SessionA_OpenTranCount = 1`, `SessionA_IadeID > 0`, `UncommittedStockAfterReturn = 18.00` (`15.00 + 3.00`).
- Inside `dbo.trg_Iadeler_StokIade`, Session A holds `UPDLOCK, HOLDLOCK` on `dbo.SiparisDetaylari (@DetailID)` plus `X` locks on `Iadeler` and `Stoklar`.

#### Step 2A.2 — Run in **Session B** (Attempt Concurrent `3.00` Return on Same Order Line)

```sql
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET NOCOUNT ON;
SET XACT_ABORT OFF;

DECLARE
    @DepoID   INT = (SELECT DepoID FROM dbo.Depolar WHERE DepoKodu = N'QA06_DEPO'),
    @OrderID  INT = (SELECT SiparisID FROM dbo.Siparisler WHERE SiparisNotu = N'QA06_RET_ORDER'),
    @UrunID   INT = (SELECT UrunID FROM dbo.Urunler WHERE StokKodu = N'QA06_SKU_RET'),
    @DetailID INT,
    @StartUtc DATETIME2(7) = SYSUTCDATETIME(),
    @ErrNum   INT = NULL,
    @ErrMsg   NVARCHAR(2000) = NULL;

SELECT @DetailID = SiparisDetayID
FROM dbo.SiparisDetaylari
WHERE SiparisID = @OrderID AND UrunID = @UrunID;

BEGIN TRY
    -- Expected to BLOCK inside dbo.trg_Iadeler_StokIade on SiparisDetaylari (UPDLOCK, HOLDLOCK)
    INSERT INTO dbo.Iadeler (SiparisID, SiparisDetayID, DepoID, IadeMiktari, IadeNedeni, IadeDurumu)
    VALUES (@OrderID, @DetailID, @DepoID, 3.00, N'QA06_SessionB_Return', 'ONAYLANDI');
END TRY
BEGIN CATCH
    SET @ErrNum = ERROR_NUMBER();
    SET @ErrMsg = ERROR_MESSAGE();
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
END CATCH;

SELECT
    @@SPID AS SessionB_SPID,
    DATEDIFF(MILLISECOND, @StartUtc, SYSUTCDATETIME()) AS BlockedDurationMs,
    @ErrNum AS ErrorNumber,
    @ErrMsg AS ErrorMessage,
    @@TRANCOUNT AS SessionB_OpenTranCount,
    (SELECT ISNULL(SUM(IadeMiktari), 0.00)
     FROM dbo.Iadeler
     WHERE SiparisDetayID = @DetailID AND IadeDurumu IN ('BEKLEMEDE', 'ONAYLANDI')) AS CumulativeActiveReturnedQty,
    (SELECT Miktar FROM dbo.Stoklar WHERE DepoID = @DepoID AND UrunID = @UrunID) AS ObservedStockAfter;
```

**Expected at Step 2A.2 (while Session A is uncommitted):**
- Session B **blocks**.
- Run **Session C** (Section 2): verify `blocking_session_id = SessionA_SPID` and `sys.dm_tran_locks` shows contention on `SiparisDetaylari` (and/or `Iadeler`).

#### Step 2A.3 — Commit in **Session A** and Inspect **Session B**

In **Session A**, execute:

```sql
COMMIT TRANSACTION;
```

**Expected Result in Session B:**
- Session B unblocks, observes Session A's committed `3.00` return, detects `3.00 + 3.00 = 6.00 > 5.00`, and **rejects** Session B's insert (`ErrorNumber IS NOT NULL`, `SessionB_OpenTranCount = 0`).
- `CumulativeActiveReturnedQty = 3.00` (strictly `<= 5.00`).
- `ObservedStockAfter = 18.00` (`15.00 + 3.00` once, never `+6.00`).

#### Step 2A.4 — Verify Return & Stock Ledger Integrity (Run in Any Session)

```sql
SET NOCOUNT ON;

DECLARE
    @DepoID   INT = (SELECT DepoID FROM dbo.Depolar WHERE DepoKodu = N'QA06_DEPO'),
    @OrderID  INT = (SELECT SiparisID FROM dbo.Siparisler WHERE SiparisNotu = N'QA06_RET_ORDER'),
    @UrunID   INT = (SELECT UrunID FROM dbo.Urunler WHERE StokKodu = N'QA06_SKU_RET'),
    @DetailID INT;

SELECT @DetailID = SiparisDetayID FROM dbo.SiparisDetaylari WHERE SiparisID = @OrderID AND UrunID = @UrunID;

SELECT
    sd.Miktar AS SoldQty,
    (SELECT ISNULL(SUM(IadeMiktari), 0.00)
     FROM dbo.Iadeler
     WHERE SiparisDetayID = @DetailID AND IadeDurumu IN ('BEKLEMEDE', 'ONAYLANDI')) AS ActiveReturnedQty,
    (SELECT COUNT(*) FROM dbo.Iadeler WHERE SiparisDetayID = @DetailID) AS ReturnRowCount,
    (SELECT COUNT(*)
     FROM dbo.StokHareketleri sh
     INNER JOIN dbo.Iadeler i ON sh.ReferansTipi = 'IADE' AND sh.ReferansID = i.IadeID
     WHERE i.SiparisDetayID = @DetailID AND sh.Yon = 1) AS ReturnLedgerRowCount,
    (SELECT Miktar FROM dbo.Stoklar WHERE DepoID = @DepoID AND UrunID = @UrunID) AS FinalStockQty,
    (SELECT SUM(Miktar * CAST(Yon AS DECIMAL(18,2)))
     FROM dbo.StokHareketleri
     WHERE DepoID = @DepoID AND UrunID = @UrunID) AS LedgerNetSum
FROM dbo.SiparisDetaylari sd
WHERE sd.SiparisDetayID = @DetailID;
```

**Pass Criteria (Test 2A):** `SoldQty = 5.00`, `ActiveReturnedQty = 3.00`, `ReturnRowCount = 1`, `ReturnLedgerRowCount = 1`, `FinalStockQty = 18.00`, `LedgerNetSum = 18.00`.

---

### Test 2B — Return Blocking + Rollback Path (Session A Rolls Back, Session B Must Succeed)

> **Precondition:** Re-run **Section 1 (Setup)** so `QA06_RET_ORDER` has `0.00` returned and `Stoklar.Miktar = 15.00`.

1. Run **Step 2A.1** in **Session A** (`3.00` `'ONAYLANDI'`, held open).
2. Run **Step 2A.2** in **Session B** (`3.00` `'ONAYLANDI'`; confirm blocking in **Session C**).
3. In **Session A**, execute `ROLLBACK TRANSACTION;`.
4. **Expected Result in Session B:**
   - Session B unblocks, sees `0.00 + 3.00 <= 5.00`, and **succeeds** (`ErrorNumber IS NULL`, `CumulativeActiveReturnedQty = 3.00`, `ObservedStockAfter = 18.00`).
5. Re-run **Step 2A.4**: `ReturnRowCount = 1` (Session B's row), `ReturnLedgerRowCount = 1`, `FinalStockQty = 18.00`, `LedgerNetSum = 18.00`.

---

### Test 2C — Concurrent `'BEKLEMEDE'` vs `'ONAYLANDI'` Quota Race (D11)

> **Precondition:** Re-run **Section 1 (Setup)**.

Repeat **Test 2A**, changing **Session A**'s `IadeDurumu` in Step 2A.1 from `'ONAYLANDI'` to `'BEKLEMEDE'`.
- While Session A holds its `'BEKLEMEDE'` row (`3.00`), Session B inserts `'ONAYLANDI'` (`3.00`) and **blocks** on `SiparisDetaylari`.
- When Session A executes `COMMIT TRANSACTION;`, Session B **must still fail** because per `D11` `'BEKLEMEDE'` consumes quota (`3.00 + 3.00 = 6.00 > 5.00`), leaving `Stoklar.Miktar = 15.00` (unchanged, since Session A is `'BEKLEMEDE'`) and `ReturnLedgerRowCount = 0`.

> **QA Note on `READ_COMMITTED_SNAPSHOT` (RCSI) & `1205` Retry (`D09`):**
> - Under **`RCSI = 1`** (`is_read_committed_snapshot_on = 1`), verify specifically during Test 2A and 2C that `dbo.trg_Iadeler_StokIade` locks `dbo.SiparisDetaylari` (`WITH (UPDLOCK, HOLDLOCK)`, `SiparisDetayID ASC`, `OPTION (MAXDOP 1)`) in a **separate first statement** before aggregating `dbo.Iadeler` in a **separate second statement**, so Session B reads Session A's newly committed `Iadeler` row under fresh statement-level snapshot rules rather than a stale pre-wait snapshot. If Session B succeeds and `ActiveReturnedQty` reaches `6.00 > 5.00`, log a **CRITICAL** concurrency defect immediately.
> - Under **`RCSI = 0`** (`is_read_committed_snapshot_on = 0`), deterministic staggered execution (Step 2A.1 -> Step 2A.2) blocks cleanly on `SiparisDetaylari` and rejects with the trigger's cumulative-cap `THROW`; however, if two sessions run uncoordinated simultaneous `INSERT INTO dbo.Iadeler` statements before entering the trigger body, SQL Server may raise Error **`1205` (Deadlock)** and roll back the victim (`D09` item 5 — integrity is still preserved, and callers must retry on `1205`).

---

## 5. Scenario 3: Reverse-Order Multi-Item Deadlock Prevention Check (`D09`)

Verifies that when Session A passes `(QA06_SKU_DL1, QA06_SKU_DL2)` and Session B passes `(QA06_SKU_DL2, QA06_SKU_DL1)` simultaneously, `dbo.sp_SiparisOlustur` normalizes lock acquisition in `UrunID ASC` order so both sessions lock `DL1` first and zero lock-order inversion deadlocks (`1205`) occur.

> **Precondition:** Run **Section 1 (Setup)** (stocks of `DL1` and `DL2` are `20.00` each).

#### Step 3.1 — Run in **Session A** (Ascending Order `DL1 -> DL2`, Hold Open)

```sql
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET NOCOUNT ON;
SET XACT_ABORT OFF;

DECLARE
    @DepoID    INT = (SELECT DepoID FROM dbo.Depolar WHERE DepoKodu = N'QA06_DEPO'),
    @CalisanID INT = (SELECT CalisanID FROM dbo.Calisanlar WHERE SicilNo = N'QA06_EMP'),
    @MusteriID INT = (SELECT MusteriID FROM dbo.Musteriler WHERE MusteriKodu = N'QA06_CUST_A'),
    @AdresID   INT,
    @UrunDL1   INT = (SELECT UrunID FROM dbo.Urunler WHERE StokKodu = N'QA06_SKU_DL1'),
    @UrunDL2   INT = (SELECT UrunID FROM dbo.Urunler WHERE StokKodu = N'QA06_SKU_DL2'),
    @SiparisID INT = NULL;

SELECT TOP (1) @AdresID = AdresID FROM dbo.MusteriAdresleri WHERE MusteriID = @MusteriID AND AktifMi = 1;

DECLARE @Kalemler dbo.SiparisKalemType;
INSERT INTO @Kalemler (UrunID, Miktar) VALUES (@UrunDL1, 2.00), (@UrunDL2, 2.00);

BEGIN TRANSACTION;

EXEC dbo.sp_SiparisOlustur
    @MusteriID   = @MusteriID,
    @AdresID     = @AdresID,
    @DepoID      = @DepoID,
    @CalisanID   = @CalisanID,
    @Kalemler    = @Kalemler,
    @SiparisNotu = N'QA06_DL_A',
    @SiparisID   = @SiparisID OUTPUT;

SELECT @@SPID AS SessionA_SPID, @@TRANCOUNT AS OpenTranCount, @SiparisID AS SessionA_OrderID;
-- Leave Session A open before COMMIT and execute Step 3.2 in Session B!
```

#### Step 3.2 — Run in **Session B** (Reverse TVP Order `DL2 -> DL1`)

```sql
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET NOCOUNT ON;
SET XACT_ABORT OFF;

DECLARE
    @DepoID    INT = (SELECT DepoID FROM dbo.Depolar WHERE DepoKodu = N'QA06_DEPO'),
    @CalisanID INT = (SELECT CalisanID FROM dbo.Calisanlar WHERE SicilNo = N'QA06_EMP'),
    @MusteriID INT = (SELECT MusteriID FROM dbo.Musteriler WHERE MusteriKodu = N'QA06_CUST_B'),
    @AdresID   INT,
    @UrunDL1   INT = (SELECT UrunID FROM dbo.Urunler WHERE StokKodu = N'QA06_SKU_DL1'),
    @UrunDL2   INT = (SELECT UrunID FROM dbo.Urunler WHERE StokKodu = N'QA06_SKU_DL2'),
    @SiparisID INT = NULL,
    @ErrNum    INT = NULL,
    @ErrMsg    NVARCHAR(2000) = NULL;

SELECT TOP (1) @AdresID = AdresID FROM dbo.MusteriAdresleri WHERE MusteriID = @MusteriID AND AktifMi = 1;

DECLARE @Kalemler dbo.SiparisKalemType;
-- Intentionally inserted in descending UrunID order (DL2 first, DL1 second)
INSERT INTO @Kalemler (UrunID, Miktar) VALUES (@UrunDL2, 2.00), (@UrunDL1, 2.00);

BEGIN TRY
    EXEC dbo.sp_SiparisOlustur
        @MusteriID   = @MusteriID,
        @AdresID     = @AdresID,
        @DepoID      = @DepoID,
        @CalisanID   = @CalisanID,
        @Kalemler    = @Kalemler,
        @SiparisNotu = N'QA06_DL_B',
        @SiparisID   = @SiparisID OUTPUT;
END TRY
BEGIN CATCH
    SET @ErrNum = ERROR_NUMBER();
    SET @ErrMsg = ERROR_MESSAGE();
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
END CATCH;

SELECT
    @@SPID AS SessionB_SPID,
    @SiparisID AS SessionB_OrderID,
    @ErrNum AS ErrorNumber,
    @ErrMsg AS ErrorMessage,
    (SELECT Miktar FROM dbo.Stoklar WHERE DepoID = @DepoID AND UrunID = @UrunDL1) AS FinalStock_DL1,
    (SELECT Miktar FROM dbo.Stoklar WHERE DepoID = @DepoID AND UrunID = @UrunDL2) AS FinalStock_DL2;
```

#### Step 3.3 — Observe Monitor & Commit

1. While Session B is waiting, run **Session C** (Section 2): verify Session B waits cleanly behind Session A (lock order normalized to `UrunID ASC`).
2. In **Session A**, execute `COMMIT TRANSACTION;`.
3. **Expected Result:** Session B finishes with `SessionB_OrderID > 0`, `ErrorNumber IS NULL` (specifically **zero Error `1205` deadlocks**), `FinalStock_DL1 = 16.00`, and `FinalStock_DL2 = 16.00`.

---

## 6. Cleanup: Remove All `QA06_*` Fixtures (Run After All Tests Complete)

```sql
/* ============================================================================
   QA06 CLEANUP (Safe: deletes ONLY QA06_* test fixtures)
============================================================================ */
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET NOCOUNT ON;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

DELETE sh FROM dbo.StokHareketleri sh INNER JOIN dbo.Depolar d ON sh.DepoID = d.DepoID WHERE d.DepoKodu LIKE N'QA06_%';
DELETE fg FROM dbo.FiyatGecmisi fg INNER JOIN dbo.Urunler u ON fg.UrunID = u.UrunID WHERE u.StokKodu LIKE N'QA06_%';
DELETE i  FROM dbo.Iadeler i INNER JOIN dbo.Siparisler s ON i.SiparisID = s.SiparisID INNER JOIN dbo.Musteriler m ON s.MusteriID = m.MusteriID WHERE m.MusteriKodu LIKE N'QA06_%';
DELETE k  FROM dbo.Kargolar k INNER JOIN dbo.Siparisler s ON k.SiparisID = s.SiparisID INNER JOIN dbo.Musteriler m ON s.MusteriID = m.MusteriID WHERE m.MusteriKodu LIKE N'QA06_%';
DELETE o  FROM dbo.Odemeler o INNER JOIN dbo.Siparisler s ON o.SiparisID = s.SiparisID INNER JOIN dbo.Musteriler m ON s.MusteriID = m.MusteriID WHERE m.MusteriKodu LIKE N'QA06_%';
DELETE sd FROM dbo.SiparisDetaylari sd INNER JOIN dbo.Siparisler s ON sd.SiparisID = s.SiparisID INNER JOIN dbo.Musteriler m ON s.MusteriID = m.MusteriID WHERE m.MusteriKodu LIKE N'QA06_%';
DELETE s  FROM dbo.Siparisler s INNER JOIN dbo.Musteriler m ON s.MusteriID = m.MusteriID WHERE m.MusteriKodu LIKE N'QA06_%';
DELETE st FROM dbo.Stoklar st INNER JOIN dbo.Depolar d ON st.DepoID = d.DepoID WHERE d.DepoKodu LIKE N'QA06_%';
DELETE ut FROM dbo.UrunTedarikci ut INNER JOIN dbo.Urunler u ON ut.UrunID = u.UrunID WHERE u.StokKodu LIKE N'QA06_%';
DELETE FROM dbo.Urunler WHERE StokKodu LIKE N'QA06_%';
DELETE FROM dbo.Markalar WHERE MarkaKodu LIKE N'QA06_%';
DELETE FROM dbo.Kategoriler WHERE KategoriKodu LIKE N'QA06_%';
DELETE ma FROM dbo.MusteriAdresleri ma INNER JOIN dbo.Musteriler m ON ma.MusteriID = m.MusteriID WHERE m.MusteriKodu LIKE N'QA06_%';
DELETE FROM dbo.Musteriler WHERE MusteriKodu LIKE N'QA06_%';
DELETE FROM dbo.Calisanlar WHERE SicilNo LIKE N'QA06_%';
DELETE FROM dbo.Departmanlar WHERE DepartmanKodu LIKE N'QA06_%';
DELETE FROM dbo.Depolar WHERE DepoKodu LIKE N'QA06_%';
DELETE FROM dbo.Sehirler WHERE SehirAdi LIKE N'QA06_%';
DELETE FROM dbo.Ulkeler WHERE UlkeAdi LIKE N'QA06_%';

-- Post-cleanup global ledger invariant check
;WITH LedgerAgg AS (
    SELECT DepoID, UrunID, SUM(Miktar * CAST(Yon AS DECIMAL(18,2))) AS NetHareket
    FROM dbo.StokHareketleri
    GROUP BY DepoID, UrunID
)
SELECT COUNT(*) AS PostCleanupLedgerMismatches
FROM dbo.Stoklar s
FULL OUTER JOIN LedgerAgg h ON s.DepoID = h.DepoID AND s.UrunID = h.UrunID
WHERE s.DepoID IS NULL OR ISNULL(s.Miktar, -1.00) <> ISNULL(h.NetHareket, 0.00);
```

---

## 7. Concurrency Verification Evidence Log (Fill Only After Actual Execution)

> Do **not** mark any row `PASS` based on static review or sequential tests.

| Field / Test | Recorded Value / Outcome |
|---|---|
| Execution Date & Operator | `<YYYY-MM-DD / Operator>` |
| SQL Server Version & Edition | `<e.g. 15.0.4385.2 Developer>` |
| Database Compatibility Level & RCSI (`is_read_committed_snapshot_on`) | `<e.g. 150 / RCSI=0>` |
| **Test 1A** (Oversell Race, Session A Commits): Session A SPID / Session B SPID / Wait Type / Session B Error / Final Stock | `<NOT EXECUTED>` |
| **Test 1B** (Oversell Race, Session A Rolls Back): Session B OrderID / Final Stock | `<NOT EXECUTED>` |
| **Test 1C** (Simultaneous `WAITFOR TIME` Final `1.00` Unit Burst): Winner SPID / Loser ErrNum / Final Stock | `<NOT EXECUTED>` |
| **Test 2A** (Return Race, Session A Commits `'ONAYLANDI'`): Wait Type / Session B Error / Cumulative Returned / Stock | `<NOT EXECUTED>` |
| **Test 2B** (Return Race, Session A Rolls Back): Session B Success / Cumulative Returned / Stock | `<NOT EXECUTED>` |
| **Test 2C** (Return Race, `'BEKLEMEDE'` vs `'ONAYLANDI'`): Session B Error / Stock Unchanged | `<NOT EXECUTED>` |
| **Test 3** (Reverse-Order TVP Deadlock Prevention): Deadlocks (`1205`) / Final Stock `DL1` & `DL2` | `<NOT EXECUTED>` |
| **Cleanup & Global Ledger Diff** | `<NOT EXECUTED>` |
