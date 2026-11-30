/*
===============================================================================
  05_reporting_reconciliation.sql
  Purpose : Phase 5 Independent Reporting Ground-Truth & Reconciliation Suite
            for sql/05_query.sql
  Contract: docs/DECISIONS.md (D13-D20), docs/DATA_DICTIONARY.md (4.4), R16-R22
  Safety  : Part A (T05.01-T05.07) is 100% Read-Only against live seeded data
            and emits Expected Control Result Sets to diff against 05_query.sql.
            Part B (T05.08) executes adversarial edge-case fixtures inside an
            isolated transaction that ALWAYS rolls back.
===============================================================================
*/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET NOCOUNT ON;
SET XACT_ABORT OFF;

IF OBJECT_ID('tempdb..#TestResults') IS NOT NULL DROP TABLE #TestResults;
IF OBJECT_ID('tempdb..#CatRootMap') IS NOT NULL DROP TABLE #CatRootMap;
IF OBJECT_ID('tempdb..#Cal12Months') IS NOT NULL DROP TABLE #Cal12Months;
IF OBJECT_ID('tempdb..#ControlGrain') IS NOT NULL DROP TABLE #ControlGrain;
IF OBJECT_ID('tempdb..#TopProdControl') IS NOT NULL DROP TABLE #TopProdControl;
IF OBJECT_ID('tempdb..#EmpRankControl') IS NOT NULL DROP TABLE #EmpRankControl;
IF OBJECT_ID('tempdb..#UnifiedReportControl') IS NOT NULL DROP TABLE #UnifiedReportControl;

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
-- PART A: Independent Control Totals on Current Database (Read-Only)
-------------------------------------------------------------------------------
DECLARE @RefTarih DATETIME2(7) = DATEADD(HOUR, 3, SYSUTCDATETIME());
DECLARE @WinStart DATETIME2(7) = DATEADD(MONTH, -11, DATEFROMPARTS(YEAR(@RefTarih), MONTH(@RefTarih), 1));
DECLARE @WinEnd   DATETIME2(7) = DATEADD(MONTH, 1, DATEFROMPARTS(YEAR(@RefTarih), MONTH(@RefTarih), 1));

-- A1. Recursive Category Root Map (D15, R21)
CREATE TABLE #CatRootMap
(
    KategoriID      INT           NOT NULL PRIMARY KEY,
    KategoriAdi     NVARCHAR(100) NOT NULL,
    AnaKategoriID   INT           NOT NULL,
    AnaKategoriAdi  NVARCHAR(100) NOT NULL,
    Depth           INT           NOT NULL
);

;WITH CatHierarchy AS (
    SELECT
        k.KategoriID,
        k.KategoriAdi,
        k.KategoriID  AS AnaKategoriID,
        k.KategoriAdi AS AnaKategoriAdi,
        1             AS Depth
    FROM dbo.Kategoriler k
    WHERE k.UstKategoriID IS NULL
    UNION ALL
    SELECT
        c.KategoriID,
        c.KategoriAdi,
        ch.AnaKategoriID,
        ch.AnaKategoriAdi,
        ch.Depth + 1
    FROM dbo.Kategoriler c
    INNER JOIN CatHierarchy ch ON c.UstKategoriID = ch.KategoriID
    WHERE ch.Depth < 100
)
INSERT INTO #CatRootMap (KategoriID, KategoriAdi, AnaKategoriID, AnaKategoriAdi, Depth)
SELECT KategoriID, KategoriAdi, AnaKategoriID, AnaKategoriAdi, Depth
FROM CatHierarchy
OPTION (MAXRECURSION 100);

DECLARE @TotalCats INT = (SELECT COUNT(*) FROM dbo.Kategoriler);
DECLARE @MappedCats INT = (SELECT COUNT(*) FROM #CatRootMap);

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T05.01',
    N'Recursive Category Map',
    N'Every row in Kategoriler rolls up to a root AnaKategoriID without cycles or unmapped nodes',
    CASE WHEN @TotalCats > 0 AND @MappedCats = @TotalCats THEN 'PASS' ELSE 'FAIL' END,
    CONCAT(N'Mapped=', @TotalCats),
    CONCAT(N'Total=', @TotalCats, N', Mapped=', @MappedCats)
);

-- A2. 12-Month Calendar Grid (D16)
CREATE TABLE #Cal12Months
(
    AyBaslangic DATE    NOT NULL PRIMARY KEY,
    Yil         INT     NOT NULL,
    Ay          INT     NOT NULL,
    YilAy       CHAR(7) NOT NULL
);

;WITH Nums AS (
    SELECT 0 AS n
    UNION ALL
    SELECT n + 1 FROM Nums WHERE n < 11
)
INSERT INTO #Cal12Months (AyBaslangic, Yil, Ay, YilAy)
SELECT
    DATEADD(MONTH, n, CAST(@WinStart AS DATE)),
    YEAR(DATEADD(MONTH, n, @WinStart)),
    MONTH(DATEADD(MONTH, n, @WinStart)),
    CONCAT(YEAR(DATEADD(MONTH, n, @WinStart)), '-', RIGHT('00' + CAST(MONTH(DATEADD(MONTH, n, @WinStart)) AS VARCHAR(2)), 2))
FROM Nums;

-- A3. Native-Grain Global Ground Truths (Anti-Fan-Out Reference) (D17)
DECLARE
    @Global_BrutCiro        DECIMAL(19,4) = 0,
    @Global_Indirim         DECIMAL(19,4) = 0,
    @Global_IadeNet         DECIMAL(19,4) = 0,
    @Global_NetCiro         DECIMAL(19,4) = 0,
    @Global_UnpaidCnt       INT           = 0,
    @Global_UnpaidAmt       DECIMAL(19,4) = 0,
    @Global_UnshippedCnt    INT           = 0,
    @Global_UnshippedAmt    DECIMAL(19,4) = 0;

SELECT
    @Global_BrutCiro = ISNULL(SUM(CAST(ROUND(sd.Miktar * sd.BirimFiyat, 4) AS DECIMAL(19,4))), 0.0000),
    @Global_Indirim  = ISNULL(SUM(sd.IndirimTutari), 0.0000)
FROM dbo.Siparisler s
INNER JOIN dbo.SiparisDetaylari sd ON s.SiparisID = sd.SiparisID
WHERE s.SiparisDurumu <> 'IPTAL'
  AND s.SiparisTarihi >= @WinStart
  AND s.SiparisTarihi <  @WinEnd;

;WITH GlobalRetAgg AS (
    SELECT
        i.SiparisDetayID,
        CAST(ROUND(SUM(i.IadeMiktari) * sd.BirimFiyat, 4) AS DECIMAL(19,4)) AS BrutIade,
        sd.IndirimOrani
    FROM dbo.Iadeler i
    INNER JOIN dbo.SiparisDetaylari sd ON i.SiparisDetayID = sd.SiparisDetayID
    INNER JOIN dbo.Siparisler s ON sd.SiparisID = s.SiparisID
    WHERE i.IadeDurumu = 'ONAYLANDI'
      AND s.SiparisDurumu <> 'IPTAL'
      AND s.SiparisTarihi >= @WinStart
      AND s.SiparisTarihi <  @WinEnd
    GROUP BY i.SiparisDetayID, sd.BirimFiyat, sd.IndirimOrani
),
GlobalRetInd AS (
    SELECT
        BrutIade,
        CAST(ROUND(BrutIade * IndirimOrani / 100.00, 4) AS DECIMAL(19,4)) AS IndIade
    FROM GlobalRetAgg
)
SELECT
    @Global_IadeNet = ISNULL(SUM(BrutIade - IndIade), 0.0000)
FROM GlobalRetInd;

SET @Global_NetCiro = @Global_BrutCiro - @Global_Indirim - @Global_IadeNet;

;WITH OrderPay AS (
    SELECT SiparisID, SUM(CASE WHEN OdemeDurumu = 'BASARILI' THEN OdemeTutari ELSE 0.0000 END) AS PaidAmt
    FROM dbo.Odemeler
    GROUP BY SiparisID
),
OrderShip AS (
    SELECT SiparisID, MAX(CASE WHEN KargoDurumu IN ('KARGOLANDI', 'TESLIM_EDILDI') THEN 1 ELSE 0 END) AS IsShipped
    FROM dbo.Kargolar
    GROUP BY SiparisID
)
SELECT
    @Global_UnpaidCnt    = ISNULL(SUM(CASE WHEN ISNULL(op.PaidAmt, 0.0000) < s.GenelToplam THEN 1 ELSE 0 END), 0),
    @Global_UnpaidAmt    = ISNULL(SUM(CASE WHEN s.GenelToplam > ISNULL(op.PaidAmt, 0.0000) THEN s.GenelToplam - ISNULL(op.PaidAmt, 0.0000) ELSE 0.0000 END), 0.0000),
    @Global_UnshippedCnt = ISNULL(SUM(CASE WHEN ISNULL(os.IsShipped, 0) = 0 THEN 1 ELSE 0 END), 0),
    @Global_UnshippedAmt = ISNULL(SUM(CASE WHEN ISNULL(os.IsShipped, 0) = 0 THEN s.GenelToplam ELSE 0.0000 END), 0.0000)
FROM dbo.Siparisler s
LEFT JOIN OrderPay op  ON s.SiparisID = op.SiparisID
LEFT JOIN OrderShip os ON s.SiparisID = os.SiparisID
WHERE s.SiparisDurumu <> 'IPTAL'
  AND s.SiparisTarihi >= @WinStart
  AND s.SiparisTarihi <  @WinEnd;

-- A4. Independent Grain Control Table (AnaKategori x Sehir x TakvimAyi)
CREATE TABLE #ControlGrain
(
    AnaKategoriID               INT           NOT NULL,
    AnaKategoriAdi              NVARCHAR(100) NOT NULL,
    SehirID                     INT           NOT NULL,
    SehirAdi                    NVARCHAR(100) NOT NULL,
    YilAy                       CHAR(7)       NOT NULL,
    BrutCiro                    DECIMAL(19,4) NOT NULL,
    IndirimTutari               DECIMAL(19,4) NOT NULL,
    IadeTutari                  DECIMAL(19,4) NOT NULL,
    NetCiro                     DECIMAL(19,4) NOT NULL,
    OncekiAyNetCiro             DECIMAL(19,4) NULL,
    MoMNetCiroDegisimYuzdesi    DECIMAL(19,2) NULL,
    TekilMusteriSayisi          INT           NOT NULL,
    SiparisSayisi               INT           NOT NULL,
    OrtalamaSepetTutari         DECIMAL(19,4) NULL,
    OdenmemisSiparisSayisi      INT           NOT NULL,
    OdenmemisSiparisTutari      DECIMAL(19,4) NOT NULL,
    KargolanmamisSiparisSayisi  INT           NOT NULL,
    KargolanmamisSiparisTutari  DECIMAL(19,4) NOT NULL
);

;WITH ApprovedReturnsAgg AS (
    SELECT
        i.SiparisDetayID,
        CAST(ROUND(SUM(i.IadeMiktari) * sd.BirimFiyat, 4) AS DECIMAL(19,4)) AS BrutIade,
        sd.IndirimOrani
    FROM dbo.Iadeler i
    INNER JOIN dbo.SiparisDetaylari sd ON i.SiparisDetayID = sd.SiparisDetayID
    WHERE i.IadeDurumu = 'ONAYLANDI'
    GROUP BY i.SiparisDetayID, sd.BirimFiyat, sd.IndirimOrani
),
ApprovedReturnsInd AS (
    SELECT
        SiparisDetayID,
        BrutIade,
        CAST(ROUND(BrutIade * IndirimOrani / 100.00, 4) AS DECIMAL(19,4)) AS IndIade
    FROM ApprovedReturnsAgg
),
ApprovedReturnsByDetail AS (
    SELECT
        SiparisDetayID,
        BrutIade - IndIade AS ReturnNetAmt
    FROM ApprovedReturnsInd
),
PayByOrder AS (
    SELECT
        SiparisID,
        CAST(ISNULL(SUM(CASE WHEN OdemeDurumu = 'BASARILI' THEN OdemeTutari ELSE 0.0000 END), 0.0000) AS DECIMAL(19,4)) AS PaidAmt
    FROM dbo.Odemeler
    GROUP BY SiparisID
),
ShipByOrder AS (
    SELECT SiparisID, MAX(CASE WHEN KargoDurumu IN ('KARGOLANDI', 'TESLIM_EDILDI') THEN 1 ELSE 0 END) AS IsShipped
    FROM dbo.Kargolar
    GROUP BY SiparisID
),
OrderCatSlice AS (
    SELECT
        s.SiparisID,
        s.MusteriID,
        s.GenelToplam,
        ma.SehirID,
        sh.SehirAdi,
        crm.AnaKategoriID,
        crm.AnaKategoriAdi,
        DATEFROMPARTS(YEAR(s.SiparisTarihi), MONTH(s.SiparisTarihi), 1) AS AyBaslangic,
        SUM(sd.SatirBrutTutar) AS CatBrut,
        SUM(sd.IndirimTutari)  AS CatIndirim,
        SUM(ISNULL(ret.ReturnNetAmt, 0.0000)) AS CatIade,
        SUM(sd.SatirToplami)   AS CatSatirToplami
    FROM dbo.Siparisler s
    INNER JOIN dbo.MusteriAdresleri ma ON s.MusteriID = ma.MusteriID AND s.AdresID = ma.AdresID
    INNER JOIN dbo.Sehirler sh ON ma.SehirID = sh.SehirID
    INNER JOIN dbo.SiparisDetaylari sd ON s.SiparisID = sd.SiparisID
    INNER JOIN dbo.Urunler u ON sd.UrunID = u.UrunID
    INNER JOIN #CatRootMap crm ON u.KategoriID = crm.KategoriID
    LEFT JOIN ApprovedReturnsByDetail ret ON sd.SiparisDetayID = ret.SiparisDetayID
    WHERE s.SiparisDurumu <> 'IPTAL'
      AND s.SiparisTarihi >= @WinStart
      AND s.SiparisTarihi <  @WinEnd
    GROUP BY
        s.SiparisID, s.MusteriID, s.GenelToplam,
        ma.SehirID, sh.SehirAdi,
        crm.AnaKategoriID, crm.AnaKategoriAdi,
        DATEFROMPARTS(YEAR(s.SiparisTarihi), MONTH(s.SiparisTarihi), 1)
),
ActiveDimPairs AS (
    SELECT DISTINCT AnaKategoriID, AnaKategoriAdi, SehirID, SehirAdi
    FROM OrderCatSlice
),
MonthlyAgg AS (
    SELECT
        ocs.AnaKategoriID,
        ocs.SehirID,
        ocs.AyBaslangic,
        SUM(ocs.CatBrut)    AS BrutCiro,
        SUM(ocs.CatIndirim) AS IndirimTutari,
        SUM(ocs.CatIade)    AS IadeTutari,
        SUM(ocs.CatBrut - ocs.CatIndirim - ocs.CatIade) AS NetCiro,
        COUNT(DISTINCT ocs.MusteriID) AS TekilMusteriSayisi,
        COUNT(DISTINCT ocs.SiparisID) AS SiparisSayisi,
        SUM(CASE WHEN ISNULL(po.PaidAmt, 0.0000) < ocs.GenelToplam THEN 1 ELSE 0 END) AS OdenmemisSiparisSayisi,
        SUM(CASE WHEN ocs.GenelToplam > ISNULL(po.PaidAmt, 0.0000)
                 THEN ISNULL(CAST(ROUND(((ocs.GenelToplam - ISNULL(po.PaidAmt, 0.0000)) * CAST(ocs.CatSatirToplami AS DECIMAL(19,4))) / NULLIF(ocs.GenelToplam, 0.0000), 4) AS DECIMAL(19,4)), 0.0000)
                 ELSE 0.0000 END) AS OdenmemisSiparisTutari,
        SUM(CASE WHEN ISNULL(so.IsShipped, 0) = 0 THEN 1 ELSE 0 END) AS KargolanmamisSiparisSayisi,
        SUM(CASE WHEN ISNULL(so.IsShipped, 0) = 0
                 THEN ISNULL(CAST(ROUND((ocs.GenelToplam * CAST(ocs.CatSatirToplami AS DECIMAL(19,4))) / NULLIF(ocs.GenelToplam, 0.0000), 4) AS DECIMAL(19,4)), 0.0000)
                 ELSE 0.0000 END) AS KargolanmamisSiparisTutari
    FROM OrderCatSlice ocs
    LEFT JOIN PayByOrder po ON ocs.SiparisID = po.SiparisID
    LEFT JOIN ShipByOrder so ON ocs.SiparisID = so.SiparisID
    GROUP BY ocs.AnaKategoriID, ocs.SehirID, ocs.AyBaslangic
),
GridWithLag AS (
    SELECT
        dp.AnaKategoriID,
        dp.AnaKategoriAdi,
        dp.SehirID,
        dp.SehirAdi,
        cal.YilAy,
        ISNULL(ma.BrutCiro, 0.0000) AS BrutCiro,
        ISNULL(ma.IndirimTutari, 0.0000) AS IndirimTutari,
        ISNULL(ma.IadeTutari, 0.0000) AS IadeTutari,
        ISNULL(ma.NetCiro, 0.0000) AS NetCiro,
        LAG(ISNULL(ma.NetCiro, 0.0000), 1) OVER (PARTITION BY dp.AnaKategoriID, dp.SehirID ORDER BY cal.YilAy) AS OncekiAyNetCiro,
        ISNULL(ma.TekilMusteriSayisi, 0) AS TekilMusteriSayisi,
        ISNULL(ma.SiparisSayisi, 0) AS SiparisSayisi,
        CASE WHEN ISNULL(ma.SiparisSayisi, 0) > 0
             THEN CAST(ROUND(ISNULL(ma.NetCiro, 0.0000) / ma.SiparisSayisi, 4) AS DECIMAL(19,4))
             ELSE NULL END AS OrtalamaSepetTutari,
        ISNULL(ma.OdenmemisSiparisSayisi, 0) AS OdenmemisSiparisSayisi,
        ISNULL(ma.OdenmemisSiparisTutari, 0.0000) AS OdenmemisSiparisTutari,
        ISNULL(ma.KargolanmamisSiparisSayisi, 0) AS KargolanmamisSiparisSayisi,
        ISNULL(ma.KargolanmamisSiparisTutari, 0.0000) AS KargolanmamisSiparisTutari
    FROM ActiveDimPairs dp
    CROSS JOIN #Cal12Months cal
    LEFT JOIN MonthlyAgg ma
        ON ma.AnaKategoriID = dp.AnaKategoriID
       AND ma.SehirID = dp.SehirID
       AND ma.AyBaslangic = cal.AyBaslangic
)
INSERT INTO #ControlGrain
SELECT
    AnaKategoriID, AnaKategoriAdi, SehirID, SehirAdi, YilAy,
    BrutCiro, IndirimTutari, IadeTutari, NetCiro,
    OncekiAyNetCiro,
    CASE WHEN OncekiAyNetCiro IS NULL OR OncekiAyNetCiro = 0.0000 THEN NULL
         ELSE CAST(ROUND(((NetCiro - OncekiAyNetCiro) / OncekiAyNetCiro) * 100.0, 2) AS DECIMAL(19,2))
    END AS MoMNetCiroDegisimYuzdesi,
    TekilMusteriSayisi, SiparisSayisi, OrtalamaSepetTutari,
    OdenmemisSiparisSayisi, OdenmemisSiparisTutari,
    KargolanmamisSiparisSayisi, KargolanmamisSiparisTutari
FROM GridWithLag;

-- T05.02: 12-Month Calendar Completeness Check
DECLARE @GridRows INT = (SELECT COUNT(*) FROM #ControlGrain);
DECLARE @PairMonthCheck INT = (
    SELECT COUNT(*)
    FROM (
        SELECT AnaKategoriID, SehirID, COUNT(*) AS Cnt
        FROM #ControlGrain
        GROUP BY AnaKategoriID, SehirID
        HAVING COUNT(*) <> 12
    ) x
);

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T05.02',
    N'12-Month Calendar Grid',
    N'Every active (AnaKategori x Sehir) pair has exactly 12 contiguous months for LAG continuity',
    CASE WHEN @GridRows > 0 AND @PairMonthCheck = 0 THEN 'PASS' ELSE 'FAIL' END,
    N'GridRows > 0, Non12Pairs = 0',
    CONCAT(N'GridRows=', @GridRows, N', Non12Pairs=', @PairMonthCheck)
);

-- T05.03: Gross / Discount / Return / Net Revenue Exact Reconciliation (D17, R17)
DECLARE
    @Grid_Brut    DECIMAL(19,4),
    @Grid_Indirim DECIMAL(19,4),
    @Grid_Iade    DECIMAL(19,4),
    @Grid_Net     DECIMAL(19,4),
    @InvalidCells INT;

SELECT
    @Grid_Brut    = ISNULL(SUM(BrutCiro), 0.0000),
    @Grid_Indirim = ISNULL(SUM(IndirimTutari), 0.0000),
    @Grid_Iade    = ISNULL(SUM(IadeTutari), 0.0000),
    @Grid_Net     = ISNULL(SUM(NetCiro), 0.0000),
    @InvalidCells = ISNULL(SUM(CASE WHEN NetCiro < 0.0000 OR NetCiro > BrutCiro THEN 1 ELSE 0 END), 0)
FROM #ControlGrain;

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T05.03',
    N'Revenue Reconciliation',
    N'Control grain Brut/Indirim/Iade/Net sums match native-table totals to 0.0000 TRY and 0 <= Net <= Brut',
    CASE WHEN @Grid_Brut = @Global_BrutCiro AND @Grid_Indirim = @Global_Indirim
              AND @Grid_Iade = @Global_IadeNet AND @Grid_Net = @Global_NetCiro AND @InvalidCells = 0
         THEN 'PASS' ELSE 'FAIL' END,
    CONCAT(N'Brut=', @Global_BrutCiro, N', Ind=', @Global_Indirim, N', Iade=', @Global_IadeNet, N', Net=', @Global_NetCiro),
    CONCAT(N'Brut=', @Grid_Brut, N', Ind=', @Grid_Indirim, N', Iade=', @Grid_Iade, N', Net=', @Grid_Net, N', InvalidCells=', @InvalidCells)
);

-- T05.04: LAG MoM % Safe Divide-by-Zero Check (D16, R18)
DECLARE @ZeroPriorRows INT = (SELECT COUNT(*) FROM #ControlGrain WHERE OncekiAyNetCiro = 0.0000 OR OncekiAyNetCiro IS NULL);
DECLARE @BadMoMRows INT = (
    SELECT COUNT(*) FROM #ControlGrain
    WHERE (OncekiAyNetCiro = 0.0000 OR OncekiAyNetCiro IS NULL) AND MoMNetCiroDegisimYuzdesi IS NOT NULL
);

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T05.04',
    N'LAG Zero Protection',
    N'Rows with zero or NULL prior-month NetCiro emit NULL MoM % without divide-by-zero error',
    CASE WHEN @BadMoMRows = 0 THEN 'PASS' ELSE 'FAIL' END,
    N'BadMoMRows=0',
    CONCAT(N'ZeroOrNullPriorRows=', @ZeroPriorRows, N', BadMoMRows=', @BadMoMRows)
);

-- T05.05: Top Product per Main Category Control (D15, R19)
CREATE TABLE #TopProdControl
(
    AnaKategoriID   INT           NOT NULL PRIMARY KEY,
    AnaKategoriAdi  NVARCHAR(100) NOT NULL,
    TopUrunID       INT           NOT NULL,
    TopStokKodu     NVARCHAR(50)  NOT NULL,
    TopUrunAdi      NVARCHAR(200) NOT NULL,
    UrunNetCiro     DECIMAL(19,4) NOT NULL,
    UrunNetMiktar   DECIMAL(18,2) NOT NULL
);

;WITH ApprovedRetAgg AS (
    SELECT
        i.SiparisDetayID,
        SUM(i.IadeMiktari) AS RetQty,
        CAST(ROUND(SUM(i.IadeMiktari) * sd.BirimFiyat, 4) AS DECIMAL(19,4)) AS BrutIade,
        sd.IndirimOrani
    FROM dbo.Iadeler i
    INNER JOIN dbo.SiparisDetaylari sd ON i.SiparisDetayID = sd.SiparisDetayID
    WHERE i.IadeDurumu = 'ONAYLANDI'
    GROUP BY i.SiparisDetayID, sd.BirimFiyat, sd.IndirimOrani
),
ApprovedRetInd AS (
    SELECT
        SiparisDetayID,
        RetQty,
        BrutIade,
        CAST(ROUND(BrutIade * IndirimOrani / 100.00, 4) AS DECIMAL(19,4)) AS IndIade
    FROM ApprovedRetAgg
),
ApprovedRetByDetail AS (
    SELECT
        SiparisDetayID,
        RetQty,
        BrutIade - IndIade AS RetNet
    FROM ApprovedRetInd
),
ProdByRoot AS (
    SELECT
        crm.AnaKategoriID,
        crm.AnaKategoriAdi,
        u.UrunID,
        u.StokKodu,
        u.UrunAdi,
        SUM(sd.SatirNetTutar - ISNULL(r.RetNet, 0.0000)) AS UrunNetCiro,
        SUM(sd.Miktar - ISNULL(r.RetQty, 0.00)) AS UrunNetMiktar
    FROM dbo.Siparisler s
    INNER JOIN dbo.SiparisDetaylari sd ON s.SiparisID = sd.SiparisID
    INNER JOIN dbo.Urunler u ON sd.UrunID = u.UrunID
    INNER JOIN #CatRootMap crm ON u.KategoriID = crm.KategoriID
    LEFT JOIN ApprovedRetByDetail r ON sd.SiparisDetayID = r.SiparisDetayID
    WHERE s.SiparisDurumu <> 'IPTAL'
      AND s.SiparisTarihi >= @WinStart
      AND s.SiparisTarihi <  @WinEnd
    GROUP BY crm.AnaKategoriID, crm.AnaKategoriAdi, u.UrunID, u.StokKodu, u.UrunAdi
),
Ranked AS (
    SELECT *, ROW_NUMBER() OVER (PARTITION BY AnaKategoriID ORDER BY UrunNetCiro DESC, UrunNetMiktar DESC, UrunID ASC) AS rn
    FROM ProdByRoot
)
INSERT INTO #TopProdControl
SELECT AnaKategoriID, AnaKategoriAdi, UrunID, StokKodu, UrunAdi, UrunNetCiro, UrunNetMiktar
FROM Ranked WHERE rn = 1;

DECLARE @ActiveRootCats INT = (SELECT COUNT(DISTINCT AnaKategoriID) FROM #ControlGrain WHERE SiparisSayisi > 0);
DECLARE @TopProdCats INT = (SELECT COUNT(*) FROM #TopProdControl);

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T05.05',
    N'Top Product / Root Cat',
    N'Every active main category has exactly 1 ranked top-selling product (including child-category roll-up)',
    CASE WHEN @ActiveRootCats > 0 AND @TopProdCats = @ActiveRootCats THEN 'PASS' ELSE 'FAIL' END,
    CONCAT(N'TopProdCats=', @ActiveRootCats),
    CONCAT(N'ActiveRootCats=', @ActiveRootCats, N', TopProdCats=', @TopProdCats)
);

-- T05.06: Unpaid, Unshipped & Anti-Fan-Out Basket/Customer Checks (D13, D14, D17, R20)
DECLARE
    @Grid_UnpaidAmt    DECIMAL(19,4),
    @Grid_UnshippedAmt DECIMAL(19,4),
    @BadCustBasket     INT;

SELECT
    @Grid_UnpaidAmt    = ISNULL(SUM(OdenmemisSiparisTutari), 0.0000),
    @Grid_UnshippedAmt = ISNULL(SUM(KargolanmamisSiparisTutari), 0.0000),
    @BadCustBasket     = ISNULL(SUM(CASE
        WHEN TekilMusteriSayisi > SiparisSayisi THEN 1
        WHEN SiparisSayisi = 0 AND OrtalamaSepetTutari IS NOT NULL THEN 1
        WHEN SiparisSayisi > 0 AND OrtalamaSepetTutari <> CAST(ROUND(NetCiro / SiparisSayisi, 4) AS DECIMAL(19,4)) THEN 1
        ELSE 0 END), 0)
FROM #ControlGrain;

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T05.06',
    N'Unpaid & Unshipped',
    N'Proportional unpaid/unshipped amounts reconcile to global totals (<=0.05 TRY rounding) & customer/basket invariants hold',
    CASE WHEN ABS(@Grid_UnpaidAmt - @Global_UnpaidAmt) <= 0.0500
              AND ABS(@Grid_UnshippedAmt - @Global_UnshippedAmt) <= 0.0500
              AND @BadCustBasket = 0
         THEN 'PASS' ELSE 'FAIL' END,
    CONCAT(N'GlobalUnpaid=', @Global_UnpaidAmt, N', GlobalUnship=', @Global_UnshippedAmt, N', BadCustBasket=0'),
    CONCAT(N'GridUnpaid=', @Grid_UnpaidAmt, N' (Diff=', (@Grid_UnpaidAmt - @Global_UnpaidAmt),
           N'), GridUnship=', @Grid_UnshippedAmt, N' (Diff=', (@Grid_UnshippedAmt - @Global_UnshippedAmt),
           N'), BadCustBasket=', @BadCustBasket)
);

-- T05.07: Top 3 Employees per Department + Manager Self-Join Control (D18, D19, R22)
CREATE TABLE #EmpRankControl
(
    DepartmanID     INT           NOT NULL,
    DepartmanAdi    NVARCHAR(100) NOT NULL,
    CalisanID       INT           NOT NULL,
    CalisanAdSoyad  NVARCHAR(201) NOT NULL,
    YoneticiAdSoyad NVARCHAR(201) NULL,
    CalisanNetCiro  DECIMAL(19,4) NOT NULL,
    DeptSira        INT           NOT NULL
);

;WITH ApprovedRetAgg AS (
    SELECT
        sd.SiparisID,
        i.SiparisDetayID,
        CAST(ROUND(SUM(i.IadeMiktari) * sd.BirimFiyat, 4) AS DECIMAL(19,4)) AS BrutIade,
        sd.IndirimOrani
    FROM dbo.Iadeler i
    INNER JOIN dbo.SiparisDetaylari sd ON i.SiparisDetayID = sd.SiparisDetayID
    WHERE i.IadeDurumu = 'ONAYLANDI'
    GROUP BY sd.SiparisID, i.SiparisDetayID, sd.BirimFiyat, sd.IndirimOrani
),
ApprovedRetInd AS (
    SELECT
        SiparisID,
        BrutIade,
        CAST(ROUND(BrutIade * IndirimOrani / 100.00, 4) AS DECIMAL(19,4)) AS IndIade
    FROM ApprovedRetAgg
),
ApprovedRetByOrder AS (
    SELECT
        SiparisID,
        SUM(BrutIade - IndIade) AS RetNet
    FROM ApprovedRetInd
    GROUP BY SiparisID
),
OrderNet AS (
    SELECT
        s.SiparisID,
        s.CalisanID,
        (s.AraToplam - s.ToplamIndirim - ISNULL(ar.RetNet, 0.0000)) AS OrderNetCiro
    FROM dbo.Siparisler s
    LEFT JOIN ApprovedRetByOrder ar ON s.SiparisID = ar.SiparisID
    WHERE s.SiparisDurumu <> 'IPTAL'
      AND s.SiparisTarihi >= @WinStart
      AND s.SiparisTarihi <  @WinEnd
),
EmpAgg AS (
    SELECT
        d.DepartmanID,
        d.DepartmanAdi,
        c.CalisanID,
        CAST(CONCAT(c.Ad, N' ', c.Soyad) AS NVARCHAR(201)) AS CalisanAdSoyad,
        CAST(CASE WHEN y.CalisanID IS NULL THEN NULL ELSE CONCAT(y.Ad, N' ', y.Soyad) END AS NVARCHAR(201)) AS YoneticiAdSoyad,
        SUM(o.OrderNetCiro) AS CalisanNetCiro
    FROM OrderNet o
    INNER JOIN dbo.Calisanlar c ON o.CalisanID = c.CalisanID
    INNER JOIN dbo.Departmanlar d ON c.DepartmanID = d.DepartmanID
    LEFT JOIN dbo.Calisanlar y ON c.YoneticiID = y.CalisanID
    GROUP BY d.DepartmanID, d.DepartmanAdi, c.CalisanID, c.Ad, c.Soyad, y.CalisanID, y.Ad, y.Soyad
)
INSERT INTO #EmpRankControl
SELECT
    DepartmanID, DepartmanAdi, CalisanID, CalisanAdSoyad, YoneticiAdSoyad, CalisanNetCiro,
    ROW_NUMBER() OVER (PARTITION BY DepartmanID ORDER BY CalisanNetCiro DESC, CalisanID ASC)
FROM EmpAgg;

DECLARE @AllEmpNetCiro DECIMAL(19,4) = (SELECT ISNULL(SUM(CalisanNetCiro), 0.0000) FROM #EmpRankControl);
DECLARE @Top3MaxViolation INT = (
    SELECT COUNT(*)
    FROM (
        SELECT DepartmanID, COUNT(*) AS Cnt
        FROM #EmpRankControl WHERE DeptSira <= 3
        GROUP BY DepartmanID
        HAVING COUNT(*) > 3
    ) v
);
DECLARE @SellingEmpCount INT = (
    SELECT COUNT(DISTINCT s.CalisanID)
    FROM dbo.Siparisler s
    WHERE s.SiparisDurumu <> 'IPTAL'
      AND s.SiparisTarihi >= @WinStart
      AND s.SiparisTarihi <  @WinEnd
);
DECLARE @ControlEmpCount INT = (SELECT COUNT(*) FROM #EmpRankControl);
DECLARE @BadMgrNullRule INT = (
    SELECT COUNT(*)
    FROM #EmpRankControl e
    INNER JOIN dbo.Calisanlar c ON e.CalisanID = c.CalisanID
    LEFT JOIN dbo.Calisanlar y ON c.YoneticiID = y.CalisanID
    WHERE (c.YoneticiID IS NULL AND e.YoneticiAdSoyad IS NOT NULL)
       OR (c.YoneticiID IS NOT NULL AND ISNULL(e.YoneticiAdSoyad, N'') <> CONCAT(y.Ad, N' ', y.Soyad))
);

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T05.07',
    N'Employee Dept Top 3',
    N'All-employee NetCiro matches Global_NetCiro; <= 3 per dept; LEFT JOIN sets YoneticiAdSoyad = NULL for root',
    CASE WHEN @AllEmpNetCiro = @Global_NetCiro AND @Top3MaxViolation = 0
              AND @ControlEmpCount = @SellingEmpCount AND @BadMgrNullRule = 0
         THEN 'PASS' ELSE 'FAIL' END,
    CONCAT(N'EmpNetCiro=', @Global_NetCiro, N', MaxViolation=0, EmpCnt=', @SellingEmpCount, N', BadMgrNull=0'),
    CONCAT(N'EmpNetCiro=', @AllEmpNetCiro, N', MaxViolation=', @Top3MaxViolation,
           N', EmpCnt=', @ControlEmpCount, N', BadMgrNull=', @BadMgrNullRule)
);

-------------------------------------------------------------------------------
-- PART B: Rollback-Isolated Adversarial Edge-Case Fixture Verification (T05.08)
-- Tests: 3-level subcategory, exact UTC+3 12-month boundary, zero-prior LAG,
--        2-cat x 3-payment x 2-shipment x 2-return fan-out immunity, IPTAL order,
--        D17 multi-partial-return rounding safety, multiply-first precision,
--        and root employee YoneticiAdSoyad = NULL.
-------------------------------------------------------------------------------
DECLARE @AdvPassed BIT = 0, @AdvDiag NVARCHAR(550) = N'Not run';

BEGIN TRANSACTION;
BEGIN TRY
    DECLARE @UCode CHAR(2) = 'Q5';
    IF EXISTS (SELECT 1 FROM dbo.Ulkeler WHERE UlkeKodu = 'Q5') SET @UCode = 'Z5';
    IF EXISTS (SELECT 1 FROM dbo.Ulkeler WHERE UlkeKodu = @UCode) SET @UCode = 'Y5';

    DECLARE @UId INT, @SId INT, @DepoId INT, @DeptId INT, @TopMgrId INT, @RepId INT, @EmpPrecId INT;
    DECLARE @Root1 INT, @Mid1 INT, @Leaf1 INT, @Root2 INT, @Root3 INT, @Root4 INT, @MrkId INT;
    DECLARE @ProdLeaf1 INT, @ProdRoot2 INT, @ProdRound INT, @ProdPrec1 INT, @ProdPrec2 INT;
    DECLARE @CustId INT, @CustDisc15 INT, @CustDisc0 INT, @AddrId INT, @AddrDisc15 INT, @AddrDisc0 INT;
    DECLARE @OrdOutWin INT, @OrdFanOut INT, @OrdZeroPrior INT, @OrdCancelled INT, @OrdRound INT, @OrdPrec INT;
    DECLARE @DetLeaf1 INT, @DetRoot2 INT, @DetRound INT;

    INSERT INTO dbo.Ulkeler (UlkeKodu, UlkeAdi) VALUES (@UCode, N'QA05_AdvUlke'); SET @UId = SCOPE_IDENTITY();
    INSERT INTO dbo.Sehirler (UlkeID, SehirKodu, SehirAdi) VALUES (@UId, N'95', N'QA05_AdvSehir'); SET @SId = SCOPE_IDENTITY();
    INSERT INTO dbo.Depolar (DepoKodu, DepoAdi, SehirID) VALUES (N'QA05_DEP', N'QA05_Depo', @SId); SET @DepoId = SCOPE_IDENTITY();
    INSERT INTO dbo.Departmanlar (DepartmanKodu, DepartmanAdi) VALUES (N'QA05_DPT', N'QA05_Dept'); SET @DeptId = SCOPE_IDENTITY();

    -- Top manager (YoneticiID IS NULL) + Rep + Precision-test Rep reporting to TopMgr
    INSERT INTO dbo.Calisanlar (SicilNo, Ad, Soyad, Email, DepartmanID, YoneticiID, Pozisyon)
    VALUES (N'QA05_MGR', N'QA05', N'GenelMudur', N'qa05_mgr@example.com', @DeptId, NULL, N'Mudur');
    SET @TopMgrId = SCOPE_IDENTITY();
    INSERT INTO dbo.Calisanlar (SicilNo, Ad, Soyad, Email, DepartmanID, YoneticiID, Pozisyon)
    VALUES (N'QA05_REP', N'QA05', N'SatisRep', N'qa05_rep@example.com', @DeptId, @TopMgrId, N'Uzman');
    SET @RepId = SCOPE_IDENTITY();
    INSERT INTO dbo.Calisanlar (SicilNo, Ad, Soyad, Email, DepartmanID, YoneticiID, Pozisyon)
    VALUES (N'QA05_PRC', N'QA05', N'HassasRep', N'qa05_prc@example.com', @DeptId, @TopMgrId, N'Uzman');
    SET @EmpPrecId = SCOPE_IDENTITY();

    -- 3-level Category hierarchy: Root1 -> Mid1 -> Leaf1; plus Root2, Root3, Root4
    INSERT INTO dbo.Kategoriler (UstKategoriID, KategoriKodu, KategoriAdi) VALUES (NULL, N'QA05_R1', N'QA05_Root1'); SET @Root1 = SCOPE_IDENTITY();
    INSERT INTO dbo.Kategoriler (UstKategoriID, KategoriKodu, KategoriAdi) VALUES (@Root1, N'QA05_M1', N'QA05_Mid1'); SET @Mid1 = SCOPE_IDENTITY();
    INSERT INTO dbo.Kategoriler (UstKategoriID, KategoriKodu, KategoriAdi) VALUES (@Mid1, N'QA05_L1', N'QA05_Leaf1'); SET @Leaf1 = SCOPE_IDENTITY();
    INSERT INTO dbo.Kategoriler (UstKategoriID, KategoriKodu, KategoriAdi) VALUES (NULL, N'QA05_R2', N'QA05_Root2'); SET @Root2 = SCOPE_IDENTITY();
    INSERT INTO dbo.Kategoriler (UstKategoriID, KategoriKodu, KategoriAdi) VALUES (NULL, N'QA05_R3', N'QA05_Root3'); SET @Root3 = SCOPE_IDENTITY();
    INSERT INTO dbo.Kategoriler (UstKategoriID, KategoriKodu, KategoriAdi) VALUES (NULL, N'QA05_R4', N'QA05_Root4'); SET @Root4 = SCOPE_IDENTITY();

    INSERT INTO dbo.Markalar (MarkaKodu, MarkaAdi, UlkeID) VALUES (N'QA05_MRK', N'QA05_Marka', @UId); SET @MrkId = SCOPE_IDENTITY();

    INSERT INTO dbo.Urunler (StokKodu, UrunAdi, KategoriID, MarkaID, BirimFiyat, KDVOrani)
    VALUES (N'QA05_P1', N'QA05_LeafProd', @Leaf1, @MrkId, 100.0000, 20.00); SET @ProdLeaf1 = SCOPE_IDENTITY();
    INSERT INTO dbo.Urunler (StokKodu, UrunAdi, KategoriID, MarkaID, BirimFiyat, KDVOrani)
    VALUES (N'QA05_P2', N'QA05_Root2Prod', @Root2, @MrkId, 200.0000, 20.00); SET @ProdRoot2 = SCOPE_IDENTITY();
    INSERT INTO dbo.Urunler (StokKodu, UrunAdi, KategoriID, MarkaID, BirimFiyat, KDVOrani)
    VALUES (N'QA05_P3', N'QA05_RoundProd', @Root3, @MrkId, 1.0300, 20.00); SET @ProdRound = SCOPE_IDENTITY();
    INSERT INTO dbo.Urunler (StokKodu, UrunAdi, KategoriID, MarkaID, BirimFiyat, KDVOrani)
    VALUES (N'QA05_P4', N'QA05_PrecProd1', @Root3, @MrkId, 100.0000, 20.00); SET @ProdPrec1 = SCOPE_IDENTITY();
    INSERT INTO dbo.Urunler (StokKodu, UrunAdi, KategoriID, MarkaID, BirimFiyat, KDVOrani)
    VALUES (N'QA05_P5', N'QA05_PrecProd2', @Root4, @MrkId, 200.0000, 20.00); SET @ProdPrec2 = SCOPE_IDENTITY();

    INSERT INTO dbo.Stoklar (DepoID, UrunID, Miktar)
    VALUES (@DepoId, @ProdLeaf1, 50.00), (@DepoId, @ProdRoot2, 50.00),
           (@DepoId, @ProdRound, 50.00), (@DepoId, @ProdPrec1, 50.00), (@DepoId, @ProdPrec2, 50.00);

    INSERT INTO dbo.Musteriler (MusteriKodu, MusteriTipi, Ad, Soyad, Email, IndirimOrani)
    VALUES (N'QA05_C1', 'BIREYSEL', N'QA05', N'Musteri', N'qa05_c@example.com', 10.00); SET @CustId = SCOPE_IDENTITY();
    INSERT INTO dbo.MusteriAdresleri (MusteriID, SehirID, AdresBasligi, AcikAdres)
    VALUES (@CustId, @SId, N'Ev', N'QA05 Adres'); SET @AddrId = SCOPE_IDENTITY();

    INSERT INTO dbo.Musteriler (MusteriKodu, MusteriTipi, Ad, Soyad, Email, IndirimOrani)
    VALUES (N'QA05_C2', 'BIREYSEL', N'QA05', N'Disc15', N'qa05_c2@example.com', 15.00); SET @CustDisc15 = SCOPE_IDENTITY();
    INSERT INTO dbo.MusteriAdresleri (MusteriID, SehirID, AdresBasligi, AcikAdres)
    VALUES (@CustDisc15, @SId, N'Ev', N'QA05 Adres2'); SET @AddrDisc15 = SCOPE_IDENTITY();

    INSERT INTO dbo.Musteriler (MusteriKodu, MusteriTipi, Ad, Soyad, Email, IndirimOrani)
    VALUES (N'QA05_C3', 'BIREYSEL', N'QA05', N'Disc0', N'qa05_c3@example.com', 0.00); SET @CustDisc0 = SCOPE_IDENTITY();
    INSERT INTO dbo.MusteriAdresleri (MusteriID, SehirID, AdresBasligi, AcikAdres)
    VALUES (@CustDisc0, @SId, N'Ev', N'QA05 Adres3'); SET @AddrDisc0 = SCOPE_IDENTITY();

    -- 1) Out-of-window order (1 second BEFORE @WinStart) -> MUST BE EXCLUDED
    INSERT INTO dbo.Siparisler (MusteriID, AdresID, DepoID, CalisanID, SiparisTarihi, SiparisDurumu, AraToplam, ToplamIndirim, ToplamKDV, GenelToplam)
    VALUES (@CustId, @AddrId, @DepoId, @RepId, DATEADD(SECOND, -1, @WinStart), 'ONAYLANDI', 100.0000, 10.0000, 18.0000, 108.0000);
    SET @OrdOutWin = SCOPE_IDENTITY();
    INSERT INTO dbo.SiparisDetaylari (SiparisID, UrunID, Miktar, BirimFiyat, IndirimOrani, KDVOrani)
    VALUES (@OrdOutWin, @ProdLeaf1, 1.00, 100.0000, 10.00, 20.00);

    -- 2) Exact window start boundary order in Month 0 (@WinStart): 1.00 * 100, 10% disc => Net = 90.0000
    --    (Month 1 has 0 sales; Month 2 has sales -> tests zero-prior LAG in Month 2!)
    INSERT INTO dbo.Siparisler (MusteriID, AdresID, DepoID, CalisanID, SiparisTarihi, SiparisDurumu, AraToplam, ToplamIndirim, ToplamKDV, GenelToplam)
    VALUES (@CustId, @AddrId, @DepoId, @TopMgrId, @WinStart, 'ONAYLANDI', 100.0000, 10.0000, 18.0000, 108.0000);
    SET @OrdZeroPrior = SCOPE_IDENTITY();
    INSERT INTO dbo.SiparisDetaylari (SiparisID, UrunID, Miktar, BirimFiyat, IndirimOrani, KDVOrani)
    VALUES (@OrdZeroPrior, @ProdLeaf1, 1.00, 100.0000, 10.00, 20.00);
    INSERT INTO dbo.Odemeler (SiparisID, OdemeTutari, OdemeYontemi, OdemeDurumu) VALUES (@OrdZeroPrior, 108.0000, 'NAKIT', 'BASARILI');
    INSERT INTO dbo.Kargolar (SiparisID, KargoFirmasi, KargoDurumu, GonderimTarihi) VALUES (@OrdZeroPrior, N'QA05Kargo', 'KARGOLANDI', @WinStart);

    -- 3) Fan-Out Bomb Order in Month +2: 2 root categories (Leaf1: qty=2*100=200; Root2: qty=1*200=200), 10% disc
    DECLARE @Month2Dt DATETIME2(7) = DATEADD(MONTH, 2, @WinStart);
    INSERT INTO dbo.Siparisler (MusteriID, AdresID, DepoID, CalisanID, SiparisTarihi, SiparisDurumu, AraToplam, ToplamIndirim, ToplamKDV, GenelToplam)
    VALUES (@CustId, @AddrId, @DepoId, @RepId, @Month2Dt, 'ONAYLANDI', 400.0000, 40.0000, 72.0000, 432.0000);
    SET @OrdFanOut = SCOPE_IDENTITY();
    INSERT INTO dbo.SiparisDetaylari (SiparisID, UrunID, Miktar, BirimFiyat, IndirimOrani, KDVOrani)
    VALUES (@OrdFanOut, @ProdLeaf1, 2.00, 100.0000, 10.00, 20.00);
    SET @DetLeaf1 = SCOPE_IDENTITY();
    INSERT INTO dbo.SiparisDetaylari (SiparisID, UrunID, Miktar, BirimFiyat, IndirimOrani, KDVOrani)
    VALUES (@OrdFanOut, @ProdRoot2, 1.00, 200.0000, 10.00, 20.00);
    SET @DetRoot2 = SCOPE_IDENTITY();

    INSERT INTO dbo.Odemeler (SiparisID, OdemeTutari, OdemeYontemi, OdemeDurumu)
    VALUES (@OrdFanOut, 100.0000, 'KREDI_KARTI', 'BASARILI'),
           (@OrdFanOut, 100.0000, 'HAVALE_EFT',  'BASARILI'),
           (@OrdFanOut, 232.0000, 'KREDI_KARTI', 'BASARISIZ');

    INSERT INTO dbo.Kargolar (SiparisID, KargoFirmasi, KargoDurumu)
    VALUES (@OrdFanOut, N'QA05Kargo', 'IPTAL'),
           (@OrdFanOut, N'QA05Kargo', 'HAZIRLANIYOR');

    INSERT INTO dbo.Iadeler (SiparisID, SiparisDetayID, DepoID, IadeMiktari, IadeNedeni, IadeDurumu)
    VALUES (@OrdFanOut, @DetLeaf1, @DepoId, 1.00, N'QA05 Approved half', 'ONAYLANDI'),
           (@OrdFanOut, @DetLeaf1, @DepoId, 0.50, N'QA05 Pending ignored', 'BEKLEMEDE');

    -- 4) Cancelled Order in Month +2 -> MUST BE EXCLUDED
    INSERT INTO dbo.Siparisler (MusteriID, AdresID, DepoID, CalisanID, SiparisTarihi, SiparisDurumu, AraToplam, ToplamIndirim, ToplamKDV, GenelToplam)
    VALUES (@CustId, @AddrId, @DepoId, @RepId, @Month2Dt, 'IPTAL', 500.0000, 0.0000, 100.0000, 600.0000);
    SET @OrdCancelled = SCOPE_IDENTITY();
    INSERT INTO dbo.SiparisDetaylari (SiparisID, UrunID, Miktar, BirimFiyat, IndirimOrani, KDVOrani)
    VALUES (@OrdCancelled, @ProdRoot2, 2.50, 200.0000, 0.00, 20.00);

    -- 5) Multi-partial-return rounding fixture (D17 CRITICAL-1) in Month +2 on Root3:
    --    0.03 * 1.0300 @ 15% disc -> Brut=0.0309, Ind=0.0046, Net=0.0263, KDV=0.0053, Top=0.0316
    --    3 separate approved returns of 0.01 each: SUM(IadeMiktari)=0.03 -> NetIade=0.0263 => NetCiro=0.0000 (not -0.0001!)
    INSERT INTO dbo.Siparisler (MusteriID, AdresID, DepoID, CalisanID, SiparisTarihi, SiparisDurumu, AraToplam, ToplamIndirim, ToplamKDV, GenelToplam)
    VALUES (@CustDisc15, @AddrDisc15, @DepoId, @EmpPrecId, @Month2Dt, 'ONAYLANDI', 0.0309, 0.0046, 0.0053, 0.0316);
    SET @OrdRound = SCOPE_IDENTITY();
    INSERT INTO dbo.SiparisDetaylari (SiparisID, UrunID, Miktar, BirimFiyat, IndirimOrani, KDVOrani)
    VALUES (@OrdRound, @ProdRound, 0.03, 1.0300, 15.00, 20.00);
    SET @DetRound = SCOPE_IDENTITY();
    INSERT INTO dbo.Odemeler (SiparisID, OdemeTutari, OdemeYontemi, OdemeDurumu) VALUES (@OrdRound, 0.0316, 'NAKIT', 'BASARILI');
    INSERT INTO dbo.Kargolar (SiparisID, KargoFirmasi, KargoDurumu, GonderimTarihi, TeslimTarihi)
    VALUES (@OrdRound, N'QA05Kargo', 'TESLIM_EDILDI', @Month2Dt, @Month2Dt);
    INSERT INTO dbo.Iadeler (SiparisID, SiparisDetayID, DepoID, IadeMiktari, IadeNedeni, IadeDurumu)
    VALUES (@OrdRound, @DetRound, @DepoId, 0.01, N'QA05 Round1', 'ONAYLANDI'),
           (@OrdRound, @DetRound, @DepoId, 0.01, N'QA05 Round2', 'ONAYLANDI'),
           (@OrdRound, @DetRound, @DepoId, 0.01, N'QA05 Round3', 'ONAYLANDI');

    -- 6) Multiply-before-divide proportional allocation fixture (HIGH-4) in Month +3 on Root3 (1/3) & Root4 (2/3):
    --    Root3=120.0000, Root4=240.0000, Genel=360.0000, Paid=60.0000 => Unpaid=300.0000
    --    Multiply-first: (300 * 120) / 360 = 100.0000 and (300 * 240) / 360 = 200.0000 (not 99.9999!)
    DECLARE @Month3Dt DATETIME2(7) = DATEADD(MONTH, 3, @WinStart);
    INSERT INTO dbo.Siparisler (MusteriID, AdresID, DepoID, CalisanID, SiparisTarihi, SiparisDurumu, AraToplam, ToplamIndirim, ToplamKDV, GenelToplam)
    VALUES (@CustDisc0, @AddrDisc0, @DepoId, @EmpPrecId, @Month3Dt, 'ONAYLANDI', 300.0000, 0.0000, 60.0000, 360.0000);
    SET @OrdPrec = SCOPE_IDENTITY();
    INSERT INTO dbo.SiparisDetaylari (SiparisID, UrunID, Miktar, BirimFiyat, IndirimOrani, KDVOrani)
    VALUES (@OrdPrec, @ProdPrec1, 1.00, 100.0000, 0.00, 20.00),
           (@OrdPrec, @ProdPrec2, 1.00, 200.0000, 0.00, 20.00);
    INSERT INTO dbo.Odemeler (SiparisID, OdemeTutari, OdemeYontemi, OdemeDurumu) VALUES (@OrdPrec, 60.0000, 'HAVALE_EFT', 'BASARILI');
    INSERT INTO dbo.Kargolar (SiparisID, KargoFirmasi, KargoDurumu, GonderimTarihi, TeslimTarihi)
    VALUES (@OrdPrec, N'QA05Kargo', 'TESLIM_EDILDI', @Month3Dt, @Month3Dt);

    -- Verify adversarial calculations on QA05_AdvSehir!
    DECLARE
        @Adv_R1_M2_Brut DECIMAL(19,4), @Adv_R1_M2_Net DECIMAL(19,4),
        @Adv_R1_M2_Onceki DECIMAL(19,4), @Adv_R1_M2_MoM DECIMAL(19,2),
        @Adv_R1_M2_Cust INT, @Adv_R1_M2_Unpaid DECIMAL(19,4), @Adv_R1_M2_Unship DECIMAL(19,4),
        @Adv_R1_TotalNet DECIMAL(19,4), @Adv_R2_TotalNet DECIMAL(19,4),
        @Adv_R3_M2_Iade DECIMAL(19,4), @Adv_R3_M2_Net DECIMAL(19,4),
        @Adv_R3_M3_Unpaid DECIMAL(19,4), @Adv_R4_M3_Unpaid DECIMAL(19,4),
        @Adv_MinNet DECIMAL(19,4),
        @Adv_RepNet DECIMAL(19,4), @Adv_TopMgrIncluded BIT = 0, @Adv_RepMgrOK BIT = 0, @Adv_PrecEmpNet DECIMAL(19,4);

    ;WITH AdvCat AS (
        SELECT KategoriID, KategoriID AS AnaKategoriID, 1 AS Depth FROM dbo.Kategoriler WHERE UstKategoriID IS NULL AND KategoriKodu LIKE N'QA05_%'
        UNION ALL
        SELECT c.KategoriID, ac.AnaKategoriID, ac.Depth + 1 FROM dbo.Kategoriler c INNER JOIN AdvCat ac ON c.UstKategoriID = ac.KategoriID WHERE ac.Depth < 100
    ),
    AdvRetAgg AS (
        SELECT
            i.SiparisDetayID,
            CAST(ROUND(SUM(i.IadeMiktari) * sd.BirimFiyat, 4) AS DECIMAL(19,4)) AS BrutIade,
            sd.IndirimOrani
        FROM dbo.Iadeler i
        INNER JOIN dbo.SiparisDetaylari sd ON i.SiparisDetayID = sd.SiparisDetayID
        WHERE i.IadeDurumu = 'ONAYLANDI'
        GROUP BY i.SiparisDetayID, sd.BirimFiyat, sd.IndirimOrani
    ),
    AdvRetInd AS (
        SELECT
            SiparisDetayID,
            BrutIade,
            CAST(ROUND(BrutIade * IndirimOrani / 100.00, 4) AS DECIMAL(19,4)) AS IndIade
        FROM AdvRetAgg
    ),
    AdvRet AS (
        SELECT SiparisDetayID, BrutIade - IndIade AS RetNet FROM AdvRetInd
    ),
    AdvPay AS (
        SELECT
            SiparisID,
            CAST(ISNULL(SUM(CASE WHEN OdemeDurumu = 'BASARILI' THEN OdemeTutari ELSE 0.0000 END), 0.0000) AS DECIMAL(19,4)) AS PaidAmt
        FROM dbo.Odemeler
        GROUP BY SiparisID
    ),
    AdvShip AS (
        SELECT SiparisID, MAX(CASE WHEN KargoDurumu IN ('KARGOLANDI', 'TESLIM_EDILDI') THEN 1 ELSE 0 END) AS IsShipped FROM dbo.Kargolar GROUP BY SiparisID
    ),
    AdvSlice AS (
        SELECT
            s.SiparisID, s.MusteriID, s.GenelToplam, ac.AnaKategoriID,
            DATEFROMPARTS(YEAR(s.SiparisTarihi), MONTH(s.SiparisTarihi), 1) AS AyBas,
            SUM(sd.SatirBrutTutar) AS Brut, SUM(sd.IndirimTutari) AS Ind,
            SUM(ISNULL(ar.RetNet, 0.0000)) AS Iade, SUM(sd.SatirToplami) AS SatirTop
        FROM dbo.Siparisler s
        INNER JOIN dbo.MusteriAdresleri ma ON s.MusteriID = ma.MusteriID AND s.AdresID = ma.AdresID
        INNER JOIN dbo.SiparisDetaylari sd ON s.SiparisID = sd.SiparisID
        INNER JOIN dbo.Urunler u ON sd.UrunID = u.UrunID
        INNER JOIN AdvCat ac ON u.KategoriID = ac.KategoriID
        LEFT JOIN AdvRet ar ON sd.SiparisDetayID = ar.SiparisDetayID
        WHERE ma.SehirID = @SId AND s.SiparisDurumu <> 'IPTAL' AND s.SiparisTarihi >= @WinStart AND s.SiparisTarihi < @WinEnd
        GROUP BY s.SiparisID, s.MusteriID, s.GenelToplam, ac.AnaKategoriID, DATEFROMPARTS(YEAR(s.SiparisTarihi), MONTH(s.SiparisTarihi), 1)
    ),
    AdvMonthly AS (
        SELECT
            ac2.AnaKategoriID, cal.AyBaslangic,
            ISNULL(SUM(sl.Brut), 0.0000) AS Brut,
            ISNULL(SUM(sl.Iade), 0.0000) AS Iade,
            ISNULL(SUM(sl.Brut - sl.Ind - sl.Iade), 0.0000) AS Net,
            COUNT(DISTINCT sl.MusteriID) AS CustCnt,
            ISNULL(SUM(CASE WHEN sl.GenelToplam > ISNULL(ap.PaidAmt, 0.0000)
                            THEN ISNULL(CAST(ROUND(((sl.GenelToplam - ISNULL(ap.PaidAmt, 0.0000)) * CAST(sl.SatirTop AS DECIMAL(19,4))) / NULLIF(sl.GenelToplam, 0.0000), 4) AS DECIMAL(19,4)), 0.0000)
                            ELSE 0.0000 END), 0.0000) AS UnpaidAmt,
            ISNULL(SUM(CASE WHEN ISNULL(ash.IsShipped, 0) = 0
                            THEN ISNULL(CAST(ROUND((sl.GenelToplam * CAST(sl.SatirTop AS DECIMAL(19,4))) / NULLIF(sl.GenelToplam, 0.0000), 4) AS DECIMAL(19,4)), 0.0000)
                            ELSE 0.0000 END), 0.0000) AS UnshipAmt
        FROM (SELECT DISTINCT AnaKategoriID FROM AdvCat) ac2
        CROSS JOIN #Cal12Months cal
        LEFT JOIN AdvSlice sl ON sl.AnaKategoriID = ac2.AnaKategoriID AND sl.AyBas = cal.AyBaslangic
        LEFT JOIN AdvPay ap ON sl.SiparisID = ap.SiparisID
        LEFT JOIN AdvShip ash ON sl.SiparisID = ash.SiparisID
        GROUP BY ac2.AnaKategoriID, cal.AyBaslangic
    ),
    AdvLag AS (
        SELECT *,
            LAG(Net, 1) OVER (PARTITION BY AnaKategoriID ORDER BY AyBaslangic) AS PrevNet
        FROM AdvMonthly
    )
    SELECT
        @Adv_R1_M2_Brut   = MAX(CASE WHEN AnaKategoriID = @Root1 AND AyBaslangic = CAST(@Month2Dt AS DATE) THEN Brut END),
        @Adv_R1_M2_Net    = MAX(CASE WHEN AnaKategoriID = @Root1 AND AyBaslangic = CAST(@Month2Dt AS DATE) THEN Net END),
        @Adv_R1_M2_Onceki = MAX(CASE WHEN AnaKategoriID = @Root1 AND AyBaslangic = CAST(@Month2Dt AS DATE) THEN PrevNet END),
        @Adv_R1_M2_MoM    = MAX(CASE WHEN AnaKategoriID = @Root1 AND AyBaslangic = CAST(@Month2Dt AS DATE) THEN CASE WHEN PrevNet IS NULL OR PrevNet = 0 THEN NULL ELSE CAST(ROUND(((Net - PrevNet)/PrevNet)*100.0, 2) AS DECIMAL(19,2)) END END),
        @Adv_R1_M2_Cust   = MAX(CASE WHEN AnaKategoriID = @Root1 AND AyBaslangic = CAST(@Month2Dt AS DATE) THEN CustCnt END),
        @Adv_R1_M2_Unpaid = MAX(CASE WHEN AnaKategoriID = @Root1 AND AyBaslangic = CAST(@Month2Dt AS DATE) THEN UnpaidAmt END),
        @Adv_R1_M2_Unship = MAX(CASE WHEN AnaKategoriID = @Root1 AND AyBaslangic = CAST(@Month2Dt AS DATE) THEN UnshipAmt END),
        @Adv_R1_TotalNet  = SUM(CASE WHEN AnaKategoriID = @Root1 THEN Net ELSE 0.0000 END),
        @Adv_R2_TotalNet  = SUM(CASE WHEN AnaKategoriID = @Root2 THEN Net ELSE 0.0000 END),
        @Adv_R3_M2_Iade   = MAX(CASE WHEN AnaKategoriID = @Root3 AND AyBaslangic = CAST(@Month2Dt AS DATE) THEN Iade END),
        @Adv_R3_M2_Net    = MAX(CASE WHEN AnaKategoriID = @Root3 AND AyBaslangic = CAST(@Month2Dt AS DATE) THEN Net END),
        @Adv_R3_M3_Unpaid = MAX(CASE WHEN AnaKategoriID = @Root3 AND AyBaslangic = CAST(@Month3Dt AS DATE) THEN UnpaidAmt END),
        @Adv_R4_M3_Unpaid = MAX(CASE WHEN AnaKategoriID = @Root4 AND AyBaslangic = CAST(@Month3Dt AS DATE) THEN UnpaidAmt END),
        @Adv_MinNet       = MIN(Net)
    FROM AdvLag
    OPTION (MAXRECURSION 100);

    ;WITH AdvEmpRetAgg AS (
        SELECT
            sd.SiparisID,
            i.SiparisDetayID,
            CAST(ROUND(SUM(i.IadeMiktari) * sd.BirimFiyat, 4) AS DECIMAL(19,4)) AS BrutIade,
            sd.IndirimOrani
        FROM dbo.Iadeler i
        INNER JOIN dbo.SiparisDetaylari sd ON i.SiparisDetayID = sd.SiparisDetayID
        WHERE i.IadeDurumu = 'ONAYLANDI'
        GROUP BY sd.SiparisID, i.SiparisDetayID, sd.BirimFiyat, sd.IndirimOrani
    ),
    AdvEmpRetInd AS (
        SELECT
            SiparisID,
            BrutIade,
            CAST(ROUND(BrutIade * IndirimOrani / 100.00, 4) AS DECIMAL(19,4)) AS IndIade
        FROM AdvEmpRetAgg
    ),
    AdvEmpRet AS (
        SELECT SiparisID, SUM(BrutIade - IndIade) AS RetNet FROM AdvEmpRetInd GROUP BY SiparisID
    ),
    AdvEmpAgg AS (
        SELECT
            c.CalisanID,
            y.CalisanID AS MgrID,
            CAST(CASE WHEN y.CalisanID IS NULL THEN NULL ELSE CONCAT(y.Ad, N' ', y.Soyad) END AS NVARCHAR(201)) AS YoneticiAdSoyad,
            SUM(s.AraToplam - s.ToplamIndirim - ISNULL(er.RetNet, 0.0000)) AS EmpNet
        FROM dbo.Siparisler s
        INNER JOIN dbo.Calisanlar c ON s.CalisanID = c.CalisanID
        LEFT JOIN dbo.Calisanlar y ON c.YoneticiID = y.CalisanID
        LEFT JOIN AdvEmpRet er ON s.SiparisID = er.SiparisID
        WHERE c.DepartmanID = @DeptId AND s.SiparisDurumu <> 'IPTAL'
          AND s.SiparisTarihi >= @WinStart AND s.SiparisTarihi < @WinEnd
        GROUP BY c.CalisanID, y.CalisanID, y.Ad, y.Soyad
    )
    SELECT
        @Adv_RepNet = MAX(CASE WHEN CalisanID = @RepId AND MgrID = @TopMgrId THEN EmpNet END),
        @Adv_RepMgrOK = MAX(CASE WHEN CalisanID = @RepId AND YoneticiAdSoyad = N'QA05 GenelMudur' THEN 1 ELSE 0 END),
        @Adv_TopMgrIncluded = MAX(CASE WHEN CalisanID = @TopMgrId AND MgrID IS NULL AND YoneticiAdSoyad IS NULL AND EmpNet = 90.0000 THEN 1 ELSE 0 END),
        @Adv_PrecEmpNet = MAX(CASE WHEN CalisanID = @EmpPrecId THEN EmpNet END)
    FROM AdvEmpAgg;

    -- Expected values:
    -- Root1 total net = Month0 (90.0000) + Month2 (200 - 20 - 90 = 90.0000) = 180.0000 (out-of-window order excluded!)
    -- Root1 Month2 Brut = 200.0000, Net = 90.0000, PrevNet(Month1) = 0.0000, MoM = NULL, Cust = 1, Unpaid = 116.0000, Unship = 216.0000
    -- Root2 total net = 180.0000 (cancelled order excluded!)
    -- Root3 Month2 rounding edge = IadeNet 0.0263, Net 0.0000; Month3 Unpaid = 100.0000; Root4 Month3 Unpaid = 200.0000
    -- Rep net = 270.0000 (90 + 180) with YoneticiAdSoyad='QA05 GenelMudur'; TopMgr net = 90.0000 with YoneticiAdSoyad IS NULL
    IF @Adv_R1_M2_Brut = 200.0000 AND @Adv_R1_M2_Net = 90.0000
       AND @Adv_R1_M2_Onceki = 0.0000 AND @Adv_R1_M2_MoM IS NULL
       AND @Adv_R1_M2_Cust = 1 AND @Adv_R1_M2_Unpaid = 116.0000 AND @Adv_R1_M2_Unship = 216.0000
       AND @Adv_R1_TotalNet = 180.0000 AND @Adv_R2_TotalNet = 180.0000
       AND @Adv_R3_M2_Iade = 0.0263 AND @Adv_R3_M2_Net = 0.0000
       AND @Adv_R3_M3_Unpaid = 100.0000 AND @Adv_R4_M3_Unpaid = 200.0000
       AND @Adv_MinNet >= 0.0000
       AND @Adv_RepNet = 270.0000 AND @Adv_RepMgrOK = 1 AND @Adv_TopMgrIncluded = 1 AND @Adv_PrecEmpNet = 300.0000
        SET @AdvPassed = 1;

    SET @AdvDiag = LEFT(CONCAT(
        N'R1M2(Brut=', @Adv_R1_M2_Brut, N',Net=', @Adv_R1_M2_Net,
        N',Prev=', @Adv_R1_M2_Onceki, N',MoM=', ISNULL(CAST(@Adv_R1_M2_MoM AS NVARCHAR(20)), N'NULL'),
        N',Cust=', @Adv_R1_M2_Cust, N',Unpaid=', @Adv_R1_M2_Unpaid, N',Unship=', @Adv_R1_M2_Unship,
        N'), R1/R2=', @Adv_R1_TotalNet, N'/', @Adv_R2_TotalNet,
        N', Round(Iade=', @Adv_R3_M2_Iade, N',Net=', @Adv_R3_M2_Net,
        N'), PrecUnp=', @Adv_R3_M3_Unpaid, N'/', @Adv_R4_M3_Unpaid,
        N', Rep=', @Adv_RepNet, N', TopMgrNullOK=', @Adv_TopMgrIncluded
    ), 550);
END TRY
BEGIN CATCH
    SET @AdvPassed = 0;
    SET @AdvDiag = LEFT(CONCAT(N'Error: ', ERROR_MESSAGE()), 550);
END CATCH;

IF @@TRANCOUNT > 0
    ROLLBACK TRANSACTION;

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T05.08',
    N'Adversarial Edge Cases',
    N'3-level cat, boundary, zero-LAG, fan-out, IPTAL, D17 partial-return rounding, multiply-first precision, NULL root mgr',
    CASE WHEN @AdvPassed = 1 THEN 'PASS' ELSE 'FAIL' END,
    N'Brut=200, Net=90, Unpaid=116, Unship=216, RoundNet=0.0000, PrecUnp=100/200, TopMgrNullOK=1',
    @AdvDiag
);

-------------------------------------------------------------------------------
-- T05.09: 31-Column UNION ALL Schema, Branch Isolation & Root Manager NULL Rule
-- Contract: docs/DATA_DICTIONARY.md Section 4.4
-------------------------------------------------------------------------------
SELECT *
INTO #UnifiedReportControl
FROM (
    SELECT
        ISNULL(CAST('1_KATEGORI_SEHIR_AY' AS VARCHAR(30)), '') AS RaporBolumu,
        cg.AnaKategoriID,
        cg.AnaKategoriAdi,
        cg.SehirID,
        cg.SehirAdi,
        cg.YilAy,
        cg.BrutCiro,
        cg.IndirimTutari,
        cg.IadeTutari,
        cg.NetCiro,
        cg.OncekiAyNetCiro,
        cg.MoMNetCiroDegisimYuzdesi,
        cg.TekilMusteriSayisi,
        cg.SiparisSayisi,
        cg.OrtalamaSepetTutari,
        tp.TopUrunID        AS AnaKategoriEnCokSatanUrunID,
        tp.TopStokKodu      AS AnaKategoriEnCokSatanStokKodu,
        tp.TopUrunAdi       AS AnaKategoriEnCokSatanUrunAdi,
        tp.UrunNetCiro      AS AnaKategoriEnCokSatanUrunNetCiro,
        tp.UrunNetMiktar    AS AnaKategoriEnCokSatanUrunNetMiktar,
        cg.OdenmemisSiparisSayisi,
        cg.OdenmemisSiparisTutari,
        cg.KargolanmamisSiparisSayisi,
        cg.KargolanmamisSiparisTutari,
        CAST(NULL AS INT)           AS DepartmanID,
        CAST(NULL AS NVARCHAR(100)) AS DepartmanAdi,
        CAST(NULL AS INT)           AS DeptSira,
        CAST(NULL AS INT)           AS CalisanID,
        CAST(NULL AS NVARCHAR(201)) AS CalisanAdSoyad,
        CAST(NULL AS NVARCHAR(201)) AS YoneticiAdSoyad,
        CAST(NULL AS DECIMAL(19,4)) AS CalisanNetCiro
    FROM #ControlGrain cg
    LEFT JOIN #TopProdControl tp ON cg.AnaKategoriID = tp.AnaKategoriID

    UNION ALL

    SELECT
        ISNULL(CAST('2_DEPARTMAN_TOP3_CALISAN' AS VARCHAR(30)), '') AS RaporBolumu,
        CAST(NULL AS INT)           AS AnaKategoriID,
        CAST(NULL AS NVARCHAR(100)) AS AnaKategoriAdi,
        CAST(NULL AS INT)           AS SehirID,
        CAST(NULL AS NVARCHAR(100)) AS SehirAdi,
        CAST(NULL AS CHAR(7))       AS YilAy,
        CAST(NULL AS DECIMAL(19,4)) AS BrutCiro,
        CAST(NULL AS DECIMAL(19,4)) AS IndirimTutari,
        CAST(NULL AS DECIMAL(19,4)) AS IadeTutari,
        CAST(NULL AS DECIMAL(19,4)) AS NetCiro,
        CAST(NULL AS DECIMAL(19,4)) AS OncekiAyNetCiro,
        CAST(NULL AS DECIMAL(19,2)) AS MoMNetCiroDegisimYuzdesi,
        CAST(NULL AS INT)           AS TekilMusteriSayisi,
        CAST(NULL AS INT)           AS SiparisSayisi,
        CAST(NULL AS DECIMAL(19,4)) AS OrtalamaSepetTutari,
        CAST(NULL AS INT)           AS AnaKategoriEnCokSatanUrunID,
        CAST(NULL AS NVARCHAR(50))  AS AnaKategoriEnCokSatanStokKodu,
        CAST(NULL AS NVARCHAR(200)) AS AnaKategoriEnCokSatanUrunAdi,
        CAST(NULL AS DECIMAL(19,4)) AS AnaKategoriEnCokSatanUrunNetCiro,
        CAST(NULL AS DECIMAL(18,2)) AS AnaKategoriEnCokSatanUrunNetMiktar,
        CAST(NULL AS INT)           AS OdenmemisSiparisSayisi,
        CAST(NULL AS DECIMAL(19,4)) AS OdenmemisSiparisTutari,
        CAST(NULL AS INT)           AS KargolanmamisSiparisSayisi,
        CAST(NULL AS DECIMAL(19,4)) AS KargolanmamisSiparisTutari,
        er.DepartmanID,
        er.DepartmanAdi,
        CAST(er.DeptSira AS INT)    AS DeptSira,
        er.CalisanID,
        CAST(er.CalisanAdSoyad AS NVARCHAR(201))  AS CalisanAdSoyad,
        CAST(er.YoneticiAdSoyad AS NVARCHAR(201)) AS YoneticiAdSoyad,
        er.CalisanNetCiro
    FROM #EmpRankControl er
    WHERE er.DeptSira <= 3
) u;

DECLARE @ExpectedUnionCols TABLE
(
    Ordinal  INT         NOT NULL PRIMARY KEY,
    ColName  SYSNAME     NOT NULL,
    TypeName SYSNAME     NOT NULL,
    MaxLen   SMALLINT    NOT NULL,
    Prec     TINYINT     NOT NULL,
    Scale    TINYINT     NOT NULL
);

INSERT INTO @ExpectedUnionCols (Ordinal, ColName, TypeName, MaxLen, Prec, Scale)
VALUES
    ( 1, N'RaporBolumu',                        N'varchar',  30,  0, 0),
    ( 2, N'AnaKategoriID',                      N'int',       4, 10, 0),
    ( 3, N'AnaKategoriAdi',                     N'nvarchar',200,  0, 0),
    ( 4, N'SehirID',                            N'int',       4, 10, 0),
    ( 5, N'SehirAdi',                           N'nvarchar',200,  0, 0),
    ( 6, N'YilAy',                              N'char',      7,  0, 0),
    ( 7, N'BrutCiro',                           N'decimal',   9, 19, 4),
    ( 8, N'IndirimTutari',                      N'decimal',   9, 19, 4),
    ( 9, N'IadeTutari',                         N'decimal',   9, 19, 4),
    (10, N'NetCiro',                            N'decimal',   9, 19, 4),
    (11, N'OncekiAyNetCiro',                    N'decimal',   9, 19, 4),
    (12, N'MoMNetCiroDegisimYuzdesi',           N'decimal',   9, 19, 2),
    (13, N'TekilMusteriSayisi',                 N'int',       4, 10, 0),
    (14, N'SiparisSayisi',                      N'int',       4, 10, 0),
    (15, N'OrtalamaSepetTutari',                N'decimal',   9, 19, 4),
    (16, N'AnaKategoriEnCokSatanUrunID',        N'int',       4, 10, 0),
    (17, N'AnaKategoriEnCokSatanStokKodu',      N'nvarchar',100,  0, 0),
    (18, N'AnaKategoriEnCokSatanUrunAdi',       N'nvarchar',400,  0, 0),
    (19, N'AnaKategoriEnCokSatanUrunNetCiro',   N'decimal',   9, 19, 4),
    (20, N'AnaKategoriEnCokSatanUrunNetMiktar', N'decimal',   9, 18, 2),
    (21, N'OdenmemisSiparisSayisi',             N'int',       4, 10, 0),
    (22, N'OdenmemisSiparisTutari',             N'decimal',   9, 19, 4),
    (23, N'KargolanmamisSiparisSayisi',         N'int',       4, 10, 0),
    (24, N'KargolanmamisSiparisTutari',         N'decimal',   9, 19, 4),
    (25, N'DepartmanID',                        N'int',       4, 10, 0),
    (26, N'DepartmanAdi',                       N'nvarchar',200,  0, 0),
    (27, N'DeptSira',                           N'int',       4, 10, 0),
    (28, N'CalisanID',                          N'int',       4, 10, 0),
    (29, N'CalisanAdSoyad',                     N'nvarchar',402,  0, 0),
    (30, N'YoneticiAdSoyad',                    N'nvarchar',402,  0, 0),
    (31, N'CalisanNetCiro',                     N'decimal',   9, 19, 4);

DECLARE @ActualUnionColCount INT = (
    SELECT COUNT(*)
    FROM tempdb.sys.columns
    WHERE object_id = OBJECT_ID(N'tempdb..#UnifiedReportControl')
);

DECLARE @BadUnionCols NVARCHAR(MAX);
SELECT @BadUnionCols = STRING_AGG(CAST(CONCAT(e.Ordinal, N':', e.ColName, N'(', ISNULL(c.name, N'MISSING'), N':', ISNULL(tp.name, N'?'), N')') AS NVARCHAR(MAX)), N', ')
FROM @ExpectedUnionCols e
LEFT JOIN tempdb.sys.columns c
    ON c.object_id = OBJECT_ID(N'tempdb..#UnifiedReportControl') AND c.column_id = e.Ordinal
LEFT JOIN tempdb.sys.types tp
    ON c.user_type_id = tp.user_type_id
WHERE c.column_id IS NULL
   OR c.name <> e.ColName
   OR tp.name <> e.TypeName
   OR c.max_length <> e.MaxLen
   OR c.precision <> e.Prec
   OR c.scale <> e.Scale
   OR (e.Ordinal = 1 AND c.is_nullable <> 0);

DECLARE @Branch1Cnt INT = (SELECT COUNT(*) FROM #UnifiedReportControl WHERE RaporBolumu = '1_KATEGORI_SEHIR_AY');
DECLARE @Branch2Cnt INT = (SELECT COUNT(*) FROM #UnifiedReportControl WHERE RaporBolumu = '2_DEPARTMAN_TOP3_CALISAN');
DECLARE @ExpectedB2Cnt INT = (SELECT COUNT(*) FROM #EmpRankControl WHERE DeptSira <= 3);
DECLARE @BranchBadNulls INT = (
    SELECT COUNT(*)
    FROM #UnifiedReportControl
    WHERE RaporBolumu IS NULL
       OR RaporBolumu NOT IN ('1_KATEGORI_SEHIR_AY', '2_DEPARTMAN_TOP3_CALISAN')
       OR (RaporBolumu = '1_KATEGORI_SEHIR_AY' AND (
               AnaKategoriID IS NULL OR SehirID IS NULL OR YilAy IS NULL OR NetCiro IS NULL
               OR DepartmanID IS NOT NULL OR DepartmanAdi IS NOT NULL OR DeptSira IS NOT NULL
               OR CalisanID IS NOT NULL OR CalisanAdSoyad IS NOT NULL OR YoneticiAdSoyad IS NOT NULL OR CalisanNetCiro IS NOT NULL
           ))
       OR (RaporBolumu = '2_DEPARTMAN_TOP3_CALISAN' AND (
               DepartmanID IS NULL OR DepartmanAdi IS NULL OR DeptSira IS NULL OR CalisanID IS NULL
               OR CalisanAdSoyad IS NULL OR CalisanNetCiro IS NULL
               OR AnaKategoriID IS NOT NULL OR AnaKategoriAdi IS NOT NULL OR SehirID IS NOT NULL OR SehirAdi IS NOT NULL
               OR YilAy IS NOT NULL OR BrutCiro IS NOT NULL OR IndirimTutari IS NOT NULL OR IadeTutari IS NOT NULL
               OR NetCiro IS NOT NULL OR OncekiAyNetCiro IS NOT NULL OR MoMNetCiroDegisimYuzdesi IS NOT NULL
               OR TekilMusteriSayisi IS NOT NULL OR SiparisSayisi IS NOT NULL OR OrtalamaSepetTutari IS NOT NULL
               OR AnaKategoriEnCokSatanUrunID IS NOT NULL OR AnaKategoriEnCokSatanStokKodu IS NOT NULL
               OR AnaKategoriEnCokSatanUrunAdi IS NOT NULL OR AnaKategoriEnCokSatanUrunNetCiro IS NOT NULL
               OR AnaKategoriEnCokSatanUrunNetMiktar IS NOT NULL OR OdenmemisSiparisSayisi IS NOT NULL
               OR OdenmemisSiparisTutari IS NOT NULL OR KargolanmamisSiparisSayisi IS NOT NULL
               OR KargolanmamisSiparisTutari IS NOT NULL
           ))
);
DECLARE @UnionBadRootMgr INT = (
    SELECT COUNT(*)
    FROM #UnifiedReportControl u
    INNER JOIN dbo.Calisanlar c ON u.CalisanID = c.CalisanID
    LEFT JOIN dbo.Calisanlar y ON c.YoneticiID = y.CalisanID
    WHERE u.RaporBolumu = '2_DEPARTMAN_TOP3_CALISAN'
      AND ((c.YoneticiID IS NULL AND u.YoneticiAdSoyad IS NOT NULL)
           OR (c.YoneticiID IS NOT NULL AND ISNULL(u.YoneticiAdSoyad, N'') <> CONCAT(y.Ad, N' ', y.Soyad)))
);

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T05.09',
    N'31-Col UNION ALL Contract',
    N'Unified UNION ALL matches 31-col DATA_DICTIONARY 4.4 schema, branch NULL isolation & root YoneticiAdSoyad=NULL',
    CASE WHEN @ActualUnionColCount = 31 AND @BadUnionCols IS NULL
              AND @Branch1Cnt = @GridRows AND @Branch1Cnt > 0
              AND @Branch2Cnt = @ExpectedB2Cnt AND @Branch2Cnt > 0
              AND @BranchBadNulls = 0 AND @UnionBadRootMgr = 0
         THEN 'PASS' ELSE 'FAIL' END,
    N'Cols=31, BadCols=NONE, BadNulls=0, BadRootMgr=0',
    LEFT(CONCAT(N'Cols=', @ActualUnionColCount, N', BadCols=', ISNULL(@BadUnionCols, N'NONE'),
                N', B1=', @Branch1Cnt, N', B2=', @Branch2Cnt,
                N', BadNulls=', @BranchBadNulls, N', BadRootMgr=', @UnionBadRootMgr), 600)
);

-------------------------------------------------------------------------------
-- Emit Expected Control Tables (For 1:1 Diff Against sql/05_query.sql Output)
-------------------------------------------------------------------------------
SELECT
    @WinStart AS ReportWindowStart_UTC3,
    @WinEnd   AS ReportWindowEndExcl_UTC3,
    @Global_BrutCiro AS Expected_Global_BrutCiro,
    @Global_Indirim  AS Expected_Global_IndirimTutari,
    @Global_IadeNet  AS Expected_Global_IadeTutari,
    @Global_NetCiro  AS Expected_Global_NetCiro,
    @Global_UnpaidCnt AS Expected_Global_UnpaidOrders,
    @Global_UnpaidAmt AS Expected_Global_UnpaidAmount,
    @Global_UnshippedCnt AS Expected_Global_UnshippedOrders,
    @Global_UnshippedAmt AS Expected_Global_UnshippedAmount;

SELECT * FROM #TopProdControl ORDER BY AnaKategoriID;

SELECT DepartmanID, DepartmanAdi, DeptSira, CalisanID, CalisanAdSoyad, YoneticiAdSoyad, CalisanNetCiro
FROM #EmpRankControl
WHERE DeptSira <= 3
ORDER BY DepartmanID, DeptSira;

SELECT *
FROM #UnifiedReportControl
ORDER BY RaporBolumu ASC, AnaKategoriID ASC, SehirID ASC, YilAy ASC, DepartmanID ASC, DeptSira ASC;

SELECT TestSeq, TestID, Area, Scenario, Status, Expected, Actual
FROM #TestResults
ORDER BY TestSeq;

DECLARE @FailedCount INT = (SELECT COUNT(*) FROM #TestResults WHERE Status = 'FAIL');
IF @FailedCount > 0
BEGIN
    DECLARE @FailMsg NVARCHAR(2000);
    SELECT @FailMsg = LEFT(CONCAT(N'05_reporting_reconciliation.sql FAILED (', @FailedCount, N' test(s)): ',
                                  STRING_AGG(CAST(CONCAT(TestID, N' [', Actual, N']') AS NVARCHAR(MAX)), N' | ')), 1950)
    FROM #TestResults
    WHERE Status = 'FAIL';
    THROW 59000, @FailMsg, 1;
END;
PRINT N'05_reporting_reconciliation.sql: ALL RECONCILIATION CHECKS PASSED.';
