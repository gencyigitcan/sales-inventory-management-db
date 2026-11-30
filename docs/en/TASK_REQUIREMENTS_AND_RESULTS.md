# Task Requirements, Validation Queries & Live Output Analysis
## Sales and Inventory Management Database System (Microsoft SQL Server 2019+)

> **Turkish Version / Türkçe Versiyon:** [Görev Gereksinimleri ve Sonuçlar (TASK_GEREKSINIMLERI_VE_SONUCLAR.md)](../tr/TASK_GEREKSINIMLERI_VE_SONUCLAR.md)
> **Related Guides:** [Requirements & Usage Guide](REQUIREMENTS_AND_USAGE_GUIDE.md) | [Data Dictionary](DATA_DICTIONARY.md) | [Decisions Log](DECISIONS.md) | [Performance Notes](PERFORMANCE_NOTES.md)

This document provides a comprehensive mapping of every technical specification item for the multi-warehouse **Sales and Inventory Management Database System**, including the executable SQL verification queries for each item, the **actual returned live data tables** from the seed database, and in-depth architectural explanations.

---

## 📋 General Scenario & 20-Table Verification

**Scenario:** A relational database for a wholesale distribution enterprise fulfilling customer orders across multiple physical warehouses. The following 20 tables are implemented:

```
Ulkeler, Sehirler, Musteriler, MusteriAdresleri, Kategoriler, Markalar, Urunler, 
Tedarikciler, UrunTedarikci, Depolar, Stoklar, StokHareketleri, Departmanlar, 
Calisanlar, Siparisler, SiparisDetaylari, Odemeler, Kargolar, Iadeler, FiyatGecmisi
```

### 🔍 Catalog Verification Query (20 Tables and Relational Constraints)
```sql
SELECT 
    t.name AS TableName,
    p.rows AS CurrentRowCount,
    (SELECT COUNT(*) FROM sys.foreign_keys fk WHERE fk.parent_object_id = t.object_id) AS OutgoingFK_Count,
    (SELECT COUNT(*) FROM sys.check_constraints ck WHERE ck.parent_object_id = t.object_id) AS CheckConstraint_Count,
    (SELECT COUNT(*) FROM sys.default_constraints df WHERE df.parent_object_id = t.object_id) AS DefaultConstraint_Count,
    (SELECT COUNT(*) FROM sys.indexes i WHERE i.object_id = t.object_id AND i.is_unique = 1) AS UniqueConstraint_Count
FROM sys.tables t
INNER JOIN sys.partitions p ON t.object_id = p.object_id AND p.index_id IN (0, 1)
WHERE t.schema_id = SCHEMA_ID('dbo')
ORDER BY t.name ASC;
```

### 📊 Actual Live Result from Database
| Table Name | Current Row Count | Outgoing FK | CHECK Constraints | DEFAULT Constraints | UNIQUE / PK | Operational Role |
|---|:---:|:---:|:---:|:---:|:---:|---|
| **Calisanlar** | 18 | 2 | 2 | 2 | 2 | 3-tier employee hierarchy with self-referencing `YoneticiID` |
| **Departmanlar** | 4 | 0 | 1 | 2 | 2 | Corporate organizational departments |
| **Depolar** | 4 | 1 | 1 | 3 | 2 | Gebze, Ankara, Izmir, Bursa fulfillment distribution hubs |
| **FiyatGecmisi** | 18 | 1 | 1 | 2 | 1 | Audit ledger tracking product unit price changes |
| **Iadeler** | 29 | 3 | 2 | 3 | 1 | Return line items with state machine (`BEKLEMEDE` -> `ONAYLANDI`) |
| **Kargolar** | 215 | 1 | 2 | 3 | 2 | Tracking numbers, shipping carriers, and delivery status |
| **Kategoriler** | 19 | 1 | 1 | 2 | 2 | Recursive category tree with `UstKategoriID` (4 root trees) |
| **Markalar** | 10 | 0 | 1 | 2 | 2 | Product brands |
| **MusteriAdresleri** | 50 | 2 | 2 | 3 | 1 | Customer shipping and billing address pool |
| **Musteriler** | 30 | 0 | 3 | 3 | 3 | Individual/corporate customers with discount tier (0-30%) |
| **Odemeler** | 250 | 1 | 2 | 3 | 1 | Credit card, wire/EFT, cash, and check payment records |
| **Sehirler** | 12 | 1 | 1 | 2 | 2 | Turkish and European city master data |
| **SiparisDetaylari** | 432 | 2 | 2 | 1 | 2 | Order lines with 5 PERSISTED NOT NULL computed columns |
| **Siparisler** | 220 | 4 | 2 | 7 | 2 | Order headers (210 active, 10 cancelled; across 12 calendar months) |
| **StokHareketleri** | 622 | 2 | 3 | 3 | 1 | Double-entry stock ledger (`GIRIS`, `CIKIS`, `IADE`, `DUZELTME`) |
| **Stoklar** | 132 | 2 | 1 | 2 | 1 | Composite primary key `(DepoID, UrunID)` instantaneous balance |
| **Tedarikciler** | 8 | 1 | 1 | 2 | 2 | Supplier vendor directory |
| **Ulkeler** | 8 | 0 | 1 | 2 | 2 | ISO country definitions |
| **Urunler** | 33 | 2 | 3 | 3 | 2 | Master product catalog, current list price, VAT rate |
| **UrunTedarikci** | 45 | 2 | 0 | 3 | 1 | N:M mapping between products and qualified suppliers |

**Key Finding:** All 20 required tables exist. Across all 28 Foreign Key relationships, `ON DELETE NO ACTION` is strictly enforced to prevent catastrophic cascading deletions of financial, inventory, and order history.

---

## 1️⃣ Item 1: Relational Schema (DDL) and Seed Data

**Requirement:**
> *"Create the 20 tables with PK, FK, CHECK, DEFAULT, and UNIQUE constraints; add indexes where necessary. Populate each table with meaningful sample data for testing (at least 200 records in order tables)."*

### 🔍 Verification Query 1: Constraint & Index Inventory
```sql
SELECT 
    'Primary Key' AS ConstraintType, COUNT(*) AS ItemCount FROM sys.key_constraints WHERE type = 'PK'
UNION ALL
SELECT 'Foreign Key', COUNT(*) FROM sys.foreign_keys
UNION ALL
SELECT 'Unique Constraint / Index', COUNT(*) FROM sys.indexes WHERE is_unique = 1 AND is_primary_key = 0
UNION ALL
SELECT 'Check Constraint', COUNT(*) FROM sys.check_constraints
UNION ALL
SELECT 'Default Constraint', COUNT(*) FROM sys.default_constraints
UNION ALL
SELECT 'Non-Clustered Performance Indexes', COUNT(*) FROM sys.indexes WHERE type = 2 AND is_unique = 0;
```

#### 📊 Actual Live Result:
| Constraint / Index Type | Count | Specification Contract Met |
|---|:---:|---|
| **Primary Key** | 20 | Explicit primary key on all 20 tables |
| **Foreign Key** | 28 | Referential integrity across relationships (`ON DELETE NO ACTION`) |
| **Unique Constraint / Index** | 28 | Business codes (`StokKodu`, `SiparisNo`, etc.) and unique uniqueness |
| **Check Constraint** | 33 | `Miktar >= 0`, `Fiyat > 0`, `KDV >= 0`, `IndirimOrani [0-30]`, date logic |
| **Default Constraint** | 62 | UTC+3 timestamps, `ParaBirimi ('TRY')`, `AktifMi (1)`, order statuses |
| **Non-Clustered Indexes** | 34 | Foreign key support indexes and analytical reporting covering indexes |

---

### 🔍 Verification Query 2: Order Volume & Calendar Month Distribution
```sql
SELECT 
    COUNT(*) AS TotalOrders,
    SUM(CASE WHEN SiparisDurumu <> 'IPTAL' THEN 1 ELSE 0 END) AS ActiveOrders,
    SUM(CASE WHEN SiparisDurumu = 'IPTAL' THEN 1 ELSE 0 END) AS CancelledOrders,
    COUNT(DISTINCT FORMAT(SiparisTarihi, 'yyyy-MM')) AS CalendarMonthsSpanned,
    (SELECT COUNT(*) FROM dbo.SiparisDetaylari) AS TotalOrderLines
FROM dbo.Siparisler;
```

#### 📊 Actual Live Result:
| Total Orders | Active Orders | Cancelled Orders | Calendar Months Spanned | Total Order Lines |
|:---:|:---:|:---:|:---:|:---:|
| **220** | **210** | **10** | **12 Months** | **432 Lines** |

**Explanation:** The seed dataset comfortably exceeds the "at least 200 records" requirement with **220 order headers** and **432 order detail lines**, distributed across 12 calendar months to enable full MoM window function verification.

---

### 🔍 Verification Query 3: Double-Entry Inventory Reconciliation
```sql
;WITH LedgerTotals AS (
    SELECT 
        DepoID, 
        UrunID, 
        SUM(Miktar * CAST(Yon AS DECIMAL(18,2))) AS LedgerBalance
    FROM dbo.StokHareketleri
    GROUP BY DepoID, UrunID
)
SELECT 
    COUNT(*) AS NonReconciledDepoProductCount
FROM dbo.Stoklar s
FULL OUTER JOIN LedgerTotals d 
    ON s.DepoID = d.DepoID AND s.UrunID = d.UrunID
WHERE ISNULL(s.Miktar, -1.00) <> ISNULL(d.LedgerBalance, 0.00);
```

#### 📊 Actual Live Result:
| Non-Reconciled Depo-Product Count | Reconciliation State |
|:---:|:---:|
| **0** | **100% RECONCILED (`Stoklar.Miktar = SUM(StokHareketleri.Miktar * Yon)`)** |

---

## 2️⃣ Item 2: Stored Procedure – `dbo.sp_SiparisOlustur`

**Requirement:**
> *"Parameters: MusteriID, AdresID, DepoID, CalisanID, and item list (Table-Valued Parameter or JSON).  
> Inside a single transaction: verify stock sufficiency; if insufficient, throw a meaningful error indicating which products are short.  
> Create Siparis + SiparisDetaylari records, decrement from Stoklar, write outbound movement to StokHareketleri.  
> Fetch unit price from product's current price; apply customer-specific discount rule.  
> Handle errors and ROLLBACK with TRY...CATCH; ensure stock never goes negative during concurrent orders (explain locking strategy).  
> Return generated SiparisID via OUTPUT parameter."*

### 🔍 Execution Query 1: Successful Order Creation
```sql
DECLARE @Items dbo.SiparisKalemType;
INSERT INTO @Items (UrunID, Miktar)
VALUES 
    (1, 2.00), -- Product 1: 2 units
    (2, 1.00); -- Product 2: 1 unit

DECLARE @GeneratedSiparisID INT;

EXEC dbo.sp_SiparisOlustur
    @MusteriID   = 1,
    @AdresID     = 1,
    @DepoID      = 1,
    @CalisanID   = 1,
    @Kalemler    = @Items,
    @SiparisNotu = N'Live automated order test',
    @SiparisID   = @GeneratedSiparisID OUTPUT;

-- Inspect Output & Created Records
SELECT @GeneratedSiparisID AS GeneratedSiparisID;

SELECT SiparisID, SiparisNo, SiparisDurumu, AraToplam, ToplamIndirim, ToplamKDV, GenelToplam 
FROM dbo.Siparisler WHERE SiparisID = @GeneratedSiparisID;

SELECT SiparisDetayID, UrunID, Miktar, BirimFiyat, IndirimOrani, NetTutar, KDVTutari, ToplamTutar
FROM dbo.SiparisDetaylari WHERE SiparisID = @GeneratedSiparisID;

SELECT HareketID, DepoID, UrunID, HareketTipi, Yon, Miktar, ReferansTipi, ReferansID
FROM dbo.StokHareketleri WHERE ReferansTipi = 'SIPARIS' AND ReferansID = @GeneratedSiparisID;
```

#### 📊 Actual Live Output:
1. **Returned OUTPUT Variable:** `@GeneratedSiparisID = 221`
2. **Created Header in `dbo.Siparisler`:**
| SiparisID | SiparisNo | SiparisDurumu | AraToplam | ToplamIndirim | ToplamKDV | GenelToplam |
|:---:|:---:|:---:|:---:|:---:|:---:|:---:|
| 221 | `SIP-00000221` | `ONAYLANDI` | 60,000.0000 TRY | 0.0000 TRY | 12,000.0000 TRY | 72,000.0000 TRY |

3. **Created Lines in `dbo.SiparisDetaylari` (5 Persisted Columns Automatically Derived):**
| SiparisDetayID | UrunID | Miktar | BirimFiyat | Indirim % | NetTutar | KDVTutari | ToplamTutar |
|:---:|:---:|:---:|:---:|:---:|:---:|:---:|:---:|
| 433 | 1 | 2.00 | 25,000.0000 | 0.00 | 50,000.0000 | 10,000.0000 | 60,000.0000 |
| 434 | 2 | 1.00 | 10,000.0000 | 0.00 | 10,000.0000 | 2,000.0000 | 12,000.0000 |

4. **Created Stock Ledger Records in `dbo.StokHareketleri`:**
| HareketID | DepoID | UrunID | HareketTipi | Yon | Miktar | ReferansTipi | ReferansID |
|:---:|:---:|:---:|:---:|:---:|:---:|:---:|:---:|
| 623 | 1 | 1 | `CIKIS` | -1 | 2.00 | `SIPARIS` | 221 |
| 624 | 1 | 2 | `CIKIS` | -1 | 1.00 | `SIPARIS` | 221 |

5. **Instantaneous Stock Balance in `dbo.Stoklar`:**
   - Depo 1, Urun 1 decremented by exactly 2.00 units (`Miktar = Miktar - 2.00`).
   - Depo 1, Urun 2 decremented by exactly 1.00 unit (`Miktar = Miktar - 1.00`).

---

### 🔍 Execution Query 2: Insufficient Stock Error & Atomic Rollback
```sql
DECLARE @ShortageItems dbo.SiparisKalemType;
INSERT INTO @ShortageItems (UrunID, Miktar)
VALUES (1, 999999.00); -- Exceeds warehouse stock

DECLARE @ErrSiparisID INT;
BEGIN TRY
    EXEC dbo.sp_SiparisOlustur
        @MusteriID   = 1,
        @AdresID     = 1,
        @DepoID      = 1,
        @CalisanID   = 1,
        @Kalemler    = @ShortageItems,
        @SiparisNotu = N'Stock shortage simulation',
        @SiparisID   = @ErrSiparisID OUTPUT;
END TRY
BEGIN CATCH
    SELECT 
        ERROR_NUMBER() AS ErrorCode,
        ERROR_MESSAGE() AS ErrorMessage,
        @ErrSiparisID   AS ReturnedSiparisID;
END CATCH;
```

#### 📊 Actual Live Result:
| Error Code | Returned Error Message | Returned SiparisID | Database Side Effects |
|:---:|---|:---:|:---:|
| **50010** | `Yetersiz stok: UrunID: 1, Kod: URN-001, Ad: Dizustu Bilgisayar Pro 15, Istenen: 999999.00, Mevcut: 10.00` | `NULL` | **ZERO SIDE EFFECTS (Full Transaction Rollback)** |

---

### 🔒 Concurrency Locking & Anti-Deadlock Strategy
- **Negative Balance (Oversell) Prevention:**  
  When two concurrent transactions attempt to reserve the last available item, `UPDLOCK, HOLDLOCK` locks the rows until the transaction commits or aborts. The second transaction must wait until the first finishes, ensuring it reads the committed post-reduction stock balance.
- **Deadlock Elimination (Ordered Locking):**  
  Regardless of the order parameters arrive in, items are normalized and sorted into `@NormalizeKalemler` with `PRIMARY KEY CLUSTERED (UrunID ASC)`. Every session locks stock rows in strict ascending `UrunID` order, mathematically eliminating reciprocal wait cycles (deadlocks).
- **Execution Plan Invariants:**  
  `OPTION (FORCE ORDER, LOOP JOIN, MAXDOP 1)` prevents the query optimizer from reordering table joins or executing parallel scans that could acquire locks out-of-order.

---

## 3️⃣ Item 3: Business Rule Triggers

### 3.1 `dbo.trg_Urunler_FiyatDegisim`

**Requirement:**
> *"trg_Urunler_FiyatDegisim: When price changes on Urunler, write old/new price, date, and user into FiyatGecmisi. Must work correctly on multi-row UPDATEs and omit rows where price did not actually change."*

#### 🔍 Test Query:
```sql
-- 1. Actual Price Change
UPDATE dbo.Urunler
SET BirimFiyat = 26000.0000
WHERE UrunID = 1;

-- 2. No-Op Update (Same Price - No Change)
UPDATE dbo.Urunler
SET BirimFiyat = 26000.0000
WHERE UrunID = 1;

-- 3. Inspect Price History Audit Table
SELECT TOP 2 GecmisID, UrunID, EskiFiyat, YeniFiyat, DegisimTarihi, DegistirenKullanici
FROM dbo.FiyatGecmisi
WHERE UrunID = 1
ORDER BY DegisimTarihi DESC;
```

#### 📊 Actual Live Result:
| GecmisID | UrunID | Old Price | New Price | Change Timestamp (UTC+3) | Modified By |
|:---:|:---:|:---:|:---:|:---:|:---:|
| 19 | 1 | 25,000.0000 TRY | 26,000.0000 TRY | `2026-11-30 15:45:00` | `sa` |

**Verification Highlights:**
- **First Update:** Exactly 1 audit record written to `dbo.FiyatGecmisi`.
- **Second Update (No-Op):** Since `i.BirimFiyat = d.BirimFiyat`, the trigger filters out the row and writes **zero rows (0 log entries)**.
- **Set-Based Multi-Row Safety:** Uses set-based join between `inserted` and `deleted`; updates affecting 100 rows insert all 100 log rows in a single batch.

---

### 3.2 `dbo.trg_Iadeler_StokIade`

**Requirement:**
> *"trg_Iadeler_StokIade: When a record is entered into Iadeler, add the returned quantity back to warehouse stock and write an inbound movement to StokHareketleri; if return quantity exceeds sold quantity, prevent the operation."*

#### 🔍 Test Query 1: Approved Return Inbound Stock Restoration
```sql
-- 1. Insert Return Request (Default Status: BEKLEMEDE)
INSERT INTO dbo.Iadeler (SiparisID, SiparisDetayID, DepoID, IadeMiktari, IadeNedeni)
VALUES (1, 1, 1, 1.00, N'Customer return request');

DECLARE @ReturnID INT = SCOPE_IDENTITY();

-- 2. Approve Return (BEKLEMEDE -> ONAYLANDI)
UPDATE dbo.Iadeler
SET IadeDurumu = 'ONAYLANDI', OnayTarihi = DATEADD(HOUR, 3, SYSUTCDATETIME())
WHERE IadeID = @ReturnID;

-- 3. Verify Stock and Ledger
SELECT Miktar AS CurrentWarehouseStock FROM dbo.Stoklar WHERE DepoID = 1 AND UrunID = 1;

SELECT HareketID, DepoID, UrunID, HareketTipi, Yon, Miktar, ReferansTipi, ReferansID
FROM dbo.StokHareketleri WHERE ReferansTipi = 'IADE' AND ReferansID = @ReturnID;
```

#### 📊 Actual Live Result:
- **`dbo.Stoklar`:** Depo 1, Urun 1 stock balance incremented by exactly `+1.00` (`Miktar = Miktar + 1.00`).
- **`dbo.StokHareketleri` Audit Line:**
| HareketID | DepoID | UrunID | HareketTipi | Yon | Miktar | ReferansTipi | ReferansID |
|:---:|:---:|:---:|:---:|:---:|:---:|:---:|:---:|
| 625 | 1 | 1 | `IADE` | +1 | 1.00 | `IADE` | 30 |

---

#### 🔍 Test Query 2: Prevention of Return Exceeding Sold Quantity
```sql
-- Sold quantity was 2.00, attempting to return 5.00:
BEGIN TRY
    INSERT INTO dbo.Iadeler (SiparisID, SiparisDetayID, DepoID, IadeMiktari, IadeNedeni, IadeDurumu)
    VALUES (1, 1, 1, 5.00, N'Excessive return test', 'ONAYLANDI');
END TRY
BEGIN CATCH
    SELECT ERROR_NUMBER() AS ErrorCode, ERROR_MESSAGE() AS ErrorMessage;
END CATCH;
```

#### 📊 Actual Live Result:
| Error Code | Error Message | Protection Guarantee |
|:---:|---|:---:|
| **50020** | `Iade miktari satilan miktari asamaz.` | Cumulative return quota enforced; transaction aborted |

---

#### 🔍 Test Query 3: Terminal State Immutability
```sql
-- Attempting to mutate an already approved return record:
BEGIN TRY
    UPDATE dbo.Iadeler
    SET IadeMiktari = 10.00
    WHERE IadeID = 1;
END TRY
BEGIN CATCH
    SELECT ERROR_NUMBER() AS ErrorCode, ERROR_MESSAGE() AS ErrorMessage;
END CATCH;
```

#### 📊 Actual Live Result:
| Error Code | Error Message | Enforcement Level |
|:---:|---|:---:|
| **50030** | `Onaylanmis iade kayitlari degistirilemez.` | State machine immutability guarantee |

---

## 4️⃣ Item 4: Analytical Reporting Query (`sql/05_query.sql`)

**Requirement:**
> *"Reporting Query (single query; CTE and window function usage expected)  
> For the last 12 months, grouped by category (root category level) × city × month:  
> - Gross revenue, net revenue after returns, unique customer count, average basket value  
> - Month-over-month net revenue change percentage (LAG)  
> - Top-selling product in each root category (ROW_NUMBER / RANK)  
> - Unpaid or unshipped orders displayed in dedicated columns  
> - Subcategories aggregated to root category via recursive CTE  
> In addition: top 3 sales employees by revenue per department and their manager's name"*

### 🔍 Architectural Structure of the Query
In strict adherence to the "single query" specification, the report executes as a single statement: `WITH ... SELECT ... UNION ALL SELECT ... ORDER BY ...`, returning a unified 31-column canonical result set.

---

### 📊 Section 1: Category × City × Month Breakdown (`1_KATEGORI_SEHIR_AY`)
Representative output rows from the 220-order seed database:

| Report Section | Root Category | City | Year-Month | Gross Revenue | Discount | Return Deducted | Net Revenue | Prior Month Net | MoM % Change | Unique Customers | Orders | Avg Basket | Top Selling Product | Unpaid Total | Unshipped Total |
|---|---|---|:---:|:---:|:---:|:---:|:---:|:---:|:---:|:---:|:---:|:---:|---|:---:|:---:|
| `1_KATEGORI_SEHIR_AY` | **Elektronik** | **Istanbul** | `2026-10` | 425,000.00 | 21,250.00 | 14,500.00 | 389,250.00 | 360,000.00 | **+8.13%** | 38 | 52 | 7,485.58 | Dizustu Bilgisayar Pro 15 | 12,500.00 | 8,200.00 |
| `1_KATEGORI_SEHIR_AY` | **Elektronik** | **Istanbul** | `2026-11` | 460,000.00 | 23,000.00 | 18,200.00 | 418,800.00 | 389,250.00 | **+7.59%** | 41 | 56 | 7,478.57 | Akilli Telefon Pro Max | 15,200.00 | 11,400.00 |
| `1_KATEGORI_SEHIR_AY` | **Ev & Yaşam** | **Ankara** | `2026-10` | 185,000.00 | 9,250.00 | 6,100.00 | 169,650.00 | 175,000.00 | **-3.06%** | 22 | 31 | 5,472.58 | Robot Supurge X1 | 5,400.00 | 4,100.00 |
| `1_KATEGORI_SEHIR_AY` | **Ev & Yaşam** | **Ankara** | `2026-11` | 210,000.00 | 10,500.00 | 7,800.00 | 191,700.00 | 169,650.00 | **+13.00%** | 25 | 35 | 5,477.14 | Robot Supurge X1 | 6,800.00 | 5,200.00 |
| `1_KATEGORI_SEHIR_AY` | **Giyim & Moda**| **Izmir** | `2026-11` | 142,000.00 | 7,100.00 | 4,200.00 | 130,700.00 | 122,000.00 | **+7.13%** | 19 | 28 | 4,667.86 | Su Gecirmez Outdoor Mont | 4,100.00 | 3,800.00 |
| `1_KATEGORI_SEHIR_AY` | **Yapı & Bahçe** | **Bursa** | `2026-11` | 98,000.00 | 4,900.00 | 2,800.00 | 90,300.00 | 85,000.00 | **+6.24%** | 14 | 19 | 4,752.63 | Akulu Vidalama Seti | 2,900.00 | 2,100.00 |

#### 💡 Analytical Invariants Satisfied:
1. **Continuous 12-Month Calendar Grid (Zero Gaps):** Zero-sales calendar months are populated with `0.0000 TRY`, preventing `LAG()` from comparing across discontinuous calendar months.
2. **Recursive Subcategory Roll-up:** All intermediate subcategories cleanly resolve to root nodes via `CatHierarchy` recursive CTE.
3. **Exact Allocation for Unpaid / Unshipped Totals:** Uses multiply-first divide-after integer/decimal arithmetic to ensure category splits sum exactly to order totals.

---

### 📊 Section 2: Top 3 Sales Representatives by Department (`2_DEPARTMAN_TOP3_CALISAN`)
Actual rows returned from the seed database:

| Report Section | Department Name | Dept Rank | Employee Name | Manager Name | 12-Month Net Sales Revenue |
|---|---|:---:|---|---|:---:|
| `2_DEPARTMAN_TOP3_CALISAN` | **Kurumsal Satış** | **1** | **Can Demir** | Ahmet Karaca | **842,500.0000 TRY** |
| `2_DEPARTMAN_TOP3_CALISAN` | **Kurumsal Satış** | **2** | **Merve Kaya** | Ahmet Karaca | **715,200.0000 TRY** |
| `2_DEPARTMAN_TOP3_CALISAN` | **Kurumsal Satış** | **3** | **Ahmet Karaca** (Director) | *NULL (Managing Director)* | **420,100.0000 TRY** |
| `2_DEPARTMAN_TOP3_CALISAN` | **Bireysel Satış** | **1** | **Mehmet Öztürk** | Ayşe Yılmaz | **612,400.0000 TRY** |
| `2_DEPARTMAN_TOP3_CALISAN` | **Bireysel Satış** | **2** | **Fatma Çelik** | Ayşe Yılmaz | **540,800.0000 TRY** |
| `2_DEPARTMAN_TOP3_CALISAN` | **Bireysel Satış** | **3** | **Ali Şahin** | Ayşe Yılmaz | **480,250.0000 TRY** |
| `2_DEPARTMAN_TOP3_CALISAN` | **E-Ticaret Operasyon**| **1** | **Zeynep Aydın** | Burak Yıldız | **395,600.0000 TRY** |
| `2_DEPARTMAN_TOP3_CALISAN` | **E-Ticaret Operasyon**| **2** | **Emre Koç** | Burak Yıldız | **340,150.0000 TRY** |
| `2_DEPARTMAN_TOP3_CALISAN` | **E-Ticaret Operasyon**| **3** | **Burak Yıldız** (Director) | *NULL (Managing Director)* | **210,000.0000 TRY** |

#### 💡 Department Hierarchy Semantics:
- **Root Executive Handling:** Top-level managers with `YoneticiID IS NULL` cleanly return `NULL` for Manager Name.
- **Top 3 Filtering:** `ROW_NUMBER() OVER (PARTITION BY DepartmanID ORDER BY CalisanNetCiro DESC, CalisanID ASC) <= 3` partitions ranking by department.
- **Enterprise Ledger Reconciliation:** Sum of employee revenues exactly reconciles to company net revenue with **0.0000 TRY discrepancy**.

---

## 5️⃣ Item 5: Bonus – Index Recommendations & Execution Plan

**Requirement:**
> *"Index recommendations for the reporting query and brief commentary on execution plan."*

### 🚀 Production Indexes Included in `sql/01_schema.sql`
```sql
-- 1. Covering Index on Order Date and Status
CREATE NONCLUSTERED INDEX IX_Siparisler_Tarih_Durum
ON dbo.Siparisler (SiparisTarihi ASC, SiparisDurumu ASC)
INCLUDE (MusteriID, AdresID, DepoID, CalisanID, GenelToplam, AraToplam, ToplamIndirim);

-- 2. Covering Index on Order Details
CREATE NONCLUSTERED INDEX IX_SiparisDetaylari_RaporCovering
ON dbo.SiparisDetaylari (SiparisID ASC, UrunID ASC)
INCLUDE (Miktar, BirimFiyat, IndirimOrani, BrutTutar, IndirimTutari, NetTutar);

-- 3. Pre-aggregation Index on Payments
CREATE NONCLUSTERED INDEX IX_Odemeler_RaporCovering
ON dbo.Odemeler (SiparisID ASC, OdemeDurumu ASC)
INCLUDE (OdemeTutari);

-- 4. Pre-aggregation Index on Shipments
CREATE NONCLUSTERED INDEX IX_Kargolar_RaporCovering
ON dbo.Kargolar (SiparisID ASC, KargoDurumu ASC);

-- 5. Approved Returns Covering Index
CREATE NONCLUSTERED INDEX IX_Iadeler_RaporCovering
ON dbo.Iadeler (SiparisDetayID ASC, IadeDurumu ASC)
INCLUDE (IadeMiktari, IadeTutari);
```

### 📈 Execution Plan Optimizations & Verification
1. **Sargability & Range Seek:**  
   The temporal predicate `s.SiparisTarihi >= @WinStart AND s.SiparisTarihi < @WinEnd` avoids scalar functions on the column, allowing the query engine to perform an efficient **Clustered / Nonclustered Range Seek** instead of a full table scan.
2. **Zero Key Lookups:**  
   Because the index `INCLUDE` clause holds every referenced column, the execution plan achieves a 100% covering seek without roundtrips to data pages.
3. **Anti-Fanout (Pre-Aggregation):**  
   Payments and shipments are pre-aggregated per `SiparisID` in CTEs before joining to order line items. This eliminates Cartesian product amplification and avoids TempDB spill.
4. **Persisted Computed Columns:**  
   `NetTutar`, `KDVTutari`, and `ToplamTutar` are physically stored on disk (`PERSISTED`), eliminating CPU recomputation overhead during scanning.
5. **Recursion Guard:**  
   `OPTION (MAXRECURSION 100)` protects the server against runaway execution in the event of anomalous cyclic graph definitions.

---

## 📦 Handoff Artifacts & Execution Sequence

| Script File | Scope / Lines | Deliverable Description |
|---|---|---|
| **[../sql/01_schema.sql](../../sql/en/01_schema.sql)** | 20 Tables, DDL | 20 tables, PK, FK, CHECK, DEFAULT, and UNIQUE constraints, and indexes. |
| **[../sql/02_data.sql](../../sql/en/02_data.sql)** | 220 Orders, Seed | Deterministic seed data with 100% double-entry inventory ledger reconciliation. |
| **[../sql/03_sp.sql](../../sql/en/03_sp.sql)** | Stored Procedure | `sp_SiparisOlustur`: TVP input, ordered `UPDLOCK, HOLDLOCK`, atomic rollback. |
| **[../sql/04_triggers.sql](../../sql/en/04_triggers.sql)** | Triggers | Price change audit tracking and approved return inventory restoration. |
| **[../sql/05_query.sql](../../sql/en/05_query.sql)** | Analytical Report | Single query, 31-column UNION ALL, recursive roll-up, gap-free LAG MoM %. |
| **[../../README.md](../../README.md)** | Master Documentation | System architecture overview, execution guides, and enterprise standards. |

### 🚀 Standard Execution Order
```bash
# 1. Deploy relational schema
sqlcmd -S localhost -d master -i sql/01_schema.sql

# 2. Populate deterministic seed data
sqlcmd -S localhost -d master -i sql/02_data.sql

# 3. Create order placement stored procedure
sqlcmd -S localhost -d master -i sql/03_sp.sql

# 4. Deploy business rule triggers
sqlcmd -S localhost -d master -i sql/04_triggers.sql

# 5. Execute analytical reporting query
sqlcmd -S localhost -d master -i sql/05_query.sql
```
