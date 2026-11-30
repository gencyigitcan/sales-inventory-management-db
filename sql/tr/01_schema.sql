/*
===============================================================================
  01_schema.sql
  Proje     : Satış ve Stok Yönetimi Veritabanı (Sales & Inventory Management)
  Hedef     : Microsoft SQL Server 2019+ (Uyumluluk Seviyesi: 150+)
  Şema      : dbo
  Sözleşme  : docs/DECISIONS.md (D01-D20), docs/DATA_DICTIONARY.md
  Nesneler  : 1 Sequence (dbo.Seq_SiparisNo), 1 TVP Tipi (dbo.SiparisKalemType),
              20 İş Tablosu, PK'lar, 28 FK (ON DELETE/UPDATE NO ACTION),
              CHECK Kısıtları, DEFAULT Değerleri (UTC+3), UNIQUE Kısıtlar,
              Filtrelenmiş Benzersiz İndeksler ve Performans İndeksleri.
  Güvenlik  : Tekrar çalıştırılabilir (Idempotent): Bağımlılık sırasına ters olarak
              (çocuk tablodan ebeveyne) temizleme yapar.
===============================================================================
*/

USE SatisStokDB;
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET NOCOUNT ON;

-------------------------------------------------------------------------------
-- 1. Tabloların Temiz Silinmesi (Ters Bağımlılık Sırası: Çocuk -> Ebeveyn)
-------------------------------------------------------------------------------
DROP TABLE IF EXISTS dbo.FiyatGecmisi;
DROP TABLE IF EXISTS dbo.Iadeler;
DROP TABLE IF EXISTS dbo.Kargolar;
DROP TABLE IF EXISTS dbo.Odemeler;
DROP TABLE IF EXISTS dbo.SiparisDetaylari;
DROP TABLE IF EXISTS dbo.Siparisler;
DROP TABLE IF EXISTS dbo.Calisanlar;
DROP TABLE IF EXISTS dbo.Departmanlar;
DROP TABLE IF EXISTS dbo.StokHareketleri;
DROP TABLE IF EXISTS dbo.Stoklar;
DROP TABLE IF EXISTS dbo.Depolar;
DROP TABLE IF EXISTS dbo.UrunTedarikci;
DROP TABLE IF EXISTS dbo.Tedarikciler;
DROP TABLE IF EXISTS dbo.Urunler;
DROP TABLE IF EXISTS dbo.Markalar;
DROP TABLE IF EXISTS dbo.Kategoriler;
DROP TABLE IF EXISTS dbo.MusteriAdresleri;
DROP TABLE IF EXISTS dbo.Musteriler;
DROP TABLE IF EXISTS dbo.Sehirler;
DROP TABLE IF EXISTS dbo.Ulkeler;

-------------------------------------------------------------------------------
-- 2. Yardımcı Sıra Numarası (Sequence) ve Tablo Tipi (TVP)
-------------------------------------------------------------------------------
IF OBJECT_ID(N'dbo.Seq_SiparisNo', N'SO') IS NULL
BEGIN
    -- Sipariş numarası üretimi için sıralı numara üretici
    CREATE SEQUENCE dbo.Seq_SiparisNo
        AS BIGINT
        START WITH 100001
        INCREMENT BY 1
        NO CYCLE;
END
ELSE
BEGIN
    ALTER SEQUENCE dbo.Seq_SiparisNo RESTART WITH 100001;
END;

IF TYPE_ID(N'dbo.SiparisKalemType') IS NULL
BEGIN
    -- Sipariş oluşturma prosedürüne parametre olarak geçilen ürün-miktar tablosu tipi
    CREATE TYPE dbo.SiparisKalemType AS TABLE
    (
        UrunID INT           NOT NULL,
        Miktar DECIMAL(18,2) NOT NULL
    );
END;
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET NOCOUNT ON;

-------------------------------------------------------------------------------
-- 3. 20 Ana ve İşlem Tablosu (İlişki ve Bağımlılık Sırasına Göre)
-------------------------------------------------------------------------------

-- ============================================================================
-- 3.1 dbo.Ulkeler
-- Açıklama: Dağıtım ağının faaliyet gösterdiği ve tedarik sağladığı ülkeleri tutar.
-- Kurallar: UlkeKodu 2 karakterli ISO standardında ve büyük harf olmak zorundadır.
-- ============================================================================
CREATE TABLE dbo.Ulkeler
(
    UlkeID          INT           IDENTITY(1,1) NOT NULL,
    UlkeKodu        CHAR(2)       NOT NULL,
    UlkeAdi         NVARCHAR(100) NOT NULL,
    AktifMi         BIT           NOT NULL CONSTRAINT DF_Ulkeler_AktifMi DEFAULT (1),
    OlusturmaTarihi DATETIME2(7)  NOT NULL CONSTRAINT DF_Ulkeler_OlusturmaTarihi DEFAULT (DATEADD(HOUR, 3, SYSUTCDATETIME())),
    CONSTRAINT PK_Ulkeler          PRIMARY KEY CLUSTERED (UlkeID),
    CONSTRAINT UQ_Ulkeler_UlkeKodu UNIQUE NONCLUSTERED (UlkeKodu),
    CONSTRAINT UQ_Ulkeler_UlkeAdi  UNIQUE NONCLUSTERED (UlkeAdi),
    CONSTRAINT CK_Ulkeler_UlkeKodu CHECK (LEN(LTRIM(RTRIM(UlkeKodu))) = 2 AND UlkeKodu = UPPER(UlkeKodu)),
    CONSTRAINT CK_Ulkeler_UlkeAdi  CHECK (LEN(LTRIM(RTRIM(UlkeAdi))) > 0)
);

-- ============================================================================
-- 3.2 dbo.Sehirler
-- Açıklama: Müşteri teslimat adresleri, depolar ve tedarikçilerin bağlı olduğu şehirler.
-- Kurallar: UlkeID üzerinden Ulkeler tablosuna bağlıdır; aynı ülkede mükerrer şehir adı açılamaz.
-- ============================================================================
CREATE TABLE dbo.Sehirler
(
    SehirID         INT           IDENTITY(1,1) NOT NULL,
    UlkeID          INT           NOT NULL,
    SehirKodu       NVARCHAR(20)  NULL,
    SehirAdi        NVARCHAR(100) NOT NULL,
    AktifMi         BIT           NOT NULL CONSTRAINT DF_Sehirler_AktifMi DEFAULT (1),
    OlusturmaTarihi DATETIME2(7)  NOT NULL CONSTRAINT DF_Sehirler_OlusturmaTarihi DEFAULT (DATEADD(HOUR, 3, SYSUTCDATETIME())),
    CONSTRAINT PK_Sehirler                PRIMARY KEY CLUSTERED (SehirID),
    CONSTRAINT FK_Sehirler_Ulkeler        FOREIGN KEY (UlkeID) REFERENCES dbo.Ulkeler(UlkeID) ON DELETE NO ACTION ON UPDATE NO ACTION,
    CONSTRAINT UQ_Sehirler_Ulke_SehirAdi  UNIQUE NONCLUSTERED (UlkeID, SehirAdi),
    CONSTRAINT CK_Sehirler_SehirAdi       CHECK (LEN(LTRIM(RTRIM(SehirAdi))) > 0)
);

-- ============================================================================
-- 3.3 dbo.Musteriler
-- Açıklama: Bireysel ve kurumsal müşteri ana verisini, iletişim bilgilerini ve indirim hakkını tutar.
-- Kurallar: MusteriTipi BIREYSEL veya KURUMSAL olmalıdır; Bireyselde Ad/Soyad, Kurumsalda Unvan zorunludur.
--           IndirimOrani %0 ile %30 arasında tanımlanabilir.
-- ============================================================================
CREATE TABLE dbo.Musteriler
(
    MusteriID        INT           IDENTITY(1,1) NOT NULL,
    MusteriKodu      NVARCHAR(30)  NOT NULL,
    MusteriTipi      VARCHAR(20)   NOT NULL CONSTRAINT DF_Musteriler_MusteriTipi DEFAULT ('BIREYSEL'),
    Ad               NVARCHAR(100) NOT NULL,
    Soyad            NVARCHAR(100) NULL,
    Unvan            NVARCHAR(200) NULL,
    Email            NVARCHAR(150) NOT NULL,
    Telefon          NVARCHAR(30)  NULL,
    VergiNo          NVARCHAR(20)  NULL,
    IndirimOrani     DECIMAL(5,2)  NOT NULL CONSTRAINT DF_Musteriler_IndirimOrani DEFAULT (0.00),
    AktifMi          BIT           NOT NULL CONSTRAINT DF_Musteriler_AktifMi DEFAULT (1),
    KayitTarihi      DATETIME2(7)  NOT NULL CONSTRAINT DF_Musteriler_KayitTarihi DEFAULT (DATEADD(HOUR, 3, SYSUTCDATETIME())),
    GuncellemeTarihi DATETIME2(7)  NULL,
    CONSTRAINT PK_Musteriler                  PRIMARY KEY CLUSTERED (MusteriID),
    CONSTRAINT UQ_Musteriler_MusteriKodu      UNIQUE NONCLUSTERED (MusteriKodu),
    CONSTRAINT UQ_Musteriler_Email            UNIQUE NONCLUSTERED (Email),
    CONSTRAINT CK_Musteriler_MusteriKodu      CHECK (LEN(LTRIM(RTRIM(MusteriKodu))) > 0),
    CONSTRAINT CK_Musteriler_MusteriTipi      CHECK (MusteriTipi IN ('BIREYSEL', 'KURUMSAL')),
    CONSTRAINT CK_Musteriler_Ad               CHECK (LEN(LTRIM(RTRIM(Ad))) > 0),
    CONSTRAINT CK_Musteriler_Soyad            CHECK (MusteriTipi = 'KURUMSAL' OR (Soyad IS NOT NULL AND LEN(LTRIM(RTRIM(Soyad))) > 0)),
    CONSTRAINT CK_Musteriler_Unvan            CHECK (MusteriTipi = 'BIREYSEL' OR (Unvan IS NOT NULL AND LEN(LTRIM(RTRIM(Unvan))) > 0)),
    CONSTRAINT CK_Musteriler_Email            CHECK (Email LIKE '%_@__%.__%'),
    CONSTRAINT CK_Musteriler_IndirimOrani     CHECK (IndirimOrani >= 0.00 AND IndirimOrani <= 30.00),
    CONSTRAINT CK_Musteriler_GuncellemeTarihi CHECK (GuncellemeTarihi IS NULL OR GuncellemeTarihi >= KayitTarihi)
);

-- ============================================================================
-- 3.4 dbo.MusteriAdresleri
-- Açıklama: Müşterilere ait teslimat ve fatura adresleri.
-- Kurallar: Siparişlerin adres sahipliğini garanti etmek için (MusteriID, AdresID) bileşik tekil
--           kısıtı içerir. Her müşterinin en fazla 1 varsayılan aktif adresi olabilir.
-- ============================================================================
CREATE TABLE dbo.MusteriAdresleri
(
    AdresID         INT           IDENTITY(1,1) NOT NULL,
    MusteriID       INT           NOT NULL,
    SehirID         INT           NOT NULL,
    AdresBasligi    NVARCHAR(50)  NOT NULL,
    AdresTipi       VARCHAR(20)   NOT NULL CONSTRAINT DF_MusteriAdresleri_AdresTipi DEFAULT ('TESLIMAT'),
    AcikAdres       NVARCHAR(500) NOT NULL,
    PostaKodu       NVARCHAR(20)  NULL,
    VarsayilanMi    BIT           NOT NULL CONSTRAINT DF_MusteriAdresleri_VarsayilanMi DEFAULT (0),
    AktifMi         BIT           NOT NULL CONSTRAINT DF_MusteriAdresleri_AktifMi DEFAULT (1),
    OlusturmaTarihi DATETIME2(7)  NOT NULL CONSTRAINT DF_MusteriAdresleri_OlusturmaTarihi DEFAULT (DATEADD(HOUR, 3, SYSUTCDATETIME())),
    CONSTRAINT PK_MusteriAdresleri                PRIMARY KEY CLUSTERED (AdresID),
    CONSTRAINT FK_MusteriAdresleri_Musteriler     FOREIGN KEY (MusteriID) REFERENCES dbo.Musteriler(MusteriID) ON DELETE NO ACTION ON UPDATE NO ACTION,
    CONSTRAINT FK_MusteriAdresleri_Sehirler       FOREIGN KEY (SehirID)   REFERENCES dbo.Sehirler(SehirID)     ON DELETE NO ACTION ON UPDATE NO ACTION,
    CONSTRAINT UQ_MusteriAdresleri_Musteri_Adres  UNIQUE NONCLUSTERED (MusteriID, AdresID),
    CONSTRAINT CK_MusteriAdresleri_AdresBasligi   CHECK (LEN(LTRIM(RTRIM(AdresBasligi))) > 0),
    CONSTRAINT CK_MusteriAdresleri_AdresTipi      CHECK (AdresTipi IN ('TESLIMAT', 'FATURA', 'HER_IKISI')),
    CONSTRAINT CK_MusteriAdresleri_AcikAdres      CHECK (LEN(LTRIM(RTRIM(AcikAdres))) > 0)
);

-- ============================================================================
-- 3.5 dbo.Kategoriler
-- Açıklama: Hiyerarşik ağaç yapısında ürün kategorileri tablosu (Recursive CTE ile açılır).
-- Kurallar: UstKategoriID NULL ise ana kategoridir; kendine referans (kendine ebeveynlik) engellenmiştir.
-- ============================================================================
CREATE TABLE dbo.Kategoriler
(
    KategoriID      INT           IDENTITY(1,1) NOT NULL,
    UstKategoriID   INT           NULL,
    KategoriKodu    NVARCHAR(30)  NOT NULL,
    KategoriAdi     NVARCHAR(100) NOT NULL,
    Aciklama        NVARCHAR(300) NULL,
    AktifMi         BIT           NOT NULL CONSTRAINT DF_Kategoriler_AktifMi DEFAULT (1),
    OlusturmaTarihi DATETIME2(7)  NOT NULL CONSTRAINT DF_Kategoriler_OlusturmaTarihi DEFAULT (DATEADD(HOUR, 3, SYSUTCDATETIME())),
    CONSTRAINT PK_Kategoriler                    PRIMARY KEY CLUSTERED (KategoriID),
    CONSTRAINT FK_Kategoriler_UstKategori        FOREIGN KEY (UstKategoriID) REFERENCES dbo.Kategoriler(KategoriID) ON DELETE NO ACTION ON UPDATE NO ACTION,
    CONSTRAINT UQ_Kategoriler_KategoriKodu       UNIQUE NONCLUSTERED (KategoriKodu),
    CONSTRAINT UQ_Kategoriler_Ust_Ad             UNIQUE NONCLUSTERED (UstKategoriID, KategoriAdi),
    CONSTRAINT CK_Kategoriler_KendineReferansYasak CHECK (UstKategoriID IS NULL OR UstKategoriID <> KategoriID),
    CONSTRAINT CK_Kategoriler_KategoriKodu       CHECK (LEN(LTRIM(RTRIM(KategoriKodu))) > 0),
    CONSTRAINT CK_Kategoriler_KategoriAdi        CHECK (LEN(LTRIM(RTRIM(KategoriAdi))) > 0)
);

-- ============================================================================
-- 3.6 dbo.Markalar
-- Açıklama: Ürünlerin üretici marka bilgileri ve menşe ülke ilişkisi.
-- ============================================================================
CREATE TABLE dbo.Markalar
(
    MarkaID         INT           IDENTITY(1,1) NOT NULL,
    MarkaKodu       NVARCHAR(30)  NOT NULL,
    MarkaAdi        NVARCHAR(100) NOT NULL,
    UlkeID          INT           NULL,
    AktifMi         BIT           NOT NULL CONSTRAINT DF_Markalar_AktifMi DEFAULT (1),
    OlusturmaTarihi DATETIME2(7)  NOT NULL CONSTRAINT DF_Markalar_OlusturmaTarihi DEFAULT (DATEADD(HOUR, 3, SYSUTCDATETIME())),
    CONSTRAINT PK_Markalar           PRIMARY KEY CLUSTERED (MarkaID),
    CONSTRAINT FK_Markalar_Ulkeler   FOREIGN KEY (UlkeID) REFERENCES dbo.Ulkeler(UlkeID) ON DELETE NO ACTION ON UPDATE NO ACTION,
    CONSTRAINT UQ_Markalar_MarkaKodu UNIQUE NONCLUSTERED (MarkaKodu),
    CONSTRAINT UQ_Markalar_MarkaAdi  UNIQUE NONCLUSTERED (MarkaAdi),
    CONSTRAINT CK_Markalar_MarkaKodu CHECK (LEN(LTRIM(RTRIM(MarkaKodu))) > 0),
    CONSTRAINT CK_Markalar_MarkaAdi  CHECK (LEN(LTRIM(RTRIM(MarkaAdi))) > 0)
);

-- ============================================================================
-- 3.7 dbo.Urunler
-- Açıklama: Satışa sunulan ürün kataloğu, güncel birim liste fiyatı ve KDV oranları.
-- Kurallar: BirimFiyat negatif olamaz; KDV %0-%100 aralığındadır. Fiyat değişimi trigger ile loglanır.
-- ============================================================================
CREATE TABLE dbo.Urunler
(
    UrunID           INT            IDENTITY(1,1) NOT NULL,
    StokKodu         NVARCHAR(50)   NOT NULL,
    Barkod           NVARCHAR(50)   NULL,
    UrunAdi          NVARCHAR(200)  NOT NULL,
    KategoriID       INT            NOT NULL,
    MarkaID          INT            NOT NULL,
    Birim            NVARCHAR(20)   NOT NULL CONSTRAINT DF_Urunler_Birim DEFAULT (N'ADET'),
    BirimFiyat       DECIMAL(19,4)  NOT NULL,
    KDVOrani         DECIMAL(5,2)   NOT NULL CONSTRAINT DF_Urunler_KDVOrani DEFAULT (20.00),
    Aciklama         NVARCHAR(1000) NULL,
    AktifMi          BIT            NOT NULL CONSTRAINT DF_Urunler_AktifMi DEFAULT (1),
    OlusturmaTarihi  DATETIME2(7)   NOT NULL CONSTRAINT DF_Urunler_OlusturmaTarihi DEFAULT (DATEADD(HOUR, 3, SYSUTCDATETIME())),
    GuncellemeTarihi DATETIME2(7)   NULL,
    CONSTRAINT PK_Urunler                  PRIMARY KEY CLUSTERED (UrunID),
    CONSTRAINT FK_Urunler_Kategoriler      FOREIGN KEY (KategoriID) REFERENCES dbo.Kategoriler(KategoriID) ON DELETE NO ACTION ON UPDATE NO ACTION,
    CONSTRAINT FK_Urunler_Markalar         FOREIGN KEY (MarkaID)    REFERENCES dbo.Markalar(MarkaID)       ON DELETE NO ACTION ON UPDATE NO ACTION,
    CONSTRAINT UQ_Urunler_StokKodu         UNIQUE NONCLUSTERED (StokKodu),
    CONSTRAINT CK_Urunler_StokKodu         CHECK (LEN(LTRIM(RTRIM(StokKodu))) > 0),
    CONSTRAINT CK_Urunler_UrunAdi          CHECK (LEN(LTRIM(RTRIM(UrunAdi))) > 0),
    CONSTRAINT CK_Urunler_Birim            CHECK (Birim IN (N'ADET', N'KG', N'LT', N'MT', N'KUTU', N'PAKET')),
    CONSTRAINT CK_Urunler_BirimFiyat       CHECK (BirimFiyat >= 0.0000),
    CONSTRAINT CK_Urunler_KDVOrani         CHECK (KDVOrani >= 0.00 AND KDVOrani <= 100.00),
    CONSTRAINT CK_Urunler_GuncellemeTarihi CHECK (GuncellemeTarihi IS NULL OR GuncellemeTarihi >= OlusturmaTarihi)
);

-- ============================================================================
-- 3.8 dbo.Tedarikciler
-- Açıklama: Depolara mal temin eden toptancı ve üretici firma kayıtları.
-- ============================================================================
CREATE TABLE dbo.Tedarikciler
(
    TedarikciID     INT           IDENTITY(1,1) NOT NULL,
    TedarikciKodu   NVARCHAR(30)  NOT NULL,
    Unvan           NVARCHAR(200) NOT NULL,
    VergiNo         NVARCHAR(20)  NOT NULL,
    IletisimKisisi  NVARCHAR(100) NULL,
    Email           NVARCHAR(150) NULL,
    Telefon         NVARCHAR(30)  NULL,
    SehirID         INT           NOT NULL,
    Adres           NVARCHAR(500) NULL,
    AktifMi         BIT           NOT NULL CONSTRAINT DF_Tedarikciler_AktifMi DEFAULT (1),
    OlusturmaTarihi DATETIME2(7)  NOT NULL CONSTRAINT DF_Tedarikciler_OlusturmaTarihi DEFAULT (DATEADD(HOUR, 3, SYSUTCDATETIME())),
    CONSTRAINT PK_Tedarikciler               PRIMARY KEY CLUSTERED (TedarikciID),
    CONSTRAINT FK_Tedarikciler_Sehirler      FOREIGN KEY (SehirID) REFERENCES dbo.Sehirler(SehirID) ON DELETE NO ACTION ON UPDATE NO ACTION,
    CONSTRAINT UQ_Tedarikciler_TedarikciKodu UNIQUE NONCLUSTERED (TedarikciKodu),
    CONSTRAINT UQ_Tedarikciler_VergiNo       UNIQUE NONCLUSTERED (VergiNo),
    CONSTRAINT CK_Tedarikciler_TedarikciKodu CHECK (LEN(LTRIM(RTRIM(TedarikciKodu))) > 0),
    CONSTRAINT CK_Tedarikciler_Unvan         CHECK (LEN(LTRIM(RTRIM(Unvan))) > 0),
    CONSTRAINT CK_Tedarikciler_VergiNo       CHECK (LEN(LTRIM(RTRIM(VergiNo))) > 0),
    CONSTRAINT CK_Tedarikciler_Email         CHECK (Email IS NULL OR Email LIKE '%_@__%.__%')
);

-- ============================================================================
-- 3.9 dbo.UrunTedarikci (Çoka-Çok İlişki Tablosu)
-- Açıklama: Ürünler ile tedarikçiler arasındaki N:M ilişki, satınalma fiyatı ve temin süresi.
-- Kurallar: Bir ürün için aynı anda en fazla 1 aktif 'BirincilTedarikci' tanımlanabilir.
-- ============================================================================
CREATE TABLE dbo.UrunTedarikci
(
    UrunID                INT           NOT NULL,
    TedarikciID           INT           NOT NULL,
    TedarikciStokKodu     NVARCHAR(50)  NULL,
    AlisFiyati            DECIMAL(19,4) NOT NULL,
    MinimumSiparisMiktari DECIMAL(18,2) NOT NULL CONSTRAINT DF_UrunTedarikci_MinimumSiparisMiktari DEFAULT (1.00),
    TeminSuresiGun        INT           NOT NULL CONSTRAINT DF_UrunTedarikci_TeminSuresiGun DEFAULT (3),
    BirincilTedarikciMi   BIT           NOT NULL CONSTRAINT DF_UrunTedarikci_BirincilTedarikciMi DEFAULT (0),
    AktifMi               BIT           NOT NULL CONSTRAINT DF_UrunTedarikci_AktifMi DEFAULT (1),
    OlusturmaTarihi       DATETIME2(7)  NOT NULL CONSTRAINT DF_UrunTedarikci_OlusturmaTarihi DEFAULT (DATEADD(HOUR, 3, SYSUTCDATETIME())),
    CONSTRAINT PK_UrunTedarikci                       PRIMARY KEY CLUSTERED (UrunID, TedarikciID),
    CONSTRAINT FK_UrunTedarikci_Urunler               FOREIGN KEY (UrunID)      REFERENCES dbo.Urunler(UrunID)           ON DELETE NO ACTION ON UPDATE NO ACTION,
    CONSTRAINT FK_UrunTedarikci_Tedarikciler          FOREIGN KEY (TedarikciID) REFERENCES dbo.Tedarikciler(TedarikciID) ON DELETE NO ACTION ON UPDATE NO ACTION,
    CONSTRAINT CK_UrunTedarikci_AlisFiyati            CHECK (AlisFiyati >= 0.0000),
    CONSTRAINT CK_UrunTedarikci_MinimumSiparisMiktari CHECK (MinimumSiparisMiktari > 0.00),
    CONSTRAINT CK_UrunTedarikci_TeminSuresiGun        CHECK (TeminSuresiGun >= 0)
);

-- ============================================================================
-- 3.10 dbo.Depolar
-- Açıklama: Şirketin satış ve sevkiyat yaptığı fiziksel dağıtım merkezleri / depolar.
-- ============================================================================
CREATE TABLE dbo.Depolar
(
    DepoID          INT           IDENTITY(1,1) NOT NULL,
    DepoKodu        NVARCHAR(30)  NOT NULL,
    DepoAdi         NVARCHAR(100) NOT NULL,
    SehirID         INT           NOT NULL,
    Adres           NVARCHAR(500) NULL,
    Telefon         NVARCHAR(30)  NULL,
    AktifMi         BIT           NOT NULL CONSTRAINT DF_Depolar_AktifMi DEFAULT (1),
    OlusturmaTarihi DATETIME2(7)  NOT NULL CONSTRAINT DF_Depolar_OlusturmaTarihi DEFAULT (DATEADD(HOUR, 3, SYSUTCDATETIME())),
    CONSTRAINT PK_Depolar          PRIMARY KEY CLUSTERED (DepoID),
    CONSTRAINT FK_Depolar_Sehirler FOREIGN KEY (SehirID) REFERENCES dbo.Sehirler(SehirID) ON DELETE NO ACTION ON UPDATE NO ACTION,
    CONSTRAINT UQ_Depolar_DepoKodu UNIQUE NONCLUSTERED (DepoKodu),
    CONSTRAINT UQ_Depolar_DepoAdi  UNIQUE NONCLUSTERED (DepoAdi),
    CONSTRAINT CK_Depolar_DepoKodu CHECK (LEN(LTRIM(RTRIM(DepoKodu))) > 0),
    CONSTRAINT CK_Depolar_DepoAdi  CHECK (LEN(LTRIM(RTRIM(DepoAdi))) > 0)
);

-- ============================================================================
-- 3.11 dbo.Stoklar
-- Açıklama: Depo ve ürün bazında anlık fiziksel stok bakiyesini saklar.
-- Kurallar: Miktar hiçbir koşulda negatif olamaz (Miktar >= 0.00 CHECK kısıtı).
--           Tüm güncellemeler eşzamanlı kilitler altında denetlenir.
-- ============================================================================
CREATE TABLE dbo.Stoklar
(
    DepoID              INT           NOT NULL,
    UrunID              INT           NOT NULL,
    Miktar              DECIMAL(18,2) NOT NULL CONSTRAINT DF_Stoklar_Miktar DEFAULT (0.00),
    KritikStokSeviyesi  DECIMAL(18,2) NOT NULL CONSTRAINT DF_Stoklar_KritikStokSeviyesi DEFAULT (0.00),
    SonGuncellemeTarihi DATETIME2(7)  NOT NULL CONSTRAINT DF_Stoklar_SonGuncellemeTarihi DEFAULT (DATEADD(HOUR, 3, SYSUTCDATETIME())),
    CONSTRAINT PK_Stoklar                   PRIMARY KEY CLUSTERED (DepoID, UrunID),
    CONSTRAINT FK_Stoklar_Depolar           FOREIGN KEY (DepoID) REFERENCES dbo.Depolar(DepoID) ON DELETE NO ACTION ON UPDATE NO ACTION,
    CONSTRAINT FK_Stoklar_Urunler           FOREIGN KEY (UrunID) REFERENCES dbo.Urunler(UrunID) ON DELETE NO ACTION ON UPDATE NO ACTION,
    CONSTRAINT CK_Stoklar_Miktar_NonNeg     CHECK (Miktar >= 0.00),
    CONSTRAINT CK_Stoklar_KritikStokSeviyesi CHECK (KritikStokSeviyesi >= 0.00)
);

-- ============================================================================
-- 3.12 dbo.StokHareketleri
-- Açıklama: Değiştirilemez (append-only) çift kayıtlı stok hareket defteri (Ledger).
-- Kurallar: HareketTipi GIRIS/IADE ise Yon = +1; CIKIS ise Yon = -1 olmalıdır.
--           Stoklar.Miktar değeri, bu tablodaki SUM(Miktar * Yon) ile kuruşu kuruşuna örtüşür.
-- ============================================================================
CREATE TABLE dbo.StokHareketleri
(
    HareketID      BIGINT        IDENTITY(1,1) NOT NULL,
    DepoID         INT           NOT NULL,
    UrunID         INT           NOT NULL,
    HareketTipi    VARCHAR(20)   NOT NULL,
    Yon            SMALLINT      NOT NULL,
    Miktar         DECIMAL(18,2) NOT NULL,
    ReferansTipi   VARCHAR(30)   NOT NULL,
    ReferansID     INT           NULL,
    Aciklama       NVARCHAR(300) NULL,
    HareketTarihi  DATETIME2(7)  NOT NULL CONSTRAINT DF_StokHareketleri_HareketTarihi DEFAULT (DATEADD(HOUR, 3, SYSUTCDATETIME())),
    KayitOlusturan NVARCHAR(128) NOT NULL CONSTRAINT DF_StokHareketleri_KayitOlusturan DEFAULT (SUSER_SNAME()),
    CONSTRAINT PK_StokHareketleri              PRIMARY KEY CLUSTERED (HareketID),
    CONSTRAINT FK_StokHareketleri_Stoklar      FOREIGN KEY (DepoID, UrunID) REFERENCES dbo.Stoklar(DepoID, UrunID) ON DELETE NO ACTION ON UPDATE NO ACTION,
    CONSTRAINT CK_StokHareketleri_HareketTipi  CHECK (HareketTipi IN ('GIRIS', 'CIKIS', 'DUZELTME', 'IADE')),
    CONSTRAINT CK_StokHareketleri_Yon          CHECK (Yon IN (1, -1)),
    CONSTRAINT CK_StokHareketleri_Miktar       CHECK (Miktar > 0.00),
    CONSTRAINT CK_StokHareketleri_ReferansTipi CHECK (ReferansTipi IN ('BASLANGIC', 'SATIN_ALMA', 'SIPARIS', 'IADE', 'SAYIM_DUZELTME', 'TRANSFER')),
    CONSTRAINT CK_StokHareketleri_TipYon       CHECK (
        (HareketTipi IN ('GIRIS', 'IADE') AND Yon = 1)
        OR (HareketTipi = 'CIKIS' AND Yon = -1)
        OR (HareketTipi = 'DUZELTME' AND Yon IN (1, -1))
    )
);

-- ============================================================================
-- 3.13 dbo.Departmanlar
-- Açıklama: Şirket organizasyon yapısındaki iş birimleri ve satış departmanları.
-- ============================================================================
CREATE TABLE dbo.Departmanlar
(
    DepartmanID     INT           IDENTITY(1,1) NOT NULL,
    DepartmanKodu   NVARCHAR(30)  NOT NULL,
    DepartmanAdi    NVARCHAR(100) NOT NULL,
    AktifMi         BIT           NOT NULL CONSTRAINT DF_Departmanlar_AktifMi DEFAULT (1),
    OlusturmaTarihi DATETIME2(7)  NOT NULL CONSTRAINT DF_Departmanlar_OlusturmaTarihi DEFAULT (DATEADD(HOUR, 3, SYSUTCDATETIME())),
    CONSTRAINT PK_Departmanlar               PRIMARY KEY CLUSTERED (DepartmanID),
    CONSTRAINT UQ_Departmanlar_DepartmanKodu UNIQUE NONCLUSTERED (DepartmanKodu),
    CONSTRAINT UQ_Departmanlar_DepartmanAdi  UNIQUE NONCLUSTERED (DepartmanAdi),
    CONSTRAINT CK_Departmanlar_DepartmanKodu CHECK (LEN(LTRIM(RTRIM(DepartmanKodu))) > 0),
    CONSTRAINT CK_Departmanlar_DepartmanAdi  CHECK (LEN(LTRIM(RTRIM(DepartmanAdi))) > 0)
);

-- ============================================================================
-- 3.14 dbo.Calisanlar
-- Açıklama: Satış ve operasyon çalışanları. YoneticiID ile kendine referanslı kurumsal hiyerarşi oluşturur.
-- Kurallar: Kendine yöneticilik yasaklanmıştır (CK_Calisanlar_KendineYoneticiYasak).
--           En üst yönetici için YoneticiID IS NULL'dur.
-- ============================================================================
CREATE TABLE dbo.Calisanlar
(
    CalisanID       INT           IDENTITY(1,1) NOT NULL,
    SicilNo         NVARCHAR(30)  NOT NULL,
    Ad              NVARCHAR(100) NOT NULL,
    Soyad           NVARCHAR(100) NOT NULL,
    Email           NVARCHAR(150) NOT NULL,
    Telefon         NVARCHAR(30)  NULL,
    DepartmanID     INT           NOT NULL,
    YoneticiID      INT           NULL,
    Pozisyon        NVARCHAR(100) NOT NULL,
    IseGirisTarihi  DATETIME2(7)  NOT NULL CONSTRAINT DF_Calisanlar_IseGirisTarihi DEFAULT (DATEADD(HOUR, 3, SYSUTCDATETIME())),
    AktifMi         BIT           NOT NULL CONSTRAINT DF_Calisanlar_AktifMi DEFAULT (1),
    OlusturmaTarihi DATETIME2(7)  NOT NULL CONSTRAINT DF_Calisanlar_OlusturmaTarihi DEFAULT (DATEADD(HOUR, 3, SYSUTCDATETIME())),
    CONSTRAINT PK_Calisanlar                     PRIMARY KEY CLUSTERED (CalisanID),
    CONSTRAINT FK_Calisanlar_Departmanlar        FOREIGN KEY (DepartmanID) REFERENCES dbo.Departmanlar(DepartmanID) ON DELETE NO ACTION ON UPDATE NO ACTION,
    CONSTRAINT FK_Calisanlar_Yonetici            FOREIGN KEY (YoneticiID)  REFERENCES dbo.Calisanlar(CalisanID)     ON DELETE NO ACTION ON UPDATE NO ACTION,
    CONSTRAINT UQ_Calisanlar_SicilNo             UNIQUE NONCLUSTERED (SicilNo),
    CONSTRAINT UQ_Calisanlar_Email               UNIQUE NONCLUSTERED (Email),
    CONSTRAINT CK_Calisanlar_KendineYoneticiYasak CHECK (YoneticiID IS NULL OR YoneticiID <> CalisanID),
    CONSTRAINT CK_Calisanlar_SicilNo             CHECK (LEN(LTRIM(RTRIM(SicilNo))) > 0),
    CONSTRAINT CK_Calisanlar_Ad                  CHECK (LEN(LTRIM(RTRIM(Ad))) > 0),
    CONSTRAINT CK_Calisanlar_Soyad               CHECK (LEN(LTRIM(RTRIM(Soyad))) > 0),
    CONSTRAINT CK_Calisanlar_Email               CHECK (Email LIKE '%_@__%.__%'),
    CONSTRAINT CK_Calisanlar_Pozisyon            CHECK (LEN(LTRIM(RTRIM(Pozisyon))) > 0)
);

-- ============================================================================
-- 3.15 dbo.Siparisler
-- Açıklama: Satış siparişlerinin başlık bilgileri. Müşteri, adres, depo ve satıcı ilişkilerini kurar.
-- Kurallar: (MusteriID, AdresID) bileşik FK sayesinde sipariş adresinin siparişi veren müşteriye
--           ait olması veritabanı seviyesinde zorunlu kılınmıştır.
--           GenelToplam = AraToplam - ToplamIndirim + ToplamKDV eşitliği CHECK ile doğrulanır.
-- ============================================================================
CREATE TABLE dbo.Siparisler
(
    SiparisID        INT           IDENTITY(1,1) NOT NULL,
    SiparisNo        NVARCHAR(30)  NOT NULL CONSTRAINT DF_Siparisler_SiparisNo DEFAULT (CONCAT(N'SIP-', RIGHT('00000000' + CAST(NEXT VALUE FOR dbo.Seq_SiparisNo AS VARCHAR(12)), 8))),
    MusteriID        INT           NOT NULL,
    AdresID          INT           NOT NULL,
    DepoID           INT           NOT NULL,
    CalisanID        INT           NOT NULL,
    SiparisTarihi    DATETIME2(7)  NOT NULL CONSTRAINT DF_Siparisler_SiparisTarihi DEFAULT (DATEADD(HOUR, 3, SYSUTCDATETIME())),
    SiparisDurumu    VARCHAR(20)   NOT NULL CONSTRAINT DF_Siparisler_SiparisDurumu DEFAULT ('ONAYLANDI'),
    ParaBirimi       CHAR(3)       NOT NULL CONSTRAINT DF_Siparisler_ParaBirimi DEFAULT ('TRY'),
    AraToplam        DECIMAL(19,4) NOT NULL CONSTRAINT DF_Siparisler_AraToplam DEFAULT (0.0000),
    ToplamIndirim    DECIMAL(19,4) NOT NULL CONSTRAINT DF_Siparisler_ToplamIndirim DEFAULT (0.0000),
    ToplamKDV        DECIMAL(19,4) NOT NULL CONSTRAINT DF_Siparisler_ToplamKDV DEFAULT (0.0000),
    GenelToplam      DECIMAL(19,4) NOT NULL CONSTRAINT DF_Siparisler_GenelToplam DEFAULT (0.0000),
    SiparisNotu      NVARCHAR(500) NULL,
    OlusturmaTarihi  DATETIME2(7)  NOT NULL CONSTRAINT DF_Siparisler_OlusturmaTarihi DEFAULT (DATEADD(HOUR, 3, SYSUTCDATETIME())),
    GuncellemeTarihi DATETIME2(7)  NULL,
    CONSTRAINT PK_Siparisler                  PRIMARY KEY CLUSTERED (SiparisID),
    CONSTRAINT FK_Siparisler_Musteriler       FOREIGN KEY (MusteriID)          REFERENCES dbo.Musteriler(MusteriID)               ON DELETE NO ACTION ON UPDATE NO ACTION,
    CONSTRAINT FK_Siparisler_MusteriAdresleri FOREIGN KEY (MusteriID, AdresID) REFERENCES dbo.MusteriAdresleri(MusteriID, AdresID) ON DELETE NO ACTION ON UPDATE NO ACTION,
    CONSTRAINT FK_Siparisler_Depolar          FOREIGN KEY (DepoID)             REFERENCES dbo.Depolar(DepoID)                     ON DELETE NO ACTION ON UPDATE NO ACTION,
    CONSTRAINT FK_Siparisler_Calisanlar       FOREIGN KEY (CalisanID)          REFERENCES dbo.Calisanlar(CalisanID)               ON DELETE NO ACTION ON UPDATE NO ACTION,
    CONSTRAINT UQ_Siparisler_SiparisNo        UNIQUE NONCLUSTERED (SiparisNo),
    CONSTRAINT CK_Siparisler_SiparisNo        CHECK (LEN(LTRIM(RTRIM(SiparisNo))) > 0),
    CONSTRAINT CK_Siparisler_SiparisDurumu    CHECK (SiparisDurumu IN ('BEKLEMEDE', 'ONAYLANDI', 'HAZIRLANIYOR', 'KARGOLANDI', 'TESLIM_EDILDI', 'IPTAL')),
    CONSTRAINT CK_Siparisler_ParaBirimi       CHECK (ParaBirimi = 'TRY'),
    CONSTRAINT CK_Siparisler_AraToplam        CHECK (AraToplam >= 0.0000),
    CONSTRAINT CK_Siparisler_ToplamIndirim    CHECK (ToplamIndirim >= 0.0000 AND ToplamIndirim <= AraToplam),
    CONSTRAINT CK_Siparisler_ToplamKDV        CHECK (ToplamKDV >= 0.0000),
    CONSTRAINT CK_Siparisler_GenelToplam      CHECK (GenelToplam >= 0.0000),
    CONSTRAINT CK_Siparisler_TutarTutari      CHECK (GenelToplam = AraToplam - ToplamIndirim + ToplamKDV),
    CONSTRAINT CK_Siparisler_GuncellemeTarihi CHECK (GuncellemeTarihi IS NULL OR GuncellemeTarihi >= OlusturmaTarihi)
);

-- ============================================================================
-- 3.16 dbo.SiparisDetaylari
-- Açıklama: Sipariş edilen ürün kalemleri, anlık satış fiyatı ve müşteri indirim oranı snapshot'ı.
-- Hesaplanan Kolonlar: 5 adet PERSISTED NOT NULL kolon (SatirBrutTutar, IndirimTutari,
--                       SatirNetTutar, KDVTutari, SatirToplami) taban kolonlar üzerinden cebirsel
--                       olarak hesaplanır ve diskte saklanır; runtime hesaplama maliyetini sıfırlar.
-- ============================================================================
CREATE TABLE dbo.SiparisDetaylari
(
    SiparisDetayID INT           IDENTITY(1,1) NOT NULL,
    SiparisID      INT           NOT NULL,
    UrunID         INT           NOT NULL,
    Miktar         DECIMAL(18,2) NOT NULL,
    BirimFiyat     DECIMAL(19,4) NOT NULL,
    IndirimOrani   DECIMAL(5,2)  NOT NULL CONSTRAINT DF_SiparisDetaylari_IndirimOrani DEFAULT (0.00),
    KDVOrani       DECIMAL(5,2)  NOT NULL CONSTRAINT DF_SiparisDetaylari_KDVOrani DEFAULT (20.00),
    SatirBrutTutar AS CAST(ROUND(Miktar * BirimFiyat, 4) AS DECIMAL(19,4)) PERSISTED NOT NULL,
    IndirimTutari  AS CAST(ROUND(CAST(ROUND(Miktar * BirimFiyat, 4) AS DECIMAL(19,4)) * IndirimOrani * 0.01, 4) AS DECIMAL(19,4)) PERSISTED NOT NULL,
    SatirNetTutar  AS CAST(CAST(ROUND(Miktar * BirimFiyat, 4) AS DECIMAL(19,4)) - CAST(ROUND(CAST(ROUND(Miktar * BirimFiyat, 4) AS DECIMAL(19,4)) * IndirimOrani * 0.01, 4) AS DECIMAL(19,4)) AS DECIMAL(19,4)) PERSISTED NOT NULL,
    KDVTutari      AS CAST(ROUND((CAST(ROUND(Miktar * BirimFiyat, 4) AS DECIMAL(19,4)) - CAST(ROUND(CAST(ROUND(Miktar * BirimFiyat, 4) AS DECIMAL(19,4)) * IndirimOrani * 0.01, 4) AS DECIMAL(19,4))) * KDVOrani * 0.01, 4) AS DECIMAL(19,4)) PERSISTED NOT NULL,
    SatirToplami   AS CAST((CAST(ROUND(Miktar * BirimFiyat, 4) AS DECIMAL(19,4)) - CAST(ROUND(CAST(ROUND(Miktar * BirimFiyat, 4) AS DECIMAL(19,4)) * IndirimOrani * 0.01, 4) AS DECIMAL(19,4))) + CAST(ROUND((CAST(ROUND(Miktar * BirimFiyat, 4) AS DECIMAL(19,4)) - CAST(ROUND(CAST(ROUND(Miktar * BirimFiyat, 4) AS DECIMAL(19,4)) * IndirimOrani * 0.01, 4) AS DECIMAL(19,4))) * KDVOrani * 0.01, 4) AS DECIMAL(19,4)) AS DECIMAL(19,4)) PERSISTED NOT NULL,
    CONSTRAINT PK_SiparisDetaylari               PRIMARY KEY CLUSTERED (SiparisDetayID),
    CONSTRAINT FK_SiparisDetaylari_Siparisler    FOREIGN KEY (SiparisID) REFERENCES dbo.Siparisler(SiparisID) ON DELETE NO ACTION ON UPDATE NO ACTION,
    CONSTRAINT FK_SiparisDetaylari_Urunler       FOREIGN KEY (UrunID)    REFERENCES dbo.Urunler(UrunID)       ON DELETE NO ACTION ON UPDATE NO ACTION,
    CONSTRAINT UQ_SiparisDetaylari_Siparis_Urun  UNIQUE NONCLUSTERED (SiparisID, UrunID),
    CONSTRAINT UQ_SiparisDetaylari_Siparis_Detay UNIQUE NONCLUSTERED (SiparisID, SiparisDetayID),
    CONSTRAINT CK_SiparisDetaylari_Miktar        CHECK (Miktar > 0.00),
    CONSTRAINT CK_SiparisDetaylari_BirimFiyat    CHECK (BirimFiyat >= 0.0000),
    CONSTRAINT CK_SiparisDetaylari_IndirimOrani  CHECK (IndirimOrani >= 0.00 AND IndirimOrani <= 30.00),
    CONSTRAINT CK_SiparisDetaylari_KDVOrani      CHECK (KDVOrani >= 0.00 AND KDVOrani <= 100.00)
);

-- ============================================================================
-- 3.17 dbo.Odemeler
-- Açıklama: Siparişler için yapılan kısmi veya tam tahsilat kayıtları.
-- Kurallar: OdemeTutari pozitif olmalıdır; banka işlem referans no tekil tutulur.
-- ============================================================================
CREATE TABLE dbo.Odemeler
(
    OdemeID         INT           IDENTITY(1,1) NOT NULL,
    SiparisID       INT           NOT NULL,
    OdemeTutari     DECIMAL(19,4) NOT NULL,
    ParaBirimi      CHAR(3)       NOT NULL CONSTRAINT DF_Odemeler_ParaBirimi DEFAULT ('TRY'),
    OdemeYontemi    VARCHAR(30)   NOT NULL,
    OdemeDurumu     VARCHAR(20)   NOT NULL CONSTRAINT DF_Odemeler_OdemeDurumu DEFAULT ('BASARILI'),
    OdemeTarihi     DATETIME2(7)  NOT NULL CONSTRAINT DF_Odemeler_OdemeTarihi DEFAULT (DATEADD(HOUR, 3, SYSUTCDATETIME())),
    IslemReferansNo NVARCHAR(100) NULL,
    Aciklama        NVARCHAR(300) NULL,
    OlusturmaTarihi DATETIME2(7)  NOT NULL CONSTRAINT DF_Odemeler_OlusturmaTarihi DEFAULT (DATEADD(HOUR, 3, SYSUTCDATETIME())),
    CONSTRAINT PK_Odemeler              PRIMARY KEY CLUSTERED (OdemeID),
    CONSTRAINT FK_Odemeler_Siparisler   FOREIGN KEY (SiparisID) REFERENCES dbo.Siparisler(SiparisID) ON DELETE NO ACTION ON UPDATE NO ACTION,
    CONSTRAINT CK_Odemeler_OdemeTutari  CHECK (OdemeTutari > 0.0000),
    CONSTRAINT CK_Odemeler_ParaBirimi   CHECK (ParaBirimi = 'TRY'),
    CONSTRAINT CK_Odemeler_OdemeYontemi CHECK (OdemeYontemi IN ('KREDI_KARTI', 'HAVALE_EFT', 'NAKIT', 'CEK', 'DIGER')),
    CONSTRAINT CK_Odemeler_OdemeDurumu  CHECK (OdemeDurumu IN ('BEKLEMEDE', 'BASARILI', 'BASARISIZ', 'IPTAL', 'IADE_EDILDI'))
);

-- ============================================================================
-- 3.18 dbo.Kargolar
-- Açıklama: Sipariş sevkiyat ve kargo takip kayıtları.
-- Kurallar: Gönderim ve teslimat tarih sırası denetlenir; kargo durum mantığı CHECK ile kilitlidir.
-- ============================================================================
CREATE TABLE dbo.Kargolar
(
    KargoID          INT           IDENTITY(1,1) NOT NULL,
    SiparisID        INT           NOT NULL,
    KargoFirmasi     NVARCHAR(100) NOT NULL,
    TakipNo          NVARCHAR(100) NULL,
    KargoDurumu      VARCHAR(20)   NOT NULL CONSTRAINT DF_Kargolar_KargoDurumu DEFAULT ('HAZIRLANIYOR'),
    KargoUcreti      DECIMAL(19,4) NOT NULL CONSTRAINT DF_Kargolar_KargoUcreti DEFAULT (0.0000),
    GonderimTarihi   DATETIME2(7)  NULL,
    TeslimTarihi     DATETIME2(7)  NULL,
    OlusturmaTarihi  DATETIME2(7)  NOT NULL CONSTRAINT DF_Kargolar_OlusturmaTarihi DEFAULT (DATEADD(HOUR, 3, SYSUTCDATETIME())),
    GuncellemeTarihi DATETIME2(7)  NULL,
    CONSTRAINT PK_Kargolar                  PRIMARY KEY CLUSTERED (KargoID),
    CONSTRAINT FK_Kargolar_Siparisler       FOREIGN KEY (SiparisID) REFERENCES dbo.Siparisler(SiparisID) ON DELETE NO ACTION ON UPDATE NO ACTION,
    CONSTRAINT CK_Kargolar_KargoFirmasi     CHECK (LEN(LTRIM(RTRIM(KargoFirmasi))) > 0),
    CONSTRAINT CK_Kargolar_KargoDurumu      CHECK (KargoDurumu IN ('HAZIRLANIYOR', 'KARGOLANDI', 'TESLIM_EDILDI', 'IPTAL')),
    CONSTRAINT CK_Kargolar_KargoUcreti      CHECK (KargoUcreti >= 0.0000),
    CONSTRAINT CK_Kargolar_GuncellemeTarihi CHECK (GuncellemeTarihi IS NULL OR GuncellemeTarihi >= OlusturmaTarihi),
    CONSTRAINT CK_Kargolar_TarihSirasi      CHECK (TeslimTarihi IS NULL OR (GonderimTarihi IS NOT NULL AND TeslimTarihi >= GonderimTarihi)),
    CONSTRAINT CK_Kargolar_DurumGonderim    CHECK (KargoDurumu NOT IN ('KARGOLANDI', 'TESLIM_EDILDI') OR GonderimTarihi IS NOT NULL),
    CONSTRAINT CK_Kargolar_DurumTeslim      CHECK (KargoDurumu <> 'TESLIM_EDILDI' OR TeslimTarihi IS NOT NULL)
);

-- ============================================================================
-- 3.19 dbo.Iadeler
-- Açıklama: Müşteri iade talepleri ve durumları. Kalem bazında onay akışı yönetilir.
-- Kurallar: (SiparisID, SiparisDetayID) bileşik FK'sı ile üst satır doğrulanır.
--           Tetikleyici trg_Iadeler_StokIade ile aşırı iade ve mükerrer restorasyon engellenir.
-- ============================================================================
CREATE TABLE dbo.Iadeler
(
    IadeID             INT           IDENTITY(1,1) NOT NULL,
    SiparisID          INT           NOT NULL,
    SiparisDetayID     INT           NOT NULL,
    DepoID             INT           NOT NULL,
    IadeMiktari        DECIMAL(18,2) NOT NULL,
    IadeTutari         DECIMAL(19,4) NULL,
    IadeNedeni         NVARCHAR(300) NOT NULL,
    IadeDurumu         VARCHAR(20)   NOT NULL CONSTRAINT DF_Iadeler_IadeDurumu DEFAULT ('BEKLEMEDE'),
    IadeTarihi         DATETIME2(7)  NOT NULL CONSTRAINT DF_Iadeler_IadeTarihi DEFAULT (DATEADD(HOUR, 3, SYSUTCDATETIME())),
    OnayTarihi         DATETIME2(7)  NULL,
    OlusturanKullanici NVARCHAR(128) NOT NULL CONSTRAINT DF_Iadeler_OlusturanKullanici DEFAULT (SUSER_SNAME()),
    CONSTRAINT PK_Iadeler                  PRIMARY KEY CLUSTERED (IadeID),
    CONSTRAINT FK_Iadeler_Siparisler       FOREIGN KEY (SiparisID)                 REFERENCES dbo.Siparisler(SiparisID)                      ON DELETE NO ACTION ON UPDATE NO ACTION,
    CONSTRAINT FK_Iadeler_SiparisDetaylari FOREIGN KEY (SiparisID, SiparisDetayID) REFERENCES dbo.SiparisDetaylari(SiparisID, SiparisDetayID) ON DELETE NO ACTION ON UPDATE NO ACTION,
    CONSTRAINT FK_Iadeler_Depolar          FOREIGN KEY (DepoID)                    REFERENCES dbo.Depolar(DepoID)                            ON DELETE NO ACTION ON UPDATE NO ACTION,
    CONSTRAINT CK_Iadeler_IadeMiktari      CHECK (IadeMiktari > 0.00),
    CONSTRAINT CK_Iadeler_IadeTutari       CHECK (IadeTutari IS NULL OR IadeTutari >= 0.0000),
    CONSTRAINT CK_Iadeler_IadeNedeni       CHECK (LEN(LTRIM(RTRIM(IadeNedeni))) > 0),
    CONSTRAINT CK_Iadeler_IadeDurumu       CHECK (IadeDurumu IN ('BEKLEMEDE', 'ONAYLANDI', 'REDDEDILDI', 'IPTAL')),
    CONSTRAINT CK_Iadeler_OnayTarihi       CHECK (OnayTarihi IS NULL OR OnayTarihi >= IadeTarihi)
);

-- ============================================================================
-- 3.20 dbo.FiyatGecmisi
-- Açıklama: Ürün birim fiyat değişimlerinin otomatik denetim izi (Audit Log) tablosu.
-- Kurallar: trg_Urunler_FiyatDegisim tetikleyicisi tarafından beslenir; EskiFiyat <> YeniFiyat şarttır.
-- ============================================================================
CREATE TABLE dbo.FiyatGecmisi
(
    FiyatGecmisID       BIGINT        IDENTITY(1,1) NOT NULL,
    UrunID              INT           NOT NULL,
    EskiFiyat           DECIMAL(19,4) NOT NULL,
    YeniFiyat           DECIMAL(19,4) NOT NULL,
    DegisimTarihi       DATETIME2(7)  NOT NULL CONSTRAINT DF_FiyatGecmisi_DegisimTarihi DEFAULT (DATEADD(HOUR, 3, SYSUTCDATETIME())),
    DegistirenKullanici NVARCHAR(128) NOT NULL CONSTRAINT DF_FiyatGecmisi_DegistirenKullanici DEFAULT (SUSER_SNAME()),
    Aciklama            NVARCHAR(300) NULL,
    CONSTRAINT PK_FiyatGecmisi             PRIMARY KEY CLUSTERED (FiyatGecmisID),
    CONSTRAINT FK_FiyatGecmisi_Urunler     FOREIGN KEY (UrunID) REFERENCES dbo.Urunler(UrunID) ON DELETE NO ACTION ON UPDATE NO ACTION,
    CONSTRAINT CK_FiyatGecmisi_EskiFiyat   CHECK (EskiFiyat >= 0.0000),
    CONSTRAINT CK_FiyatGecmisi_YeniFiyat   CHECK (YeniFiyat >= 0.0000),
    CONSTRAINT CK_FiyatGecmisi_FarkliFiyat CHECK (EskiFiyat <> YeniFiyat)
);
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET NOCOUNT ON;

-------------------------------------------------------------------------------
-- 4. Filtrelenmiş Benzersiz İndeksler ve Performans İndeksleri
-------------------------------------------------------------------------------

-- 4.1 Musteriler İndeksleri:
-- VergiNo tekilliği (NULL değerlere izin veren filtrelenmiş tekil indeks)
CREATE UNIQUE NONCLUSTERED INDEX UX_Musteriler_VergiNo
    ON dbo.Musteriler (VergiNo)
    WHERE VergiNo IS NOT NULL;

-- 4.2 MusteriAdresleri İndeksleri:
-- Her müşteri için yalnızca 1 adet aktif varsayılan adres bulunabilir
CREATE UNIQUE NONCLUSTERED INDEX UX_MusteriAdresleri_Varsayilan
    ON dbo.MusteriAdresleri (MusteriID)
    WHERE VarsayilanMi = 1 AND AktifMi = 1;

-- Şehir bazlı müşteri adres aramalarını hızlandırmak için örtücü indeks
CREATE NONCLUSTERED INDEX IX_MusteriAdresleri_SehirID
    ON dbo.MusteriAdresleri (SehirID)
    INCLUDE (MusteriID);

-- 4.3 Kategoriler İndeksleri:
-- Recursive hiyerarşi yürütme performansını artırmak için üst kategori indeksi
CREATE NONCLUSTERED INDEX IX_Kategoriler_UstKategoriID
    ON dbo.Kategoriler (UstKategoriID)
    INCLUDE (KategoriAdi);

-- 4.4 Markalar İndeksleri:
-- Ülke bazlı marka aramaları için filtrelenmiş indeks
CREATE NONCLUSTERED INDEX IX_Markalar_UlkeID
    ON dbo.Markalar (UlkeID)
    WHERE UlkeID IS NOT NULL;

-- 4.5 Urunler İndeksleri:
-- Barkod tekilliği (NULL değerlere izin veren filtrelenmiş tekil indeks)
CREATE UNIQUE NONCLUSTERED INDEX UX_Urunler_Barkod
    ON dbo.Urunler (Barkod)
    WHERE Barkod IS NOT NULL;

-- Kategori bazlı ürün listeleme ve ciro raporları için örtücü indeks
CREATE NONCLUSTERED INDEX IX_Urunler_KategoriID
    ON dbo.Urunler (KategoriID)
    INCLUDE (UrunAdi, BirimFiyat, KDVOrani, AktifMi);

-- Marka bazlı ürün aramaları için indeks
CREATE NONCLUSTERED INDEX IX_Urunler_MarkaID
    ON dbo.Urunler (MarkaID);

-- 4.6 Tedarikciler İndeksleri:
-- Şehir bazlı tedarikçi filtreleme indeksi
CREATE NONCLUSTERED INDEX IX_Tedarikciler_SehirID
    ON dbo.Tedarikciler (SehirID);

-- 4.7 UrunTedarikci İndeksleri:
-- Tedarikçi bazlı satınalma koşulları örtücü indeksi
CREATE NONCLUSTERED INDEX IX_UrunTedarikci_TedarikciID
    ON dbo.UrunTedarikci (TedarikciID)
    INCLUDE (AlisFiyati, BirincilTedarikciMi);

-- Her ürün için sadece 1 adet aktif birincil tedarikçi tanımlanabilir
CREATE UNIQUE NONCLUSTERED INDEX UX_UrunTedarikci_Birincil
    ON dbo.UrunTedarikci (UrunID)
    WHERE BirincilTedarikciMi = 1 AND AktifMi = 1;

-- 4.8 Depolar İndeksleri:
-- Şehir bazlı depo dağıtım indeksi
CREATE NONCLUSTERED INDEX IX_Depolar_SehirID
    ON dbo.Depolar (SehirID);

-- 4.9 Stoklar İndeksleri:
-- Ürün bazında tüm depolardaki stokları hızlı sorgulama örtücü indeksi
CREATE NONCLUSTERED INDEX IX_Stoklar_UrunID
    ON dbo.Stoklar (UrunID, DepoID)
    INCLUDE (Miktar, KritikStokSeviyesi);

-- 4.10 StokHareketleri İndeksleri:
-- Belirli bir depodaki ürünün hareket geçmişini tarihe göre hızlı tarama
CREATE NONCLUSTERED INDEX IX_StokHareketleri_Depo_Urun_Tarih
    ON dbo.StokHareketleri (DepoID, UrunID, HareketTarihi DESC)
    INCLUDE (HareketTipi, Yon, Miktar);

-- İşlem referansına (SIPARIS, IADE vb.) göre stok hareketlerini bulma indeksi
CREATE NONCLUSTERED INDEX IX_StokHareketleri_Referans
    ON dbo.StokHareketleri (ReferansTipi, ReferansID)
    WHERE ReferansID IS NOT NULL;

-- 4.11 Calisanlar İndeksleri:
-- Departman bazlı çalışan hiyerarşisi ve satış performans örtücü indeksi
CREATE NONCLUSTERED INDEX IX_Calisanlar_DepartmanID
    ON dbo.Calisanlar (DepartmanID)
    INCLUDE (Ad, Soyad, YoneticiID, AktifMi);

-- Yöneticiye bağlı personelleri hızlı bulma indeksi
CREATE NONCLUSTERED INDEX IX_Calisanlar_YoneticiID
    ON dbo.Calisanlar (YoneticiID)
    WHERE YoneticiID IS NOT NULL;

-- 4.12 Siparisler İndeksleri:
-- Analitik raporlama için tarih ve durum bazlı covering range seek indeksi
CREATE NONCLUSTERED INDEX IX_Siparisler_Tarih_Durum
    ON dbo.Siparisler (SiparisTarihi, SiparisDurumu)
    INCLUDE (MusteriID, AdresID, DepoID, CalisanID, GenelToplam);

-- Müşterinin geçmiş siparişlerini tarihe göre sıralı listeleme indeksi
CREATE NONCLUSTERED INDEX IX_Siparisler_MusteriID
    ON dbo.Siparisler (MusteriID, SiparisTarihi DESC);

-- Çalışanın belirli dönemdeki siparişlerini sorgulama indeksi
CREATE NONCLUSTERED INDEX IX_Siparisler_CalisanID
    ON dbo.Siparisler (CalisanID, SiparisTarihi)
    INCLUDE (SiparisDurumu);

-- Depo bazlı sipariş sevkiyat takip indeksi
CREATE NONCLUSTERED INDEX IX_Siparisler_DepoID
    ON dbo.Siparisler (DepoID);

-- 4.13 SiparisDetaylari İndeksleri:
-- Ürün bazında satış, indirim ve net ciro agregasyonları için örtücü indeks
CREATE NONCLUSTERED INDEX IX_SiparisDetaylari_UrunID
    ON dbo.SiparisDetaylari (UrunID)
    INCLUDE (SiparisID, Miktar, SatirBrutTutar, IndirimTutari, SatirNetTutar, SatirToplami);

-- 4.14 Odemeler İndeksleri:
-- Banka işlem referans no tekilliği (mükerrer tahsilat önleme)
CREATE UNIQUE NONCLUSTERED INDEX UX_Odemeler_ReferansNo
    ON dbo.Odemeler (IslemReferansNo)
    WHERE IslemReferansNo IS NOT NULL;

-- Sipariş bazında başarılı/bekleyen ödeme tutarlarını toplama örtücü indeksi
CREATE NONCLUSTERED INDEX IX_Odemeler_Siparis_Durum
    ON dbo.Odemeler (SiparisID, OdemeDurumu)
    INCLUDE (OdemeTutari, OdemeTarihi);

-- 4.15 Kargolar İndeksleri:
-- Kargo firması bazında takip no tekilliği
CREATE UNIQUE NONCLUSTERED INDEX UX_Kargolar_TakipNo
    ON dbo.Kargolar (KargoFirmasi, TakipNo)
    WHERE TakipNo IS NOT NULL;

-- Siparişe ait kargo sevkiyat durumunu sorgulama örtücü indeksi
CREATE NONCLUSTERED INDEX IX_Kargolar_Siparis_Durum
    ON dbo.Kargolar (SiparisID, KargoDurumu)
    INCLUDE (GonderimTarihi, TeslimTarihi);

-- 4.16 Iadeler İndeksleri:
-- Sipariş detay satırının kümülatif iadelerini ve onay durumunu kilitleme indeksi
CREATE NONCLUSTERED INDEX IX_Iadeler_SiparisDetay_Durum
    ON dbo.Iadeler (SiparisDetayID, IadeDurumu)
    INCLUDE (IadeMiktari, DepoID, IadeTarihi);

-- Sipariş bazında tüm iade taleplerini listeleme indeksi
CREATE NONCLUSTERED INDEX IX_Iadeler_SiparisID
    ON dbo.Iadeler (SiparisID, IadeDurumu);

-- 4.17 FiyatGecmisi İndeksleri:
-- Ürünün geçmiş fiyat değişimlerini ve değiştiren kullanıcıyı tarihe göre listeleme
CREATE NONCLUSTERED INDEX IX_FiyatGecmisi_Urun_Tarih
    ON dbo.FiyatGecmisi (UrunID, DegisimTarihi DESC)
    INCLUDE (EskiFiyat, YeniFiyat, DegistirenKullanici);
GO
