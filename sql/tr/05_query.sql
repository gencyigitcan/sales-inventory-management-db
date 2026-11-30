/*
===============================================================================
  05_query.sql
  Database Engine  : Microsoft SQL Server 2019+
  Project          : Satis ve Stok Yonetimi (Sales & Inventory Management)
  Artifact         : 05_query.sql
  Dependencies     : sql/01_schema.sql, sql/02_data.sql, sql/03_sp.sql, sql/04_triggers.sql
  Contracts        : docs/DECISIONS.md (D13, D14, D15, D16, D17, D18, D19, D20)
                     docs/DATA_DICTIONARY.md (§4.4)
                     tests/05_reporting_reconciliation.sql (T05.01 - T05.09)
  Description      :
    Tek bir SELECT ifadesi altinda UNION ALL ile 31 kolonluk kanonik rapor:
    1. Bolum ('1_KATEGORI_SEHIR_AY'):
       - Dinamik 12 aylik takvim penceresi [WinStart, WinEnd) (D16, D20)
       - Recursive CTE ile kok AnaKategori hiyerarsi rollup'i (D15)
       - AnaKategori x Sehir x Takvim Ayi bazinda 12 aylik kesintisiz matris (D16)
       - Brut Ciro, Indirim Tutari, Onayli Iade Tutari (Brut - Indirim) ve Net Ciro (D17)
       - LAG ile OncekiAyNetCiro ve sifira bolme korumali MoM % Degisim (D16, R18)
       - Anti-fanout tekil musteri ve siparis sayisi, ortalama sepet tutari (R16, R17)
       - Kok AnaKategori basina en cok satan urun (ROW_NUMBER 1) (D15, R19)
       - Odenmemis ve kargolanmamis siparis metrikleri (D13, D14, R20)
    2. Bolum ('2_DEPARTMAN_TOP3_CALISAN'):
       - Ayni 12 aylik pencerede siparis alan calisanlarin Net Cirosu (D18, D19, R22)
       - Departman basina Net Ciroya gore ilk 3 calisan (D18, D19)
       - Yonetici self-join (Ust yonetici icin YoneticiAdSoyad = NULL) (D18, D19)
       - Sirket genel Net Cirosu ile kurusu kurusuna mutabakat
===============================================================================
*/

USE SatisStokDB;
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

DECLARE @RefTarih DATETIME2(7) = DATEADD(HOUR, 3, SYSUTCDATETIME());
DECLARE @WinStart DATETIME2(7) = DATEADD(MONTH, -11, DATEFROMPARTS(YEAR(@RefTarih), MONTH(@RefTarih), 1));
DECLARE @WinEnd   DATETIME2(7) = DATEADD(MONTH, 1, DATEFROMPARTS(YEAR(@RefTarih), MONTH(@RefTarih), 1));

;WITH
-------------------------------------------------------------------------------
-- 1. Recursive Kategori Hiyerarsisi (D15, R21)
-- Tum alt kategorileri kok kategoriye (UstKategoriID IS NULL) baglar
-------------------------------------------------------------------------------
CatHierarchy AS (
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
),

-------------------------------------------------------------------------------
-- 2. 12 Aylik Takvim Serisi (D16)
-- [WinStart, WinEnd) araligindaki tam 12 ardisik takvim ayi
-------------------------------------------------------------------------------
Nums AS (
    SELECT 0 AS n
    UNION ALL
    SELECT n + 1 FROM Nums WHERE n < 11
),
Cal12Months AS (
    SELECT
        DATEADD(MONTH, n, CAST(@WinStart AS DATE)) AS AyBaslangic,
        CAST(CONCAT(YEAR(DATEADD(MONTH, n, @WinStart)), '-', RIGHT('00' + CAST(MONTH(DATEADD(MONTH, n, @WinStart)) AS VARCHAR(2)), 2)) AS CHAR(7)) AS YilAy
    FROM Nums
),

-------------------------------------------------------------------------------
-- 3. Onayli Iadelerin Detay Bazinda Hesaplanmasi (D17)
-- Cift yuvarlama hatasini onlemek icin detay basina SUM(IadeMiktari) gruplanir
-------------------------------------------------------------------------------
ApprovedReturnsAgg AS (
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
ApprovedReturnsInd AS (
    SELECT
        SiparisDetayID,
        RetQty,
        BrutIade,
        CAST(ROUND(BrutIade * IndirimOrani / 100.00, 4) AS DECIMAL(19,4)) AS IndIade
    FROM ApprovedReturnsAgg
),
ApprovedReturnsByDetail AS (
    SELECT
        SiparisDetayID,
        RetQty,
        BrutIade - IndIade AS ReturnNetAmt
    FROM ApprovedReturnsInd
),

-------------------------------------------------------------------------------
-- 4. Odeme ve Kargo Agregasyonlari (Anti-Fanout Siparis Duzeyi) (D13, D14)
-------------------------------------------------------------------------------
PayByOrder AS (
    SELECT
        SiparisID,
        CAST(ISNULL(SUM(CASE WHEN OdemeDurumu = 'BASARILI' THEN OdemeTutari ELSE 0.0000 END), 0.0000) AS DECIMAL(19,4)) AS PaidAmt
    FROM dbo.Odemeler
    GROUP BY SiparisID
),
ShipByOrder AS (
    SELECT
        SiparisID,
        MAX(CASE WHEN KargoDurumu IN ('KARGOLANDI', 'TESLIM_EDILDI') THEN 1 ELSE 0 END) AS IsShipped
    FROM dbo.Kargolar
    GROUP BY SiparisID
),

-------------------------------------------------------------------------------
-- 5. Siparis Kalemi x Kok Kategori x Sehir x Ay Slice
-------------------------------------------------------------------------------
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
    INNER JOIN CatHierarchy crm ON u.KategoriID = crm.KategoriID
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

-------------------------------------------------------------------------------
-- 6. Aktif Boyut Ciftleri (AnaKategori x Sehir)
-------------------------------------------------------------------------------
ActiveDimPairs AS (
    SELECT DISTINCT AnaKategoriID, AnaKategoriAdi, SehirID, SehirAdi
    FROM OrderCatSlice
),

-------------------------------------------------------------------------------
-- 7. Aylik Agregasyon ve Oransal Dagitim (D13, D14, D17)
-------------------------------------------------------------------------------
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

-------------------------------------------------------------------------------
-- 8. 12 Aylik Kesintisiz Matris ve LAG ile MoM % (D16, R18)
-------------------------------------------------------------------------------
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
    CROSS JOIN Cal12Months cal
    LEFT JOIN MonthlyAgg ma
        ON ma.AnaKategoriID = dp.AnaKategoriID
       AND ma.SehirID = dp.SehirID
       AND ma.AyBaslangic = cal.AyBaslangic
),
GrainComputed AS (
    SELECT
        AnaKategoriID,
        AnaKategoriAdi,
        SehirID,
        SehirAdi,
        YilAy,
        BrutCiro,
        IndirimTutari,
        IadeTutari,
        NetCiro,
        OncekiAyNetCiro,
        CASE WHEN OncekiAyNetCiro IS NULL OR OncekiAyNetCiro = 0.0000 THEN NULL
             ELSE CAST(ROUND(((NetCiro - OncekiAyNetCiro) / OncekiAyNetCiro) * 100.0, 2) AS DECIMAL(19,2))
        END AS MoMNetCiroDegisimYuzdesi,
        TekilMusteriSayisi,
        SiparisSayisi,
        OrtalamaSepetTutari,
        OdenmemisSiparisSayisi,
        OdenmemisSiparisTutari,
        KargolanmamisSiparisSayisi,
        KargolanmamisSiparisTutari
    FROM GridWithLag
),

-------------------------------------------------------------------------------
-- 9. Ana Kategori Basina En Cok Satan Urun (D15, R19)
-------------------------------------------------------------------------------
ProdByRoot AS (
    SELECT
        crm.AnaKategoriID,
        crm.AnaKategoriAdi,
        u.UrunID,
        u.StokKodu,
        u.UrunAdi,
        SUM(sd.SatirNetTutar - ISNULL(r.ReturnNetAmt, 0.0000)) AS UrunNetCiro,
        SUM(sd.Miktar - ISNULL(r.RetQty, 0.00)) AS UrunNetMiktar
    FROM dbo.Siparisler s
    INNER JOIN dbo.SiparisDetaylari sd ON s.SiparisID = sd.SiparisID
    INNER JOIN dbo.Urunler u ON sd.UrunID = u.UrunID
    INNER JOIN CatHierarchy crm ON u.KategoriID = crm.KategoriID
    LEFT JOIN ApprovedReturnsByDetail r ON sd.SiparisDetayID = r.SiparisDetayID
    WHERE s.SiparisDurumu <> 'IPTAL'
      AND s.SiparisTarihi >= @WinStart
      AND s.SiparisTarihi <  @WinEnd
    GROUP BY crm.AnaKategoriID, crm.AnaKategoriAdi, u.UrunID, u.StokKodu, u.UrunAdi
),
TopProductRanked AS (
    SELECT
        *,
        ROW_NUMBER() OVER (PARTITION BY AnaKategoriID ORDER BY UrunNetCiro DESC, UrunNetMiktar DESC, UrunID ASC) AS rn
    FROM ProdByRoot
),
TopProductPerCategory AS (
    SELECT
        AnaKategoriID,
        UrunID        AS TopUrunID,
        StokKodu      AS TopStokKodu,
        UrunAdi       AS TopUrunAdi,
        UrunNetCiro   AS TopUrunNetCiro,
        UrunNetMiktar AS TopUrunNetMiktar
    FROM TopProductRanked
    WHERE rn = 1
),

-------------------------------------------------------------------------------
-- 10. Departman Basina Top 3 Calisan (D18, D19, R22)
-------------------------------------------------------------------------------
ApprovedRetByOrder AS (
    SELECT
        sd.SiparisID,
        SUM(r.ReturnNetAmt) AS RetNet
    FROM ApprovedReturnsByDetail r
    INNER JOIN dbo.SiparisDetaylari sd ON r.SiparisDetayID = sd.SiparisDetayID
    GROUP BY sd.SiparisID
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
),
EmpRanked AS (
    SELECT
        DepartmanID,
        DepartmanAdi,
        CalisanID,
        CalisanAdSoyad,
        YoneticiAdSoyad,
        CalisanNetCiro,
        CAST(ROW_NUMBER() OVER (PARTITION BY DepartmanID ORDER BY CalisanNetCiro DESC, CalisanID ASC) AS INT) AS DeptSira
    FROM EmpAgg
)

-------------------------------------------------------------------------------
-- 11. Birlestirilmis Rapor Ciktisi (31 Kolonluk Kanonik UNION ALL Semasi)
-------------------------------------------------------------------------------
SELECT
    ISNULL(CAST('1_KATEGORI_SEHIR_AY' AS VARCHAR(30)), '') AS RaporBolumu,
    cg.AnaKategoriID,
    CAST(cg.AnaKategoriAdi AS NVARCHAR(100)) AS AnaKategoriAdi,
    cg.SehirID,
    CAST(cg.SehirAdi AS NVARCHAR(100)) AS SehirAdi,
    CAST(cg.YilAy AS CHAR(7)) AS YilAy,
    CAST(cg.BrutCiro AS DECIMAL(19,4)) AS BrutCiro,
    CAST(cg.IndirimTutari AS DECIMAL(19,4)) AS IndirimTutari,
    CAST(cg.IadeTutari AS DECIMAL(19,4)) AS IadeTutari,
    CAST(cg.NetCiro AS DECIMAL(19,4)) AS NetCiro,
    CAST(cg.OncekiAyNetCiro AS DECIMAL(19,4)) AS OncekiAyNetCiro,
    cg.MoMNetCiroDegisimYuzdesi,
    cg.TekilMusteriSayisi,
    cg.SiparisSayisi,
    cg.OrtalamaSepetTutari,
    tp.TopUrunID        AS AnaKategoriEnCokSatanUrunID,
    CAST(tp.TopStokKodu AS NVARCHAR(50))   AS AnaKategoriEnCokSatanStokKodu,
    CAST(tp.TopUrunAdi  AS NVARCHAR(200))  AS AnaKategoriEnCokSatanUrunAdi,
    CAST(tp.TopUrunNetCiro AS DECIMAL(19,4))   AS AnaKategoriEnCokSatanUrunNetCiro,
    CAST(tp.TopUrunNetMiktar AS DECIMAL(18,2)) AS AnaKategoriEnCokSatanUrunNetMiktar,
    cg.OdenmemisSiparisSayisi,
    CAST(cg.OdenmemisSiparisTutari AS DECIMAL(19,4)) AS OdenmemisSiparisTutari,
    cg.KargolanmamisSiparisSayisi,
    CAST(cg.KargolanmamisSiparisTutari AS DECIMAL(19,4)) AS KargolanmamisSiparisTutari,
    CAST(NULL AS INT)           AS DepartmanID,
    CAST(NULL AS NVARCHAR(100)) AS DepartmanAdi,
    CAST(NULL AS INT)           AS DeptSira,
    CAST(NULL AS INT)           AS CalisanID,
    CAST(NULL AS NVARCHAR(201)) AS CalisanAdSoyad,
    CAST(NULL AS NVARCHAR(201)) AS YoneticiAdSoyad,
    CAST(NULL AS DECIMAL(19,4)) AS CalisanNetCiro
FROM GrainComputed cg
LEFT JOIN TopProductPerCategory tp ON cg.AnaKategoriID = tp.AnaKategoriID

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
    CAST(er.DepartmanAdi AS NVARCHAR(100))   AS DepartmanAdi,
    er.DeptSira,
    er.CalisanID,
    CAST(er.CalisanAdSoyad AS NVARCHAR(201)) AS CalisanAdSoyad,
    CAST(er.YoneticiAdSoyad AS NVARCHAR(201)) AS YoneticiAdSoyad,
    CAST(er.CalisanNetCiro AS DECIMAL(19,4)) AS CalisanNetCiro
FROM EmpRanked er
WHERE er.DeptSira <= 3

ORDER BY
    RaporBolumu ASC,
    AnaKategoriID ASC,
    SehirID ASC,
    YilAy ASC,
    DepartmanID ASC,
    DeptSira ASC
OPTION (MAXRECURSION 100);
GO
