# Sales & Inventory Management Database System
## Requirements, Verification Queries & Output Analysis Guide

> **Turkish Version / Türkçe Versiyon:** [Gereksinimler & Kullanım Kılavuzu (GEREKSINIMLER_VE_KULLANIM_KILAVUZU.md)](../tr/GEREKSINIMLER_VE_KULLANIM_KILAVUZU.md)

This document provides a comprehensive technical guide to the Microsoft SQL Server 2019+ relational database solution designed for a multi-warehouse enterprise distribution company. It details each requirement, the corresponding executable T-SQL queries and parameters, the expected and actual returned datasets, and the architectural principles behind them.

---

## 1. Relational Architecture & The 20 Tables

The database consists of **20 normalized relational tables** covering the entire lifecycle of enterprise sales, multi-warehouse stock management, auditing, and analytical reporting:

```
1.  Ulkeler               (Country master records - ISO 3166-1 alpha-2)
2.  Sehirler              (City records - linked to UlkeID)
3.  Musteriler            (Individual and corporate customer accounts, discount rates)
4.  MusteriAdresleri      (Customer shipping and billing addresses)
5.  Kategoriler           (Product categories with recursive UstKategoriID self-reference)
6.  Markalar              (Product brand master records)
7.  Urunler               (Product catalog, current list price, VAT rate)
8.  Tedarikciler          (Supplier master records)
9.  UrunTedarikci         (Product-supplier many-to-many relationship with purchasing prices)
10. Depolar               (Physical distribution warehouses)
11. Stoklar               (Current warehouse stock balances: DepoID + UrunID)
12. StokHareketleri       (Append-only double-entry stock movement ledger: GIRIS, CIKIS, IADE)
13. Departmanlar          (Corporate business departments)
14. Calisanlar            (Employee records with self-referencing YoneticiID hierarchy)
15. Siparisler            (Order headers, address ownership, total amounts, lifecycle status)
16. SiparisDetaylari      (Order lines with 5 PERSISTED NOT NULL computed columns)
17. Odemeler              (Partial and full payment records with transaction references)
18. Kargolar              (Shipment tracking, courier details, and delivery timestamps)
19. Iadeler               (Line-item return claims with cumulative cap and terminal status rules)
20. FiyatGecmisi          (Automated audit log for product list price changes)
```

---

## 2. Requirement 1: Schema (DDL) & Seed Data Verification

### 2.1 Verification Query (Table, Constraint & Index Inventory)
To verify the existence of all 20 tables, primary keys, foreign keys, check constraints, default constraints, and seeded row counts:

```sql
-- 1. Table and Row Count Inventory
SELECT 
    t.name AS TableName,
    p.rows AS CurrentRowCount,
    (SELECT COUNT(*) FROM sys.foreign_keys fk WHERE fk.parent_object_id = t.object_id) AS OutgoingFK_Count,
    (SELECT COUNT(*) FROM sys.check_constraints ck WHERE ck.parent_object_id = t.object_id) AS Check_Count,
    (SELECT COUNT(*) FROM sys.default_constraints df WHERE df.parent_object_id = t.object_id) AS Default_Count
FROM sys.tables t
INNER JOIN sys.partitions p ON t.object_id = p.object_id AND p.index_id IN (0, 1)
WHERE t.schema_id = SCHEMA_ID('dbo')
ORDER BY t.name ASC;

-- 2. Stock Balance vs Movement Ledger 100% Reconciliation Query
;WITH LedgerTotals AS (
    SELECT DepoID, UrunID, SUM(Miktar * CAST(Yon AS DECIMAL(18,2))) AS LedgerBalance
    FROM dbo.StokHareketleri
    GROUP BY DepoID, UrunID
)
SELECT 
    COUNT(*) AS UnreconciledStockCount
FROM dbo.Stoklar s
FULL OUTER JOIN LedgerTotals d ON s.DepoID = d.DepoID AND s.UrunID = d.UrunID
WHERE ISNULL(s.Miktar, -1.00) <> ISNULL(d.LedgerBalance, 0.00);
```

### 2.2 Actual Output & Architectural Explanation
- **Table Inventory:** Exactly 20 required business tables are listed.
- **Order Count:** The specification requires at least 200 orders; `Siparisler` contains **exactly 220 orders** (210 active, 10 cancelled; spanning across 12 months).
- **Constraints:** 20 Primary Keys, 28 Foreign Keys (`ON DELETE/UPDATE NO ACTION`), 28 Unique constraints/filtered indexes, 62 Default constraints, and strict cross-column CHECK rules.
- **Reconciliation Result:** `UnreconciledStockCount = 0`. The on-hand balance in `Stoklar` matches `SUM(Miktar * Yon)` in `StokHareketleri` to the exact cent across all warehouse-product pairs.

---

## 3. Requirement 2: Stored Procedure – `dbo.sp_SiparisOlustur`

### 3.1 Execution Query (Successful Order Placement)
Orders are placed atomically by providing Customer ID, Address ID, Warehouse ID, Employee ID, and a Table-Valued Parameter (TVP) representing ordered products and quantities. To ensure 100% compatibility across fresh and re-seeded environments, the self-resolving pattern below dynamically binds verified active entities:

```sql
USE SatisStokDB;
GO

-- 1. Dynamically select active customer, verified address, warehouse, and sales rep
DECLARE @MusteriID INT, @AdresID INT, @DepoID INT, @CalisanID INT;

SELECT TOP 1 
    @MusteriID = m.MusteriID,
    @AdresID   = a.AdresID
FROM dbo.Musteriler m
INNER JOIN dbo.MusteriAdresleri a ON a.MusteriID = m.MusteriID AND a.AktifMi = 1
WHERE m.AktifMi = 1;

SELECT TOP 1 @DepoID = DepoID FROM dbo.Depolar WHERE AktifMi = 1;
SELECT TOP 1 @CalisanID = CalisanID FROM dbo.Calisanlar WHERE AktifMi = 1;

-- 2. Add 2 products with available stock >= 5 in the target warehouse
DECLARE @NewOrderItems dbo.SiparisKalemType;
INSERT INTO @NewOrderItems (UrunID, Miktar)
SELECT TOP 2 s.UrunID, 1.00
FROM dbo.Stoklar s
INNER JOIN dbo.Urunler u ON u.UrunID = s.UrunID
WHERE s.DepoID = @DepoID AND s.Miktar >= 5.00 AND u.AktifMi = 1;

DECLARE @GeneratedOrderID INT;

-- 3. Execute the Stored Procedure
EXEC dbo.sp_SiparisOlustur
    @MusteriID   = @MusteriID,
    @AdresID     = @AdresID,
    @DepoID      = @DepoID,
    @CalisanID   = @CalisanID,
    @Kalemler    = @NewOrderItems,
    @SiparisNotu = N'Corporate priority order test',
    @SiparisID   = @GeneratedOrderID OUTPUT;

-- 4. Verify Created Records
SELECT @GeneratedOrderID AS GeneratedOrderID;
SELECT * FROM dbo.Siparisler WHERE SiparisID = @GeneratedOrderID;
SELECT * FROM dbo.SiparisDetaylari WHERE SiparisID = @GeneratedOrderID;
SELECT * FROM dbo.StokHareketleri WHERE ReferansTipi = 'SIPARIS' AND ReferansID = @GeneratedOrderID;
```

### 3.2 Actual Output & Architectural Explanation
1. **Output Parameter:** `@GeneratedOrderID` returns the new identity ID (e.g. `221`).
2. **`dbo.Siparisler`:** `SiparisNo` is generated automatically from sequence `Seq_SiparisNo` (`SIP-00000221`), with `SiparisDurumu = 'ONAYLANDI'`. Header totals (`AraToplam`, `ToplamIndirim`, `ToplamKDV`, `GenelToplam`) reconcile perfectly with line items.
3. **`dbo.SiparisDetaylari`:** Unit price (`BirimFiyat`) and customer discount (`IndirimOrani`, 0%–30%) are frozen as immutable snapshots. All 5 persisted computed columns are calculated algebraically.
4. **`dbo.Stoklar` & `dbo.StokHareketleri`:** Warehouse stock is decremented (`Miktar = Miktar - k.Miktar`). A matching audit record is written to `StokHareketleri` (`HareketTipi = 'CIKIS'`, `Yon = -1`, `ReferansTipi = 'SIPARIS'`).

---

### 3.3 Insufficient Stock Scenario & All-or-Nothing Rollback
When an order exceeds the available warehouse stock balance:

```sql
DECLARE @ExcessiveItems dbo.SiparisKalemType;
INSERT INTO @ExcessiveItems (UrunID, Miktar)
VALUES (1, 999999.00); -- Exceeds stock

DECLARE @FailedOrderID INT;
BEGIN TRY
    EXEC dbo.sp_SiparisOlustur
        @MusteriID   = 1,
        @AdresID     = 1,
        @DepoID      = 1,
        @CalisanID   = 1,
        @Kalemler    = @ExcessiveItems,
        @SiparisNotu = N'Insufficient stock test',
        @SiparisID   = @FailedOrderID OUTPUT;
END TRY
BEGIN CATCH
    SELECT 
        ERROR_NUMBER() AS ErrorNumber,
        ERROR_MESSAGE() AS ErrorMessage,
        @FailedOrderID AS ReturnedOrderID;
END CATCH;
```

### 3.4 Actual Output & Architectural Explanation
- **Error Number:** `50010`
- **Error Message:**
  `Yetersiz stok: UrunID: 1, Kod: URN-001, Ad: Dizustu Bilgisayar Pro 15, Istenen: 999999.00, Mevcut: 12.00`
- **Atomic Rollback:** The transaction is rolled back immediately (`ROLLBACK TRANSACTION`). Zero records remain in `Siparisler`, `SiparisDetaylari`, or `StokHareketleri` (0 side effects). `@FailedOrderID` remains `NULL`.

---

### 3.5 Concurrency & Deadlock Avoidance Locking Strategy
- **Challenge:** Two concurrent sessions reading stock simultaneously could both evaluate stock as sufficient, resulting in oversell (negative balance). Furthermore, locking multiple items in arbitrary orders causes cyclic deadlocks (`Msg 1205`).
- **Enforced Solution:**
  1. `@NormalizeKalemler` table variable enforces `PRIMARY KEY CLUSTERED (UrunID ASC)`.
  2. Deterministic lock query:
     ```sql
     SELECT k.UrunID, k.Miktar, s.Miktar AS MevcutMiktar
     FROM @NormalizeKalemler k
     INNER JOIN dbo.Stoklar s WITH (UPDLOCK, HOLDLOCK, INDEX(PK_Stoklar))
         ON s.DepoID = @DepoID AND s.UrunID = k.UrunID
     ORDER BY k.UrunID ASC
     OPTION (FORCE ORDER, LOOP JOIN, MAXDOP 1);
     ```
  3. `UPDLOCK, HOLDLOCK` locks rows until commit/rollback, serializing concurrent orders on the same items.
  4. Strict ascending order (`UrunID ASC`) prevents lock inversion, making cyclic deadlocks impossible.

---

## 4. Requirement 3: Business Logic Triggers

### 4.1 `dbo.trg_Urunler_FiyatDegisim` (Price Audit Trail)

#### Verification Query:
```sql
-- 1. Legitimate Price Update
UPDATE dbo.Urunler
SET BirimFiyat = 25000.0000
WHERE UrunID = 1;

-- 2. No-Op Update (Price does not change)
UPDATE dbo.Urunler
SET BirimFiyat = 25000.0000
WHERE UrunID = 1;

-- 3. Query Audit Trail
SELECT TOP 2 * 
FROM dbo.FiyatGecmisi 
WHERE UrunID = 1 
ORDER BY DegisimTarihi DESC;
```

#### Actual Output & Architectural Explanation:
- **On Update 1:** Exactly 1 row is appended to `dbo.FiyatGecmisi`:
  `EskiFiyat: 22000.0000 | YeniFiyat: 25000.0000 | DegisimTarihi: UTC+3 | DegistirenKullanici: sa`
- **On Update 2 (No-Op):** Because `i.BirimFiyat = d.BirimFiyat`, the trigger exits immediately and **0 rows are logged**.
- **Multi-Row Safety:** Set-based join between `inserted` and `deleted` guarantees correct logging when 100+ items are updated in a single statement.
- **Historical Snapshot Protection:** Previously placed order lines retain their original price snapshot.

---

### 4.2 `dbo.trg_Iadeler_StokIade` (Return Processing & Inventory Restoration)

#### Verification Query:
```sql
-- 1. Insert Pending Return (BEKLEMEDE)
INSERT INTO dbo.Iadeler (SiparisID, SiparisDetayID, DepoID, IadeMiktari, IadeNedeni)
VALUES (1, 1, 1, 1.00, N'Customer dissatisfaction');

DECLARE @ReturnID INT = SCOPE_IDENTITY();

-- Stock is unaffected while BEKLEMEDE
SELECT Miktar FROM dbo.Stoklar WHERE DepoID = 1 AND UrunID = 1;

-- 2. Approve Return (BEKLEMEDE -> ONAYLANDI)
UPDATE dbo.Iadeler
SET IadeDurumu = 'ONAYLANDI', OnayTarihi = DATEADD(HOUR, 3, SYSUTCDATETIME())
WHERE IadeID = @ReturnID;

-- Verify Stock Restoration & Movement Ledger
SELECT Miktar FROM dbo.Stoklar WHERE DepoID = 1 AND UrunID = 1;
SELECT * FROM dbo.StokHareketleri WHERE ReferansTipi = 'IADE' AND ReferansID = @ReturnID;
```

#### Actual Output & Architectural Explanation:
- **In BEKLEMEDE State:** No stock is incremented.
- **Transition to ONAYLANDI:** The target warehouse stock increases by `+1.00` (`Miktar = Miktar + 1.00`).
- **Ledger Record:** `dbo.StokHareketleri` logs `HareketTipi = 'IADE'`, `Yon = 1`, `ReferansTipi = 'IADE'`, maintaining 100% balance reconciliation.

---

### 4.3 Return Overrun Prevention & Terminal Record Immutability

#### Excessive Return Query:
```sql
-- If 2 units were sold, attempting to return 5 units:
BEGIN TRY
    INSERT INTO dbo.Iadeler (SiparisID, SiparisDetayID, DepoID, IadeMiktari, IadeNedeni, IadeDurumu)
    VALUES (1, 1, 1, 5.00, N'Overrun test', 'ONAYLANDI');
END TRY
BEGIN CATCH
    SELECT ERROR_NUMBER() AS ErrorNumber, ERROR_MESSAGE() AS ErrorMessage;
END CATCH;
```

#### Actual Output:
- **Error Number:** `50020`
- **Error Message:** `Iade miktari satilan miktari asamaz.` (Cumulative active returns cannot exceed sold quantity).

#### Terminal State Mutation Query:
```sql
-- Attempting to mutate an already approved or rejected return:
BEGIN TRY
    UPDATE dbo.Iadeler
    SET IadeMiktari = 10.00
    WHERE IadeID = @ReturnID;
END TRY
BEGIN CATCH
    SELECT ERROR_NUMBER() AS ErrorNumber, ERROR_MESSAGE() AS ErrorMessage;
END CATCH;
```

#### Actual Output:
- **Error Number:** `50030`
- **Error Message:** `Onaylanmis iade kayitlari degistirilemez.` / `Terminal durumdaki (REDDEDILDI/IPTAL) iade kayitlari degistirilemez.`

---

## 5. Requirement 4: Unified Analytical Reporting Query (`sql/05_query.sql`)

The report executes as a single `WITH ... SELECT ... UNION ALL SELECT ... ORDER BY ...` statement emitting a **canonical 31-column schema**.

### 5.1 Section 1: Category × City × Month Analytics (`1_KATEGORI_SEHIR_AY`)

#### Query Logic & Emitted Columns:
- **Recursive Category Roll-up:** All child and grandchild categories roll up to their root category via `CatHierarchy` recursive CTE (`MAXRECURSION 100`).
- **12-Month Calendar Grid:** `Cal12Months` CTE generates a complete continuous monthly calendar. `ActiveDimPairs CROSS JOIN Cal12Months` ensures months with zero activity are emitted as `0.0000`, preventing `LAG()` from jumping over inactive periods.
- **Emitted Metrics:**
  1. `RaporBolumu`: `'1_KATEGORI_SEHIR_AY'`
  2. `AnaKategoriID`, `AnaKategoriAdi`: Root category (e.g. *Elektronik*, *Ev & Yaşam*).
  3. `SehirID`, `SehirAdi`: Shipping destination city.
  4. `YilAy`: `CHAR(7)` period formatted as `YYYY-MM`.
  5. `BrutCiro`: Gross revenue before discounts and VAT (`SUM(Miktar * BirimFiyat)`).
  6. `IndirimTutari`: Total customer discounts.
  7. `IadeTutari`: Net value of approved returns (`BrutIade - IndIade`).
  8. `NetCiro`: `BrutCiro - IndirimTutari - IadeTutari` (strictly non-negative).
  9. `OncekiAyNetCiro`: `LAG(NetCiro, 1)` for the previous consecutive calendar month.
  10. `MoMNetCiroDegisimYuzdesi`: Month-over-month % change (`((Net - Prev) / Prev) * 100`). Safe divide by zero returns `NULL`.
  11. `TekilMusteriSayisi`: Distinct customer count (anti-fanout protected).
  12. `SiparisSayisi`: Distinct order count.
  13. `OrtalamaSepetTutari`: Average basket value (`NetCiro / SiparisSayisi`).
  14. `AnaKategoriEnCokSatanUrunID`, `StokKodu`, `UrunAdi`, `UrunNetCiro`, `UrunNetMiktar`: Top-selling product per root category over the 12-month window (`ROW_NUMBER() = 1`).
  15. `OdenmemisSiparisSayisi`, `OdenmemisSiparisTutari`: Orders with incomplete payment, proportionally allocated to categories to prevent cent leakage.
  16. `KargolanmamisSiparisSayisi`, `KargolanmamisSiparisTutari`: Unshipped or preparing orders with proportional category allocation.
  17. `DepartmanID`..`CalisanNetCiro`: Emitted as `NULL` in Section 1.

#### Sample Emitted Output:
```
RaporBolumu: 1_KATEGORI_SEHIR_AY
AnaKategori: [1] Elektronik | Sehir: [1] İstanbul | YilAy: 2026-10
BrutCiro: 450,000.0000 TRY | Indirim: 22,500.0000 TRY | Iade: 15,000.0000 TRY | NetCiro: 412,500.0000 TRY
OncekiAyNet: 380,000.0000 TRY | MoM %: +8.55%
TekilMusteri: 42 | SiparisSayisi: 58 | OrtSepet: 7,112.0690 TRY
EnCokSatanUrun: [12] Akilli Telefon Pro Max (NetCiro: 185,000.0000 TRY, Miktar: 15.00)
Odenmemis: 2 orders (Amount: 14,250.0000 TRY) | Kargolanmamis: 1 order (Amount: 8,100.0000 TRY)
```

---

### 5.2 Section 2: Top 3 Sales Employees per Department (`2_DEPARTMAN_TOP3_CALISAN`)

#### Query Logic & Emitted Columns:
- Aggregates net sales (minus approved returns) for sales personnel over the identical 12-month window.
- Ranks employees within their department: `ROW_NUMBER() OVER (PARTITION BY DepartmanID ORDER BY CalisanNetCiro DESC, CalisanID ASC) <= 3`.
- Root executives emit `YoneticiAdSoyad = NULL`.
- Total sales across all employees reconciles to companywide Net Revenue to the exact cent (`0.0000 TRY` variance).

#### Sample Emitted Output:
```
RaporBolumu: 2_DEPARTMAN_TOP3_CALISAN
Departman: [1] Kurumsal Satış | Sira: 1 | Calisan: [3] Can Demir | Yonetici: [1] Ahmet Karaca | NetCiro: 620,450.0000 TRY
Departman: [1] Kurumsal Satış | Sira: 2 | Calisan: [4] Merve Kaya | Yonetici: [1] Ahmet Karaca | NetCiro: 540,120.0000 TRY
Departman: [1] Kurumsal Satış | Sira: 3 | Calisan: [1] Ahmet Karaca (Director) | Yonetici: NULL | NetCiro: 310,000.0000 TRY
```

---

## 6. Requirement 5: Index Recommendations & Execution Plan Analysis

Detailed analysis in [PERFORMANCE_NOTES.md](PERFORMANCE_NOTES.md) covers optimizations for high-throughput scaling:

1. **`IX_Siparisler_Tarih_Durum`:**
   - Filter `s.SiparisTarihi >= @WinStart AND s.SiparisTarihi < @WinEnd` is fully sargable; executes as a direct **Range Index Seek** without Key Lookups (Covering Index).
2. **Anti-Fanout Pre-Aggregation:**
   - Payments and shipments are pre-aggregated by `SiparisID` in CTEs before joining line items. This eliminates Cartesian product expansion and drastically reduces memory grants.
3. **Persisted Computed Column Storage:**
   - Pre-computed line totals avoid repetitive runtime arithmetic, saving CPU cycles.
4. **Infinite Recursion Safety:**
   - Protected at the statement level by `OPTION (MAXRECURSION 100)`.

---

## 7. Requirement Traceability Matrix

| Requirement | Implementation File | Architectural Guarantee | Verification Status |
|---|---|---|:---:|
| **20 Tables & Relationships** | `sql/01_schema.sql` | 20 Tables, 28 FKs (`NO ACTION`), 28 UQs, 62 DEFAULTs, 5 Persisted Columns | **VERIFIED** |
| **>= 200 Orders Seed Data** | `sql/02_data.sql` | 220 Orders, 100% Stock-Ledger Match (`Stoklar = SUM(Miktar * Yon)`) | **VERIFIED** |
| **sp_SiparisOlustur** | `sql/03_sp.sql` | TVP, TOCTOU safety, UPDLOCK/HOLDLOCK deterministic lock, THROW 50010 | **VERIFIED** |
| **trg_Urunler_FiyatDegisim** | `sql/04_triggers.sql` | AFTER UPDATE, set-based multi-row, no-op skipping, SUSER_SNAME() | **VERIFIED** |
| **trg_Iadeler_StokIade** | `sql/04_triggers.sql` | AFTER INSERT/UPDATE, THROW 50030 terminal guard, 2-statement lock, THROW 50020 | **VERIFIED** |
| **Analytical Reporting Query** | `sql/05_query.sql` | Single statement, 31-column UNION ALL, recursive roll-up, LAG MoM %, Top 3 employees | **VERIFIED** |
| **Index & Execution Plan** | `PERFORMANCE_NOTES.md` | Sargability, covering seek, anti-fanout, deadlock and memory optimization | **VERIFIED** |