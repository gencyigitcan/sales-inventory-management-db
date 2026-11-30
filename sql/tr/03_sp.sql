/*
===============================================================================
  03_sp.sql
  Veritabanı Motoru : Microsoft SQL Server 2019+ (Uyumluluk Seviyesi: 150+)
  Proje             : Satış ve Stok Yönetimi (Sales & Inventory Management)
  Bileşen           : 03_sp.sql (Saklı Yordam / Stored Procedure)
  Bağımlılıklar     : sql/01_schema.sql (Tablolar, Kısıtlar, Tipler, Sıralar)
  Sözleşmeler       : docs/DECISIONS.md (D01-D09, D20), docs/DATA_DICTIONARY.md (§4.1, §4.2)
  Oluşturulan Nesne :
    - dbo.sp_SiparisOlustur (Atomik Sipariş Oluşturma Saklı Yordamı)
  
  MİMARİ VE EŞZAMANLILIK (CONCURRENCY) İLKELERİ:
    1. ANSI Uyumluluğu:
       - Filtrelenmiş indeksler ve SiparisDetaylari hesaplanan (PERSISTED) kolonlarının
         hata üretmemesi (Msg 1934) için her DDL partisinde SET ANSI_NULLS ON ve
         SET QUOTED_IDENTIFIER ON zorunlu kılınmıştır.
    2. Atomik İşlem Bütünlüğü (All-or-Nothing):
       - SET XACT_ABORT ON ve TRY...CATCH mimarisiyle işlem esnasında herhangi bir
         hata durumunda tüm adımlar eksiksiz geri alınır (ROLLBACK TRANSACTION).
    3. TOCTOU (Time-of-Check to Time-of-Use) Yarış Durumu Koruması:
       - Parametre null/pozitiflik kontrolü transaction öncesinde yapılır.
       - Müşteri, adres, depo, çalışan ve ürün aktiflik doğrulamaları transaction
         içerisinde HOLDLOCK ile korunarak okunur; okuma ile yazma arasında durum
         değişimi engellenir.
    4. Negatif Stok ve Deadlock Engelleme Stratejisi:
       - Sipariş kalemleri UrunID ASC sıralı kümelenmiş indeksli (CLUSTERED PK)
         tablo değişkenine toplanır (deterministik sıralama).
       - dbo.Stoklar tablosundaki satırlar UPDLOCK, HOLDLOCK, INDEX(PK_Stoklar)
         ve FORCE ORDER, LOOP JOIN, MAXDOP 1 ipuçlarıyla kilitlenir. Böylece ters
         yönlü kilitlenme döngüleri (deadlock cycle) matematiksel olarak imkansız kılınır.
    5. Müşteri İndirim ve Fiyat Snapshot Güvenliği:
       - Ürünün güncel BirimFiyat'ı ve müşterinin anlık IndirimOrani satırlara
         kopyalanır; gelecekteki fiyat/indirim değişimlerinden geçmiş siparişler etkilenmez.
===============================================================================
*/

USE SatisStokDB;
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

-- 1. Table-Valued Parameter (TVP) Tipinin Güvenli Varlık Denetimi
IF TYPE_ID(N'dbo.SiparisKalemType') IS NULL
BEGIN
    CREATE TYPE dbo.SiparisKalemType AS TABLE
    (
        UrunID INT           NOT NULL,
        Miktar DECIMAL(18,2) NOT NULL
    );
END;
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

-------------------------------------------------------------------------------
-- 2. dbo.sp_SiparisOlustur Saklı Yordamı
-------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.sp_SiparisOlustur
    @MusteriID   INT,
    @AdresID     INT,
    @DepoID      INT,
    @CalisanID   INT,
    @Kalemler    dbo.SiparisKalemType READONLY,
    @SiparisNotu NVARCHAR(500) = NULL,
    @SiparisID   INT = NULL OUTPUT
AS
BEGIN
    -- Performans optimizasyonu ve satır sayısı mesajlarının kapatılması
    SET NOCOUNT ON;
    -- Çalışma anındaki SQL hatalarında otomatik transaction iptali güvenliği
    SET XACT_ABORT ON;
    -- Başlangıçta çıktı parametresinin sıfırlanması
    SET @SiparisID = NULL;

    BEGIN TRY
        -----------------------------------------------------------------------
        -- ADIM 1: Parametre Varlık ve Biçim Doğrulamaları (Transaction Öncesi)
        -----------------------------------------------------------------------
        -- 1.1 Zorunlu anahtar parametrelerin NULL kontrolü (THROW 50001)
        IF @MusteriID IS NULL
           OR @AdresID IS NULL
           OR @DepoID IS NULL
           OR @CalisanID IS NULL
        BEGIN
            THROW 50001, N'MusteriID, AdresID, DepoID ve CalisanID parametreleri NULL olamaz.', 1;
        END;

        -- 1.2 Sipariş kalem listesinin boş olmaması kontrolü (THROW 50002)
        IF NOT EXISTS (SELECT 1 FROM @Kalemler)
        BEGIN
            THROW 50002, N'Kalemler listesi bos olamaz.', 1;
        END;

        -- 1.3 Kalemlerde geçersiz UrunID ve negatif/sıfır miktar kontrolü (THROW 50003)
        IF EXISTS (
            SELECT 1
            FROM @Kalemler
            WHERE UrunID IS NULL
               OR Miktar IS NULL
               OR Miktar <= 0.00
        )
        BEGIN
            THROW 50003, N'Tum siparis kalemlerinde UrunID dolu ve Miktar sifirdan buyuk olmalidir.', 1;
        END;

        -- 1.4 Aynı siparişte tekrarlanan ürünlerin miktarlarını deterministik olarak toplama
        -- UrunID ASC Clustered Primary Key ile satırlar kilitlenme sırasına hazırlanır
        DECLARE @NormalizeKalemler TABLE
        (
            UrunID INT           NOT NULL,
            Miktar DECIMAL(18,2) NOT NULL,
            PRIMARY KEY CLUSTERED (UrunID ASC)
        );

        INSERT INTO @NormalizeKalemler (UrunID, Miktar)
        SELECT
            k.UrunID,
            SUM(k.Miktar)
        FROM @Kalemler k
        GROUP BY k.UrunID;

        -----------------------------------------------------------------------
        -- ADIM 2: Transaction Başlatma ve TOCTOU Güvenli Varlık Doğrulamaları
        -----------------------------------------------------------------------
        BEGIN TRANSACTION;

        -- 2.1 Müşteri varlık, aktiflik ve indirim oranı denetimi (HOLDLOCK)
        DECLARE
            @MusteriAktif   BIT          = NULL,
            @MusteriIndirim DECIMAL(5,2) = NULL;

        SELECT
            @MusteriAktif   = m.AktifMi,
            @MusteriIndirim = m.IndirimOrani
        FROM dbo.Musteriler m WITH (HOLDLOCK)
        WHERE m.MusteriID = @MusteriID;

        IF @MusteriAktif IS NULL OR @MusteriAktif = 0
        BEGIN
            THROW 50004, N'Gecersiz veya pasif musteri.', 1;
        END;

        -- 2.2 Teslimat adresi aidiyet ve aktiflik denetimi (HOLDLOCK)
        DECLARE
            @AdresMusteriID INT = NULL,
            @AdresAktif     BIT = NULL;

        SELECT
            @AdresMusteriID = ma.MusteriID,
            @AdresAktif     = ma.AktifMi
        FROM dbo.MusteriAdresleri ma WITH (HOLDLOCK)
        WHERE ma.AdresID = @AdresID;

        IF @AdresMusteriID IS NULL OR @AdresMusteriID <> @MusteriID
        BEGIN
            THROW 50005, N'Teslimat adresi bulunamadi veya belirtilen musteriye ait degil.', 1;
        END;

        IF @AdresAktif = 0
        BEGIN
            THROW 50006, N'Secilen teslimat adresi pasif durumdadir.', 1;
        END;

        -- 2.3 Depo varlık ve aktiflik denetimi (HOLDLOCK)
        IF NOT EXISTS (
            SELECT 1
            FROM dbo.Depolar d WITH (HOLDLOCK)
            WHERE d.DepoID = @DepoID
              AND d.AktifMi = 1
        )
        BEGIN
            THROW 50007, N'Gecersiz veya pasif depo.', 1;
        END;

        -- 2.4 Satışı gerçekleştiren çalışan varlık ve aktiflik denetimi (HOLDLOCK)
        IF NOT EXISTS (
            SELECT 1
            FROM dbo.Calisanlar c WITH (HOLDLOCK)
            WHERE c.CalisanID = @CalisanID
              AND c.AktifMi = 1
        )
        BEGIN
            THROW 50008, N'Gecersiz veya pasif calisan.', 1;
        END;

        -- 2.5 Ürünlerin ana bilgilerini (Fiyat, KDV, Aktiflik) UrunID ASC sırasıyla kilitleme ve kopyalama
        DECLARE @UrunSnapshot TABLE
        (
            UrunID     INT           NOT NULL,
            StokKodu   NVARCHAR(50)  NOT NULL,
            UrunAdi    NVARCHAR(200) NOT NULL,
            BirimFiyat DECIMAL(19,4) NOT NULL,
            KDVOrani   DECIMAL(5,2)  NOT NULL,
            AktifMi    BIT           NOT NULL,
            PRIMARY KEY CLUSTERED (UrunID ASC)
        );

        INSERT INTO @UrunSnapshot (UrunID, StokKodu, UrunAdi, BirimFiyat, KDVOrani, AktifMi)
        SELECT
            u.UrunID,
            u.StokKodu,
            u.UrunAdi,
            u.BirimFiyat,
            u.KDVOrani,
            u.AktifMi
        FROM @NormalizeKalemler k
        INNER JOIN dbo.Urunler u WITH (HOLDLOCK)
            ON u.UrunID = k.UrunID
        ORDER BY k.UrunID ASC
        OPTION (FORCE ORDER, LOOP JOIN, MAXDOP 1);

        -- Pasif veya katalogda bulunmayan ürün kontrolü (THROW 50009)
        IF EXISTS (
            SELECT 1
            FROM @NormalizeKalemler k
            LEFT JOIN @UrunSnapshot u
                ON u.UrunID = k.UrunID
            WHERE u.UrunID IS NULL
               OR u.AktifMi = 0
        )
        BEGIN
            THROW 50009, N'Siparis kalemleri gecersiz veya pasif urun iceriyor.', 1;
        END;

        -----------------------------------------------------------------------
        -- ADIM 3: Deterministik Sıralı Stok Kilitleme (UPDLOCK, HOLDLOCK)
        -----------------------------------------------------------------------
        -- Deadlock oluşumunu engellemek amacıyla ilgili depodaki stok satırları
        -- kesin olarak UrunID ASC sırasında kilitlenir.
        DECLARE @LockedStocks TABLE
        (
            UrunID       INT           NOT NULL,
            MevcutMiktar DECIMAL(18,2) NOT NULL,
            PRIMARY KEY CLUSTERED (UrunID ASC)
        );

        INSERT INTO @LockedStocks (UrunID, MevcutMiktar)
        SELECT
            k.UrunID,
            ISNULL(s.Miktar, 0.00)
        FROM @NormalizeKalemler k
        LEFT JOIN dbo.Stoklar s WITH (UPDLOCK, HOLDLOCK, INDEX(PK_Stoklar))
            ON s.DepoID = @DepoID
           AND s.UrunID = k.UrunID
        ORDER BY k.UrunID ASC
        OPTION (FORCE ORDER, LOOP JOIN, MAXDOP 1);

        -----------------------------------------------------------------------
        -- ADIM 4: Hep ya da Hiç (All-or-Nothing) Stok Yeterlilik Denetimi
        -----------------------------------------------------------------------
        -- Talep edilen miktar mevcut stoktan büyükse işlem reddedilir ve
        -- yetersiz olan tüm ürünler ayrıntılı bir mesajla kullanıcıya bildirilir.
        IF EXISTS (
            SELECT 1
            FROM @NormalizeKalemler k
            LEFT JOIN @LockedStocks ls
                ON ls.UrunID = k.UrunID
            WHERE k.Miktar > ISNULL(ls.MevcutMiktar, 0.00)
        )
        BEGIN
            DECLARE @InsuffList NVARCHAR(MAX);

            -- Yetersiz ürünleri birleştirerek açıklayıcı hata metni oluşturma
            SELECT @InsuffList = STRING_AGG(
                CAST(
                    CONCAT(
                        N'UrunID=', k.UrunID,
                        N', StokKodu=', u.StokKodu,
                        N', UrunAdi=', u.UrunAdi,
                        N', IstenenMiktar=', k.Miktar,
                        N', MevcutMiktar=', ISNULL(ls.MevcutMiktar, 0.00)
                    ) AS NVARCHAR(MAX)
                ),
                N'; '
            ) WITHIN GROUP (ORDER BY k.UrunID ASC)
            FROM @NormalizeKalemler k
            INNER JOIN @UrunSnapshot u
                ON u.UrunID = k.UrunID
            LEFT JOIN @LockedStocks ls
                ON ls.UrunID = k.UrunID
            WHERE k.Miktar > ISNULL(ls.MevcutMiktar, 0.00);

            -- SQL Server THROW mesaj sınırı olan 2048 karaktere uygun kırpma
            DECLARE @ErrMsg NVARCHAR(2000) = LEFT(CONCAT(N'Yetersiz stok: ', @InsuffList), 1950);
            THROW 50010, @ErrMsg, 1;
        END;

        -----------------------------------------------------------------------
        -- ADIM 5: Atomik Sipariş Kaydı, Stok Düşümü ve Defter Kayıtları
        -----------------------------------------------------------------------
        DECLARE @IslemZamani DATETIME2(7) = DATEADD(HOUR, 3, SYSUTCDATETIME());

        -- 5.1 Sipariş başlık kaydının eklenmesi (SiparisNo varsayılan diziden üretilir)
        INSERT INTO dbo.Siparisler
        (
            MusteriID,
            AdresID,
            DepoID,
            CalisanID,
            SiparisTarihi,
            SiparisDurumu,
            ParaBirimi,
            AraToplam,
            ToplamIndirim,
            ToplamKDV,
            GenelToplam,
            SiparisNotu,
            OlusturmaTarihi
        )
        VALUES
        (
            @MusteriID,
            @AdresID,
            @DepoID,
            @CalisanID,
            @IslemZamani,
            'ONAYLANDI',
            'TRY',
            0.0000,
            0.0000,
            0.0000,
            0.0000,
            @SiparisNotu,
            @IslemZamani
        );

        -- Yeni üretilen identity sipariş anahtarını yakalama
        SET @SiparisID = CAST(SCOPE_IDENTITY() AS INT);

        -- 5.2 Sipariş detay satırlarının snapshot fiyat ve indirimle eklenmesi
        -- Satır tutarları, indirimler ve KDV'ler PERSISTED kolonlar tarafından otomatik hesaplanır
        INSERT INTO dbo.SiparisDetaylari
        (
            SiparisID,
            UrunID,
            Miktar,
            BirimFiyat,
            IndirimOrani,
            KDVOrani
        )
        SELECT
            @SiparisID,
            k.UrunID,
            k.Miktar,
            u.BirimFiyat,
            @MusteriIndirim,
            u.KDVOrani
        FROM @NormalizeKalemler k
        INNER JOIN @UrunSnapshot u
            ON u.UrunID = k.UrunID
        ORDER BY k.UrunID ASC;

        -- 5.3 Sipariş başlık toplamlarının satır toplamları üzerinden güncellenmesi
        ;WITH LineTotals AS
        (
            SELECT
                sd.SiparisID,
                SUM(sd.SatirBrutTutar) AS AraToplam,
                SUM(sd.IndirimTutari)  AS ToplamIndirim,
                SUM(sd.KDVTutari)      AS ToplamKDV,
                SUM(sd.SatirToplami)   AS GenelToplam
            FROM dbo.SiparisDetaylari sd
            WHERE sd.SiparisID = @SiparisID
            GROUP BY sd.SiparisID
        )
        UPDATE s
        SET
            s.AraToplam     = lt.AraToplam,
            s.ToplamIndirim = lt.ToplamIndirim,
            s.ToplamKDV     = lt.ToplamKDV,
            s.GenelToplam   = lt.GenelToplam
        FROM dbo.Siparisler s
        INNER JOIN LineTotals lt
            ON lt.SiparisID = s.SiparisID;

        -- 5.4 İlgili depodaki stok bakiyelerinin düşülmesi
        UPDATE s
        SET
            s.Miktar              = s.Miktar - k.Miktar,
            s.SonGuncellemeTarihi = @IslemZamani
        FROM @NormalizeKalemler k
        INNER JOIN dbo.Stoklar s WITH (INDEX(PK_Stoklar))
            ON s.DepoID = @DepoID
           AND s.UrunID = k.UrunID
        OPTION (FORCE ORDER, LOOP JOIN, MAXDOP 1);

        -- 5.5 Çift kayıtlı denetim defterine (Ledger) stok çıkış hareketinin işlenmesi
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
            @DepoID,
            k.UrunID,
            'CIKIS',
            -1,
            k.Miktar,
            'SIPARIS',
            @SiparisID,
            LEFT(CONCAT(N'Siparis satisi #', @SiparisID), 300),
            @IslemZamani,
            SUSER_SNAME()
        FROM @NormalizeKalemler k
        ORDER BY k.UrunID ASC;

        -- Tüm adımlar başarıyla tamamlandı: Transaction'ı onayla
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        -- Hata durumunda açık transaction varsa derhal geri al (Rollback)
        IF @@TRANCOUNT > 0
        BEGIN
            ROLLBACK TRANSACTION;
        END;
        -- Hata durumunda SiparisID çıktısını sıfırla
        SET @SiparisID = NULL;
        -- Yakalanan hatayı çağıran istemciye yeniden fırlat
        THROW;
    END CATCH;
END;
GO
