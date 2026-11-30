/*
===============================================================================
  04_triggers.sql
  Database Engine  : Microsoft SQL Server 2019+
  Project          : Satis ve Stok Yonetimi (Sales & Inventory Management)
  Artifact         : 04_triggers.sql
  Dependencies     : sql/01_schema.sql (Tables, FKs, UQs, Defaults, Constraints)
  Contracts        : docs/DECISIONS.md (D06, D07, D08, D09, D10, D11, D12, D20)
                     docs/DATA_DICTIONARY.md (§4.3.1, §4.3.2)
  Rules Enforced   :
    1. dbo.trg_Urunler_FiyatDegisim (AFTER UPDATE on dbo.Urunler)
       - Audits BirimFiyat changes to dbo.FiyatGecmisi
       - Multi-row safe, skips no-op updates (BirimFiyat unchanged)
       - Preserves historical snapshot integrity (D06)
       - Records SUSER_SNAME() and UTC+3 timestamp (D20)
    2. dbo.trg_Iadeler_StokIade (AFTER INSERT, UPDATE on dbo.Iadeler)
       - Multi-row safe, set-based execution
       - Zero-row DML safe (IF NOT EXISTS (SELECT 1 FROM inserted) RETURN)
       - Blocks mutations on terminal return records (ONAYLANDI, REDDEDILDI, IPTAL) via THROW 50030 (D10)
       - Blocks invalid transitions from REDDEDILDI or IPTAL via THROW 50030 (D10)
       - Blocks returns against cancelled orders (SiparisDurumu = 'IPTAL') via THROW 50020 (D10)
       - Blocks returns to inactive warehouses (AktifMi = 0) via THROW 50020 (D08, D12)
       - RCSI-safe 2-statement locking on dbo.SiparisDetaylari with UPDLOCK, HOLDLOCK, INDEX(PK_SiparisDetaylari) (D09, D11)
       - Cumulative return cap validation (ONAYLANDI + BEKLEMEDE <= sold quantity) via THROW 50020 (D11)
       - Deterministic missing stock creation in destination warehouse (DepoID ASC, UrunID ASC) via INSERT ... WHERE NOT EXISTS (D09, D12)
       - Deterministic stock increment on target warehouse (D08)
       - Stock movement logging to dbo.StokHareketleri (HareketTipi='IADE', Yon=1, ReferansTipi='IADE') (D07, D08)
       - Sifir kirlilik: Kilitsiz kirli okuma ipucu kesinlikle kullanilmaz
===============================================================================
*/

USE SatisStokDB;
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

-------------------------------------------------------------------------------
-- 1. dbo.trg_Urunler_FiyatDegisim
-- AFTER UPDATE Trigger on dbo.Urunler
-------------------------------------------------------------------------------
CREATE OR ALTER TRIGGER dbo.trg_Urunler_FiyatDegisim
ON dbo.Urunler
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    -- BirimFiyat kolonu guncellenmemisse erken cikis (T03.03)
    IF NOT UPDATE(BirimFiyat)
        RETURN;

    -- Bos kume DML durumunda erken cikis (T03.06)
    IF NOT EXISTS (SELECT 1 FROM inserted)
        RETURN;

    -- Yalnizca BirimFiyat degeri gercekten degisen satirlari denetim tablosuna ekle (T03.01, T03.02, T03.04, T03.05)
    INSERT INTO dbo.FiyatGecmisi
    (
        UrunID,
        EskiFiyat,
        YeniFiyat,
        DegisimTarihi,
        DegistirenKullanici,
        Aciklama
    )
    SELECT
        i.UrunID,
        d.BirimFiyat,
        i.BirimFiyat,
        DATEADD(HOUR, 3, SYSUTCDATETIME()),
        SUSER_SNAME(),
        N'trg_Urunler_FiyatDegisim: Fiyat guncelleme denetim kaydi'
    FROM inserted i
    INNER JOIN deleted d ON i.UrunID = d.UrunID
    WHERE i.BirimFiyat <> d.BirimFiyat;
END;
GO

-------------------------------------------------------------------------------
-- 2. dbo.trg_Iadeler_StokIade
-- AFTER INSERT, UPDATE Trigger on dbo.Iadeler
-------------------------------------------------------------------------------
CREATE OR ALTER TRIGGER dbo.trg_Iadeler_StokIade
ON dbo.Iadeler
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    -- 0. Bos kume DML guvenligi (T04.15)
    IF NOT EXISTS (SELECT 1 FROM inserted)
        RETURN;

    -- 1. Terminal Durum Degismezlik ve Gecis Kontrolleri (D10, THROW 50030, T04.12, T04.14)
    IF EXISTS (SELECT 1 FROM deleted)
    BEGIN
        -- 1.1. Onaylanmis ('ONAYLANDI') iade kayitlarinin herhangi bir alaninin degistirilmesi yasaktir (T04.12)
        IF EXISTS (
            SELECT 1
            FROM deleted d
            INNER JOIN inserted i ON d.IadeID = i.IadeID
            WHERE d.IadeDurumu = 'ONAYLANDI'
              AND (
                  i.IadeDurumu <> d.IadeDurumu
                  OR i.IadeMiktari <> d.IadeMiktari
                  OR i.SiparisDetayID <> d.SiparisDetayID
                  OR i.SiparisID <> d.SiparisID
                  OR i.DepoID <> d.DepoID
              )
        )
        BEGIN
            THROW 50030, N'Onaylanmis iade kayitlari degistirilemez.', 1;
        END;

        -- 1.2. Terminal durumdaki ('REDDEDILDI', 'IPTAL') iade kayitlarinin baska bir duruma gecirilmesi veya degistirilmesi yasaktir (T04.14)
        IF EXISTS (
            SELECT 1
            FROM deleted d
            INNER JOIN inserted i ON d.IadeID = i.IadeID
            WHERE d.IadeDurumu IN ('REDDEDILDI', 'IPTAL')
              AND (
                  i.IadeDurumu <> d.IadeDurumu
                  OR i.IadeMiktari <> d.IadeMiktari
                  OR i.SiparisDetayID <> d.SiparisDetayID
                  OR i.SiparisID <> d.SiparisID
                  OR i.DepoID <> d.DepoID
              )
        )
        BEGIN
            THROW 50030, N'Terminal durumdaki (REDDEDILDI/IPTAL) iade kayitlari degistirilemez.', 1;
        END;

        -- 1.3. Var olan herhangi bir iade kaydinin bagli oldugu SiparisID veya SiparisDetayID degistirilemez
        IF EXISTS (
            SELECT 1
            FROM deleted d
            INNER JOIN inserted i ON d.IadeID = i.IadeID
            WHERE d.SiparisID <> i.SiparisID
               OR d.SiparisDetayID <> i.SiparisDetayID
        )
        BEGIN
            THROW 50020, N'Iade kaydinin bagli oldugu siparis veya siparis detayi degistirilemez.', 1;
        END;
    END;

    -- 2. Pasif Depo Kontrolu (D08, D12, THROW 50020, T04.13)
    IF EXISTS (
        SELECT 1
        FROM inserted i
        INNER JOIN dbo.Depolar dep ON i.DepoID = dep.DepoID
        WHERE dep.AktifMi = 0
    )
    BEGIN
        THROW 50020, N'Pasif depoya iade yapilamaz.', 1;
    END;

    -- 3. Iptal Edilmis Siparis Kontrolu (D10, THROW 50020, T04.11)
    IF EXISTS (
        SELECT 1
        FROM inserted i
        INNER JOIN dbo.Siparisler s ON i.SiparisID = s.SiparisID
        WHERE s.SiparisDurumu = 'IPTAL'
    )
    BEGIN
        THROW 50020, N'Iptal edilmis siparislere iade yapilamaz.', 1;
    END;

    -- 4. Iki Ifadeli RCSI-Guvenli Kilit ve Kumulatif Iade Kontrolu (D09, D11, T04.05, T04.06, T04.08)
    -- Ifade 1 (Statement 1): Etkilenen ust siparis satirlarini deterministik sirada kilitle
    DECLARE @EtkilenenDetaylar TABLE
    (
        SiparisDetayID INT NOT NULL PRIMARY KEY CLUSTERED (SiparisDetayID ASC)
    );

    INSERT INTO @EtkilenenDetaylar (SiparisDetayID)
    SELECT DISTINCT SiparisDetayID
    FROM inserted
    ORDER BY SiparisDetayID ASC;

    DECLARE @KilitliDetaylar TABLE
    (
        SiparisDetayID INT NOT NULL PRIMARY KEY CLUSTERED (SiparisDetayID ASC),
        SatisMiktari   DECIMAL(18,2) NOT NULL
    );

    INSERT INTO @KilitliDetaylar (SiparisDetayID, SatisMiktari)
    SELECT sd.SiparisDetayID, sd.Miktar
    FROM @EtkilenenDetaylar aff
    INNER JOIN dbo.SiparisDetaylari sd WITH (UPDLOCK, HOLDLOCK, INDEX(PK_SiparisDetaylari))
        ON sd.SiparisDetayID = aff.SiparisDetayID
    ORDER BY aff.SiparisDetayID ASC
    OPTION (FORCE ORDER, LOOP JOIN, MAXDOP 1);

    -- Ifade 2 (Statement 2): Kumulatif aktif ('BEKLEMEDE' + 'ONAYLANDI') iadeleri kontrol et
    -- Bu ifade ayri bir ifade olarak calistirildigi icin RCSI=1 ortaminda Statement 1 kilidi sonrasinda
    -- en guncel statement snapshot ile degerlendirilir ve eszamanli asim engellenir (D09).
    IF EXISTS (
        SELECT 1
        FROM @KilitliDetaylar kd
        INNER JOIN (
            SELECT
                i.SiparisDetayID,
                SUM(i.IadeMiktari) AS ToplamIade
            FROM dbo.Iadeler i
            WHERE i.IadeDurumu IN ('BEKLEMEDE', 'ONAYLANDI')
              AND i.SiparisDetayID IN (SELECT SiparisDetayID FROM @KilitliDetaylar)
            GROUP BY i.SiparisDetayID
        ) cur ON kd.SiparisDetayID = cur.SiparisDetayID
        WHERE cur.ToplamIade > kd.SatisMiktari
    )
    BEGIN
        THROW 50020, N'Iade miktari satilan miktari asamaz.', 1;
    END;

    -- 5. Stogu Artirilacak ve Stok Hareketi Yazilacak Yeni Onaylanan Satirlari Belirle (D10, T04.01, T04.02, T04.03, T04.07, T04.09)
    DECLARE @YeniOnaylananlar TABLE
    (
        IadeID         INT NOT NULL PRIMARY KEY CLUSTERED (IadeID ASC),
        SiparisDetayID INT NOT NULL,
        DepoID         INT NOT NULL,
        UrunID         INT NOT NULL,
        IadeMiktari    DECIMAL(18,2) NOT NULL
    );

    IF NOT EXISTS (SELECT 1 FROM deleted)
    BEGIN
        -- INSERT islemi: Dogrudan 'ONAYLANDI' olarak eklenenler
        INSERT INTO @YeniOnaylananlar (IadeID, SiparisDetayID, DepoID, UrunID, IadeMiktari)
        SELECT i.IadeID, i.SiparisDetayID, i.DepoID, sd.UrunID, i.IadeMiktari
        FROM inserted i
        INNER JOIN dbo.SiparisDetaylari sd ON i.SiparisDetayID = sd.SiparisDetayID
        WHERE i.IadeDurumu = 'ONAYLANDI';
    END
    ELSE
    BEGIN
        -- UPDATE islemi: 'BEKLEMEDE' durumundan 'ONAYLANDI' durumuna gecenler
        INSERT INTO @YeniOnaylananlar (IadeID, SiparisDetayID, DepoID, UrunID, IadeMiktari)
        SELECT i.IadeID, i.SiparisDetayID, i.DepoID, sd.UrunID, i.IadeMiktari
        FROM inserted i
        INNER JOIN deleted d ON i.IadeID = d.IadeID
        INNER JOIN dbo.SiparisDetaylari sd ON i.SiparisDetayID = sd.SiparisDetayID
        WHERE d.IadeDurumu = 'BEKLEMEDE'
          AND i.IadeDurumu = 'ONAYLANDI';
    END;

    -- Yeni onaylanan iade yoksa stoga dokunulmaz (T04.01, T04.04, T04.14)
    IF NOT EXISTS (SELECT 1 FROM @YeniOnaylananlar)
        RETURN;

    -- 6. Hedef Depodaki Eksik Stoklar Satirlarini Deterministik Sirada Ekle (D09, D12, T04.10)
    -- Alternatif depoda daha once bu urun icin Stoklar satiri acilmamis olabilir.
    -- Deadlock onleme kurali: (DepoID ASC, UrunID ASC) deterministik sirasi ve tekil INSERT WHERE NOT EXISTS deseni!
    DECLARE @EksikStoklar TABLE
    (
        DepoID INT NOT NULL,
        UrunID INT NOT NULL,
        PRIMARY KEY CLUSTERED (DepoID ASC, UrunID ASC)
    );

    INSERT INTO @EksikStoklar (DepoID, UrunID)
    SELECT DISTINCT yo.DepoID, yo.UrunID
    FROM @YeniOnaylananlar yo
    ORDER BY yo.DepoID ASC, yo.UrunID ASC;

    INSERT INTO dbo.Stoklar (DepoID, UrunID, Miktar, SonGuncellemeTarihi)
    SELECT es.DepoID, es.UrunID, 0.00, DATEADD(HOUR, 3, SYSUTCDATETIME())
    FROM @EksikStoklar es
    WHERE NOT EXISTS (
        SELECT 1
        FROM dbo.Stoklar s WITH (UPDLOCK, HOLDLOCK, INDEX(PK_Stoklar))
        WHERE s.DepoID = es.DepoID AND s.UrunID = es.UrunID
    )
    ORDER BY es.DepoID ASC, es.UrunID ASC;

    -- 7. Hedef Depodaki Stok Bakiyesini Artir (D08, D12)
    UPDATE s
    SET
        s.Miktar = s.Miktar + yo.ToplamIadeMiktari,
        s.SonGuncellemeTarihi = DATEADD(HOUR, 3, SYSUTCDATETIME())
    FROM dbo.Stoklar s WITH (INDEX(PK_Stoklar))
    INNER JOIN (
        SELECT DepoID, UrunID, SUM(IadeMiktari) AS ToplamIadeMiktari
        FROM @YeniOnaylananlar
        GROUP BY DepoID, UrunID
    ) yo ON s.DepoID = yo.DepoID AND s.UrunID = yo.UrunID;

    -- 8. Stok Defterine 'IADE' Hareketi Ekle (Yon = 1) (D07, D08, T04.02, T04.03, T04.07, T04.09, T04.10, T04.13)
    INSERT INTO dbo.StokHareketleri
    (
        DepoID,
        UrunID,
        HareketTipi,
        Yon,
        Miktar,
        ReferansTipi,
        ReferansID,
        Aciklama,
        HareketTarihi,
        KayitOlusturan
    )
    SELECT
        yo.DepoID,
        yo.UrunID,
        'IADE',
        1,
        yo.IadeMiktari,
        'IADE',
        yo.IadeID,
        CONCAT(N'Iade kabul: IadeID=', yo.IadeID, N', SiparisDetayID=', yo.SiparisDetayID),
        DATEADD(HOUR, 3, SYSUTCDATETIME()),
        SUSER_SNAME()
    FROM @YeniOnaylananlar yo
    ORDER BY yo.IadeID ASC;
END;
GO
