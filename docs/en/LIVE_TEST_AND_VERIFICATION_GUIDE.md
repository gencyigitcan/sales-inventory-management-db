# Live Test and Verification Guide (Verification Playbook)
## Executing SQL Server 2019+ Database Objects, Test Data & Verification Scenarios

This guide provides evaluators, architects, and engineers with an immediate, **copy-paste executable playbook** to test and verify stored procedures, business rules, triggers, and analytical reports against live database data without needing to search for valid IDs or relationships manually.

> **Turkish Version / Türkçe Versiyon:** [Canlı Test ve Doğrulama Kılavuzu (CANLI_TEST_VE_DOGRULAMA_KILAVUZU.md)](../tr/CANLI_TEST_VE_DOGRULAMA_KILAVUZU.md)

---

## 📌 Quick Navigation
1. [Why Calling `sp_SiparisOlustur` with Static ID=1 Raises Errors](#1-why-calling-sp_siparisolustur-with-static-id1-raises-errors)
2. [Scenario 1: `sp_SiparisOlustur` Order Creation (Happy Path)](#scenario-1-sp_siparisolustur-order-creation-happy-path)
3. [Scenario 2: Insufficient Stock & Atomic Rollback (Negative Test)](#scenario-2-insufficient-stock--atomic-rollback-negative-test)
4. [Scenario 3: Address & Customer Mismatch Protection (Security Test)](#scenario-3-address--customer-mismatch-protection-security-test)
5. [Scenario 4: `trg_Urunler_FiyatDegisim` Price Change Audit Trigger](#scenario-4-trg_urunler_fiyatdegisim-price-change-audit-trigger)
6. [Scenario 5: `trg_Iadeler_StokIade` Return & Warehouse Stock Restoration](#scenario-5-trg_iadeler_stokiade-return--warehouse-stock-restoration)
7. [Scenario 6: Excessive Return Cap Enforcement](#scenario-6-excessive-return-cap-enforcement)
8. [Scenario 7: Executing the Unified Analytical Reporting Query](#scenario-7-executing-the-unified-analytical-reporting-query)

---

## 1. Why Calling `sp_SiparisOlustur` with Static ID=1 Raises Errors

Under our enterprise relational integrity rules, `dbo.sp_SiparisOlustur` strictly validates relationships and physical balances before committing any financial transaction:

1. **Address Ownership Validation:** `@AdresID` must belong to the active address list of `@MusteriID` (`MusteriAdresleri.MusteriID = @MusteriID`). Mismatched addresses trigger `THROW 50005`.
2. **Entity Status Check:** Customer, address, warehouse, employee, and product must have `AktifMi = 1`.
3. **Warehouse Stock Availability:** Each item in the order basket must have sufficient stock in the specified warehouse (`Stoklar.Miktar >= RequestedQty`). Insufficient inventory triggers `THROW 50010` with a detailed list of missing products.

Because table auto-increment sequences (IDENTITY) may vary if tables are re-seeded, the scripts below use **self-resolving dynamic SQL patterns** that pick active entities and items with verified physical stock automatically.

---

## Scenario 1: `sp_SiparisOlustur` Order Creation (Happy Path)

This script dynamically selects the first active customer, their verified active address, an active warehouse, and 2 products having available stock, executing the order procedure in a single atomic transaction.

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

-- 2. Add 2 items with available stock >= 5 in the selected warehouse
DECLARE @OrderBasket dbo.SiparisKalemType;

INSERT INTO @OrderBasket (UrunID, Miktar)
SELECT TOP 2 s.UrunID, 1.00
FROM dbo.Stoklar s
INNER JOIN dbo.Urunler u ON u.UrunID = s.UrunID
WHERE s.DepoID = @DepoID AND s.Miktar >= 5.00 AND u.AktifMi = 1;

-- 3. Execute the stored procedure
DECLARE @NewOrderID INT;

EXEC dbo.sp_SiparisOlustur
    @MusteriID   = @MusteriID,
    @AdresID     = @AdresID,
    @DepoID      = @DepoID,
    @CalisanID   = @CalisanID,
    @Kalemler    = @OrderBasket,
    @SiparisNotu = N'Live Playbook Verification Order',
    @SiparisID   = @NewOrderID OUTPUT;

-- 4. Verify outputs across tables
SELECT @NewOrderID AS [1_Created_OrderID];

-- Order Header (AraToplam, ToplamIndirim, ToplamKDV, GenelToplam)
SELECT SiparisID, SiparisNo, MusteriID, DepoID, AraToplam, ToplamIndirim, ToplamKDV, GenelToplam, SiparisDurumu 
FROM dbo.Siparisler 
WHERE SiparisID = @NewOrderID;

-- Order Lines (Snapshot BirimFiyat & PERSISTED computed columns)
SELECT SiparisDetayID, SiparisID, UrunID, Miktar, BirimFiyat, IndirimOrani, SatirNetTutar, KDVTutari, SatirToplami 
FROM dbo.SiparisDetaylari 
WHERE SiparisID = @NewOrderID;

-- Inventory Ledger (StokHareketleri decrement entry)
SELECT HareketID, DepoID, UrunID, HareketTipi, Miktar, Yon, ReferansTipi, ReferansID, Aciklama 
FROM dbo.StokHareketleri 
WHERE ReferansTipi = 'SIPARIS' AND ReferansID = @NewOrderID;
```

---

## Scenario 2: Insufficient Stock & Atomic Rollback (Negative Test)

When ordering more quantity than available in the warehouse (e.g., 999,999 units), the procedure aborts, executes an atomic `ROLLBACK`, leaves zero orphaned records, and outputs an itemized shortage report.

```sql
USE SatisStokDB;
GO

DECLARE @MusteriID INT, @AdresID INT, @DepoID INT, @CalisanID INT;
SELECT TOP 1 @MusteriID = m.MusteriID, @AdresID = a.AdresID 
FROM dbo.Musteriler m JOIN dbo.MusteriAdresleri a ON a.MusteriID = m.MusteriID;
SELECT TOP 1 @DepoID = DepoID FROM dbo.Depolar WHERE AktifMi = 1;
SELECT TOP 1 @CalisanID = CalisanID FROM dbo.Calisanlar WHERE AktifMi = 1;

-- Demand an impossible quantity for an item in this warehouse
DECLARE @ExcessBasket dbo.SiparisKalemType;
INSERT INTO @ExcessBasket (UrunID, Miktar)
SELECT TOP 1 UrunID, 999999.00 FROM dbo.Stoklar WHERE DepoID = @DepoID;

DECLARE @FailedOrderID INT = -1;

BEGIN TRY
    EXEC dbo.sp_SiparisOlustur
        @MusteriID   = @MusteriID,
        @AdresID     = @AdresID,
        @DepoID      = @DepoID,
        @CalisanID   = @CalisanID,
        @Kalemler    = @ExcessBasket,
        @SiparisNotu = N'This order must rollback',
        @SiparisID   = @FailedOrderID OUTPUT;
END TRY
BEGIN CATCH
    SELECT 
        ERROR_NUMBER()  AS [Caught_Error_Number],
        ERROR_MESSAGE() AS [Itemized_Shortage_Message],
        'Order rolled back atomically with zero side-effects.' AS [Transaction_Status];
END CATCH;
```
> **Expected Output:** `Caught_Error_Number: 50010`, `Itemized_Shortage_Message: Yetersiz stok: UrunID=..., StokKodu=..., MevcutMiktar=..., IstenenMiktar=999999.00`.

---

## Scenario 3: Address & Customer Mismatch Protection (Security Test)

Verifies that passing Customer A with Customer B's Address ID is rejected immediately:

```sql
USE SatisStokDB;
GO

DECLARE @CustA INT = (SELECT TOP 1 MusteriID FROM dbo.Musteriler ORDER BY MusteriID ASC);
DECLARE @AddrB INT = (SELECT TOP 1 AdresID FROM dbo.MusteriAdresleri WHERE MusteriID <> @CustA);

DECLARE @Basket dbo.SiparisKalemType;
INSERT INTO @Basket (UrunID, Miktar) VALUES (1, 1.00);

BEGIN TRY
    EXEC dbo.sp_SiparisOlustur
        @MusteriID   = @CustA,
        @AdresID     = @AddrB, -- Mismatched address!
        @DepoID      = 1,
        @CalisanID   = 1,
        @Kalemler    = @Basket,
        @SiparisID   = NULL;
END TRY
BEGIN CATCH
    SELECT 
        ERROR_NUMBER()  AS [Error_Number],
        ERROR_MESSAGE() AS [Validation_Message];
END CATCH;
```
> **Expected Output:** `Error_Number: 50005`, `Validation_Message: AdresID musterinin aktif bir adresine ait degildir.`

---

## Scenario 4: `trg_Urunler_FiyatDegisim` Price Change Audit Trigger

Verifies that updating a product price automatically logs old price, new price, UTC+3 timestamp, and session user to `FiyatGecmisi`.

```sql
USE SatisStokDB;
GO

-- 1. Get current price
DECLARE @TestUrunID INT, @OldPrice DECIMAL(19,4);
SELECT TOP 1 @TestUrunID = UrunID, @OldPrice = Fiyat FROM dbo.Urunler;

-- 2. Update price (+500 TRY)
UPDATE dbo.Urunler
SET Fiyat = Fiyat + 500.00
WHERE UrunID = @TestUrunID;

-- 3. Check audit trail in FiyatGecmisi
SELECT TOP 1 
    GecmisID, UrunID, EskiFiyat, YeniFiyat, DegisimTarihi, DegistirenKullanici
FROM dbo.FiyatGecmisi
WHERE UrunID = @TestUrunID
ORDER BY GecmisID DESC;

-- 4. Revert price back to original
UPDATE dbo.Urunler
SET Fiyat = @OldPrice
WHERE UrunID = @TestUrunID;
```

---

## Scenario 5: `trg_Iadeler_StokIade` Return & Warehouse Stock Restoration

Verifies that inserting an approved return (`IadeDurumu = 'ONAYLANDI'`) increments inventory in the target warehouse and records an `IADE` movement in `StokHareketleri`.

```sql
USE SatisStokDB;
GO

-- 1. Find a delivered order line item with no existing returns
DECLARE @SiparisID INT, @SiparisDetayID INT, @DepoID INT, @UrunID INT;

SELECT TOP 1 
    @SiparisID      = s.SiparisID,
    @SiparisDetayID = sd.SiparisDetayID,
    @DepoID         = s.DepoID,
    @UrunID         = sd.UrunID
FROM dbo.Siparisler s
INNER JOIN dbo.SiparisDetaylari sd ON sd.SiparisID = s.SiparisID
WHERE s.SiparisDurumu = 'TESLIM_EDILDI'
  AND NOT EXISTS (SELECT 1 FROM dbo.Iadeler i WHERE i.SiparisDetayID = sd.SiparisDetayID);

-- 2. Record pre-return warehouse stock
DECLARE @PreStock DECIMAL(18,2) = (SELECT Miktar FROM dbo.Stoklar WHERE DepoID = @DepoID AND UrunID = @UrunID);

-- 3. Insert 1 approved return item
INSERT INTO dbo.Iadeler
    (SiparisID, SiparisDetayID, DepoID, IadeMiktari, IadeTutari, IadeNedeni, IadeDurumu, IadeTarihi, OnayTarihi, OlusturanKullanici)
VALUES
    (@SiparisID, @SiparisDetayID, @DepoID, 1.00, 100.00, N'Live Return Trigger Test', 'ONAYLANDI', SYSDATETIME(), SYSDATETIME(), SUSER_SNAME());

-- 4. Compare post-return stock (+1 restored)
DECLARE @PostStock DECIMAL(18,2) = (SELECT Miktar FROM dbo.Stoklar WHERE DepoID = @DepoID AND UrunID = @UrunID);

SELECT 
    @PreStock  AS [Pre_Return_Stock],
    @PostStock AS [Post_Return_Stock],
    (@PostStock - @PreStock) AS [Net_Restored_Units];

-- 5. Inspect ledger audit entry
SELECT TOP 1 * FROM dbo.StokHareketleri WHERE ReferansTipi = 'IADE' ORDER BY HareketID DESC;
```

---

## Scenario 6: Excessive Return Cap Enforcement

Verifies that attempting to return more than the sold line quantity triggers `THROW 50020`:

```sql
USE SatisStokDB;
GO

DECLARE @SiparisID INT, @SiparisDetayID INT, @DepoID INT;
SELECT TOP 1 @SiparisID = s.SiparisID, @SiparisDetayID = sd.SiparisDetayID, @DepoID = s.DepoID
FROM dbo.Siparisler s JOIN dbo.SiparisDetaylari sd ON sd.SiparisID = s.SiparisID
WHERE s.SiparisDurumu = 'TESLIM_EDILDI';

BEGIN TRY
    INSERT INTO dbo.Iadeler
        (SiparisID, SiparisDetayID, DepoID, IadeMiktari, IadeTutari, IadeNedeni, IadeDurumu, IadeTarihi, OlusturanKullanici)
    VALUES
        (@SiparisID, @SiparisDetayID, @DepoID, 9999.00, 50000.00, N'Excessive Return Attempt', 'ONAYLANDI', SYSDATETIME(), SUSER_SNAME());
END TRY
BEGIN CATCH
    SELECT 
        ERROR_NUMBER()  AS [Blocked_Error_Number],
        ERROR_MESSAGE() AS [Rule_Violation_Message];
END CATCH;
```
> **Expected Output:** `Blocked_Error_Number: 50020`, `Rule_Violation_Message: Iade miktari satilan siparis miktarini asamaz.`

---

## Scenario 7: Executing the Unified Analytical Reporting Query

Execute `sql/en/05_query.sql` (or `sql/tr/05_query.sql`) via VS Code (`Cmd + Shift + E`) or `sqlcmd`:

```bash
sqlcmd -S localhost -d SatisStokDB -U sa -P 'YourStrongPassword!' -I -i sql/05_query.sql
```

**Output Architecture & Highlights:**
1. **Section `1_KATEGORI_SEHIR_AY`:**
   - Recursive category roll-up (Root Category Level) × City × 12-Month Calendar Grid.
   - Gross Revenue, Net Revenue (deducting approved returns), and Average Basket Size.
   - Month-over-Month Net Revenue percentage change (`LAG()`).
   - Top-selling product per main category (`ROW_NUMBER()`).
   - Dedicated metrics for unpaid and unshipped orders.
2. **Section `2_DEPARTMAN_TOP3_CALISAN`:**
   - Top 3 sales representatives per department based on net sales revenue.
   - Manager names resolved via self-referencing hierarchy (`YoneticiID`).
