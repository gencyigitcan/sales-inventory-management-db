# Canlı Test ve Doğrulama Kılavuzu (Verification Playbook)
## SQL Server 2019+ Nesnelerini Çalıştırma, Test Verileri ve Doğrulama Senaryoları

Bu kılavuz; teslim edilen veritabanı çözümünü inceleyen mühendis ve yöneticilerin, herhangi bir tabloyu veya ID'yi manuel araştırmak zorunda kalmadan, **kopyala-yapıştır** yöntemiyle tüm iş mantıklarını, saklı yordamları ve tetikleyicileri anında canlı olarak test edebilmeleri için hazırlanmıştır.

> **English Version / İngilizce Versiyon:** [Live Test and Verification Guide (LIVE_TEST_AND_VERIFICATION_GUIDE.md)](../en/LIVE_TEST_AND_VERIFICATION_GUIDE.md)

---

## 📌 Hızlı Gezinme
1. [Neden `sp_SiparisOlustur` Doğrudan ID=1 ile Çağrıldığında Hata Verir?](#1-neden-sp_siparisolustur-doğrudan-id1-ile-çağrıldığında-hata-verir)
2. [Senaryo 1: `sp_SiparisOlustur` Başarılı Sipariş Oluşturma (Happy Path)](#senaryo-1-sp_siparisolustur-başarılı-sipariş-oluşturma-happy-path)
3. [Senaryo 2: `sp_SiparisOlustur` Yetersiz Stok ve Rollback Testi (Negatif Test)](#senaryo-2-sp_siparisolustur-yetersiz-stok-ve-rollback-testi-negatif-test)
4. [Senaryo 3: Adres ve Müşteri Uyumsuzluğu Koruması (Güvenlik Testi)](#senaryo-3-adres-ve-müşteri-uyumsuzluğu-koruması-güvenlik-testi)
5. [Senaryo 4: `trg_Urunler_FiyatDegisim` Fiyat Audit Tetikleyicisi Testi](#senaryo-4-trg_urunler_fiyatdegisim-fiyat-audit-tetikleyicisi-testi)
6. [Senaryo 5: `trg_Iadeler_StokIade` İade ve Stok Restorasyonu Testi](#senaryo-5-trg_iadeler_stokiade-iade-ve-stok-restorasyonu-testi)
7. [Senaryo 6: Aşırı İade Engelleme Testi (Kota Aşımı)](#senaryo-6-aşırı-iade-engelleme-testi-kota-aşımı)
8. [Senaryo 7: Analitik Rapor Sorgusunun Çalıştırılması](#senaryo-7-analitik-rapor-sorgusunun-çalıştırılması)

---

## 1. Neden `sp_SiparisOlustur` Doğrudan ID=1 ile Çağrıldığında Hata Verir?

Kurumsal veri bütünlüğü mimarimiz gereği, `sp_SiparisOlustur` yordamı rastgele tamsayı parametreleri kabul etmez; **ilişkisel ve operasyonel iş kurallarını** sıkı şekilde denetler:

1. **Adres Sahipliği Doğrulaması:** `@AdresID`, mutlaka `@MusteriID`'ye ait aktif bir adres olmalıdır (`MusteriAdresleri.MusteriID = @MusteriID`). Başka bir müşterinin adresi girilirse işlem engellenir (`THROW 50005`).
2. **Aktiflik Kontrolü:** Müşteri, adres, depo ve çalışan `AktifMi = 1` durumunda olmalıdır.
3. **Depo Bazlı Stok Yeterliliği:** Sepete eklenen her ürünün, seçilen depoda (`@DepoID`) sipariş edilen miktar kadar fiziksel stoğu bulunmalıdır (`Stoklar.Miktar >= TalepEdilen`). Yetersizse eksik ürünler listelenerek sipariş iptal edilir (`THROW 50010`).

Veritabanı yeniden kurulduğunda veya tohum veriler yüklendiğinde otomatik artan ID'ler (IDENTITY) farklı değerler alabileceğinden, **en güvenli ve profesyonel test yöntemi**, parametreleri mevcut aktif kayıtlardan dinamik çözen aşağıdaki hazır test bloklarını kullanmaktır.

---

## Senaryo 1: `sp_SiparisOlustur` Başarılı Sipariş Oluşturma (Happy Path)

Bu betik; sistemdeki ilk aktif müşteriyi, o müşterinin geçerli adresini, aktif bir depoyu ve o depoda yeterli stoğu bulunan 2 ürünü dinamik olarak seçer ve siparişi tek transaction içinde eksiksiz oluşturur.

```sql
USE SatisStokDB;
GO

-- 1. Dinamik olarak geçerli iş ortaklarını ve depoyu seç
DECLARE @MusteriID INT, @AdresID INT, @DepoID INT, @CalisanID INT;

SELECT TOP 1 
    @MusteriID = m.MusteriID,
    @AdresID   = a.AdresID
FROM dbo.Musteriler m
INNER JOIN dbo.MusteriAdresleri a ON a.MusteriID = m.MusteriID AND a.AktifMi = 1
WHERE m.AktifMi = 1;

SELECT TOP 1 @DepoID = DepoID FROM dbo.Depolar WHERE AktifMi = 1;
SELECT TOP 1 @CalisanID = CalisanID FROM dbo.Calisanlar WHERE AktifMi = 1;

-- 2. Seçilen depoda mevcut stoğu >= 5 olan 2 ürünü sepete ekle
DECLARE @SiparisSepeti dbo.SiparisKalemType;

INSERT INTO @SiparisSepeti (UrunID, Miktar)
SELECT TOP 2 s.UrunID, 1.00
FROM dbo.Stoklar s
INNER JOIN dbo.Urunler u ON u.UrunID = s.UrunID
WHERE s.DepoID = @DepoID AND s.Miktar >= 5.00 AND u.AktifMi = 1;

-- 3. Saklı yordamı çalıştır
DECLARE @YeniSiparisID INT;

EXEC dbo.sp_SiparisOlustur
    @MusteriID   = @MusteriID,
    @AdresID     = @AdresID,
    @DepoID      = @DepoID,
    @CalisanID   = @CalisanID,
    @Kalemler    = @SiparisSepeti,
    @SiparisNotu = N'Canlı Doğrulama Test Siparişi',
    @SiparisID   = @YeniSiparisID OUTPUT;

-- 4. Doğrulama ve Çıktılar
SELECT @YeniSiparisID AS [1_Olusan_SiparisID];

-- Başlık tablosu (İndirim, KDV ve Genel Toplam hesaplandı mı?)
SELECT SiparisID, SiparisNo, MusteriID, DepoID, AraToplam, ToplamIndirim, ToplamKDV, GenelToplam, SiparisDurumu 
FROM dbo.Siparisler 
WHERE SiparisID = @YeniSiparisID;

-- Kalem detayları (Snapshot fiyat ve kural uygulandı mı?)
SELECT SiparisDetayID, SiparisID, UrunID, Miktar, BirimFiyat, IndirimOrani, SatirNetTutar, KDVTutari, SatirToplami 
FROM dbo.SiparisDetaylari 
WHERE SiparisID = @YeniSiparisID;

-- Stok Defteri (StokHareketleri'ne çıkış yazıldı mı?)
SELECT HareketID, DepoID, UrunID, HareketTipi, Miktar, Yon, ReferansTipi, ReferansID, Aciklama 
FROM dbo.StokHareketleri 
WHERE ReferansTipi = 'SIPARIS' AND ReferansID = @YeniSiparisID;
```

---

## Senaryo 2: `sp_SiparisOlustur` Yetersiz Stok ve Rollback Testi (Negatif Test)

Depoda mevcut olan miktardan (örneğin 999.999 adet) fazla ürün sipariş edildiğinde, saklı yordamın siparişi oluşturmayıp atomik olarak geri almasını (`ROLLBACK`) ve hangi ürünün eksik olduğunu hata mesajında bildirmesini doğrular.

```sql
USE SatisStokDB;
GO

DECLARE @MusteriID INT, @AdresID INT, @DepoID INT, @CalisanID INT;
SELECT TOP 1 @MusteriID = m.MusteriID, @AdresID = a.AdresID 
FROM dbo.Musteriler m JOIN dbo.MusteriAdresleri a ON a.MusteriID = m.MusteriID;
SELECT TOP 1 @DepoID = DepoID FROM dbo.Depolar WHERE AktifMi = 1;
SELECT TOP 1 @CalisanID = CalisanID FROM dbo.Calisanlar WHERE AktifMi = 1;

-- Depodaki bir üründen imkansız miktarda talep et
DECLARE @AsiriSepet dbo.SiparisKalemType;
INSERT INTO @AsiriSepet (UrunID, Miktar)
SELECT TOP 1 UrunID, 999999.00 FROM dbo.Stoklar WHERE DepoID = @DepoID;

DECLARE @BasarisizSiparisID INT = -1;

BEGIN TRY
    EXEC dbo.sp_SiparisOlustur
        @MusteriID   = @MusteriID,
        @AdresID     = @AdresID,
        @DepoID      = @DepoID,
        @CalisanID   = @CalisanID,
        @Kalemler    = @AsiriSepet,
        @SiparisNotu = N'Bu sipariş iptal edilmelidir',
        @SiparisID   = @BasarisizSiparisID OUTPUT;
END TRY
BEGIN CATCH
    SELECT 
        ERROR_NUMBER()  AS [Firlatilan_Hata_Kodu],
        ERROR_MESSAGE() AS [Detayli_Hata_Mesaji],
        'Siparis basariyla ROLLBACK edildi, hicbir kayit olusmadi.' AS [Durum];
END CATCH;
```
> **Beklenen Çıktı:** `Firlatilan_Hata_Kodu: 50010`, `Detayli_Hata_Mesaji: Yetersiz stok: UrunID=..., StokKodu=..., MevcutMiktar=..., IstenenMiktar=999999.00`.

---

## Senaryo 3: Adres ve Müşteri Uyumsuzluğu Koruması (Güvenlik Testi)

Bir müşteriye ait siparişte başka bir müşterinin adres ID'si verildiğinde yordamın işlemi anında reddettiğini doğrular:

```sql
USE SatisStokDB;
GO

-- 1. Müşteri A'yı ve Müşteri B'nin adresini bul
DECLARE @MusteriA INT = (SELECT TOP 1 MusteriID FROM dbo.Musteriler ORDER BY MusteriID ASC);
DECLARE @AdresB INT   = (SELECT TOP 1 AdresID FROM dbo.MusteriAdresleri WHERE MusteriID <> @MusteriA);

DECLARE @Sepet dbo.SiparisKalemType;
INSERT INTO @Sepet (UrunID, Miktar) VALUES (1, 1.00);

BEGIN TRY
    EXEC dbo.sp_SiparisOlustur
        @MusteriID   = @MusteriA,
        @AdresID     = @AdresB, -- Uyuşmayan adres!
        @DepoID      = 1,
        @CalisanID   = 1,
        @Kalemler    = @Sepet,
        @SiparisID   = NULL;
END TRY
BEGIN CATCH
    SELECT 
        ERROR_NUMBER()  AS [Hata_Kodu],
        ERROR_MESSAGE() AS [Guvenlik_Mesaji];
END CATCH;
```
> **Beklenen Çıktı:** `Hata_Kodu: 50005`, `Guvenlik_Mesaji: AdresID musterinin aktif bir adresine ait degildir.`

---

## Senaryo 4: `trg_Urunler_FiyatDegisim` Fiyat Audit Tetikleyicisi Testi

Ürün fiyatı güncellendiğinde tetikleyicinin eski fiyatı, yeni fiyatı, değişim tarihini ve oturum kullanıcısını `FiyatGecmisi` tablosuna otomatik olarak kaydettiğini doğrular.

```sql
USE SatisStokDB;
GO

-- 1. Bir ürünün mevcut fiyatını al
DECLARE @TestUrunID INT, @EskiFiyat DECIMAL(19,4);
SELECT TOP 1 @TestUrunID = UrunID, @EskiFiyat = Fiyat FROM dbo.Urunler;

-- 2. Fiyatı 500 TL artır
UPDATE dbo.Urunler
SET Fiyat = Fiyat + 500.00
WHERE UrunID = @TestUrunID;

-- 3. FiyatGecmisi tablosuna log düştü mü kontrol et
SELECT TOP 1 
    GecmisID, UrunID, EskiFiyat, YeniFiyat, DegisimTarihi, DegistirenKullanici
FROM dbo.FiyatGecmisi
WHERE UrunID = @TestUrunID
ORDER BY GecmisID DESC;

-- 4. Test sonrası fiyatı orijinal haline getir
UPDATE dbo.Urunler
SET Fiyat = @EskiFiyat
WHERE UrunID = @TestUrunID;
```

---

## Senaryo 5: `trg_Iadeler_StokIade` İade ve Stok Restorasyonu Testi

Teslim edilmiş bir siparişteki ürün için iade kaydı girildiğinde (`IadeDurumu = 'ONAYLANDI'`), tetikleyicinin ilgili deponun stoğunu otomatik artırdığını ve `StokHareketleri` tablosuna `IADE` hareketi yazdığını doğrular.

```sql
USE SatisStokDB;
GO

-- 1. Teslim edilmiş ve henüz iade edilmemiş uygun bir sipariş kalemi bul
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

-- 2. İade öncesi mevcut stok miktarını kaydet
DECLARE @StokOnce DECIMAL(18,2) = (SELECT Miktar FROM dbo.Stoklar WHERE DepoID = @DepoID AND UrunID = @UrunID);

-- 3. 1 adet onaylı iade kaydı gir (Tetikleyici devreye girer)
INSERT INTO dbo.Iadeler
    (SiparisID, SiparisDetayID, DepoID, IadeMiktari, IadeTutari, IadeNedeni, IadeDurumu, IadeTarihi, OnayTarihi, OlusturanKullanici)
VALUES
    (@SiparisID, @SiparisDetayID, @DepoID, 1.00, 100.00, N'Canlı tetikleyici testi iadesi', 'ONAYLANDI', SYSDATETIME(), SYSDATETIME(), SUSER_SNAME());

-- 4. İade sonrası stok miktarını kontrol et (+1 artmış olmalı)
DECLARE @StokSonra DECIMAL(18,2) = (SELECT Miktar FROM dbo.Stoklar WHERE DepoID = @DepoID AND UrunID = @UrunID);

SELECT 
    @StokOnce  AS [Iade_Oncesi_Stok],
    @StokSonra AS [Iade_Sonrasi_Stok],
    (@StokSonra - @StokOnce) AS [Net_Eklenen_Stok_Artisi];

-- 5. StokHareketleri'ne yazılan denetim kaydını gör
SELECT TOP 1 * FROM dbo.StokHareketleri WHERE ReferansTipi = 'IADE' ORDER BY HareketID DESC;
```

---

## Senaryo 6: Aşırı İade Engelleme Testi (Kota Aşımı)

Bir sipariş detayında satın alınan miktardan daha fazla iade girilmeye çalışıldığında (`trg_Iadeler_StokIade`) işlemin kural gereği engellendiğini doğrular:

```sql
USE SatisStokDB;
GO

-- 1 adet satın alınmış bir kaleme 99 adet iade girmeyi dene
DECLARE @SiparisID INT, @SiparisDetayID INT, @DepoID INT;
SELECT TOP 1 @SiparisID = s.SiparisID, @SiparisDetayID = sd.SiparisDetayID, @DepoID = s.DepoID
FROM dbo.Siparisler s JOIN dbo.SiparisDetaylari sd ON sd.SiparisID = s.SiparisID
WHERE s.SiparisDurumu = 'TESLIM_EDILDI';

BEGIN TRY
    INSERT INTO dbo.Iadeler
        (SiparisID, SiparisDetayID, DepoID, IadeMiktari, IadeTutari, IadeNedeni, IadeDurumu, IadeTarihi, OlusturanKullanici)
    VALUES
        (@SiparisID, @SiparisDetayID, @DepoID, 9999.00, 50000.00, N'Hatalı aşırı iade', 'ONAYLANDI', SYSDATETIME(), SUSER_SNAME());
END TRY
BEGIN CATCH
    SELECT 
        ERROR_NUMBER()  AS [Engellenen_Hata_Kodu],
        ERROR_MESSAGE() AS [Kural_Mesaji];
END CATCH;
```
> **Beklenen Çıktı:** `Engellenen_Hata_Kodu: 50020`, `Kural_Mesaji: Iade miktari satilan siparis miktarini asamaz.`

---

## Senaryo 7: Analitik Rapor Sorgusunun Çalıştırılması

Tüm iş süreçlerinin ve tohum verilerin 12 aylık kanonik görünümünü tek sorguda test etmek için:

```sql
-- sql/tr/05_query.sql dosyasını VS Code'da açıp çalıştırabilir 
-- veya doğrudan aşağıdaki dosya yolunu sqlcmd ile yürütebilirsiniz:
-- sqlcmd -S localhost -d SatisStokDB -U sa -P 'Parolaniz' -I -i sql/tr/05_query.sql
```

**Rapor Çıktısında İncelenebilecek Temel Metrikler:**
1. **1_KATEGORI_SEHIR_AY Bölümü:**
   - Kategori (Ana kategori seviyesinde recursive roll-up) × Şehir × Ay kırılımında dinamik 12 ay.
   - Brüt Ciro, İadeler Düşülmüş Net Ciro, Ortalama Sepet Tutarı.
   - Bir önceki aya göre ciro değişim yüzdesi (`LAG()` MoM %).
   - Her ana kategoride en çok satan ürün (`ROW_NUMBER()` ile 1. ürün).
   - Ödemesi tamamlanmamış ve kargolanmamış sipariş adet ve tutarları.
2. **2_DEPARTMAN_TOP3_CALISAN Bölümü:**
   - Her departmanda en çok satış yapan ilk 3 çalışan (`DeptSira 1..3`).
   - Çalışanların yöneticilerinin isimleri (Kendi kendine referans veren self-join).
