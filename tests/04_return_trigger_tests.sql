/*
===============================================================================
  04_return_trigger_tests.sql
  Purpose : Phase 4 Verification for dbo.trg_Iadeler_StokIade
  Contract: docs/DECISIONS.md (D07-D12, D20), docs/DATA_DICTIONARY.md (4.3.2), R14, R15
  Safety  : Creates isolated QA04_* fixtures and cleans them up at start & end.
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
    Scenario NVARCHAR(220) NOT NULL,
    Status   VARCHAR(10)   NOT NULL,
    Expected NVARCHAR(300) NOT NULL,
    Actual   NVARCHAR(600) NOT NULL
);

-------------------------------------------------------------------------------
-- T04.00: Trigger Existence, Active Status, and Events Check
-------------------------------------------------------------------------------
DECLARE @TrgExists BIT = 0, @TrgEnabled BIT = 0, @HasIns BIT = 0, @HasUpd BIT = 0;
SELECT
    @TrgExists = 1,
    @TrgEnabled = CASE WHEN tr.is_disabled = 0 THEN 1 ELSE 0 END,
    @HasIns = CASE WHEN EXISTS (SELECT 1 FROM sys.trigger_events te WHERE te.object_id = tr.object_id AND te.type_desc = N'INSERT') THEN 1 ELSE 0 END,
    @HasUpd = CASE WHEN EXISTS (SELECT 1 FROM sys.trigger_events te WHERE te.object_id = tr.object_id AND te.type_desc = N'UPDATE') THEN 1 ELSE 0 END
FROM sys.triggers tr
WHERE tr.object_id = OBJECT_ID(N'dbo.trg_Iadeler_StokIade')
  AND tr.parent_id = OBJECT_ID(N'dbo.Iadeler')
  AND tr.is_instead_of_trigger = 0;

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T04.00',
    N'Object Inventory',
    N'dbo.trg_Iadeler_StokIade exists on dbo.Iadeler, is enabled, and handles AFTER INSERT, UPDATE',
    CASE WHEN @TrgExists = 1 AND @TrgEnabled = 1 AND @HasIns = 1 AND @HasUpd = 1 THEN 'PASS' ELSE 'FAIL' END,
    N'Exists=1, Enabled=1, Insert=1, Update=1',
    CONCAT(N'Exists=', @TrgExists, N', Enabled=', @TrgEnabled, N', Insert=', @HasIns, N', Update=', @HasUpd)
);

-------------------------------------------------------------------------------
-- Pre-Cleanup of Any Remnant QA04_* Fixtures
-------------------------------------------------------------------------------
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

DELETE sh FROM dbo.StokHareketleri sh INNER JOIN dbo.Depolar d ON sh.DepoID = d.DepoID WHERE d.DepoKodu LIKE N'QA04_%';
DELETE fg FROM dbo.FiyatGecmisi fg INNER JOIN dbo.Urunler u ON fg.UrunID = u.UrunID WHERE u.StokKodu LIKE N'QA04_%';
DELETE i  FROM dbo.Iadeler i INNER JOIN dbo.Siparisler s ON i.SiparisID = s.SiparisID INNER JOIN dbo.Musteriler m ON s.MusteriID = m.MusteriID WHERE m.MusteriKodu LIKE N'QA04_%';
DELETE k  FROM dbo.Kargolar k INNER JOIN dbo.Siparisler s ON k.SiparisID = s.SiparisID INNER JOIN dbo.Musteriler m ON s.MusteriID = m.MusteriID WHERE m.MusteriKodu LIKE N'QA04_%';
DELETE o  FROM dbo.Odemeler o INNER JOIN dbo.Siparisler s ON o.SiparisID = s.SiparisID INNER JOIN dbo.Musteriler m ON s.MusteriID = m.MusteriID WHERE m.MusteriKodu LIKE N'QA04_%';
DELETE sd FROM dbo.SiparisDetaylari sd INNER JOIN dbo.Siparisler s ON sd.SiparisID = s.SiparisID INNER JOIN dbo.Musteriler m ON s.MusteriID = m.MusteriID WHERE m.MusteriKodu LIKE N'QA04_%';
DELETE s  FROM dbo.Siparisler s INNER JOIN dbo.Musteriler m ON s.MusteriID = m.MusteriID WHERE m.MusteriKodu LIKE N'QA04_%';
DELETE st FROM dbo.Stoklar st INNER JOIN dbo.Depolar d ON st.DepoID = d.DepoID WHERE d.DepoKodu LIKE N'QA04_%';
DELETE FROM dbo.Urunler WHERE StokKodu LIKE N'QA04_%';
DELETE FROM dbo.Markalar WHERE MarkaKodu LIKE N'QA04_%';
DELETE FROM dbo.Kategoriler WHERE KategoriKodu LIKE N'QA04_%';
DELETE ma FROM dbo.MusteriAdresleri ma INNER JOIN dbo.Musteriler m ON ma.MusteriID = m.MusteriID WHERE m.MusteriKodu LIKE N'QA04_%';
DELETE FROM dbo.Musteriler WHERE MusteriKodu LIKE N'QA04_%';
DELETE FROM dbo.Calisanlar WHERE SicilNo LIKE N'QA04_%';
DELETE FROM dbo.Departmanlar WHERE DepartmanKodu LIKE N'QA04_%';
DELETE FROM dbo.Depolar WHERE DepoKodu LIKE N'QA04_%';
DELETE FROM dbo.Sehirler WHERE SehirAdi LIKE N'QA04_%';
DELETE FROM dbo.Ulkeler WHERE UlkeAdi LIKE N'QA04_%';

-------------------------------------------------------------------------------
-- Setup QA04 Fixtures
-------------------------------------------------------------------------------
DECLARE @UlkeCode CHAR(2) = 'Q4';
IF EXISTS (SELECT 1 FROM dbo.Ulkeler WHERE UlkeKodu = 'Q4') SET @UlkeCode = 'Z4';
IF EXISTS (SELECT 1 FROM dbo.Ulkeler WHERE UlkeKodu = @UlkeCode) SET @UlkeCode = 'Y4';

DECLARE
    @UlkeID INT, @SehirID INT,
    @W1 INT, @W2_AltActive INT, @W3_Inactive INT,
    @DeptID INT, @CalID INT, @KatID INT, @MarkaID INT,
    @PA INT, @PB INT, @PC INT, @PD INT,
    @CustID INT, @AddrID INT,
    @O1_Active INT, @O2_Cancelled INT,
    @L1 INT, @L2 INT, @L3 INT, @L5 INT, @L4_Cancelled INT;

INSERT INTO dbo.Ulkeler (UlkeKodu, UlkeAdi) VALUES (@UlkeCode, N'QA04_Ulke');
SET @UlkeID = SCOPE_IDENTITY();
INSERT INTO dbo.Sehirler (UlkeID, SehirKodu, SehirAdi) VALUES (@UlkeID, N'94', N'QA04_Sehir');
SET @SehirID = SCOPE_IDENTITY();

INSERT INTO dbo.Depolar (DepoKodu, DepoAdi, SehirID, AktifMi) VALUES (N'QA04_W1', N'QA04_AnaDepo', @SehirID, 1); SET @W1 = SCOPE_IDENTITY();
INSERT INTO dbo.Depolar (DepoKodu, DepoAdi, SehirID, AktifMi) VALUES (N'QA04_W2', N'QA04_AltDepo', @SehirID, 1); SET @W2_AltActive = SCOPE_IDENTITY();
INSERT INTO dbo.Depolar (DepoKodu, DepoAdi, SehirID, AktifMi) VALUES (N'QA04_W3', N'QA04_PasifDepo', @SehirID, 0); SET @W3_Inactive = SCOPE_IDENTITY();

INSERT INTO dbo.Departmanlar (DepartmanKodu, DepartmanAdi) VALUES (N'QA04_DEPT', N'QA04_Dept');
SET @DeptID = SCOPE_IDENTITY();
INSERT INTO dbo.Calisanlar (SicilNo, Ad, Soyad, Email, DepartmanID, Pozisyon)
VALUES (N'QA04_EMP', N'QA04', N'Rep', N'qa04_emp@example.com', @DeptID, N'Uzman');
SET @CalID = SCOPE_IDENTITY();
INSERT INTO dbo.Kategoriler (KategoriKodu, KategoriAdi) VALUES (N'QA04_KAT', N'QA04_Kategori');
SET @KatID = SCOPE_IDENTITY();
INSERT INTO dbo.Markalar (MarkaKodu, MarkaAdi, UlkeID) VALUES (N'QA04_MRK', N'QA04_Marka', @UlkeID);
SET @MarkaID = SCOPE_IDENTITY();

INSERT INTO dbo.Urunler (StokKodu, UrunAdi, KategoriID, MarkaID, BirimFiyat) VALUES (N'QA04_PA', N'QA04_UrunA', @KatID, @MarkaID, 100.0000); SET @PA = SCOPE_IDENTITY();
INSERT INTO dbo.Urunler (StokKodu, UrunAdi, KategoriID, MarkaID, BirimFiyat) VALUES (N'QA04_PB', N'QA04_UrunB', @KatID, @MarkaID, 150.0000); SET @PB = SCOPE_IDENTITY();
INSERT INTO dbo.Urunler (StokKodu, UrunAdi, KategoriID, MarkaID, BirimFiyat) VALUES (N'QA04_PC', N'QA04_UrunC', @KatID, @MarkaID, 200.0000); SET @PC = SCOPE_IDENTITY();
INSERT INTO dbo.Urunler (StokKodu, UrunAdi, KategoriID, MarkaID, BirimFiyat) VALUES (N'QA04_PD', N'QA04_UrunD', @KatID, @MarkaID, 50.0000);  SET @PD = SCOPE_IDENTITY();

-- Note: Intentionally DO NOT create Stoklar(W2_AltActive, PC) so T04.10 tests automatic stock creation on alt warehouse return!
INSERT INTO dbo.Stoklar (DepoID, UrunID, Miktar)
VALUES (@W1, @PA, 20.00), (@W1, @PB, 20.00), (@W1, @PC, 20.00), (@W1, @PD, 20.00);

INSERT INTO dbo.StokHareketleri (DepoID, UrunID, HareketTipi, Yon, Miktar, ReferansTipi, Aciklama)
VALUES
    (@W1, @PA, 'GIRIS', 1, 20.00, 'BASLANGIC', N'QA04 init'),
    (@W1, @PB, 'GIRIS', 1, 20.00, 'BASLANGIC', N'QA04 init'),
    (@W1, @PC, 'GIRIS', 1, 20.00, 'BASLANGIC', N'QA04 init'),
    (@W1, @PD, 'GIRIS', 1, 20.00, 'BASLANGIC', N'QA04 init');

INSERT INTO dbo.Musteriler (MusteriKodu, MusteriTipi, Ad, Soyad, Email)
VALUES (N'QA04_CUST', 'BIREYSEL', N'QA04', N'Musteri', N'qa04_c@example.com');
SET @CustID = SCOPE_IDENTITY();
INSERT INTO dbo.MusteriAdresleri (MusteriID, SehirID, AdresBasligi, AcikAdres)
VALUES (@CustID, @SehirID, N'Ev', N'QA04 Adres');
SET @AddrID = SCOPE_IDENTITY();

-- Create Active Order O1 via SP so stock/ledger reflect real sale
DECLARE @O1Items dbo.SiparisKalemType;
INSERT INTO @O1Items VALUES (@PA, 10.00), (@PB, 5.00), (@PC, 4.00), (@PD, 5.00);
EXEC dbo.sp_SiparisOlustur @CustID, @AddrID, @W1, @CalID, @O1Items, N'QA04 Active Order', @O1_Active OUTPUT;

SELECT @L1 = SiparisDetayID FROM dbo.SiparisDetaylari WHERE SiparisID = @O1_Active AND UrunID = @PA;
SELECT @L2 = SiparisDetayID FROM dbo.SiparisDetaylari WHERE SiparisID = @O1_Active AND UrunID = @PB;
SELECT @L3 = SiparisDetayID FROM dbo.SiparisDetaylari WHERE SiparisID = @O1_Active AND UrunID = @PC;
SELECT @L5 = SiparisDetayID FROM dbo.SiparisDetaylari WHERE SiparisID = @O1_Active AND UrunID = @PD;

-- Create Cancelled Order O2 (ledger-balanced) for T04.11
INSERT INTO dbo.Siparisler (MusteriID, AdresID, DepoID, CalisanID, SiparisDurumu, AraToplam, ToplamIndirim, ToplamKDV, GenelToplam)
VALUES (@CustID, @AddrID, @W1, @CalID, 'IPTAL', 500.0000, 0.0000, 100.0000, 600.0000);
SET @O2_Cancelled = SCOPE_IDENTITY();
INSERT INTO dbo.SiparisDetaylari (SiparisID, UrunID, Miktar, BirimFiyat) VALUES (@O2_Cancelled, @PA, 5.00, 100.0000);
SET @L4_Cancelled = SCOPE_IDENTITY();

-------------------------------------------------------------------------------
-- T04.01: 'BEKLEMEDE' (Default) Return Does NOT Increase Stock Yet (D10)
-------------------------------------------------------------------------------
DECLARE @PreStockPA DECIMAL(18,2) = (SELECT Miktar FROM dbo.Stoklar WHERE DepoID = @W1 AND UrunID = @PA); -- 10.00
DECLARE @PreMovCnt  INT = (SELECT COUNT(*) FROM dbo.StokHareketleri WHERE DepoID = @W1 AND UrunID = @PA);

INSERT INTO dbo.Iadeler (SiparisID, SiparisDetayID, DepoID, IadeMiktari, IadeNedeni)
VALUES (@O1_Active, @L1, @W1, 3.00, N'QA04 Pending default');
DECLARE @Iade1 INT = SCOPE_IDENTITY();

DECLARE @Iade1Status VARCHAR(20) = (SELECT IadeDurumu FROM dbo.Iadeler WHERE IadeID = @Iade1);
DECLARE @PostStockPA1 DECIMAL(18,2) = (SELECT Miktar FROM dbo.Stoklar WHERE DepoID = @W1 AND UrunID = @PA);
DECLARE @PostMovCnt1 INT = (SELECT COUNT(*) FROM dbo.StokHareketleri WHERE DepoID = @W1 AND UrunID = @PA);

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T04.01',
    N'Pending Return',
    N'Default BEKLEMEDE return insert does not alter stock or write IADE movement',
    CASE WHEN @Iade1Status = 'BEKLEMEDE' AND @PostStockPA1 = @PreStockPA AND @PostMovCnt1 = @PreMovCnt THEN 'PASS' ELSE 'FAIL' END,
    N'Status=BEKLEMEDE, StockDelta=0, MovDelta=0',
    CONCAT(N'Status=', @Iade1Status, N', StockDelta=', (@PostStockPA1 - @PreStockPA), N', MovDelta=', (@PostMovCnt1 - @PreMovCnt))
);

-------------------------------------------------------------------------------
-- T04.02: Approval Transition (BEKLEMEDE -> ONAYLANDI) Restores Stock & Writes IN Movement
-------------------------------------------------------------------------------
UPDATE dbo.Iadeler
SET IadeDurumu = 'ONAYLANDI', OnayTarihi = DATEADD(HOUR, 3, SYSUTCDATETIME())
WHERE IadeID = @Iade1;

DECLARE @PostStockPA2 DECIMAL(18,2) = (SELECT Miktar FROM dbo.Stoklar WHERE DepoID = @W1 AND UrunID = @PA);
DECLARE @Mov1Cnt INT, @Mov1Qty DECIMAL(18,2), @Mov1Type VARCHAR(20), @Mov1Yon SMALLINT;
SELECT @Mov1Cnt = COUNT(*), @Mov1Qty = MAX(Miktar), @Mov1Type = MAX(HareketTipi), @Mov1Yon = MAX(Yon)
FROM dbo.StokHareketleri WHERE ReferansTipi = 'IADE' AND ReferansID = @Iade1;

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T04.02',
    N'Return Approval Update',
    N'Updating BEKLEMEDE -> ONAYLANDI increases target warehouse stock by +3.00 and logs IADE (Yon=1)',
    CASE WHEN @PostStockPA2 = (@PreStockPA + 3.00) AND @Mov1Cnt = 1 AND @Mov1Qty = 3.00 AND @Mov1Type = 'IADE' AND @Mov1Yon = 1
         THEN 'PASS' ELSE 'FAIL' END,
    N'Stock=13.00, MovCnt=1, MovQty=3.00, Type=IADE, Yon=1',
    CONCAT(N'Stock=', @PostStockPA2, N', MovCnt=', @Mov1Cnt, N', MovQty=', @Mov1Qty, N', Type=', @Mov1Type, N', Yon=', @Mov1Yon)
);

-------------------------------------------------------------------------------
-- T04.03: Direct ONAYLANDI Partial Return Insert
-------------------------------------------------------------------------------
INSERT INTO dbo.Iadeler (SiparisID, SiparisDetayID, DepoID, IadeMiktari, IadeNedeni, IadeDurumu, OnayTarihi)
VALUES (@O1_Active, @L1, @W1, 4.00, N'QA04 Direct approved partial', 'ONAYLANDI', DATEADD(HOUR, 3, SYSUTCDATETIME()));
DECLARE @Iade2 INT = SCOPE_IDENTITY();

DECLARE @PostStockPA3 DECIMAL(18,2) = (SELECT Miktar FROM dbo.Stoklar WHERE DepoID = @W1 AND UrunID = @PA);
DECLARE @Mov2Cnt INT = (SELECT COUNT(*) FROM dbo.StokHareketleri WHERE ReferansTipi = 'IADE' AND ReferansID = @Iade2 AND Yon = 1 AND Miktar = 4.00);

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T04.03',
    N'Direct Approved Return',
    N'Direct ONAYLANDI partial return (4.00; cumulative 7/10) increases stock to 17.00 and logs movement',
    CASE WHEN @PostStockPA3 = 17.00 AND @Mov2Cnt = 1 THEN 'PASS' ELSE 'FAIL' END,
    N'Stock=17.00, MovCnt=1',
    CONCAT(N'Stock=', @PostStockPA3, N', MovCnt=', @Mov2Cnt)
);

-------------------------------------------------------------------------------
-- T04.04: Rejected Return Releases Quota & Leaves Stock Untouched (D10, D11)
-------------------------------------------------------------------------------
INSERT INTO dbo.Iadeler (SiparisID, SiparisDetayID, DepoID, IadeMiktari, IadeNedeni, IadeDurumu)
VALUES (@O1_Active, @L1, @W1, 3.00, N'QA04 Will be rejected', 'BEKLEMEDE');
DECLARE @IadeRej INT = SCOPE_IDENTITY();

UPDATE dbo.Iadeler SET IadeDurumu = 'REDDEDILDI' WHERE IadeID = @IadeRej;
DECLARE @StockAfterRej DECIMAL(18,2) = (SELECT Miktar FROM dbo.Stoklar WHERE DepoID = @W1 AND UrunID = @PA);

-- Now remaining quota of 3.00 must still be available for an ONAYLANDI return (3 + 4 + 3 = 10.00)
INSERT INTO dbo.Iadeler (SiparisID, SiparisDetayID, DepoID, IadeMiktari, IadeNedeni, IadeDurumu)
VALUES (@O1_Active, @L1, @W1, 3.00, N'QA04 Uses released quota', 'ONAYLANDI');
DECLARE @StockAfterCap DECIMAL(18,2) = (SELECT Miktar FROM dbo.Stoklar WHERE DepoID = @W1 AND UrunID = @PA);

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T04.04',
    N'Rejected Quota Release',
    N'REDDEDILDI return does not add stock and frees quota so exact 10.00/10.00 return succeeds',
    CASE WHEN @StockAfterRej = 17.00 AND @StockAfterCap = 20.00 THEN 'PASS' ELSE 'FAIL' END,
    N'StockAfterRej=17.00, StockAfterCap=20.00',
    CONCAT(N'StockAfterRej=', @StockAfterRej, N', StockAfterCap=', @StockAfterCap)
);

-------------------------------------------------------------------------------
-- T04.05: Cumulative Return Overrun Rejected (10.00/10.00 already returned; +0.01 fails)
-------------------------------------------------------------------------------
DECLARE @OverPendBlk BIT = 0, @OverAppBlk BIT = 0;
DECLARE @PreIadeCnt5 INT = (SELECT COUNT(*) FROM dbo.Iadeler WHERE SiparisDetayID = @L1);

BEGIN TRY
    INSERT INTO dbo.Iadeler (SiparisID, SiparisDetayID, DepoID, IadeMiktari, IadeNedeni, IadeDurumu)
    VALUES (@O1_Active, @L1, @W1, 0.01, N'QA04 Overrun pending', 'BEKLEMEDE');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    SET @OverPendBlk = 1;
END CATCH;

BEGIN TRY
    INSERT INTO dbo.Iadeler (SiparisID, SiparisDetayID, DepoID, IadeMiktari, IadeNedeni, IadeDurumu)
    VALUES (@O1_Active, @L1, @W1, 0.01, N'QA04 Overrun approved', 'ONAYLANDI');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    SET @OverAppBlk = 1;
END CATCH;

DECLARE @PostIadeCnt5 INT = (SELECT COUNT(*) FROM dbo.Iadeler WHERE SiparisDetayID = @L1);
DECLARE @StockAfterOver5 DECIMAL(18,2) = (SELECT Miktar FROM dbo.Stoklar WHERE DepoID = @W1 AND UrunID = @PA);

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T04.05',
    N'Cumulative Cap Overrun',
    N'Over-returning past cumulative 10.00/10.00 fails for both BEKLEMEDE and ONAYLANDI with zero side effects',
    CASE WHEN @OverPendBlk = 1 AND @OverAppBlk = 1 AND @PostIadeCnt5 = @PreIadeCnt5 AND @StockAfterOver5 = 20.00
         THEN 'PASS' ELSE 'FAIL' END,
    N'PendBlk=1, AppBlk=1, RowDelta=0, Stock=20.00',
    CONCAT(N'PendBlk=', @OverPendBlk, N', AppBlk=', @OverAppBlk, N', RowDelta=', (@PostIadeCnt5 - @PreIadeCnt5), N', Stock=', @StockAfterOver5)
);

-------------------------------------------------------------------------------
-- T04.06: BEKLEMEDE Returns Count Toward Cumulative Quota (D11)
-------------------------------------------------------------------------------
INSERT INTO dbo.Iadeler (SiparisID, SiparisDetayID, DepoID, IadeMiktari, IadeNedeni, IadeDurumu)
VALUES (@O1_Active, @L2, @W1, 4.00, N'QA04 L2 Pending 4/5', 'BEKLEMEDE');

DECLARE @L2OverPendBlk BIT = 0;
BEGIN TRY
    INSERT INTO dbo.Iadeler (SiparisID, SiparisDetayID, DepoID, IadeMiktari, IadeNedeni, IadeDurumu)
    VALUES (@O1_Active, @L2, @W1, 2.00, N'QA04 L2 Overrun 4+2>5', 'BEKLEMEDE');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    SET @L2OverPendBlk = 1;
END CATCH;

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T04.06',
    N'Pending Quota Guard',
    N'Existing BEKLEMEDE return (4/5) blocks second return (2/5) exceeding sold quantity',
    CASE WHEN @L2OverPendBlk = 1 AND (SELECT COUNT(*) FROM dbo.Iadeler WHERE SiparisDetayID = @L2) = 1
         THEN 'PASS' ELSE 'FAIL' END,
    N'Blocked=1, L2RowCnt=1',
    CONCAT(N'Blocked=', @L2OverPendBlk, N', L2RowCnt=', (SELECT COUNT(*) FROM dbo.Iadeler WHERE SiparisDetayID = @L2))
);

-------------------------------------------------------------------------------
-- T04.07: Multi-Row Valid Approved Return Insert (Set-Based) (R14)
-------------------------------------------------------------------------------
DECLARE @PrePB DECIMAL(18,2) = (SELECT Miktar FROM dbo.Stoklar WHERE DepoID = @W1 AND UrunID = @PB); -- 15.00
DECLARE @PrePC DECIMAL(18,2) = (SELECT Miktar FROM dbo.Stoklar WHERE DepoID = @W1 AND UrunID = @PC); -- 16.00

INSERT INTO dbo.Iadeler (SiparisID, SiparisDetayID, DepoID, IadeMiktari, IadeNedeni, IadeDurumu)
VALUES
    (@O1_Active, @L2, @W1, 1.00, N'QA04 Multi L2 1.00', 'ONAYLANDI'),
    (@O1_Active, @L3, @W1, 1.50, N'QA04 Multi L3 1.50', 'ONAYLANDI');

DECLARE @PostPB DECIMAL(18,2) = (SELECT Miktar FROM dbo.Stoklar WHERE DepoID = @W1 AND UrunID = @PB);
DECLARE @PostPC DECIMAL(18,2) = (SELECT Miktar FROM dbo.Stoklar WHERE DepoID = @W1 AND UrunID = @PC);
DECLARE @MultiMovCnt INT = (
    SELECT COUNT(*) FROM dbo.StokHareketleri sh
    INNER JOIN dbo.Iadeler i ON sh.ReferansTipi = 'IADE' AND sh.ReferansID = i.IadeID
    WHERE i.SiparisDetayID IN (@L2, @L3) AND sh.Yon = 1
);

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T04.07',
    N'Multi-Row Valid Insert',
    N'Single INSERT with 2 ONAYLANDI rows across L2 & L3 updates both stocks and writes 2 IADE movements',
    CASE WHEN @PostPB = (@PrePB + 1.00) AND @PostPC = (@PrePC + 1.50) AND @MultiMovCnt = 2
         THEN 'PASS' ELSE 'FAIL' END,
    N'PB=+1.00, PC=+1.50, MovCnt=2',
    CONCAT(N'PB_Delta=', (@PostPB - @PrePB), N', PC_Delta=', (@PostPC - @PrePC), N', MovCnt=', @MultiMovCnt)
);

-------------------------------------------------------------------------------
-- T04.08: Multi-Row Atomic Rollback (Two Same-Line Rows Exceed Cap + Mixed Valid Row)
-- L3 sold 4.00, 1.50 returned -> 2.50 remaining.
-- Single INSERT has: (L5 valid 1.00) + (L3 1.50) + (L3 1.50) -> L3 total 4.50 > 4.00!
-- ENTIRE statement MUST roll back (even L5 must NOT be inserted!).
-------------------------------------------------------------------------------
DECLARE @PrePD DECIMAL(18,2) = (SELECT Miktar FROM dbo.Stoklar WHERE DepoID = @W1 AND UrunID = @PD); -- 15.00
DECLARE @PreIadeO1 INT = (SELECT COUNT(*) FROM dbo.Iadeler WHERE SiparisID = @O1_Active);
DECLARE @MultiFailBlk BIT = 0;

BEGIN TRY
    INSERT INTO dbo.Iadeler (SiparisID, SiparisDetayID, DepoID, IadeMiktari, IadeNedeni, IadeDurumu)
    VALUES
        (@O1_Active, @L5, @W1, 1.00, N'QA04 Mixed Valid L5', 'ONAYLANDI'),
        (@O1_Active, @L3, @W1, 1.50, N'QA04 Mixed L3 Part1', 'ONAYLANDI'),
        (@O1_Active, @L3, @W1, 1.50, N'QA04 Mixed L3 Part2 Exceeds', 'ONAYLANDI');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    SET @MultiFailBlk = 1;
END CATCH;

DECLARE @PostPD DECIMAL(18,2) = (SELECT Miktar FROM dbo.Stoklar WHERE DepoID = @W1 AND UrunID = @PD);
DECLARE @PostPC8 DECIMAL(18,2) = (SELECT Miktar FROM dbo.Stoklar WHERE DepoID = @W1 AND UrunID = @PC);
DECLARE @PostIadeO1 INT = (SELECT COUNT(*) FROM dbo.Iadeler WHERE SiparisID = @O1_Active);

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T04.08',
    N'Multi-Row Atomic Failure',
    N'Multi-row INSERT exceeding cap via combined rows rolls back ALL rows (incl. valid L5 row)',
    CASE WHEN @MultiFailBlk = 1 AND @PostIadeO1 = @PreIadeO1 AND @PostPD = @PrePD AND @PostPC8 = @PostPC
         THEN 'PASS' ELSE 'FAIL' END,
    N'Blocked=1, IadeDelta=0, PD_Delta=0, PC_Delta=0',
    CONCAT(N'Blocked=', @MultiFailBlk, N', IadeDelta=', (@PostIadeO1 - @PreIadeO1),
           N', PD_Delta=', (@PostPD - @PrePD), N', PC_Delta=', (@PostPC8 - @PostPC))
);

-------------------------------------------------------------------------------
-- T04.09: Multi-Row UPDATE (BEKLEMEDE -> ONAYLANDI for 2 rows on same product)
-------------------------------------------------------------------------------
DECLARE @PreMaxIadeID9 INT = ISNULL((SELECT MAX(IadeID) FROM dbo.Iadeler), 0);

INSERT INTO dbo.Iadeler (SiparisID, SiparisDetayID, DepoID, IadeMiktari, IadeNedeni, IadeDurumu)
VALUES
    (@O1_Active, @L3, @W1, 1.00, N'QA04 MultiUpd1', 'BEKLEMEDE'),
    (@O1_Active, @L3, @W1, 1.00, N'QA04 MultiUpd2', 'BEKLEMEDE');

DECLARE @PrePC9 DECIMAL(18,2) = (SELECT Miktar FROM dbo.Stoklar WHERE DepoID = @W1 AND UrunID = @PC);
UPDATE dbo.Iadeler
SET IadeDurumu = 'ONAYLANDI'
WHERE SiparisDetayID = @L3 AND IadeDurumu = 'BEKLEMEDE';
DECLARE @PostPC9 DECIMAL(18,2) = (SELECT Miktar FROM dbo.Stoklar WHERE DepoID = @W1 AND UrunID = @PC);

DECLARE @MovCnt9 INT = (
    SELECT COUNT(*)
    FROM dbo.StokHareketleri sh
    INNER JOIN dbo.Iadeler i ON sh.ReferansTipi = 'IADE' AND sh.ReferansID = i.IadeID
    WHERE i.SiparisDetayID = @L3
      AND i.IadeID > @PreMaxIadeID9
      AND sh.DepoID = @W1
      AND sh.UrunID = @PC
      AND sh.HareketTipi = 'IADE'
      AND sh.Yon = 1
      AND sh.Miktar = 1.00
);

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T04.09',
    N'Multi-Row Approval Update',
    N'Single UPDATE approving 2 pending returns for same product adds +2.00 stock and writes 2 IADE movements',
    CASE WHEN @PostPC9 = (@PrePC9 + 2.00) AND @MovCnt9 = 2 THEN 'PASS' ELSE 'FAIL' END,
    N'PC_Delta=2.00, MovCnt=2',
    CONCAT(N'PC_Delta=', (@PostPC9 - @PrePC9), N', MovCnt=', @MovCnt9)
);

-------------------------------------------------------------------------------
-- T04.10: Return to Alternative Active Warehouse Without Prior Stoklar Row (D12)
-- L3 has 0.50 remaining quota (4.00 - 1.50 - 2.00 = 0.50); W2 has NO row for PC.
-------------------------------------------------------------------------------
INSERT INTO dbo.Iadeler (SiparisID, SiparisDetayID, DepoID, IadeMiktari, IadeNedeni, IadeDurumu)
VALUES (@O1_Active, @L3, @W2_AltActive, 0.50, N'QA04 Return to Alt Warehouse W2', 'ONAYLANDI');
DECLARE @IadeAltW2 INT = SCOPE_IDENTITY();

DECLARE @W2Stock DECIMAL(18,2) = (SELECT Miktar FROM dbo.Stoklar WHERE DepoID = @W2_AltActive AND UrunID = @PC);
DECLARE @W2MovCnt INT = (
    SELECT COUNT(*) FROM dbo.StokHareketleri
    WHERE DepoID = @W2_AltActive AND UrunID = @PC AND HareketTipi = 'IADE' AND Yon = 1 AND ReferansID = @IadeAltW2 AND Miktar = 0.50
);

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T04.10',
    N'Alternative Warehouse',
    N'Return to alternative active warehouse creates missing Stoklar row (0.50) and IADE movement',
    CASE WHEN @W2Stock = 0.50 AND @W2MovCnt = 1 THEN 'PASS' ELSE 'FAIL' END,
    N'W2Stock=0.50, W2MovCnt=1',
    CONCAT(N'W2Stock=', ISNULL(CAST(@W2Stock AS NVARCHAR(20)), N'NULL'), N', W2MovCnt=', @W2MovCnt)
);

-------------------------------------------------------------------------------
-- T04.11: Return Against Cancelled Order ('IPTAL') Rejected (D10)
-------------------------------------------------------------------------------
DECLARE @CancelledOrderRetBlk BIT = 0;
BEGIN TRY
    INSERT INTO dbo.Iadeler (SiparisID, SiparisDetayID, DepoID, IadeMiktari, IadeNedeni, IadeDurumu)
    VALUES (@O2_Cancelled, @L4_Cancelled, @W1, 1.00, N'QA04 Cancelled Order Return', 'ONAYLANDI');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    SET @CancelledOrderRetBlk = 1;
END CATCH;

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T04.11',
    N'Cancelled Order Guard',
    N'Return against SiparisDurumu = IPTAL order rejected via THROW',
    CASE WHEN @CancelledOrderRetBlk = 1 AND (SELECT COUNT(*) FROM dbo.Iadeler WHERE SiparisID = @O2_Cancelled) = 0
         THEN 'PASS' ELSE 'FAIL' END,
    N'Blocked=1, CancelledReturns=0',
    CONCAT(N'Blocked=', @CancelledOrderRetBlk, N', Cnt=', (SELECT COUNT(*) FROM dbo.Iadeler WHERE SiparisID = @O2_Cancelled))
);

-------------------------------------------------------------------------------
-- T04.12: Already-Approved Return Mutation Blocked with THROW 50030 (Ledger Immutability, D10)
-------------------------------------------------------------------------------
DECLARE @MutateQtyErr INT = NULL, @MutateStatusErr INT = NULL;
BEGIN TRY
    UPDATE dbo.Iadeler SET IadeMiktari = 1.00 WHERE IadeID = @Iade1;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    SET @MutateQtyErr = ERROR_NUMBER();
END CATCH;

BEGIN TRY
    UPDATE dbo.Iadeler SET IadeDurumu = 'IPTAL' WHERE IadeID = @Iade1;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    SET @MutateStatusErr = ERROR_NUMBER();
END CATCH;

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T04.12',
    N'Approved Immutability',
    N'Updating IadeMiktari or IadeDurumu on an already ONAYLANDI return is rejected with THROW 50030',
    CASE WHEN @MutateQtyErr = 50030 AND @MutateStatusErr = 50030 THEN 'PASS' ELSE 'FAIL' END,
    N'MutateQtyErr=50030, MutateStatusErr=50030',
    CONCAT(N'MutateQtyErr=', ISNULL(CAST(@MutateQtyErr AS NVARCHAR(20)), N'NULL'),
           N', MutateStatusErr=', ISNULL(CAST(@MutateStatusErr AS NVARCHAR(20)), N'NULL'))
);

-------------------------------------------------------------------------------
-- T04.13: Inactive Target Warehouse Rejected & Full Ledger Reconciliation (D08, D09, D12)
-------------------------------------------------------------------------------
DECLARE @InactWhRetBlk BIT = 0;
BEGIN TRY
    INSERT INTO dbo.Iadeler (SiparisID, SiparisDetayID, DepoID, IadeMiktari, IadeNedeni, IadeDurumu)
    VALUES (@O1_Active, @L5, @W3_Inactive, 1.00, N'QA04 Inactive Warehouse', 'ONAYLANDI');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    SET @InactWhRetBlk = 1;
END CATCH;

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

DECLARE @TrgDef NVARCHAR(MAX) = OBJECT_DEFINITION(OBJECT_ID(N'dbo.trg_Iadeler_StokIade'));
DECLARE @HasUpdHold BIT = CASE WHEN @TrgDef LIKE N'%UPDLOCK%' AND @TrgDef LIKE N'%HOLDLOCK%' THEN 1 ELSE 0 END;
DECLARE @HasNoLock  BIT = CASE WHEN @TrgDef LIKE N'%NOLOCK%' THEN 1 ELSE 0 END;

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T04.13',
    N'Warehouse & Ledger Hygiene',
    N'Inactive Depo return blocked; Stoklar=SUM(Miktar*Yon); trigger uses UPDLOCK+HOLDLOCK & 0 NOLOCK (2-session return race in 06_concurrency_test_instructions.md)',
    CASE WHEN @InactWhRetBlk = 1 AND @LedgerDiffs = 0 AND @HasUpdHold = 1 AND @HasNoLock = 0 THEN 'PASS' ELSE 'FAIL' END,
    N'InactWhBlk=1, LedgerDiffs=0, UpdHold=1, NoLock=0',
    CONCAT(N'InactWhBlk=', @InactWhRetBlk, N', LedgerDiffs=', @LedgerDiffs, N', UpdHold=', @HasUpdHold, N', NoLock=', @HasNoLock)
);

-------------------------------------------------------------------------------
-- T04.14: Terminal States ('REDDEDILDI', 'IPTAL') Cannot Transition to 'ONAYLANDI' or 'BEKLEMEDE' (THROW 50030, D10)
-- Uses @L5 (@PD) which has 0.00/5.00 returned so spare quota ensures only terminal guard can reject.
-------------------------------------------------------------------------------
DECLARE @PrePD14 DECIMAL(18,2) = (SELECT Miktar FROM dbo.Stoklar WHERE DepoID = @W1 AND UrunID = @PD);
DECLARE @IadeTermRej INT, @IadeTermIpt INT;

INSERT INTO dbo.Iadeler (SiparisID, SiparisDetayID, DepoID, IadeMiktari, IadeNedeni, IadeDurumu)
VALUES (@O1_Active, @L5, @W1, 1.00, N'QA04 Term Rej', 'BEKLEMEDE');
SET @IadeTermRej = SCOPE_IDENTITY();
UPDATE dbo.Iadeler SET IadeDurumu = 'REDDEDILDI' WHERE IadeID = @IadeTermRej;

INSERT INTO dbo.Iadeler (SiparisID, SiparisDetayID, DepoID, IadeMiktari, IadeNedeni, IadeDurumu)
VALUES (@O1_Active, @L5, @W1, 1.00, N'QA04 Term Ipt', 'BEKLEMEDE');
SET @IadeTermIpt = SCOPE_IDENTITY();
UPDATE dbo.Iadeler SET IadeDurumu = 'IPTAL' WHERE IadeID = @IadeTermIpt;

DECLARE @RejToAppErr INT = NULL, @RejToPendErr INT = NULL, @IptToAppErr INT = NULL, @IptToPendErr INT = NULL;

BEGIN TRY
    UPDATE dbo.Iadeler SET IadeDurumu = 'ONAYLANDI' WHERE IadeID = @IadeTermRej;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    SET @RejToAppErr = ERROR_NUMBER();
END CATCH;

BEGIN TRY
    UPDATE dbo.Iadeler SET IadeDurumu = 'BEKLEMEDE' WHERE IadeID = @IadeTermRej;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    SET @RejToPendErr = ERROR_NUMBER();
END CATCH;

BEGIN TRY
    UPDATE dbo.Iadeler SET IadeDurumu = 'ONAYLANDI' WHERE IadeID = @IadeTermIpt;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    SET @IptToAppErr = ERROR_NUMBER();
END CATCH;

BEGIN TRY
    UPDATE dbo.Iadeler SET IadeDurumu = 'BEKLEMEDE' WHERE IadeID = @IadeTermIpt;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    SET @IptToPendErr = ERROR_NUMBER();
END CATCH;

DECLARE @PostPD14 DECIMAL(18,2) = (SELECT Miktar FROM dbo.Stoklar WHERE DepoID = @W1 AND UrunID = @PD);
DECLARE @TermRejStatus VARCHAR(20) = (SELECT IadeDurumu FROM dbo.Iadeler WHERE IadeID = @IadeTermRej);
DECLARE @TermIptStatus VARCHAR(20) = (SELECT IadeDurumu FROM dbo.Iadeler WHERE IadeID = @IadeTermIpt);
DECLARE @TermMovCnt14 INT = (
    SELECT COUNT(*) FROM dbo.StokHareketleri
    WHERE ReferansTipi = 'IADE' AND ReferansID IN (@IadeTermRej, @IadeTermIpt)
);

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T04.14',
    N'Terminal State Guard',
    N'Transitions from REDDEDILDI or IPTAL to ONAYLANDI or BEKLEMEDE fail with THROW 50030 and leave stock untouched',
    CASE WHEN @RejToAppErr = 50030 AND @RejToPendErr = 50030
              AND @IptToAppErr = 50030 AND @IptToPendErr = 50030
              AND @TermRejStatus = 'REDDEDILDI' AND @TermIptStatus = 'IPTAL'
              AND @PostPD14 = @PrePD14 AND @TermMovCnt14 = 0
         THEN 'PASS' ELSE 'FAIL' END,
    N'All 4 Err=50030, Statuses preserved, PD_Delta=0, MovCnt=0',
    CONCAT(N'Rej->Onay=', ISNULL(CAST(@RejToAppErr AS NVARCHAR(10)), N'NULL'),
           N', Rej->Bek=', ISNULL(CAST(@RejToPendErr AS NVARCHAR(10)), N'NULL'),
           N', Ipt->Onay=', ISNULL(CAST(@IptToAppErr AS NVARCHAR(10)), N'NULL'),
           N', Ipt->Bek=', ISNULL(CAST(@IptToPendErr AS NVARCHAR(10)), N'NULL'),
           N', St=', ISNULL(@TermRejStatus, N'?'), N'/', ISNULL(@TermIptStatus, N'?'),
           N', PD_Delta=', (@PostPD14 - @PrePD14), N', MovCnt=', @TermMovCnt14)
);

-------------------------------------------------------------------------------
-- T04.15: Zero-Row DML Safe Handling (0-Row INSERT & 0-Row UPDATE) + Final Ledger Check
-------------------------------------------------------------------------------
DECLARE @PreMovTotal15 INT = (SELECT COUNT(*) FROM dbo.StokHareketleri);
DECLARE @ZeroInsErr15 NVARCHAR(300) = NULL, @ZeroUpdErr15 NVARCHAR(300) = NULL;
DECLARE @ZeroInsRows15 INT = -1, @ZeroUpdRows15 INT = -1;

BEGIN TRY
    INSERT INTO dbo.Iadeler (SiparisID, SiparisDetayID, DepoID, IadeMiktari, IadeNedeni, IadeDurumu)
    SELECT @O1_Active, @L5, @W1, 1.00, N'QA04 ZeroRowInsert', 'ONAYLANDI'
    WHERE 1 = 0;
    SET @ZeroInsRows15 = @@ROWCOUNT;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    SET @ZeroInsErr15 = ERROR_MESSAGE();
END CATCH;

BEGIN TRY
    UPDATE dbo.Iadeler
    SET IadeDurumu = 'ONAYLANDI'
    WHERE IadeID = -999999;
    SET @ZeroUpdRows15 = @@ROWCOUNT;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    SET @ZeroUpdErr15 = ERROR_MESSAGE();
END CATCH;

DECLARE @PostMovTotal15 INT = (SELECT COUNT(*) FROM dbo.StokHareketleri);
DECLARE @LedgerDiffs15 INT;
;WITH LedgerAgg15 AS (
    SELECT DepoID, UrunID, SUM(Miktar * CAST(Yon AS DECIMAL(18,2))) AS NetHareket
    FROM dbo.StokHareketleri
    GROUP BY DepoID, UrunID
)
SELECT @LedgerDiffs15 = COUNT(*)
FROM dbo.Stoklar s
FULL OUTER JOIN LedgerAgg15 h ON s.DepoID = h.DepoID AND s.UrunID = h.UrunID
WHERE s.DepoID IS NULL OR ISNULL(s.Miktar, -1.00) <> ISNULL(h.NetHareket, 0.00);

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T04.15',
    N'Empty Set DML',
    N'0-row INSERT and 0-row UPDATE on Iadeler execute cleanly with 0 movements and 0 ledger diffs',
    CASE WHEN @ZeroInsErr15 IS NULL AND @ZeroUpdErr15 IS NULL
              AND @ZeroInsRows15 = 0 AND @ZeroUpdRows15 = 0
              AND @PostMovTotal15 = @PreMovTotal15 AND @LedgerDiffs15 = 0 AND @@TRANCOUNT = 0
         THEN 'PASS' ELSE 'FAIL' END,
    N'Err=NONE, Rows=0/0, MovDelta=0, LedgerDiffs=0',
    CONCAT(N'InsErr=', ISNULL(@ZeroInsErr15, N'NONE'), N' (Rows=', @ZeroInsRows15,
           N'), UpdErr=', ISNULL(@ZeroUpdErr15, N'NONE'), N' (Rows=', @ZeroUpdRows15,
           N'), MovDelta=', (@PostMovTotal15 - @PreMovTotal15), N', LedgerDiffs=', @LedgerDiffs15)
);

-------------------------------------------------------------------------------
-- Post-Test Cleanup
-------------------------------------------------------------------------------
DELETE sh FROM dbo.StokHareketleri sh INNER JOIN dbo.Depolar d ON sh.DepoID = d.DepoID WHERE d.DepoKodu LIKE N'QA04_%';
DELETE fg FROM dbo.FiyatGecmisi fg INNER JOIN dbo.Urunler u ON fg.UrunID = u.UrunID WHERE u.StokKodu LIKE N'QA04_%';
DELETE i  FROM dbo.Iadeler i INNER JOIN dbo.Siparisler s ON i.SiparisID = s.SiparisID INNER JOIN dbo.Musteriler m ON s.MusteriID = m.MusteriID WHERE m.MusteriKodu LIKE N'QA04_%';
DELETE k  FROM dbo.Kargolar k INNER JOIN dbo.Siparisler s ON k.SiparisID = s.SiparisID INNER JOIN dbo.Musteriler m ON s.MusteriID = m.MusteriID WHERE m.MusteriKodu LIKE N'QA04_%';
DELETE o  FROM dbo.Odemeler o INNER JOIN dbo.Siparisler s ON o.SiparisID = s.SiparisID INNER JOIN dbo.Musteriler m ON s.MusteriID = m.MusteriID WHERE m.MusteriKodu LIKE N'QA04_%';
DELETE sd FROM dbo.SiparisDetaylari sd INNER JOIN dbo.Siparisler s ON sd.SiparisID = s.SiparisID INNER JOIN dbo.Musteriler m ON s.MusteriID = m.MusteriID WHERE m.MusteriKodu LIKE N'QA04_%';
DELETE s  FROM dbo.Siparisler s INNER JOIN dbo.Musteriler m ON s.MusteriID = m.MusteriID WHERE m.MusteriKodu LIKE N'QA04_%';
DELETE st FROM dbo.Stoklar st INNER JOIN dbo.Depolar d ON st.DepoID = d.DepoID WHERE d.DepoKodu LIKE N'QA04_%';
DELETE FROM dbo.Urunler WHERE StokKodu LIKE N'QA04_%';
DELETE FROM dbo.Markalar WHERE MarkaKodu LIKE N'QA04_%';
DELETE FROM dbo.Kategoriler WHERE KategoriKodu LIKE N'QA04_%';
DELETE ma FROM dbo.MusteriAdresleri ma INNER JOIN dbo.Musteriler m ON ma.MusteriID = m.MusteriID WHERE m.MusteriKodu LIKE N'QA04_%';
DELETE FROM dbo.Musteriler WHERE MusteriKodu LIKE N'QA04_%';
DELETE FROM dbo.Calisanlar WHERE SicilNo LIKE N'QA04_%';
DELETE FROM dbo.Departmanlar WHERE DepartmanKodu LIKE N'QA04_%';
DELETE FROM dbo.Depolar WHERE DepoKodu LIKE N'QA04_%';
DELETE FROM dbo.Sehirler WHERE SehirAdi LIKE N'QA04_%';
DELETE FROM dbo.Ulkeler WHERE UlkeAdi LIKE N'QA04_%';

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
    SELECT @FailMsg = LEFT(CONCAT(N'04_return_trigger_tests.sql FAILED (', @FailedCount, N' test(s)): ',
                                  STRING_AGG(CAST(CONCAT(TestID, N' [', Actual, N']') AS NVARCHAR(MAX)), N' | ')), 1950)
    FROM #TestResults
    WHERE Status = 'FAIL';
    THROW 59000, @FailMsg, 1;
END;
PRINT N'04_return_trigger_tests.sql: ALL ASSERTIONS PASSED.';
