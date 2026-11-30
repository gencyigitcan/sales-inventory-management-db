/*
===============================================================================
  03_price_trigger_tests.sql
  Purpose : Phase 4 Verification for dbo.trg_Urunler_FiyatDegisim
  Contract: docs/DECISIONS.md (D06, D20), docs/DATA_DICTIONARY.md (4.3.1), R12, R13
  Safety  : Creates isolated QA03_* fixtures and cleans them up at start & end.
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
-- T03.00: Trigger Existence & Active Status Check
-------------------------------------------------------------------------------
DECLARE @TrgExists BIT = 0, @TrgEnabled BIT = 0, @TrgUpdateEvent BIT = 0;
SELECT
    @TrgExists = 1,
    @TrgEnabled = CASE WHEN tr.is_disabled = 0 THEN 1 ELSE 0 END,
    @TrgUpdateEvent = CASE WHEN EXISTS (
        SELECT 1 FROM sys.trigger_events te
        WHERE te.object_id = tr.object_id AND te.type_desc = N'UPDATE'
    ) THEN 1 ELSE 0 END
FROM sys.triggers tr
WHERE tr.object_id = OBJECT_ID(N'dbo.trg_Urunler_FiyatDegisim')
  AND tr.parent_id = OBJECT_ID(N'dbo.Urunler')
  AND tr.is_instead_of_trigger = 0;

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T03.00',
    N'Object Inventory',
    N'dbo.trg_Urunler_FiyatDegisim exists on dbo.Urunler, is enabled, and handles AFTER UPDATE',
    CASE WHEN @TrgExists = 1 AND @TrgEnabled = 1 AND @TrgUpdateEvent = 1 THEN 'PASS' ELSE 'FAIL' END,
    N'Exists=1, Enabled=1, AfterUpdate=1',
    CONCAT(N'Exists=', @TrgExists, N', Enabled=', @TrgEnabled, N', AfterUpdate=', @TrgUpdateEvent)
);

-------------------------------------------------------------------------------
-- Pre-Cleanup of Any Remnant QA03_* Fixtures
-------------------------------------------------------------------------------
DELETE fg FROM dbo.FiyatGecmisi fg INNER JOIN dbo.Urunler u ON fg.UrunID = u.UrunID WHERE u.StokKodu LIKE N'QA03_%';
DELETE sd FROM dbo.SiparisDetaylari sd INNER JOIN dbo.Siparisler s ON sd.SiparisID = s.SiparisID INNER JOIN dbo.Musteriler m ON s.MusteriID = m.MusteriID WHERE m.MusteriKodu LIKE N'QA03_%';
DELETE s  FROM dbo.Siparisler s INNER JOIN dbo.Musteriler m ON s.MusteriID = m.MusteriID WHERE m.MusteriKodu LIKE N'QA03_%';
DELETE FROM dbo.Urunler WHERE StokKodu LIKE N'QA03_%';
DELETE FROM dbo.Markalar WHERE MarkaKodu LIKE N'QA03_%';
DELETE FROM dbo.Kategoriler WHERE KategoriKodu LIKE N'QA03_%';
DELETE ma FROM dbo.MusteriAdresleri ma INNER JOIN dbo.Musteriler m ON ma.MusteriID = m.MusteriID WHERE m.MusteriKodu LIKE N'QA03_%';
DELETE FROM dbo.Musteriler WHERE MusteriKodu LIKE N'QA03_%';
DELETE FROM dbo.Calisanlar WHERE SicilNo LIKE N'QA03_%';
DELETE FROM dbo.Departmanlar WHERE DepartmanKodu LIKE N'QA03_%';
DELETE FROM dbo.Depolar WHERE DepoKodu LIKE N'QA03_%';
DELETE FROM dbo.Sehirler WHERE SehirAdi LIKE N'QA03_%';
DELETE FROM dbo.Ulkeler WHERE UlkeAdi LIKE N'QA03_%';

-------------------------------------------------------------------------------
-- Setup QA03 Fixtures
-------------------------------------------------------------------------------
DECLARE @UlkeCode CHAR(2) = 'Q3';
IF EXISTS (SELECT 1 FROM dbo.Ulkeler WHERE UlkeKodu = 'Q3') SET @UlkeCode = 'Z3';
IF EXISTS (SELECT 1 FROM dbo.Ulkeler WHERE UlkeKodu = @UlkeCode) SET @UlkeCode = 'Y3';

DECLARE @UlkeID INT, @SehirID INT, @DepoID INT, @DeptID INT, @CalID INT, @KatID INT, @MarkaID INT;
DECLARE @CustID INT, @AddrID INT, @HistOrderID INT;
DECLARE @P1 INT, @P2 INT, @P3 INT, @P4 INT, @P5 INT;

INSERT INTO dbo.Ulkeler (UlkeKodu, UlkeAdi) VALUES (@UlkeCode, N'QA03_Ulke');
SET @UlkeID = SCOPE_IDENTITY();
INSERT INTO dbo.Sehirler (UlkeID, SehirKodu, SehirAdi) VALUES (@UlkeID, N'93', N'QA03_Sehir');
SET @SehirID = SCOPE_IDENTITY();
INSERT INTO dbo.Depolar (DepoKodu, DepoAdi, SehirID) VALUES (N'QA03_DEPO', N'QA03_Depo', @SehirID);
SET @DepoID = SCOPE_IDENTITY();
INSERT INTO dbo.Departmanlar (DepartmanKodu, DepartmanAdi) VALUES (N'QA03_DEPT', N'QA03_Dept');
SET @DeptID = SCOPE_IDENTITY();
INSERT INTO dbo.Calisanlar (SicilNo, Ad, Soyad, Email, DepartmanID, Pozisyon)
VALUES (N'QA03_EMP', N'QA03', N'Rep', N'qa03_emp@example.com', @DeptID, N'Uzman');
SET @CalID = SCOPE_IDENTITY();
INSERT INTO dbo.Kategoriler (KategoriKodu, KategoriAdi) VALUES (N'QA03_KAT', N'QA03_Kategori');
SET @KatID = SCOPE_IDENTITY();
INSERT INTO dbo.Markalar (MarkaKodu, MarkaAdi, UlkeID) VALUES (N'QA03_MRK', N'QA03_Marka', @UlkeID);
SET @MarkaID = SCOPE_IDENTITY();

INSERT INTO dbo.Urunler (StokKodu, UrunAdi, KategoriID, MarkaID, BirimFiyat) VALUES (N'QA03_P1', N'QA03_Urun1', @KatID, @MarkaID, 100.0000); SET @P1 = SCOPE_IDENTITY();
INSERT INTO dbo.Urunler (StokKodu, UrunAdi, KategoriID, MarkaID, BirimFiyat) VALUES (N'QA03_P2', N'QA03_Urun2', @KatID, @MarkaID, 200.0000); SET @P2 = SCOPE_IDENTITY();
INSERT INTO dbo.Urunler (StokKodu, UrunAdi, KategoriID, MarkaID, BirimFiyat) VALUES (N'QA03_P3', N'QA03_Urun3', @KatID, @MarkaID, 300.0000); SET @P3 = SCOPE_IDENTITY();
INSERT INTO dbo.Urunler (StokKodu, UrunAdi, KategoriID, MarkaID, BirimFiyat) VALUES (N'QA03_P4', N'QA03_Urun4', @KatID, @MarkaID, 400.0000); SET @P4 = SCOPE_IDENTITY();
INSERT INTO dbo.Urunler (StokKodu, UrunAdi, KategoriID, MarkaID, BirimFiyat) VALUES (N'QA03_P5', N'QA03_Urun5', @KatID, @MarkaID, 500.0000); SET @P5 = SCOPE_IDENTITY();

-- Historical order line for P1 at 100.0000 to verify D06 snapshot isolation after price trigger runs
INSERT INTO dbo.Musteriler (MusteriKodu, MusteriTipi, Ad, Soyad, Email) VALUES (N'QA03_CUST', 'BIREYSEL', N'QA03', N'Musteri', N'qa03_c@example.com');
SET @CustID = SCOPE_IDENTITY();
INSERT INTO dbo.MusteriAdresleri (MusteriID, SehirID, AdresBasligi, AcikAdres) VALUES (@CustID, @SehirID, N'Ev', N'QA03 Adres');
SET @AddrID = SCOPE_IDENTITY();
INSERT INTO dbo.Siparisler (MusteriID, AdresID, DepoID, CalisanID, AraToplam, ToplamIndirim, ToplamKDV, GenelToplam)
VALUES (@CustID, @AddrID, @DepoID, @CalID, 100.0000, 0.0000, 20.0000, 120.0000);
SET @HistOrderID = SCOPE_IDENTITY();
INSERT INTO dbo.SiparisDetaylari (SiparisID, UrunID, Miktar, BirimFiyat, IndirimOrani, KDVOrani)
VALUES (@HistOrderID, @P1, 1.00, 100.0000, 0.00, 20.00);

-------------------------------------------------------------------------------
-- T03.01: Single-Row Price Update Audit (Old/New, Actor, UTC+3 Timestamp)
-------------------------------------------------------------------------------
UPDATE dbo.Urunler SET BirimFiyat = 125.5000 WHERE UrunID = @P1;

DECLARE @Cnt1 INT, @Old1 DECIMAL(19,4), @New1 DECIMAL(19,4), @Actor1 NVARCHAR(128), @Ts1 DATETIME2(7);
SELECT @Cnt1 = COUNT(*), @Old1 = MAX(EskiFiyat), @New1 = MAX(YeniFiyat),
       @Actor1 = MAX(DegistirenKullanici), @Ts1 = MAX(DegisimTarihi)
FROM dbo.FiyatGecmisi WHERE UrunID = @P1;

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T03.01',
    N'Single Update',
    N'Single-row price change logs 1 FiyatGecmisi row with old/new price, actor, and UTC+3 timestamp',
    CASE WHEN @Cnt1 = 1 AND @Old1 = 100.0000 AND @New1 = 125.5000 AND @Actor1 = SUSER_SNAME()
              AND ABS(DATEDIFF(SECOND, DATEADD(HOUR, 3, SYSUTCDATETIME()), @Ts1)) <= 120
         THEN 'PASS' ELSE 'FAIL' END,
    N'Cnt=1, Old=100.0000, New=125.5000, Actor=SUSER_SNAME()',
    CONCAT(N'Cnt=', @Cnt1, N', Old=', @Old1, N', New=', @New1, N', Actor=', ISNULL(@Actor1, N'NULL'))
);

-------------------------------------------------------------------------------
-- T03.02: No-Op Price Update Ignored (Same Value) (R13)
-------------------------------------------------------------------------------
UPDATE dbo.Urunler SET BirimFiyat = BirimFiyat WHERE UrunID = @P2;
UPDATE dbo.Urunler SET BirimFiyat = 200.0000 WHERE UrunID = @P2;

DECLARE @CntP2NoOp INT = (SELECT COUNT(*) FROM dbo.FiyatGecmisi WHERE UrunID = @P2);
INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T03.02',
    N'No-Op Update',
    N'Updating BirimFiyat to the exact same value produces 0 FiyatGecmisi rows',
    CASE WHEN @CntP2NoOp = 0 THEN 'PASS' ELSE 'FAIL' END,
    N'HistoryRows=0',
    CONCAT(N'HistoryRows=', @CntP2NoOp)
);

-------------------------------------------------------------------------------
-- T03.03: Non-Price Column Update Ignored (IF NOT UPDATE(BirimFiyat))
-------------------------------------------------------------------------------
UPDATE dbo.Urunler SET UrunAdi = N'QA03_Urun3_Renamed', KDVOrani = 10.00 WHERE UrunID = @P3;

DECLARE @CntP3NonPrice INT = (SELECT COUNT(*) FROM dbo.FiyatGecmisi WHERE UrunID = @P3);
INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T03.03',
    N'Non-Price Update',
    N'Updating non-price columns (UrunAdi, KDVOrani) writes 0 FiyatGecmisi rows',
    CASE WHEN @CntP3NonPrice = 0 THEN 'PASS' ELSE 'FAIL' END,
    N'HistoryRows=0',
    CONCAT(N'HistoryRows=', @CntP3NonPrice)
);

-------------------------------------------------------------------------------
-- T03.04: Multi-Row Mixed Update (Changed + Unchanged + Decrease + Zero Price) (R12, R13)
-------------------------------------------------------------------------------
DECLARE @PreMultiCnt INT = (SELECT COUNT(*) FROM dbo.FiyatGecmisi fg INNER JOIN dbo.Urunler u ON fg.UrunID = u.UrunID WHERE u.StokKodu LIKE N'QA03_%');

UPDATE dbo.Urunler
SET BirimFiyat = CASE UrunID
    WHEN @P1 THEN 140.0000 -- changed: 125.50 -> 140.00
    WHEN @P2 THEN 200.0000 -- NO-OP: 200.00 -> 200.00 (MUST NOT LOG)
    WHEN @P3 THEN 275.0000 -- decrease: 300.00 -> 275.00
    WHEN @P4 THEN 0.0000   -- edge: 400.00 -> 0.00
END
WHERE UrunID IN (@P1, @P2, @P3, @P4);

DECLARE @PostMultiCnt INT = (SELECT COUNT(*) FROM dbo.FiyatGecmisi fg INNER JOIN dbo.Urunler u ON fg.UrunID = u.UrunID WHERE u.StokKodu LIKE N'QA03_%');
DECLARE @P2StillZero INT = (SELECT COUNT(*) FROM dbo.FiyatGecmisi WHERE UrunID = @P2);
DECLARE @P1SecondOK BIT = CASE WHEN EXISTS (SELECT 1 FROM dbo.FiyatGecmisi WHERE UrunID = @P1 AND EskiFiyat = 125.5000 AND YeniFiyat = 140.0000) THEN 1 ELSE 0 END;
DECLARE @P3DecreaseOK BIT = CASE WHEN EXISTS (SELECT 1 FROM dbo.FiyatGecmisi WHERE UrunID = @P3 AND EskiFiyat = 300.0000 AND YeniFiyat = 275.0000) THEN 1 ELSE 0 END;
DECLARE @P4ZeroOK BIT = CASE WHEN EXISTS (SELECT 1 FROM dbo.FiyatGecmisi WHERE UrunID = @P4 AND EskiFiyat = 400.0000 AND YeniFiyat = 0.0000) THEN 1 ELSE 0 END;

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T03.04',
    N'Multi-Row Mixed Update',
    N'Single 4-row UPDATE with 3 changes (incl. decrease & 0.00) and 1 no-op logs exactly 3 rows',
    CASE WHEN (@PostMultiCnt - @PreMultiCnt) = 3 AND @P2StillZero = 0
              AND @P1SecondOK = 1 AND @P3DecreaseOK = 1 AND @P4ZeroOK = 1
         THEN 'PASS' ELSE 'FAIL' END,
    N'Delta=3, P2=0, P1(125.5->140)=1, P3(300->275)=1, P4(400->0)=1',
    CONCAT(N'Delta=', (@PostMultiCnt - @PreMultiCnt), N', P2=', @P2StillZero,
           N', P1=', @P1SecondOK, N', P3=', @P3DecreaseOK, N', P4=', @P4ZeroOK)
);

-------------------------------------------------------------------------------
-- T03.05: Sequential Price Updates Preserve Chronological History
-------------------------------------------------------------------------------
UPDATE dbo.Urunler SET BirimFiyat = 550.0000 WHERE UrunID = @P5;
UPDATE dbo.Urunler SET BirimFiyat = 525.0000 WHERE UrunID = @P5;

DECLARE @P5Cnt INT = (SELECT COUNT(*) FROM dbo.FiyatGecmisi WHERE UrunID = @P5);
DECLARE @P5Step1 BIT = CASE WHEN EXISTS (SELECT 1 FROM dbo.FiyatGecmisi WHERE UrunID = @P5 AND EskiFiyat = 500.0000 AND YeniFiyat = 550.0000) THEN 1 ELSE 0 END;
DECLARE @P5Step2 BIT = CASE WHEN EXISTS (SELECT 1 FROM dbo.FiyatGecmisi WHERE UrunID = @P5 AND EskiFiyat = 550.0000 AND YeniFiyat = 525.0000) THEN 1 ELSE 0 END;

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T03.05',
    N'Sequential Updates',
    N'Sequential price updates on same product produce distinct chronological audit rows',
    CASE WHEN @P5Cnt = 2 AND @P5Step1 = 1 AND @P5Step2 = 1 THEN 'PASS' ELSE 'FAIL' END,
    N'Cnt=2, Step1=1, Step2=1',
    CONCAT(N'Cnt=', @P5Cnt, N', Step1=', @P5Step1, N', Step2=', @P5Step2)
);

-------------------------------------------------------------------------------
-- T03.06: Zero-Row UPDATE Safe Handling
-------------------------------------------------------------------------------
DECLARE @PreZeroRowCnt INT = (SELECT COUNT(*) FROM dbo.FiyatGecmisi);
DECLARE @ZeroRowErr NVARCHAR(300) = NULL;
BEGIN TRY
    UPDATE dbo.Urunler SET BirimFiyat = 999.0000 WHERE StokKodu = N'QA03_NON_EXISTENT_SKU';
END TRY
BEGIN CATCH
    SET @ZeroRowErr = ERROR_MESSAGE();
END CATCH;
DECLARE @PostZeroRowCnt INT = (SELECT COUNT(*) FROM dbo.FiyatGecmisi);

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T03.06',
    N'Empty Set Update',
    N'0-row UPDATE executes without error and inserts 0 FiyatGecmisi rows',
    CASE WHEN @ZeroRowErr IS NULL AND @PostZeroRowCnt = @PreZeroRowCnt THEN 'PASS' ELSE 'FAIL' END,
    N'Err=NULL, Delta=0',
    CONCAT(N'Err=', ISNULL(@ZeroRowErr, N'NONE'), N', Delta=', (@PostZeroRowCnt - @PreZeroRowCnt))
);

-------------------------------------------------------------------------------
-- T03.07: Historical Order Snapshot Unaffected by Product Price Updates (D06)
-------------------------------------------------------------------------------
DECLARE @HistLinePrice DECIMAL(19,4) = (
    SELECT BirimFiyat FROM dbo.SiparisDetaylari WHERE SiparisID = @HistOrderID AND UrunID = @P1
);

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T03.07',
    N'Historical Order Isolation',
    N'Past SiparisDetaylari.BirimFiyat remains 100.0000 after multiple P1 price updates',
    CASE WHEN @HistLinePrice = 100.0000 THEN 'PASS' ELSE 'FAIL' END,
    N'HistLinePrice=100.0000',
    CONCAT(N'HistLinePrice=', @HistLinePrice)
);

-------------------------------------------------------------------------------
-- Post-Test Cleanup
-------------------------------------------------------------------------------
DELETE fg FROM dbo.FiyatGecmisi fg INNER JOIN dbo.Urunler u ON fg.UrunID = u.UrunID WHERE u.StokKodu LIKE N'QA03_%';
DELETE sd FROM dbo.SiparisDetaylari sd INNER JOIN dbo.Siparisler s ON sd.SiparisID = s.SiparisID INNER JOIN dbo.Musteriler m ON s.MusteriID = m.MusteriID WHERE m.MusteriKodu LIKE N'QA03_%';
DELETE s  FROM dbo.Siparisler s INNER JOIN dbo.Musteriler m ON s.MusteriID = m.MusteriID WHERE m.MusteriKodu LIKE N'QA03_%';
DELETE FROM dbo.Urunler WHERE StokKodu LIKE N'QA03_%';
DELETE FROM dbo.Markalar WHERE MarkaKodu LIKE N'QA03_%';
DELETE FROM dbo.Kategoriler WHERE KategoriKodu LIKE N'QA03_%';
DELETE ma FROM dbo.MusteriAdresleri ma INNER JOIN dbo.Musteriler m ON ma.MusteriID = m.MusteriID WHERE m.MusteriKodu LIKE N'QA03_%';
DELETE FROM dbo.Musteriler WHERE MusteriKodu LIKE N'QA03_%';
DELETE FROM dbo.Calisanlar WHERE SicilNo LIKE N'QA03_%';
DELETE FROM dbo.Departmanlar WHERE DepartmanKodu LIKE N'QA03_%';
DELETE FROM dbo.Depolar WHERE DepoKodu LIKE N'QA03_%';
DELETE FROM dbo.Sehirler WHERE SehirAdi LIKE N'QA03_%';
DELETE FROM dbo.Ulkeler WHERE UlkeAdi LIKE N'QA03_%';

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
    SELECT @FailMsg = LEFT(CONCAT(N'03_price_trigger_tests.sql FAILED (', @FailedCount, N' test(s)): ',
                                  STRING_AGG(CAST(CONCAT(TestID, N' [', Actual, N']') AS NVARCHAR(MAX)), N' | ')), 1950)
    FROM #TestResults
    WHERE Status = 'FAIL';
    THROW 59000, @FailMsg, 1;
END;
PRINT N'03_price_trigger_tests.sql: ALL ASSERTIONS PASSED.';
