/*
===============================================================================
  01_seed_assertions.sql
  Purpose : Phase 2 Seed Data Integrity, Reconciliation & Coverage Assertions
  Contract: docs/DECISIONS.md (D01-D20), docs/DATA_DICTIONARY.md, R04, R05
  Safety  : 100% Read-Only (uses temp tables only; leaves database untouched).
            Run immediately after sql/02_data.sql.
===============================================================================
*/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET NOCOUNT ON;

IF OBJECT_ID('tempdb..#TestResults') IS NOT NULL DROP TABLE #TestResults;
IF OBJECT_ID('tempdb..#SeedRowCounts') IS NOT NULL DROP TABLE #SeedRowCounts;

CREATE TABLE #TestResults
(
    TestSeq  INT IDENTITY(1,1) PRIMARY KEY,
    TestID   VARCHAR(20)   NOT NULL,
    Area     NVARCHAR(60)  NOT NULL,
    Scenario NVARCHAR(200) NOT NULL,
    Status   VARCHAR(10)   NOT NULL,
    Expected NVARCHAR(300) NOT NULL,
    Actual   NVARCHAR(500) NOT NULL
);

CREATE TABLE #SeedRowCounts
(
    TableName SYSNAME NOT NULL PRIMARY KEY,
    RowCnt    BIGINT  NOT NULL
);

INSERT INTO #SeedRowCounts (TableName, RowCnt)
SELECT N'Ulkeler',          COUNT_BIG(*) FROM dbo.Ulkeler UNION ALL
SELECT N'Sehirler',         COUNT_BIG(*) FROM dbo.Sehirler UNION ALL
SELECT N'Musteriler',       COUNT_BIG(*) FROM dbo.Musteriler UNION ALL
SELECT N'MusteriAdresleri', COUNT_BIG(*) FROM dbo.MusteriAdresleri UNION ALL
SELECT N'Kategoriler',      COUNT_BIG(*) FROM dbo.Kategoriler UNION ALL
SELECT N'Markalar',         COUNT_BIG(*) FROM dbo.Markalar UNION ALL
SELECT N'Urunler',          COUNT_BIG(*) FROM dbo.Urunler UNION ALL
SELECT N'Tedarikciler',     COUNT_BIG(*) FROM dbo.Tedarikciler UNION ALL
SELECT N'UrunTedarikci',    COUNT_BIG(*) FROM dbo.UrunTedarikci UNION ALL
SELECT N'Depolar',          COUNT_BIG(*) FROM dbo.Depolar UNION ALL
SELECT N'Stoklar',          COUNT_BIG(*) FROM dbo.Stoklar UNION ALL
SELECT N'StokHareketleri',  COUNT_BIG(*) FROM dbo.StokHareketleri UNION ALL
SELECT N'Departmanlar',     COUNT_BIG(*) FROM dbo.Departmanlar UNION ALL
SELECT N'Calisanlar',       COUNT_BIG(*) FROM dbo.Calisanlar UNION ALL
SELECT N'Siparisler',       COUNT_BIG(*) FROM dbo.Siparisler UNION ALL
SELECT N'SiparisDetaylari', COUNT_BIG(*) FROM dbo.SiparisDetaylari UNION ALL
SELECT N'Odemeler',         COUNT_BIG(*) FROM dbo.Odemeler UNION ALL
SELECT N'Kargolar',         COUNT_BIG(*) FROM dbo.Kargolar UNION ALL
SELECT N'Iadeler',          COUNT_BIG(*) FROM dbo.Iadeler UNION ALL
SELECT N'FiyatGecmisi',     COUNT_BIG(*) FROM dbo.FiyatGecmisi;

-------------------------------------------------------------------------------
-- T01.01: Every One of the 20 Tables Has Meaningful Data (RowCnt >= 1) (R04)
-------------------------------------------------------------------------------
DECLARE @EmptyTables NVARCHAR(MAX);
SELECT @EmptyTables = STRING_AGG(CAST(TableName AS NVARCHAR(MAX)), N', ')
FROM #SeedRowCounts
WHERE RowCnt = 0;

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T01.01',
    N'Seed Row Counts',
    N'All 20 tables contain at least 1 row',
    CASE WHEN @EmptyTables IS NULL THEN 'PASS' ELSE 'FAIL' END,
    N'EmptyTables=NONE',
    LEFT(CONCAT(N'EmptyTables=', ISNULL(@EmptyTables, N'NONE')), 500)
);

-------------------------------------------------------------------------------
-- T01.02: Minimum 200 Orders Rule (R05)
-------------------------------------------------------------------------------
DECLARE @TotalOrders INT, @ActiveOrders INT, @CancelledOrders INT;
SELECT
    @TotalOrders = COUNT(*),
    @ActiveOrders = SUM(CASE WHEN SiparisDurumu <> 'IPTAL' THEN 1 ELSE 0 END),
    @CancelledOrders = SUM(CASE WHEN SiparisDurumu = 'IPTAL' THEN 1 ELSE 0 END)
FROM dbo.Siparisler;

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T01.02',
    N'Order Volume',
    N'At least 200 orders exist in Siparisler (including active and >= 1 cancelled order)',
    CASE WHEN @TotalOrders >= 200 AND @ActiveOrders >= 190 AND @CancelledOrders >= 1 THEN 'PASS' ELSE 'FAIL' END,
    N'Total >= 200, Active >= 190, Cancelled >= 1',
    CONCAT(N'Total=', @TotalOrders, N', Active=', @ActiveOrders, N', Cancelled=', @CancelledOrders)
);

-------------------------------------------------------------------------------
-- T01.03: Zero Orphan Records Across All 28 Foreign Key Relationships (R04)
-------------------------------------------------------------------------------
DECLARE @OrphanTotal BIGINT = 0;
DECLARE @OrphanDetails NVARCHAR(MAX) = N'';

;WITH OrphanChecks AS (
    SELECT 'Sehirler->Ulkeler' AS Rel, COUNT_BIG(*) AS Cnt FROM dbo.Sehirler c LEFT JOIN dbo.Ulkeler p ON c.UlkeID = p.UlkeID WHERE p.UlkeID IS NULL UNION ALL
    SELECT 'MusteriAdresleri->Musteriler', COUNT_BIG(*) FROM dbo.MusteriAdresleri c LEFT JOIN dbo.Musteriler p ON c.MusteriID = p.MusteriID WHERE p.MusteriID IS NULL UNION ALL
    SELECT 'MusteriAdresleri->Sehirler', COUNT_BIG(*) FROM dbo.MusteriAdresleri c LEFT JOIN dbo.Sehirler p ON c.SehirID = p.SehirID WHERE p.SehirID IS NULL UNION ALL
    SELECT 'Kategoriler->UstKategori', COUNT_BIG(*) FROM dbo.Kategoriler c LEFT JOIN dbo.Kategoriler p ON c.UstKategoriID = p.KategoriID WHERE c.UstKategoriID IS NOT NULL AND p.KategoriID IS NULL UNION ALL
    SELECT 'Markalar->Ulkeler', COUNT_BIG(*) FROM dbo.Markalar c LEFT JOIN dbo.Ulkeler p ON c.UlkeID = p.UlkeID WHERE c.UlkeID IS NOT NULL AND p.UlkeID IS NULL UNION ALL
    SELECT 'Urunler->Kategoriler', COUNT_BIG(*) FROM dbo.Urunler c LEFT JOIN dbo.Kategoriler p ON c.KategoriID = p.KategoriID WHERE p.KategoriID IS NULL UNION ALL
    SELECT 'Urunler->Markalar', COUNT_BIG(*) FROM dbo.Urunler c LEFT JOIN dbo.Markalar p ON c.MarkaID = p.MarkaID WHERE p.MarkaID IS NULL UNION ALL
    SELECT 'Tedarikciler->Sehirler', COUNT_BIG(*) FROM dbo.Tedarikciler c LEFT JOIN dbo.Sehirler p ON c.SehirID = p.SehirID WHERE p.SehirID IS NULL UNION ALL
    SELECT 'UrunTedarikci->Urunler', COUNT_BIG(*) FROM dbo.UrunTedarikci c LEFT JOIN dbo.Urunler p ON c.UrunID = p.UrunID WHERE p.UrunID IS NULL UNION ALL
    SELECT 'UrunTedarikci->Tedarikciler', COUNT_BIG(*) FROM dbo.UrunTedarikci c LEFT JOIN dbo.Tedarikciler p ON c.TedarikciID = p.TedarikciID WHERE p.TedarikciID IS NULL UNION ALL
    SELECT 'Depolar->Sehirler', COUNT_BIG(*) FROM dbo.Depolar c LEFT JOIN dbo.Sehirler p ON c.SehirID = p.SehirID WHERE p.SehirID IS NULL UNION ALL
    SELECT 'Stoklar->Depolar', COUNT_BIG(*) FROM dbo.Stoklar c LEFT JOIN dbo.Depolar p ON c.DepoID = p.DepoID WHERE p.DepoID IS NULL UNION ALL
    SELECT 'Stoklar->Urunler', COUNT_BIG(*) FROM dbo.Stoklar c LEFT JOIN dbo.Urunler p ON c.UrunID = p.UrunID WHERE p.UrunID IS NULL UNION ALL
    SELECT 'StokHareketleri->Stoklar', COUNT_BIG(*) FROM dbo.StokHareketleri c LEFT JOIN dbo.Stoklar p ON c.DepoID = p.DepoID AND c.UrunID = p.UrunID WHERE p.DepoID IS NULL UNION ALL
    SELECT 'Calisanlar->Departmanlar', COUNT_BIG(*) FROM dbo.Calisanlar c LEFT JOIN dbo.Departmanlar p ON c.DepartmanID = p.DepartmanID WHERE p.DepartmanID IS NULL UNION ALL
    SELECT 'Calisanlar->Yonetici', COUNT_BIG(*) FROM dbo.Calisanlar c LEFT JOIN dbo.Calisanlar p ON c.YoneticiID = p.CalisanID WHERE c.YoneticiID IS NOT NULL AND p.CalisanID IS NULL UNION ALL
    SELECT 'Siparisler->Musteriler', COUNT_BIG(*) FROM dbo.Siparisler c LEFT JOIN dbo.Musteriler p ON c.MusteriID = p.MusteriID WHERE p.MusteriID IS NULL UNION ALL
    SELECT 'Siparisler->MusteriAdresleri(Composite)', COUNT_BIG(*) FROM dbo.Siparisler c LEFT JOIN dbo.MusteriAdresleri p ON c.MusteriID = p.MusteriID AND c.AdresID = p.AdresID WHERE p.AdresID IS NULL UNION ALL
    SELECT 'Siparisler->Depolar', COUNT_BIG(*) FROM dbo.Siparisler c LEFT JOIN dbo.Depolar p ON c.DepoID = p.DepoID WHERE p.DepoID IS NULL UNION ALL
    SELECT 'Siparisler->Calisanlar', COUNT_BIG(*) FROM dbo.Siparisler c LEFT JOIN dbo.Calisanlar p ON c.CalisanID = p.CalisanID WHERE p.CalisanID IS NULL UNION ALL
    SELECT 'SiparisDetaylari->Siparisler', COUNT_BIG(*) FROM dbo.SiparisDetaylari c LEFT JOIN dbo.Siparisler p ON c.SiparisID = p.SiparisID WHERE p.SiparisID IS NULL UNION ALL
    SELECT 'SiparisDetaylari->Urunler', COUNT_BIG(*) FROM dbo.SiparisDetaylari c LEFT JOIN dbo.Urunler p ON c.UrunID = p.UrunID WHERE p.UrunID IS NULL UNION ALL
    SELECT 'Odemeler->Siparisler', COUNT_BIG(*) FROM dbo.Odemeler c LEFT JOIN dbo.Siparisler p ON c.SiparisID = p.SiparisID WHERE p.SiparisID IS NULL UNION ALL
    SELECT 'Kargolar->Siparisler', COUNT_BIG(*) FROM dbo.Kargolar c LEFT JOIN dbo.Siparisler p ON c.SiparisID = p.SiparisID WHERE p.SiparisID IS NULL UNION ALL
    SELECT 'Iadeler->Siparisler', COUNT_BIG(*) FROM dbo.Iadeler c LEFT JOIN dbo.Siparisler p ON c.SiparisID = p.SiparisID WHERE p.SiparisID IS NULL UNION ALL
    SELECT 'Iadeler->SiparisDetaylari(Composite)', COUNT_BIG(*) FROM dbo.Iadeler c LEFT JOIN dbo.SiparisDetaylari p ON c.SiparisID = p.SiparisID AND c.SiparisDetayID = p.SiparisDetayID WHERE p.SiparisDetayID IS NULL UNION ALL
    SELECT 'Iadeler->Depolar', COUNT_BIG(*) FROM dbo.Iadeler c LEFT JOIN dbo.Depolar p ON c.DepoID = p.DepoID WHERE p.DepoID IS NULL UNION ALL
    SELECT 'FiyatGecmisi->Urunler', COUNT_BIG(*) FROM dbo.FiyatGecmisi c LEFT JOIN dbo.Urunler p ON c.UrunID = p.UrunID WHERE p.UrunID IS NULL
)
SELECT
    @OrphanTotal = SUM(Cnt),
    @OrphanDetails = STRING_AGG(CAST(CASE WHEN Cnt > 0 THEN CONCAT(Rel, N'=', Cnt) END AS NVARCHAR(MAX)), N', ')
FROM OrphanChecks;

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T01.03',
    N'Referential Integrity',
    N'Zero orphan records across all 28 foreign key relationships',
    CASE WHEN @OrphanTotal = 0 THEN 'PASS' ELSE 'FAIL' END,
    N'Orphans=0',
    LEFT(CONCAT(N'Orphans=', @OrphanTotal, CASE WHEN @OrphanDetails IS NOT NULL THEN CONCAT(N' (', @OrphanDetails, N')') ELSE N'' END), 500)
);

-------------------------------------------------------------------------------
-- T01.04: Stock Balance vs Ledger Reconciliation (D08)
-- Stoklar.Miktar = SUM(StokHareketleri.Miktar * Yon) for every (DepoID, UrunID)
-------------------------------------------------------------------------------
DECLARE @StockDiffCount INT, @NegStockCount INT, @BadLedgerSignCount INT;

;WITH LedgerAgg AS (
    SELECT
        DepoID,
        UrunID,
        SUM(Miktar * CAST(Yon AS DECIMAL(18,2))) AS NetHareket
    FROM dbo.StokHareketleri
    GROUP BY DepoID, UrunID
)
SELECT @StockDiffCount = COUNT(*)
FROM dbo.Stoklar s
FULL OUTER JOIN LedgerAgg h ON s.DepoID = h.DepoID AND s.UrunID = h.UrunID
WHERE s.DepoID IS NULL
   OR ISNULL(s.Miktar, -1.00) <> ISNULL(h.NetHareket, 0.00);

SELECT @NegStockCount = COUNT(*) FROM dbo.Stoklar WHERE Miktar < 0.00;
SELECT @BadLedgerSignCount = COUNT(*)
FROM dbo.StokHareketleri
WHERE Miktar <= 0.00
   OR (HareketTipi IN ('GIRIS', 'IADE') AND Yon <> 1)
   OR (HareketTipi = 'CIKIS' AND Yon <> -1)
   OR (HareketTipi = 'DUZELTME' AND Yon NOT IN (1, -1));

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T01.04',
    N'Stock Reconciliation',
    N'Stoklar.Miktar = SUM(StokHareketleri.Miktar * Yon) with 0 mismatches and 0 negative balances',
    CASE WHEN @StockDiffCount = 0 AND @NegStockCount = 0 AND @BadLedgerSignCount = 0 THEN 'PASS' ELSE 'FAIL' END,
    N'StockDiff=0, NegStock=0, BadSigns=0',
    CONCAT(N'StockDiff=', @StockDiffCount, N', NegStock=', @NegStockCount, N', BadSigns=', @BadLedgerSignCount)
);

-------------------------------------------------------------------------------
-- T01.05: Order Header vs Detail Algebraic Reconciliation (D02, D03)
-------------------------------------------------------------------------------
DECLARE @HeaderLessOrders INT, @HeaderMismatchCount INT, @DetailFormulaMismatch INT;

SELECT @HeaderLessOrders = COUNT(*)
FROM dbo.Siparisler s
WHERE NOT EXISTS (SELECT 1 FROM dbo.SiparisDetaylari sd WHERE sd.SiparisID = s.SiparisID);

;WITH LineTotals AS (
    SELECT
        SiparisID,
        SUM(SatirBrutTutar) AS SumBrut,
        SUM(IndirimTutari)  AS SumIndirim,
        SUM(KDVTutari)      AS SumKDV,
        SUM(SatirToplami)   AS SumGenel
    FROM dbo.SiparisDetaylari
    GROUP BY SiparisID
)
SELECT @HeaderMismatchCount = COUNT(*)
FROM dbo.Siparisler s
INNER JOIN LineTotals lt ON s.SiparisID = lt.SiparisID
WHERE s.AraToplam <> lt.SumBrut
   OR s.ToplamIndirim <> lt.SumIndirim
   OR s.ToplamKDV <> lt.SumKDV
   OR s.GenelToplam <> lt.SumGenel;

SELECT @DetailFormulaMismatch = COUNT(*)
FROM dbo.SiparisDetaylari
WHERE SatirBrutTutar <> CAST(ROUND(Miktar * BirimFiyat, 4) AS DECIMAL(19,4))
   OR IndirimTutari <> CAST(ROUND(ROUND(Miktar * BirimFiyat, 4) * IndirimOrani / 100.00, 4) AS DECIMAL(19,4))
   OR SatirNetTutar <> (SatirBrutTutar - IndirimTutari)
   OR KDVTutari <> CAST(ROUND(SatirNetTutar * KDVOrani / 100.00, 4) AS DECIMAL(19,4))
   OR SatirToplami <> (SatirNetTutar + KDVTutari);

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T01.05',
    N'Order Totals',
    N'Every order has lines and matches SUM(SiparisDetaylari) across AraToplam, Indirim, KDV, GenelToplam',
    CASE WHEN @HeaderLessOrders = 0 AND @HeaderMismatchCount = 0 AND @DetailFormulaMismatch = 0 THEN 'PASS' ELSE 'FAIL' END,
    N'NoLines=0, HeaderMismatch=0, DetailFormulaMismatch=0',
    CONCAT(N'NoLines=', @HeaderLessOrders, N', HeaderMismatch=', @HeaderMismatchCount, N', DetailFormulaMismatch=', @DetailFormulaMismatch)
);

-------------------------------------------------------------------------------
-- T01.06: Seeded Return Integrity & Cumulative Cap Compliance (D10, D11)
-------------------------------------------------------------------------------
DECLARE @OverReturnLines INT, @CancelledOrderReturns INT;

SELECT @OverReturnLines = COUNT(*)
FROM (
    SELECT
        sd.SiparisDetayID,
        sd.Miktar AS SoldQty,
        SUM(CASE WHEN i.IadeDurumu IN ('BEKLEMEDE', 'ONAYLANDI') THEN i.IadeMiktari ELSE 0.00 END) AS ActiveReturnedQty
    FROM dbo.SiparisDetaylari sd
    INNER JOIN dbo.Iadeler i ON sd.SiparisDetayID = i.SiparisDetayID
    GROUP BY sd.SiparisDetayID, sd.Miktar
    HAVING SUM(CASE WHEN i.IadeDurumu IN ('BEKLEMEDE', 'ONAYLANDI') THEN i.IadeMiktari ELSE 0.00 END) > sd.Miktar
) x;

SELECT @CancelledOrderReturns = COUNT(*)
FROM dbo.Iadeler i
INNER JOIN dbo.Siparisler s ON i.SiparisID = s.SiparisID
WHERE s.SiparisDurumu = 'IPTAL';

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T01.06',
    N'Return Integrity',
    N'Seeded returns obey cumulative sold quantity cap and exclude IPTAL orders',
    CASE WHEN @OverReturnLines = 0 AND @CancelledOrderReturns = 0 THEN 'PASS' ELSE 'FAIL' END,
    N'OverReturnLines=0, CancelledOrderReturns=0',
    CONCAT(N'OverReturnLines=', @OverReturnLines, N', CancelledOrderReturns=', @CancelledOrderReturns)
);

-------------------------------------------------------------------------------
-- T01.07: Report Dimension Coverage (12-Month Window, Cities, Warehouses, Categories)
-------------------------------------------------------------------------------
DECLARE @RefTarih DATETIME2(7) = DATEADD(HOUR, 3, SYSUTCDATETIME());
DECLARE @WinStart DATETIME2(7) = DATEADD(MONTH, -11, DATEFROMPARTS(YEAR(@RefTarih), MONTH(@RefTarih), 1));
DECLARE @WinEnd   DATETIME2(7) = DATEADD(MONTH, 1, DATEFROMPARTS(YEAR(@RefTarih), MONTH(@RefTarih), 1));

DECLARE @DistinctMonths INT, @DistinctCities INT, @DistinctWarehouses INT;
DECLARE @RootCats INT, @MaxCatDepth INT, @ChildCatSoldProducts INT, @MultiCatOrders INT;

SELECT @DistinctMonths = COUNT(DISTINCT YEAR(SiparisTarihi) * 100 + MONTH(SiparisTarihi))
FROM dbo.Siparisler
WHERE SiparisDurumu <> 'IPTAL' AND SiparisTarihi >= @WinStart AND SiparisTarihi < @WinEnd;

SELECT @DistinctCities = COUNT(DISTINCT ma.SehirID)
FROM dbo.Siparisler s
INNER JOIN dbo.MusteriAdresleri ma ON s.MusteriID = ma.MusteriID AND s.AdresID = ma.AdresID
WHERE s.SiparisDurumu <> 'IPTAL' AND s.SiparisTarihi >= @WinStart AND s.SiparisTarihi < @WinEnd;

SELECT @DistinctWarehouses = COUNT(DISTINCT DepoID)
FROM dbo.Siparisler
WHERE SiparisDurumu <> 'IPTAL';

;WITH CatTree AS (
    SELECT KategoriID, KategoriID AS RootID, 1 AS Depth
    FROM dbo.Kategoriler
    WHERE UstKategoriID IS NULL
    UNION ALL
    SELECT k.KategoriID, ct.RootID, ct.Depth + 1
    FROM dbo.Kategoriler k
    INNER JOIN CatTree ct ON k.UstKategoriID = ct.KategoriID
    WHERE ct.Depth < 100
)
SELECT
    @RootCats = COUNT(DISTINCT RootID),
    @MaxCatDepth = MAX(Depth),
    @ChildCatSoldProducts = (
        SELECT COUNT(DISTINCT u.UrunID)
        FROM dbo.SiparisDetaylari sd
        INNER JOIN dbo.Urunler u ON sd.UrunID = u.UrunID
        INNER JOIN CatTree ct2 ON u.KategoriID = ct2.KategoriID
        WHERE ct2.Depth >= 2
    ),
    @MultiCatOrders = (
        SELECT COUNT(*)
        FROM (
            SELECT sd.SiparisID
            FROM dbo.SiparisDetaylari sd
            INNER JOIN dbo.Siparisler s ON sd.SiparisID = s.SiparisID
            INNER JOIN dbo.Urunler u ON sd.UrunID = u.UrunID
            INNER JOIN CatTree ct3 ON u.KategoriID = ct3.KategoriID
            WHERE s.SiparisDurumu <> 'IPTAL'
            GROUP BY sd.SiparisID
            HAVING COUNT(DISTINCT ct3.RootID) >= 2
        ) m
    )
FROM CatTree
OPTION (MAXRECURSION 100);

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T01.07',
    N'Fixture Coverage',
    N'Coverage of months(>=6), cities(>=3), warehouses(>=2), root cats(>=2), child cat sales, multi-cat orders',
    CASE WHEN @DistinctMonths >= 6 AND @DistinctCities >= 3 AND @DistinctWarehouses >= 2
              AND @RootCats >= 2 AND @MaxCatDepth >= 2 AND @ChildCatSoldProducts >= 1 AND @MultiCatOrders >= 1
         THEN 'PASS' ELSE 'FAIL' END,
    N'Months>=6, Cities>=3, Warehouses>=2, RootCats>=2, Depth>=2, ChildSales>=1, MultiCatOrders>=1',
    CONCAT(N'Months=', @DistinctMonths, N', Cities=', @DistinctCities, N', Warehouses=', @DistinctWarehouses,
           N', RootCats=', @RootCats, N', MaxDepth=', @MaxCatDepth,
           N', ChildSales=', @ChildCatSoldProducts, N', MultiCatOrders=', @MultiCatOrders)
);

-------------------------------------------------------------------------------
-- T01.08: Payment, Shipment, Return & Employee Hierarchy Fixture Coverage
-------------------------------------------------------------------------------
DECLARE @FullPaid INT, @PartialPaid INT, @UnpaidActive INT, @MultiPayOrders INT, @FailedPayRows INT;
DECLARE @ShippedActive INT, @UnshippedNoRow INT, @UnshippedPrepOnly INT, @MultiShipOrders INT;
DECLARE @ApprovedReturns INT, @PendingOrRejectedReturns INT;
DECLARE @DeptsWithOrders INT, @MaxEmpPerDept INT, @NullMgrEmp INT, @NonNullMgrEmp INT;

;WITH PayAgg AS (
    SELECT
        s.SiparisID,
        s.SiparisDurumu,
        s.GenelToplam,
        ISNULL(SUM(CASE WHEN o.OdemeDurumu = 'BASARILI' THEN o.OdemeTutari ELSE 0.0000 END), 0.0000) AS PaidAmt,
        COUNT(o.OdemeID) AS PayCnt
    FROM dbo.Siparisler s
    LEFT JOIN dbo.Odemeler o ON s.SiparisID = o.SiparisID
    WHERE s.SiparisDurumu <> 'IPTAL'
    GROUP BY s.SiparisID, s.SiparisDurumu, s.GenelToplam
)
SELECT
    @FullPaid = SUM(CASE WHEN PaidAmt >= GenelToplam THEN 1 ELSE 0 END),
    @PartialPaid = SUM(CASE WHEN PaidAmt > 0 AND PaidAmt < GenelToplam THEN 1 ELSE 0 END),
    @UnpaidActive = SUM(CASE WHEN PaidAmt = 0 THEN 1 ELSE 0 END),
    @MultiPayOrders = SUM(CASE WHEN PayCnt >= 2 THEN 1 ELSE 0 END)
FROM PayAgg;

SELECT @FailedPayRows = COUNT(*) FROM dbo.Odemeler WHERE OdemeDurumu <> 'BASARILI';

;WITH ShipAgg AS (
    SELECT
        s.SiparisID,
        COUNT(k.KargoID) AS ShipRowCnt,
        MAX(CASE WHEN k.KargoDurumu IN ('KARGOLANDI', 'TESLIM_EDILDI') THEN 1 ELSE 0 END) AS IsShipped
    FROM dbo.Siparisler s
    LEFT JOIN dbo.Kargolar k ON s.SiparisID = k.SiparisID
    WHERE s.SiparisDurumu <> 'IPTAL'
    GROUP BY s.SiparisID
)
SELECT
    @ShippedActive = SUM(CASE WHEN IsShipped = 1 THEN 1 ELSE 0 END),
    @UnshippedNoRow = SUM(CASE WHEN ShipRowCnt = 0 THEN 1 ELSE 0 END),
    @UnshippedPrepOnly = SUM(CASE WHEN ShipRowCnt > 0 AND IsShipped = 0 THEN 1 ELSE 0 END),
    @MultiShipOrders = SUM(CASE WHEN ShipRowCnt >= 2 THEN 1 ELSE 0 END)
FROM ShipAgg;

SELECT
    @ApprovedReturns = SUM(CASE WHEN IadeDurumu = 'ONAYLANDI' THEN 1 ELSE 0 END),
    @PendingOrRejectedReturns = SUM(CASE WHEN IadeDurumu IN ('BEKLEMEDE', 'REDDEDILDI') THEN 1 ELSE 0 END)
FROM dbo.Iadeler;

SELECT
    @DeptsWithOrders = COUNT(DISTINCT c.DepartmanID),
    @MaxEmpPerDept = (
        SELECT MAX(EmpCnt)
        FROM (
            SELECT c2.DepartmanID, COUNT(DISTINCT s2.CalisanID) AS EmpCnt
            FROM dbo.Siparisler s2
            INNER JOIN dbo.Calisanlar c2 ON s2.CalisanID = c2.CalisanID
            WHERE s2.SiparisDurumu <> 'IPTAL'
            GROUP BY c2.DepartmanID
        ) d
    )
FROM dbo.Siparisler s
INNER JOIN dbo.Calisanlar c ON s.CalisanID = c.CalisanID
WHERE s.SiparisDurumu <> 'IPTAL';

SELECT
    @NullMgrEmp = SUM(CASE WHEN YoneticiID IS NULL THEN 1 ELSE 0 END),
    @NonNullMgrEmp = SUM(CASE WHEN YoneticiID IS NOT NULL THEN 1 ELSE 0 END)
FROM dbo.Calisanlar;

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T01.08',
    N'Workflow Fixtures',
    N'Fixtures cover full/partial/unpaid/failed payments, shipped/unshipped, approved/pending returns, dept >=4 reps & managers',
    CASE WHEN @FullPaid >= 1 AND @PartialPaid >= 1 AND @UnpaidActive >= 1 AND @MultiPayOrders >= 1 AND @FailedPayRows >= 1
              AND @ShippedActive >= 1 AND (@UnshippedNoRow + @UnshippedPrepOnly) >= 1
              AND @ApprovedReturns >= 1 AND @PendingOrRejectedReturns >= 1
              AND @DeptsWithOrders >= 2 AND @MaxEmpPerDept >= 4 AND @NullMgrEmp >= 1 AND @NonNullMgrEmp >= 1
         THEN 'PASS' ELSE 'FAIL' END,
    N'All payment, shipment, return, and employee hierarchy scenarios >= 1 (MaxEmpPerDept >= 4)',
    CONCAT(N'Full=', @FullPaid, N', Part=', @PartialPaid, N', Unpaid=', @UnpaidActive, N', MultiPay=', @MultiPayOrders,
           N', NonSuccessPay=', @FailedPayRows, N', Shipped=', @ShippedActive,
           N', Unshipped(NoRow/Prep)=', @UnshippedNoRow, N'/', @UnshippedPrepOnly, N', MultiShip=', @MultiShipOrders,
           N', Ret(App/PendRej)=', @ApprovedReturns, N'/', @PendingOrRejectedReturns,
           N', Depts=', @DeptsWithOrders, N', MaxEmpDept=', @MaxEmpPerDept,
           N', Mgr(Null/Has)=', @NullMgrEmp, N'/', @NonNullMgrEmp)
);

-------------------------------------------------------------------------------
-- Output Seed Row Counts & Assertion Results
-------------------------------------------------------------------------------
SELECT TableName, RowCnt FROM #SeedRowCounts ORDER BY TableName;
SELECT TestSeq, TestID, Area, Scenario, Status, Expected, Actual FROM #TestResults ORDER BY TestSeq;

DECLARE @FailedCount INT = (SELECT COUNT(*) FROM #TestResults WHERE Status = 'FAIL');
IF @FailedCount > 0
BEGIN
    DECLARE @FailMsg NVARCHAR(2000);
    SELECT @FailMsg = LEFT(CONCAT(N'01_seed_assertions.sql FAILED (', @FailedCount, N' test(s)): ',
                                  STRING_AGG(CAST(CONCAT(TestID, N' [', Actual, N']') AS NVARCHAR(MAX)), N' | ')), 1950)
    FROM #TestResults
    WHERE Status = 'FAIL';
    THROW 59000, @FailMsg, 1;
END;
PRINT N'01_seed_assertions.sql: ALL ASSERTIONS PASSED.';
