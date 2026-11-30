/*
===============================================================================
  02_order_procedure_tests.sql
  Purpose : Phase 3 Verification for dbo.SiparisKalemType & dbo.sp_SiparisOlustur
  Contract: docs/DECISIONS.md (D01-D09, D20), docs/DATA_DICTIONARY.md (4.1, 4.2)
  Safety  : Creates isolated QA02_* fixtures and cleans them up at start & end.
            Sequential tests DO NOT prove concurrency safety; execute
            tests/06_concurrency_test_instructions.md with two real sessions.
===============================================================================
*/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET NOCOUNT ON;
SET XACT_ABORT OFF;

IF OBJECT_ID('tempdb..#TestResults') IS NOT NULL DROP TABLE #TestResults;
CREATE TABLE #TestResults
(
    TestSeq  INT IDENTITY(1,1) PRIMARY KEY,
    TestID   VARCHAR(20)   NOT NULL,
    Area     NVARCHAR(60)  NOT NULL,
    Scenario NVARCHAR(200) NOT NULL,
    Status   VARCHAR(10)   NOT NULL,
    Expected NVARCHAR(300) NOT NULL,
    Actual   NVARCHAR(600) NOT NULL
);

-------------------------------------------------------------------------------
-- T02.00: Pre-flight Existence Check for TVP & Stored Procedure
-------------------------------------------------------------------------------
DECLARE @TVPExists BIT = CASE WHEN TYPE_ID(N'dbo.SiparisKalemType') IS NOT NULL THEN 1 ELSE 0 END;
DECLARE @SPExists  BIT = CASE WHEN OBJECT_ID(N'dbo.sp_SiparisOlustur', N'P') IS NOT NULL THEN 1 ELSE 0 END;

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T02.00',
    N'Object Inventory',
    N'dbo.SiparisKalemType TVP and dbo.sp_SiparisOlustur procedure exist',
    CASE WHEN @TVPExists = 1 AND @SPExists = 1 THEN 'PASS' ELSE 'FAIL' END,
    N'TVP=1, SP=1',
    CONCAT(N'TVP=', @TVPExists, N', SP=', @SPExists)
);

-------------------------------------------------------------------------------
-- Cleanup Helper Macro Pattern (Idempotent Removal of Prior QA02_* Fixtures)
-------------------------------------------------------------------------------
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

DELETE sh
FROM dbo.StokHareketleri sh
INNER JOIN dbo.Depolar d ON sh.DepoID = d.DepoID
WHERE d.DepoKodu LIKE N'QA02_%';

DELETE fg
FROM dbo.FiyatGecmisi fg
INNER JOIN dbo.Urunler u ON fg.UrunID = u.UrunID
WHERE u.StokKodu LIKE N'QA02_%';

DELETE i
FROM dbo.Iadeler i
INNER JOIN dbo.Siparisler s ON i.SiparisID = s.SiparisID
INNER JOIN dbo.Musteriler m ON s.MusteriID = m.MusteriID
WHERE m.MusteriKodu LIKE N'QA02_%';

DELETE k
FROM dbo.Kargolar k
INNER JOIN dbo.Siparisler s ON k.SiparisID = s.SiparisID
INNER JOIN dbo.Musteriler m ON s.MusteriID = m.MusteriID
WHERE m.MusteriKodu LIKE N'QA02_%';

DELETE o
FROM dbo.Odemeler o
INNER JOIN dbo.Siparisler s ON o.SiparisID = s.SiparisID
INNER JOIN dbo.Musteriler m ON s.MusteriID = m.MusteriID
WHERE m.MusteriKodu LIKE N'QA02_%';

DELETE sd
FROM dbo.SiparisDetaylari sd
INNER JOIN dbo.Siparisler s ON sd.SiparisID = s.SiparisID
INNER JOIN dbo.Musteriler m ON s.MusteriID = m.MusteriID
WHERE m.MusteriKodu LIKE N'QA02_%';

DELETE s
FROM dbo.Siparisler s
INNER JOIN dbo.Musteriler m ON s.MusteriID = m.MusteriID
WHERE m.MusteriKodu LIKE N'QA02_%';

DELETE st
FROM dbo.Stoklar st
INNER JOIN dbo.Depolar d ON st.DepoID = d.DepoID
WHERE d.DepoKodu LIKE N'QA02_%';

DELETE ut
FROM dbo.UrunTedarikci ut
INNER JOIN dbo.Urunler u ON ut.UrunID = u.UrunID
WHERE u.StokKodu LIKE N'QA02_%';

DELETE FROM dbo.Urunler WHERE StokKodu LIKE N'QA02_%';
DELETE FROM dbo.Markalar WHERE MarkaKodu LIKE N'QA02_%';
DELETE FROM dbo.Kategoriler WHERE KategoriKodu LIKE N'QA02_%';

DELETE ma
FROM dbo.MusteriAdresleri ma
INNER JOIN dbo.Musteriler m ON ma.MusteriID = m.MusteriID
WHERE m.MusteriKodu LIKE N'QA02_%';

DELETE FROM dbo.Musteriler WHERE MusteriKodu LIKE N'QA02_%';
DELETE FROM dbo.Calisanlar WHERE SicilNo LIKE N'QA02_%';
DELETE FROM dbo.Departmanlar WHERE DepartmanKodu LIKE N'QA02_%';
DELETE FROM dbo.Depolar WHERE DepoKodu LIKE N'QA02_%';
DELETE FROM dbo.Sehirler WHERE SehirAdi LIKE N'QA02_%';
DELETE FROM dbo.Ulkeler WHERE UlkeAdi LIKE N'QA02_%';

-------------------------------------------------------------------------------
-- Setup Isolated QA02 Fixtures
-------------------------------------------------------------------------------
DECLARE
    @UlkeID INT, @SehirID INT,
    @DepoActiveID INT, @DepoInactiveID INT,
    @DeptID INT, @EmpActiveID INT, @EmpInactiveID INT,
    @KatID INT, @MarkaID INT,
    @UrunA INT, @UrunB INT, @UrunC_Inactive INT, @UrunD_NoStockRow INT, @UrunE INT,
    @Cust1_Disc15 INT, @Cust2_Disc0 INT, @Cust3_Inactive INT,
    @Addr1_Active INT, @Addr1_Inactive INT, @Addr2_Active INT;

DECLARE @UlkeCode CHAR(2) = 'Q2';
IF EXISTS (SELECT 1 FROM dbo.Ulkeler WHERE UlkeKodu = 'Q2') SET @UlkeCode = 'Z2';
IF EXISTS (SELECT 1 FROM dbo.Ulkeler WHERE UlkeKodu = @UlkeCode) SET @UlkeCode = 'Y2';

INSERT INTO dbo.Ulkeler (UlkeKodu, UlkeAdi) VALUES (@UlkeCode, N'QA02_Ulke');
SET @UlkeID = SCOPE_IDENTITY();

INSERT INTO dbo.Sehirler (UlkeID, SehirKodu, SehirAdi) VALUES (@UlkeID, N'92', N'QA02_Sehir');
SET @SehirID = SCOPE_IDENTITY();

INSERT INTO dbo.Depolar (DepoKodu, DepoAdi, SehirID, AktifMi) VALUES (N'QA02_DEPO_ACT', N'QA02_Depo_Aktif', @SehirID, 1);
SET @DepoActiveID = SCOPE_IDENTITY();

INSERT INTO dbo.Depolar (DepoKodu, DepoAdi, SehirID, AktifMi) VALUES (N'QA02_DEPO_INA', N'QA02_Depo_Pasif', @SehirID, 0);
SET @DepoInactiveID = SCOPE_IDENTITY();

INSERT INTO dbo.Departmanlar (DepartmanKodu, DepartmanAdi) VALUES (N'QA02_DEPT', N'QA02_Satis');
SET @DeptID = SCOPE_IDENTITY();

INSERT INTO dbo.Calisanlar (SicilNo, Ad, Soyad, Email, DepartmanID, Pozisyon, AktifMi)
VALUES (N'QA02_EMP1', N'QA02', N'AktifCalisan', N'qa02_emp1@example.com', @DeptID, N'Satis Uzmani', 1);
SET @EmpActiveID = SCOPE_IDENTITY();

INSERT INTO dbo.Calisanlar (SicilNo, Ad, Soyad, Email, DepartmanID, Pozisyon, AktifMi)
VALUES (N'QA02_EMP2', N'QA02', N'PasifCalisan', N'qa02_emp2@example.com', @DeptID, N'Satis Uzmani', 0);
SET @EmpInactiveID = SCOPE_IDENTITY();

INSERT INTO dbo.Kategoriler (KategoriKodu, KategoriAdi) VALUES (N'QA02_KAT', N'QA02_Kategori');
SET @KatID = SCOPE_IDENTITY();

INSERT INTO dbo.Markalar (MarkaKodu, MarkaAdi, UlkeID) VALUES (N'QA02_MRK', N'QA02_Marka', @UlkeID);
SET @MarkaID = SCOPE_IDENTITY();

-- UrunA: 100.0000 TRY, 20.00% KDV (default), initial stock = 12.00
INSERT INTO dbo.Urunler (StokKodu, UrunAdi, KategoriID, MarkaID, BirimFiyat, KDVOrani, AktifMi)
VALUES (N'QA02_SKU_A', N'QA02_Urun_A', @KatID, @MarkaID, 100.0000, 20.00, 1);
SET @UrunA = SCOPE_IDENTITY();

-- UrunB: 250.5000 TRY, 10.00% KDV (custom), initial stock = 10.00
INSERT INTO dbo.Urunler (StokKodu, UrunAdi, KategoriID, MarkaID, BirimFiyat, KDVOrani, AktifMi)
VALUES (N'QA02_SKU_B', N'QA02_Urun_B', @KatID, @MarkaID, 250.5000, 10.00, 1);
SET @UrunB = SCOPE_IDENTITY();

-- UrunC: Inactive product with stock = 10.00
INSERT INTO dbo.Urunler (StokKodu, UrunAdi, KategoriID, MarkaID, BirimFiyat, KDVOrani, AktifMi)
VALUES (N'QA02_SKU_C', N'QA02_Urun_C_Pasif', @KatID, @MarkaID, 50.0000, 20.00, 0);
SET @UrunC_Inactive = SCOPE_IDENTITY();

-- UrunD: Active product with NO Stoklar row in DepoActiveID
INSERT INTO dbo.Urunler (StokKodu, UrunAdi, KategoriID, MarkaID, BirimFiyat, KDVOrani, AktifMi)
VALUES (N'QA02_SKU_D', N'QA02_Urun_D_Stoksuz', @KatID, @MarkaID, 75.0000, 20.00, 1);
SET @UrunD_NoStockRow = SCOPE_IDENTITY();

-- UrunE: Sufficient stock = 10.00 (used in mixed all-or-nothing rollback test)
INSERT INTO dbo.Urunler (StokKodu, UrunAdi, KategoriID, MarkaID, BirimFiyat, KDVOrani, AktifMi)
VALUES (N'QA02_SKU_E', N'QA02_Urun_E', @KatID, @MarkaID, 40.0000, 20.00, 1);
SET @UrunE = SCOPE_IDENTITY();

-- Stock + Ledger Initialization (D08)
INSERT INTO dbo.Stoklar (DepoID, UrunID, Miktar)
VALUES
    (@DepoActiveID, @UrunA, 12.00),
    (@DepoActiveID, @UrunB, 10.00),
    (@DepoActiveID, @UrunC_Inactive, 10.00),
    (@DepoActiveID, @UrunE, 10.00),
    (@DepoInactiveID, @UrunA, 10.00);

INSERT INTO dbo.StokHareketleri (DepoID, UrunID, HareketTipi, Yon, Miktar, ReferansTipi, Aciklama)
VALUES
    (@DepoActiveID, @UrunA, 'GIRIS', 1, 12.00, 'BASLANGIC', N'QA02 init'),
    (@DepoActiveID, @UrunB, 'GIRIS', 1, 10.00, 'BASLANGIC', N'QA02 init'),
    (@DepoActiveID, @UrunC_Inactive, 'GIRIS', 1, 10.00, 'BASLANGIC', N'QA02 init'),
    (@DepoActiveID, @UrunE, 'GIRIS', 1, 10.00, 'BASLANGIC', N'QA02 init'),
    (@DepoInactiveID, @UrunA, 'GIRIS', 1, 10.00, 'BASLANGIC', N'QA02 init');

-- Customers & Addresses
INSERT INTO dbo.Musteriler (MusteriKodu, MusteriTipi, Ad, Soyad, Email, IndirimOrani, AktifMi)
VALUES (N'QA02_CUST1', 'BIREYSEL', N'QA02', N'Musteri1', N'qa02_c1@example.com', 15.00, 1);
SET @Cust1_Disc15 = SCOPE_IDENTITY();

INSERT INTO dbo.Musteriler (MusteriKodu, MusteriTipi, Ad, Soyad, Email, IndirimOrani, AktifMi)
VALUES (N'QA02_CUST2', 'BIREYSEL', N'QA02', N'Musteri2', N'qa02_c2@example.com', 0.00, 1);
SET @Cust2_Disc0 = SCOPE_IDENTITY();

INSERT INTO dbo.Musteriler (MusteriKodu, MusteriTipi, Ad, Soyad, Email, IndirimOrani, AktifMi)
VALUES (N'QA02_CUST3', 'BIREYSEL', N'QA02', N'Musteri3_Pasif', N'qa02_c3@example.com', 0.00, 0);
SET @Cust3_Inactive = SCOPE_IDENTITY();

INSERT INTO dbo.MusteriAdresleri (MusteriID, SehirID, AdresBasligi, AcikAdres, AktifMi)
VALUES (@Cust1_Disc15, @SehirID, N'Ofis', N'QA02 C1 Aktif Adres', 1);
SET @Addr1_Active = SCOPE_IDENTITY();

INSERT INTO dbo.MusteriAdresleri (MusteriID, SehirID, AdresBasligi, AcikAdres, AktifMi)
VALUES (@Cust1_Disc15, @SehirID, N'EskiEv', N'QA02 C1 Pasif Adres', 0);
SET @Addr1_Inactive = SCOPE_IDENTITY();

INSERT INTO dbo.MusteriAdresleri (MusteriID, SehirID, AdresBasligi, AcikAdres, AktifMi)
VALUES (@Cust2_Disc0, @SehirID, N'Ev', N'QA02 C2 Aktif Adres', 1);
SET @Addr2_Active = SCOPE_IDENTITY();

-------------------------------------------------------------------------------
-- T02.01: Positive Multi-Item Order + Price/Discount/KDV Math + Output @SiparisID
-------------------------------------------------------------------------------
DECLARE @Order1ID INT = NULL;
DECLARE @Items1 dbo.SiparisKalemType;
INSERT INTO @Items1 (UrunID, Miktar) VALUES (@UrunA, 2.00), (@UrunB, 3.00);

BEGIN TRY
    EXEC dbo.sp_SiparisOlustur
        @MusteriID   = @Cust1_Disc15,
        @AdresID     = @Addr1_Active,
        @DepoID      = @DepoActiveID,
        @CalisanID   = @EmpActiveID,
        @Kalemler    = @Items1,
        @SiparisNotu = N'QA02 Happy Path',
        @SiparisID   = @Order1ID OUTPUT;

    DECLARE
        @H_Ara DECIMAL(19,4), @H_Ind DECIMAL(19,4), @H_KDV DECIMAL(19,4), @H_Gen DECIMAL(19,4),
        @H_Durum VARCHAR(20), @H_Para CHAR(3), @H_Tarih DATETIME2(7),
        @StokA DECIMAL(18,2), @StokB DECIMAL(18,2), @OutMovCnt INT;

    SELECT
        @H_Ara = AraToplam, @H_Ind = ToplamIndirim, @H_KDV = ToplamKDV, @H_Gen = GenelToplam,
        @H_Durum = SiparisDurumu, @H_Para = ParaBirimi, @H_Tarih = SiparisTarihi
    FROM dbo.Siparisler WHERE SiparisID = @Order1ID;

    SELECT @StokA = Miktar FROM dbo.Stoklar WHERE DepoID = @DepoActiveID AND UrunID = @UrunA;
    SELECT @StokB = Miktar FROM dbo.Stoklar WHERE DepoID = @DepoActiveID AND UrunID = @UrunB;
    SELECT @OutMovCnt = COUNT(*)
    FROM dbo.StokHareketleri
    WHERE ReferansTipi = 'SIPARIS' AND ReferansID = @Order1ID AND HareketTipi = 'CIKIS' AND Yon = -1;

    -- Expected math:
    -- Line A: 2 * 100 = 200.0000; Disc(15%) = 30.0000; Net = 170.0000; KDV(20%) = 34.0000; Total = 204.0000
    -- Line B: 3 * 250.5 = 751.5000; Disc(15%) = 112.7250; Net = 638.7750; KDV(10%) = 63.8775; Total = 702.6525
    -- Header: Ara=951.5000, Ind=142.7250, KDV=97.8775, Gen=906.6525
    INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
    VALUES (
        'T02.01',
        N'Happy Path',
        N'Multi-item order commits header, details, tax/discount math, stock decrement, OUT movements & @SiparisID',
        CASE WHEN @Order1ID IS NOT NULL AND @Order1ID > 0 AND @@TRANCOUNT = 0
                  AND @H_Durum = 'ONAYLANDI' AND @H_Para = 'TRY'
                  AND @H_Ara = 951.5000 AND @H_Ind = 142.7250 AND @H_KDV = 97.8775 AND @H_Gen = 906.6525
                  AND @StokA = 10.00 AND @StokB = 7.00 AND @OutMovCnt = 2
                  AND ABS(DATEDIFF(SECOND, DATEADD(HOUR, 3, SYSUTCDATETIME()), @H_Tarih)) <= 120
             THEN 'PASS' ELSE 'FAIL' END,
        N'OrderID>0, Ara=951.5000, Ind=142.7250, KDV=97.8775, Gen=906.6525, StokA=10, StokB=7, OutMov=2',
        CONCAT(N'OrderID=', ISNULL(CAST(@Order1ID AS NVARCHAR(20)), N'NULL'),
               N', Ara=', @H_Ara, N', Ind=', @H_Ind, N', KDV=', @H_KDV, N', Gen=', @H_Gen,
               N', StokA=', @StokA, N', StokB=', @StokB, N', OutMov=', @OutMovCnt, N', TRAN=', @@TRANCOUNT)
    );
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
    VALUES ('T02.01', N'Happy Path', N'Multi-item order', 'FAIL', N'Succeeds cleanly', ERROR_MESSAGE());
END CATCH;

-------------------------------------------------------------------------------
-- T02.02: Price & Discount Snapshot Isolation After Master Data Changes (D06)
-------------------------------------------------------------------------------
UPDATE dbo.Urunler SET BirimFiyat = 999.0000 WHERE UrunID = @UrunA;
UPDATE dbo.Musteriler SET IndirimOrani = 5.00 WHERE MusteriID = @Cust1_Disc15;

DECLARE @SnapPrice DECIMAL(19,4), @SnapDisc DECIMAL(5,2), @SnapGen DECIMAL(19,4);
SELECT @SnapPrice = BirimFiyat, @SnapDisc = IndirimOrani
FROM dbo.SiparisDetaylari WHERE SiparisID = @Order1ID AND UrunID = @UrunA;
SELECT @SnapGen = GenelToplam FROM dbo.Siparisler WHERE SiparisID = @Order1ID;

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T02.02',
    N'Snapshot Isolation',
    N'Master product price and customer discount changes do not alter past order lines/header',
    CASE WHEN @SnapPrice = 100.0000 AND @SnapDisc = 15.00 AND @SnapGen = 906.6525 THEN 'PASS' ELSE 'FAIL' END,
    N'SnapPrice=100.0000, SnapDisc=15.00, SnapGen=906.6525',
    CONCAT(N'SnapPrice=', @SnapPrice, N', SnapDisc=', @SnapDisc, N', SnapGen=', @SnapGen)
);

-- Restore price/discount for remaining tests
UPDATE dbo.Urunler SET BirimFiyat = 100.0000 WHERE UrunID = @UrunA;
UPDATE dbo.Musteriler SET IndirimOrani = 15.00 WHERE MusteriID = @Cust1_Disc15;

-------------------------------------------------------------------------------
-- T02.03: Duplicate UrunID in TVP Deterministic Aggregation (D04, R06)
-- Part A: (UrunA, 3.00) + (UrunA, 4.00) = 7.00 <= 10.00 -> succeeds as 1 detail row
-- Part B: (UrunA, 2.00) + (UrunA, 2.00) = 4.00 > 3.00 -> MUST reject even though each row <= 3.00!
-------------------------------------------------------------------------------
DECLARE @OrderDupOK INT = NULL, @OrderDupFail INT = 999999;
DECLARE @DupLineCnt INT = 0, @DupQty DECIMAL(18,2) = 0, @StokAAfterDup DECIMAL(18,2) = -1;
DECLARE @DupOverBlocked BIT = 0, @StokAAfterDupOver DECIMAL(18,2) = -1;

DECLARE @ItemsDupOK dbo.SiparisKalemType;
INSERT INTO @ItemsDupOK (UrunID, Miktar) VALUES (@UrunA, 3.00), (@UrunA, 4.00);

BEGIN TRY
    EXEC dbo.sp_SiparisOlustur
        @MusteriID = @Cust2_Disc0, @AdresID = @Addr2_Active, @DepoID = @DepoActiveID, @CalisanID = @EmpActiveID,
        @Kalemler = @ItemsDupOK, @SiparisNotu = N'QA02 Dup OK', @SiparisID = @OrderDupOK OUTPUT;

    SELECT @DupLineCnt = COUNT(*), @DupQty = SUM(Miktar)
    FROM dbo.SiparisDetaylari WHERE SiparisID = @OrderDupOK AND UrunID = @UrunA;
    SELECT @StokAAfterDup = Miktar FROM dbo.Stoklar WHERE DepoID = @DepoActiveID AND UrunID = @UrunA;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
END CATCH;

DECLARE @ItemsDupOver dbo.SiparisKalemType;
INSERT INTO @ItemsDupOver (UrunID, Miktar) VALUES (@UrunA, 2.00), (@UrunA, 2.00); -- 4.00 > 3.00 remaining

BEGIN TRY
    EXEC dbo.sp_SiparisOlustur
        @MusteriID = @Cust2_Disc0, @AdresID = @Addr2_Active, @DepoID = @DepoActiveID, @CalisanID = @EmpActiveID,
        @Kalemler = @ItemsDupOver, @SiparisNotu = N'QA02 Dup Over', @SiparisID = @OrderDupFail OUTPUT;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    SET @DupOverBlocked = 1;
END CATCH;

SELECT @StokAAfterDupOver = Miktar FROM dbo.Stoklar WHERE DepoID = @DepoActiveID AND UrunID = @UrunA;

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T02.03',
    N'Duplicate TVP Rows',
    N'Duplicate UrunID rows aggregated before stock check and merged into single SiparisDetaylari row',
    CASE WHEN @OrderDupOK > 0 AND @DupLineCnt = 1 AND @DupQty = 7.00 AND @StokAAfterDup = 3.00
              AND @DupOverBlocked = 1 AND @OrderDupFail IS NULL AND @StokAAfterDupOver = 3.00
         THEN 'PASS' ELSE 'FAIL' END,
    N'LineCnt=1, Qty=7.00, Stok=3.00; OverDupBlocked=1, OrderDupFail=NULL, Stok=3.00',
    CONCAT(N'DupOK=', ISNULL(CAST(@OrderDupOK AS NVARCHAR(20)), N'NULL'),
           N', Lines=', @DupLineCnt, N', Qty=', @DupQty, N', Stok=', @StokAAfterDup,
           N'; OverBlocked=', @DupOverBlocked, N', FailOut=', ISNULL(CAST(@OrderDupFail AS NVARCHAR(20)), N'NULL'),
           N', StokAfter=', @StokAAfterDupOver)
);

-------------------------------------------------------------------------------
-- T02.04: Exact Remaining Stock Consumption Down to 0.00 (D08 - Row Preserved)
-------------------------------------------------------------------------------
DECLARE @OrderZeroID INT = NULL, @StokARowCnt INT = 0, @StokAVal DECIMAL(18,2) = -1;
DECLARE @ItemsZero dbo.SiparisKalemType;
INSERT INTO @ItemsZero (UrunID, Miktar) VALUES (@UrunA, 3.00);

BEGIN TRY
    EXEC dbo.sp_SiparisOlustur
        @MusteriID = @Cust2_Disc0, @AdresID = @Addr2_Active, @DepoID = @DepoActiveID, @CalisanID = @EmpActiveID,
        @Kalemler = @ItemsZero, @SiparisNotu = N'QA02 Exact Zero', @SiparisID = @OrderZeroID OUTPUT;
    SELECT @StokARowCnt = COUNT(*), @StokAVal = MAX(Miktar)
    FROM dbo.Stoklar WHERE DepoID = @DepoActiveID AND UrunID = @UrunA;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
END CATCH;

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T02.04',
    N'Zero Stock Boundary',
    N'Order consuming exact remaining stock leaves Stoklar row intact at Miktar = 0.00',
    CASE WHEN @OrderZeroID > 0 AND @StokARowCnt = 1 AND @StokAVal = 0.00 THEN 'PASS' ELSE 'FAIL' END,
    N'OrderID>0, RowCnt=1, Miktar=0.00',
    CONCAT(N'OrderID=', ISNULL(CAST(@OrderZeroID AS NVARCHAR(20)), N'NULL'), N', RowCnt=', @StokARowCnt, N', Miktar=', @StokAVal)
);

-------------------------------------------------------------------------------
-- T02.05: All-or-Nothing Insufficient Stock Rollback + Multi-Product Error List (D04, R07)
-- UrunE=10.00 (req 3.00 OK!), UrunA=0.00 (req 1.00 FAIL), UrunB=7.00 (req 10.00 FAIL), UrunD=missing (req 1.00 FAIL)
-------------------------------------------------------------------------------
DECLARE @PreOrders INT, @PreDetails INT, @PreMovs INT;
DECLARE @PreStokE DECIMAL(18,2), @PreStokA DECIMAL(18,2), @PreStokB DECIMAL(18,2);

SELECT @PreOrders = COUNT(*) FROM dbo.Siparisler;
SELECT @PreDetails = COUNT(*) FROM dbo.SiparisDetaylari;
SELECT @PreMovs = COUNT(*) FROM dbo.StokHareketleri;
SELECT @PreStokE = Miktar FROM dbo.Stoklar WHERE DepoID = @DepoActiveID AND UrunID = @UrunE;
SELECT @PreStokA = Miktar FROM dbo.Stoklar WHERE DepoID = @DepoActiveID AND UrunID = @UrunA;
SELECT @PreStokB = Miktar FROM dbo.Stoklar WHERE DepoID = @DepoActiveID AND UrunID = @UrunB;

DECLARE @OrderFailMulti INT = 999999; -- sentinel to prove SP resets @SiparisID = NULL on failure (T02.11 too)
DECLARE @ErrNumMulti INT = NULL, @ErrMsgMulti NVARCHAR(2000) = N'', @ThrewMulti BIT = 0;
DECLARE @ItemsFailMulti dbo.SiparisKalemType;
INSERT INTO @ItemsFailMulti (UrunID, Miktar)
VALUES (@UrunE, 3.00), (@UrunA, 1.00), (@UrunB, 10.00), (@UrunD_NoStockRow, 1.00);

BEGIN TRY
    EXEC dbo.sp_SiparisOlustur
        @MusteriID = @Cust1_Disc15, @AdresID = @Addr1_Active, @DepoID = @DepoActiveID, @CalisanID = @EmpActiveID,
        @Kalemler = @ItemsFailMulti, @SiparisNotu = N'QA02 Fail Multi', @SiparisID = @OrderFailMulti OUTPUT;
END TRY
BEGIN CATCH
    SET @ErrNumMulti = ERROR_NUMBER();
    SET @ErrMsgMulti = ERROR_MESSAGE();
    SET @ThrewMulti = 1;
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
END CATCH;

DECLARE @PostOrders INT = (SELECT COUNT(*) FROM dbo.Siparisler);
DECLARE @PostDetails INT = (SELECT COUNT(*) FROM dbo.SiparisDetaylari);
DECLARE @PostMovs INT = (SELECT COUNT(*) FROM dbo.StokHareketleri);
DECLARE @PostStokE DECIMAL(18,2) = (SELECT Miktar FROM dbo.Stoklar WHERE DepoID = @DepoActiveID AND UrunID = @UrunE);
DECLARE @PostStokA DECIMAL(18,2) = (SELECT Miktar FROM dbo.Stoklar WHERE DepoID = @DepoActiveID AND UrunID = @UrunA);
DECLARE @PostStokB DECIMAL(18,2) = (SELECT Miktar FROM dbo.Stoklar WHERE DepoID = @DepoActiveID AND UrunID = @UrunB);

-- Token-bounded SKU (escaped '_' wildcard) & UrunID (non-decimal boundary) matching to prevent LIKE false positives
DECLARE @PaddedErr NVARCHAR(2010) = CONCAT(N' ', ISNULL(@ErrMsgMulti, N''), N' ');
DECLARE @HasSkuA BIT = CASE WHEN @PaddedErr LIKE N'%[^0-9A-Za-z_]QA02\_SKU\_A[^0-9A-Za-z_]%' ESCAPE N'\' THEN 1 ELSE 0 END;
DECLARE @HasSkuB BIT = CASE WHEN @PaddedErr LIKE N'%[^0-9A-Za-z_]QA02\_SKU\_B[^0-9A-Za-z_]%' ESCAPE N'\' THEN 1 ELSE 0 END;
DECLARE @HasSkuD BIT = CASE WHEN @PaddedErr LIKE N'%[^0-9A-Za-z_]QA02\_SKU\_D[^0-9A-Za-z_]%' ESCAPE N'\' THEN 1 ELSE 0 END;
DECLARE @HasIdA  BIT = CASE WHEN PATINDEX(CONCAT(N'%[^0-9.]', @UrunA, N'[^0-9.]%'), @PaddedErr) > 0 THEN 1 ELSE 0 END;
DECLARE @HasIdB  BIT = CASE WHEN PATINDEX(CONCAT(N'%[^0-9.]', @UrunB, N'[^0-9.]%'), @PaddedErr) > 0 THEN 1 ELSE 0 END;
DECLARE @HasIdD  BIT = CASE WHEN PATINDEX(CONCAT(N'%[^0-9.]', @UrunD_NoStockRow, N'[^0-9.]%'), @PaddedErr) > 0 THEN 1 ELSE 0 END;
DECLARE @OmitsSufficientE BIT = CASE WHEN @PaddedErr NOT LIKE N'%[^0-9A-Za-z_]QA02\_SKU\_E[^0-9A-Za-z_]%' ESCAPE N'\' THEN 1 ELSE 0 END;

DECLARE @MentionsAll3 BIT = CASE
    WHEN @HasSkuA = 1 AND @HasSkuB = 1 AND @HasSkuD = 1
     AND @HasIdA  = 1 AND @HasIdB  = 1 AND @HasIdD  = 1
     AND @OmitsSufficientE = 1
    THEN 1 ELSE 0 END;

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T02.05',
    N'All-or-Nothing Rollback',
    N'Insufficient/missing stock rolls back ALL writes (incl. UrunE) and lists ALL 3 failing SKUs/IDs in THROW 50010',
    CASE WHEN @ThrewMulti = 1 AND @ErrNumMulti = 50010 AND @OrderFailMulti IS NULL AND @@TRANCOUNT = 0
              AND @PreOrders = @PostOrders AND @PreDetails = @PostDetails AND @PreMovs = @PostMovs
              AND @PreStokE = @PostStokE AND @PreStokA = @PostStokA AND @PreStokB = @PostStokB
              AND @MentionsAll3 = 1
         THEN 'PASS' ELSE 'FAIL' END,
    N'Threw=1, ErrNum=50010, OrderID=NULL, ZeroSideEffects, MentionsAll3=1',
    LEFT(CONCAT(N'Threw=', @ThrewMulti, N', ErrNum=', ISNULL(CAST(@ErrNumMulti AS NVARCHAR(20)), N'NULL'),
           N', Out=', ISNULL(CAST(@OrderFailMulti AS NVARCHAR(20)), N'NULL'),
           N', SideEffects=', CASE WHEN @PreOrders = @PostOrders AND @PreDetails = @PostDetails AND @PreMovs = @PostMovs AND @PreStokE = @PostStokE THEN N'NONE' ELSE N'CORRUPTED' END,
           N', MentionsAll3=', @MentionsAll3,
           N' (SKU=', @HasSkuA, @HasSkuB, @HasSkuD, N',ID=', @HasIdA, @HasIdB, @HasIdD, N',NoE=', @OmitsSufficientE, N')',
           N', Msg=', LEFT(@ErrMsgMulti, 180)), 600)
);

-------------------------------------------------------------------------------
-- T02.06 & T02.07: Address Ownership & Active Status Validation (D05)
-------------------------------------------------------------------------------
DECLARE @ItemsValid1 dbo.SiparisKalemType;
INSERT INTO @ItemsValid1 (UrunID, Miktar) VALUES (@UrunE, 1.00);

DECLARE @CrossAddrBlocked BIT = 0, @CrossOut INT = 999999;
BEGIN TRY
    EXEC dbo.sp_SiparisOlustur
        @MusteriID = @Cust1_Disc15, @AdresID = @Addr2_Active, @DepoID = @DepoActiveID, @CalisanID = @EmpActiveID,
        @Kalemler = @ItemsValid1, @SiparisID = @CrossOut OUTPUT;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    SET @CrossAddrBlocked = 1;
END CATCH;

DECLARE @InactAddrBlocked BIT = 0, @InactOut INT = 999999;
BEGIN TRY
    EXEC dbo.sp_SiparisOlustur
        @MusteriID = @Cust1_Disc15, @AdresID = @Addr1_Inactive, @DepoID = @DepoActiveID, @CalisanID = @EmpActiveID,
        @Kalemler = @ItemsValid1, @SiparisID = @InactOut OUTPUT;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    SET @InactAddrBlocked = 1;
END CATCH;

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T02.06',
    N'Address Ownership',
    N'Cross-customer AdresID rejected with @SiparisID = NULL and zero writes',
    CASE WHEN @CrossAddrBlocked = 1 AND @CrossOut IS NULL
              AND (SELECT Miktar FROM dbo.Stoklar WHERE DepoID = @DepoActiveID AND UrunID = @UrunE) = @PreStokE
         THEN 'PASS' ELSE 'FAIL' END,
    N'Blocked=1, Out=NULL, StockUnchanged',
    CONCAT(N'Blocked=', @CrossAddrBlocked, N', Out=', ISNULL(CAST(@CrossOut AS NVARCHAR(20)), N'NULL'))
);

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T02.07',
    N'Address Active Flag',
    N'Inactive customer AdresID (AktifMi=0) rejected with @SiparisID = NULL and zero writes',
    CASE WHEN @InactAddrBlocked = 1 AND @InactOut IS NULL
              AND (SELECT Miktar FROM dbo.Stoklar WHERE DepoID = @DepoActiveID AND UrunID = @UrunE) = @PreStokE
         THEN 'PASS' ELSE 'FAIL' END,
    N'Blocked=1, Out=NULL, StockUnchanged',
    CONCAT(N'Blocked=', @InactAddrBlocked, N', Out=', ISNULL(CAST(@InactOut AS NVARCHAR(20)), N'NULL'))
);

-------------------------------------------------------------------------------
-- T02.08: Zero, Negative & Mixed-Sign Duplicate Quantities Rejected (D04)
-------------------------------------------------------------------------------
DECLARE @ZeroBlocked BIT = 0, @NegBlocked BIT = 0, @MixedNegBlocked BIT = 0;
DECLARE @ItemsQ0 dbo.SiparisKalemType, @ItemsQNeg dbo.SiparisKalemType, @ItemsQMix dbo.SiparisKalemType;
DECLARE @TmpOut INT;

INSERT INTO @ItemsQ0 VALUES (@UrunE, 0.00);
INSERT INTO @ItemsQNeg VALUES (@UrunE, -2.00);
INSERT INTO @ItemsQMix VALUES (@UrunE, 5.00), (@UrunE, -2.00); -- sum > 0, but negative row must still fail!

BEGIN TRY
    SET @TmpOut = 999;
    EXEC dbo.sp_SiparisOlustur @Cust1_Disc15, @Addr1_Active, @DepoActiveID, @EmpActiveID, @ItemsQ0, NULL, @TmpOut OUTPUT;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    IF @TmpOut IS NULL SET @ZeroBlocked = 1;
END CATCH;

BEGIN TRY
    SET @TmpOut = 999;
    EXEC dbo.sp_SiparisOlustur @Cust1_Disc15, @Addr1_Active, @DepoActiveID, @EmpActiveID, @ItemsQNeg, NULL, @TmpOut OUTPUT;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    IF @TmpOut IS NULL SET @NegBlocked = 1;
END CATCH;

BEGIN TRY
    SET @TmpOut = 999;
    EXEC dbo.sp_SiparisOlustur @Cust1_Disc15, @Addr1_Active, @DepoActiveID, @EmpActiveID, @ItemsQMix, NULL, @TmpOut OUTPUT;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    IF @TmpOut IS NULL SET @MixedNegBlocked = 1;
END CATCH;

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T02.08',
    N'Quantity Validation',
    N'Zero, negative, and mixed-sign duplicate TVP quantities all rejected with @SiparisID=NULL',
    CASE WHEN @ZeroBlocked = 1 AND @NegBlocked = 1 AND @MixedNegBlocked = 1 THEN 'PASS' ELSE 'FAIL' END,
    N'Zero=1, Neg=1, MixedNeg=1',
    CONCAT(N'Zero=', @ZeroBlocked, N', Neg=', @NegBlocked, N', MixedNeg=', @MixedNegBlocked)
);

-------------------------------------------------------------------------------
-- T02.09: Empty TVP Rejection (R06)
-------------------------------------------------------------------------------
DECLARE @EmptyTVP dbo.SiparisKalemType;
DECLARE @EmptyBlocked BIT = 0, @EmptyOut INT = 999999;
BEGIN TRY
    EXEC dbo.sp_SiparisOlustur @Cust1_Disc15, @Addr1_Active, @DepoActiveID, @EmpActiveID, @EmptyTVP, NULL, @EmptyOut OUTPUT;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    SET @EmptyBlocked = 1;
END CATCH;

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T02.09',
    N'Empty Input',
    N'Empty @Kalemler TVP rejected without creating empty Siparisler header',
    CASE WHEN @EmptyBlocked = 1 AND @EmptyOut IS NULL AND (SELECT COUNT(*) FROM dbo.Siparisler) = @PostOrders THEN 'PASS' ELSE 'FAIL' END,
    N'Blocked=1, Out=NULL, OrderCntUnchanged',
    CONCAT(N'Blocked=', @EmptyBlocked, N', Out=', ISNULL(CAST(@EmptyOut AS NVARCHAR(20)), N'NULL'))
);

-------------------------------------------------------------------------------
-- T02.10: Inactive & Non-Existent Master Entities Rejection (R07)
-------------------------------------------------------------------------------
DECLARE @InactCustBlk BIT = 0, @InactDepoBlk BIT = 0, @InactEmpBlk BIT = 0, @InactProdBlk BIT = 0, @BadProdBlk BIT = 0, @BadCustBlk BIT = 0;
DECLARE @ItemsInactProd dbo.SiparisKalemType, @ItemsBadProd dbo.SiparisKalemType;
INSERT INTO @ItemsInactProd VALUES (@UrunC_Inactive, 1.00);
INSERT INTO @ItemsBadProd VALUES (-99999, 1.00);

BEGIN TRY SET @TmpOut = 999; EXEC dbo.sp_SiparisOlustur @Cust3_Inactive, @Addr1_Active, @DepoActiveID, @EmpActiveID, @ItemsValid1, NULL, @TmpOut OUTPUT; END TRY
BEGIN CATCH IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION; IF @TmpOut IS NULL SET @InactCustBlk = 1; END CATCH;

BEGIN TRY SET @TmpOut = 999; EXEC dbo.sp_SiparisOlustur @Cust1_Disc15, @Addr1_Active, @DepoInactiveID, @EmpActiveID, @ItemsValid1, NULL, @TmpOut OUTPUT; END TRY
BEGIN CATCH IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION; IF @TmpOut IS NULL SET @InactDepoBlk = 1; END CATCH;

BEGIN TRY SET @TmpOut = 999; EXEC dbo.sp_SiparisOlustur @Cust1_Disc15, @Addr1_Active, @DepoActiveID, @EmpInactiveID, @ItemsValid1, NULL, @TmpOut OUTPUT; END TRY
BEGIN CATCH IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION; IF @TmpOut IS NULL SET @InactEmpBlk = 1; END CATCH;

BEGIN TRY SET @TmpOut = 999; EXEC dbo.sp_SiparisOlustur @Cust1_Disc15, @Addr1_Active, @DepoActiveID, @EmpActiveID, @ItemsInactProd, NULL, @TmpOut OUTPUT; END TRY
BEGIN CATCH IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION; IF @TmpOut IS NULL SET @InactProdBlk = 1; END CATCH;

BEGIN TRY SET @TmpOut = 999; EXEC dbo.sp_SiparisOlustur @Cust1_Disc15, @Addr1_Active, @DepoActiveID, @EmpActiveID, @ItemsBadProd, NULL, @TmpOut OUTPUT; END TRY
BEGIN CATCH IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION; IF @TmpOut IS NULL SET @BadProdBlk = 1; END CATCH;

BEGIN TRY SET @TmpOut = 999; EXEC dbo.sp_SiparisOlustur -99999, @Addr1_Active, @DepoActiveID, @EmpActiveID, @ItemsValid1, NULL, @TmpOut OUTPUT; END TRY
BEGIN CATCH IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION; IF @TmpOut IS NULL SET @BadCustBlk = 1; END CATCH;

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T02.10',
    N'Master Validation',
    N'Inactive or missing customer, warehouse, employee, and product IDs all rejected with @SiparisID=NULL',
    CASE WHEN @InactCustBlk = 1 AND @InactDepoBlk = 1 AND @InactEmpBlk = 1
              AND @InactProdBlk = 1 AND @BadProdBlk = 1 AND @BadCustBlk = 1
         THEN 'PASS' ELSE 'FAIL' END,
    N'All 6 master validation checks = 1',
    CONCAT(N'Cust=', @InactCustBlk, N', Depo=', @InactDepoBlk, N', Emp=', @InactEmpBlk,
           N', InactProd=', @InactProdBlk, N', BadProd=', @BadProdBlk, N', BadCust=', @BadCustBlk)
);

-------------------------------------------------------------------------------
-- T02.11: Lock Hint Static Contract & Full Stock/Ledger Reconciliation (D08, D09)
-------------------------------------------------------------------------------
DECLARE @SPDef NVARCHAR(MAX) = OBJECT_DEFINITION(OBJECT_ID(N'dbo.sp_SiparisOlustur'));
DECLARE @HasUpdHold BIT = CASE WHEN @SPDef LIKE N'%UPDLOCK%' AND @SPDef LIKE N'%HOLDLOCK%' THEN 1 ELSE 0 END;
DECLARE @HasXactAbort BIT = CASE WHEN @SPDef LIKE N'%XACT_ABORT%ON%' THEN 1 ELSE 0 END;
DECLARE @HasNoLock BIT = CASE WHEN @SPDef LIKE N'%NOLOCK%' THEN 1 ELSE 0 END;

DECLARE @LedgerDiffs INT;
;WITH LedgerAgg AS (
    SELECT DepoID, UrunID, SUM(Miktar * CAST(Yon AS DECIMAL(18,2))) AS NetHareket
    FROM dbo.StokHareketleri
    GROUP BY DepoID, UrunID
)
SELECT @LedgerDiffs = COUNT(*)
FROM dbo.Stoklar s
FULL OUTER JOIN LedgerAgg h ON s.DepoID = h.DepoID AND s.UrunID = h.UrunID
WHERE s.DepoID IS NULL OR ISNULL(s.Miktar, -1.00) <> ISNULL(h.NetHareket, 0.00);

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T02.11',
    N'Ledger & Lock Hygiene',
    N'Stoklar=SUM(Miktar*Yon) after all SP tests; SP uses UPDLOCK+HOLDLOCK+XACT_ABORT ON and zero NOLOCK (Note: 2-session concurrency tested in 06_concurrency_test_instructions.md)',
    CASE WHEN @LedgerDiffs = 0 AND @HasUpdHold = 1 AND @HasXactAbort = 1 AND @HasNoLock = 0 THEN 'PASS' ELSE 'FAIL' END,
    N'LedgerDiffs=0, UpdHold=1, XactAbort=1, NoLock=0',
    CONCAT(N'LedgerDiffs=', @LedgerDiffs, N', UpdHold=', @HasUpdHold, N', XactAbort=', @HasXactAbort, N', NoLock=', @HasNoLock)
);

-------------------------------------------------------------------------------
-- Post-Test Fixture Cleanup (Leaves Seeded DB Clean)
-------------------------------------------------------------------------------
DELETE sh FROM dbo.StokHareketleri sh INNER JOIN dbo.Depolar d ON sh.DepoID = d.DepoID WHERE d.DepoKodu LIKE N'QA02_%';
DELETE fg FROM dbo.FiyatGecmisi fg INNER JOIN dbo.Urunler u ON fg.UrunID = u.UrunID WHERE u.StokKodu LIKE N'QA02_%';
DELETE i  FROM dbo.Iadeler i INNER JOIN dbo.Siparisler s ON i.SiparisID = s.SiparisID INNER JOIN dbo.Musteriler m ON s.MusteriID = m.MusteriID WHERE m.MusteriKodu LIKE N'QA02_%';
DELETE k  FROM dbo.Kargolar k INNER JOIN dbo.Siparisler s ON k.SiparisID = s.SiparisID INNER JOIN dbo.Musteriler m ON s.MusteriID = m.MusteriID WHERE m.MusteriKodu LIKE N'QA02_%';
DELETE o  FROM dbo.Odemeler o INNER JOIN dbo.Siparisler s ON o.SiparisID = s.SiparisID INNER JOIN dbo.Musteriler m ON s.MusteriID = m.MusteriID WHERE m.MusteriKodu LIKE N'QA02_%';
DELETE sd FROM dbo.SiparisDetaylari sd INNER JOIN dbo.Siparisler s ON sd.SiparisID = s.SiparisID INNER JOIN dbo.Musteriler m ON s.MusteriID = m.MusteriID WHERE m.MusteriKodu LIKE N'QA02_%';
DELETE s  FROM dbo.Siparisler s INNER JOIN dbo.Musteriler m ON s.MusteriID = m.MusteriID WHERE m.MusteriKodu LIKE N'QA02_%';
DELETE st FROM dbo.Stoklar st INNER JOIN dbo.Depolar d ON st.DepoID = d.DepoID WHERE d.DepoKodu LIKE N'QA02_%';
DELETE ut FROM dbo.UrunTedarikci ut INNER JOIN dbo.Urunler u ON ut.UrunID = u.UrunID WHERE u.StokKodu LIKE N'QA02_%';
DELETE FROM dbo.Urunler WHERE StokKodu LIKE N'QA02_%';
DELETE FROM dbo.Markalar WHERE MarkaKodu LIKE N'QA02_%';
DELETE FROM dbo.Kategoriler WHERE KategoriKodu LIKE N'QA02_%';
DELETE ma FROM dbo.MusteriAdresleri ma INNER JOIN dbo.Musteriler m ON ma.MusteriID = m.MusteriID WHERE m.MusteriKodu LIKE N'QA02_%';
DELETE FROM dbo.Musteriler WHERE MusteriKodu LIKE N'QA02_%';
DELETE FROM dbo.Calisanlar WHERE SicilNo LIKE N'QA02_%';
DELETE FROM dbo.Departmanlar WHERE DepartmanKodu LIKE N'QA02_%';
DELETE FROM dbo.Depolar WHERE DepoKodu LIKE N'QA02_%';
DELETE FROM dbo.Sehirler WHERE SehirAdi LIKE N'QA02_%';
DELETE FROM dbo.Ulkeler WHERE UlkeAdi LIKE N'QA02_%';

-------------------------------------------------------------------------------
-- Output Results & Throw on Failure
-------------------------------------------------------------------------------
SELECT TestSeq, TestID, Area, Scenario, Status, Expected, Actual
FROM #TestResults
ORDER BY TestSeq;

DECLARE @FailedCount INT = (SELECT COUNT(*) FROM #TestResults WHERE Status = 'FAIL');
IF @FailedCount > 0
BEGIN
    DECLARE @FailMsg NVARCHAR(2000);
    SELECT @FailMsg = LEFT(CONCAT(N'02_order_procedure_tests.sql FAILED (', @FailedCount, N' test(s)): ',
                                  STRING_AGG(CAST(CONCAT(TestID, N' [', Actual, N']') AS NVARCHAR(MAX)), N' | ')), 1950)
    FROM #TestResults
    WHERE Status = 'FAIL';
    THROW 59000, @FailMsg, 1;
END;
PRINT N'02_order_procedure_tests.sql: ALL ASSERTIONS PASSED.';
