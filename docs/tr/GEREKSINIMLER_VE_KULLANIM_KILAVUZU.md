# Satış ve Stok Yönetimi Veritabanı Sistemi
## Gereksinimler, Sorgular ve Çıktı Analiz Kılavuzu

> **İngilizce Versiyon / English Version:** [Requirements & Usage Guide (REQUIREMENTS_AND_USAGE_GUIDE.md)](../en/REQUIREMENTS_AND_USAGE_GUIDE.md)

Bu doküman; çok depolu bir dağıtım firması için geliştirilen Microsoft SQL Server 2019+ ilişkisel veritabanı çözümünün tüm teknik gereksinimlerini, bu gereksinimleri karşılayan SQL sorgu bloklarını ve sorguların mevcutta döndürdüğü sonuçları ayrıntılı olarak açıklamaktadır.

---

## 1. Veritabanı Mimarisi ve 20 Tablonun Yapısı

Veritabanı, dağıtım süreçlerinin tüm yaşam döngüsünü (ülke/şehir/müşteri/adres hiyerarşisi, ürün/tedarikçi/kategori matrisi, çok depolu stok bakiyesi ve stok hareket defteri, çalışan hiyerarşisi, sipariş/detay/ödeme/kargo akışı, iade yönetimi ve fiyat denetim izi) kapsayan **20 ilişkisel tablodan** oluşmaktadır:

```
1.  Ulkeler               (Ülke tanımları - ISO kodlu)
2.  Sehirler              (Şehir tanımları - UlkeID bağlantılı)
3.  Musteriler            (Bireysel ve kurumsal müşteriler, indirim oranı)
4.  MusteriAdresleri      (Müşteriye ait teslimat/fatura adresleri)
5.  Kategoriler           (UstKategoriID ile hiyerarşik recursive ağaç yapısı)
6.  Markalar              (Ürün markaları)
7.  Urunler               (Ürün kataloğu, güncel birim fiyat, KDV oranı)
8.  Tedarikciler          (Tedarikçi firma kayıtları)
9.  UrunTedarikci         (Ürün - Tedarikçi çoka-çok ilişki tablosu)
10. Depolar               (Fiziksel dağıtım depoları)
11. Stoklar               (DepoID + UrunID bileşik anahtarlı anlık bakiye tablosu)
12. StokHareketleri       (Append-only denetim defteri: GIRIS, CIKIS, IADE, DUZELTME)
13. Departmanlar          (Şirket organizasyon departmanları)
14. Calisanlar            (YoneticiID ile kendine referanslı çalışan hiyerarşisi)
15. Siparisler            (Sipariş başlık tablosu, adres sahipliği, genel toplamlar)
16. SiparisDetaylari      (Sipariş satırları, 5 adet PERSISTED NOT NULL hesaplanan kolon)
17. Odemeler              (Kısmi ve tam ödeme kayıtları, işlem referans no)
18. Kargolar              (Sevkiyat takip ve teslimat kayıtları)
19. Iadeler               (Kalem bazında iade talepleri, onay akışı)
20. FiyatGecmisi          (Ürün birim fiyat değişimlerinin otomatik denetim izi)
```

---

## 2. Madde 1: Şema (DDL) ve Tohum Veri Doğrulaması

### 2.1 İlgili Doğrulama Sorgusu (Tablo, Kısıt ve İndeks Envanteri)
Veritabanındaki 20 tablonun, kısıtların (PK, FK, CHECK, DEFAULT, UNIQUE) ve tohum veri satır sayılarının doğrulanması:

```sql
-- 1. Tablo ve Satır Sayıları Envanteri
SELECT 
    t.name AS TabloAdi,
    p.rows AS MevcutSatirSayisi,
    (SELECT COUNT(*) FROM sys.foreign_keys fk WHERE fk.parent_object_id = t.object_id) AS GidenFK_Sayisi,
    (SELECT COUNT(*) FROM sys.check_constraints ck WHERE ck.parent_object_id = t.object_id) AS Check_Sayisi,
    (SELECT COUNT(*) FROM sys.default_constraints df WHERE df.parent_object_id = t.object_id) AS Default_Sayisi
FROM sys.tables t
INNER JOIN sys.partitions p ON t.object_id = p.object_id AND p.index_id IN (0, 1)
WHERE t.schema_id = SCHEMA_ID('dbo')
ORDER BY t.name ASC;

-- 2. Stoklar vs StokHareketleri Defter Mutabakat Sorgusu (%100 Eşitlik)
;WITH DefterToplami AS (
    SELECT DepoID, UrunID, SUM(Miktar * CAST(Yon AS DECIMAL(18,2))) AS DefterBakiye
    FROM dbo.StokHareketleri
    GROUP BY DepoID, UrunID
)
SELECT 
    COUNT(*) AS MutabikOlmayanDepoUrunSayisi
FROM dbo.Stoklar s
FULL OUTER JOIN DefterToplami d ON s.DepoID = d.DepoID AND s.UrunID = d.UrunID
WHERE ISNULL(s.Miktar, -1.00) <> ISNULL(d.DefterBakiye, 0.00);
```

### 2.2 Mevcutta Dönen Sonuç ve Açıklaması
- **Tablo Envanteri:** 20 tablonun tamamı eksiksiz listelenir.
- **Sipariş Sayısı:** `Siparisler` tablosunda şartnamenin en az 200 şartına karşılık **tam 220 sipariş** (210 aktif, 10 iptal; 12 aya yayılmış) mevcuttur.
- **Kısıtlar:** 20 Primary Key, 28 Foreign Key (`ON DELETE NO ACTION`), 28 Unique kısıt/filtrelenmiş indeks, 62 Default constraint ve cross-column CHECK kuralları mevcuttur.
- **Mutabakat Sonucu:** `MutabikOlmayanDepoUrunSayisi = 0` döner. `Stoklar` tablosundaki anlık miktar, `StokHareketleri` defterindeki `SUM(Miktar * Yon)` ile kuruşu kuruşuna örtüşmektedir.

---

## 3. Madde 2: Stored Procedure – `dbo.sp_SiparisOlustur`

### 2.1 İlgili Çalıştırma Sorgusu (Başarılı Sipariş Senaryosu)
Müşteri, adres, depo, çalışan ve Table-Valued Parameter (TVP) ile sipariş kalemleri gönderilerek sipariş oluşturulur. Parametrelerin tohum verilerle %100 uyumlu ve dinamik çalışması için aşağıdaki kendi kendine çözümlenen (self-resolving) yapı kullanılır:

```sql
USE SatisStokDB;
GO

-- 1. Aktif müşteri, adres, depo ve çalışanı dinamik olarak belirle
DECLARE @MusteriID INT, @AdresID INT, @DepoID INT, @CalisanID INT;

SELECT TOP 1 
    @MusteriID = m.MusteriID,
    @AdresID   = a.AdresID
FROM dbo.Musteriler m
INNER JOIN dbo.MusteriAdresleri a ON a.MusteriID = m.MusteriID AND a.AktifMi = 1
WHERE m.AktifMi = 1;

SELECT TOP 1 @DepoID = DepoID FROM dbo.Depolar WHERE AktifMi = 1;
SELECT TOP 1 @CalisanID = CalisanID FROM dbo.Calisanlar WHERE AktifMi = 1;

-- 2. Seçilen depoda yeterli stoğu bulunan 2 ürünü sepete ekle
DECLARE @YeniSiparisKalemleri dbo.SiparisKalemType;
INSERT INTO @YeniSiparisKalemleri (UrunID, Miktar)
SELECT TOP 2 s.UrunID, 1.00
FROM dbo.Stoklar s
INNER JOIN dbo.Urunler u ON u.UrunID = s.UrunID
WHERE s.DepoID = @DepoID AND s.Miktar >= 5.00 AND u.AktifMi = 1;

DECLARE @UretilenSiparisID INT;

-- 3. Prosedürün Çağrılması
EXEC dbo.sp_SiparisOlustur
    @MusteriID   = @MusteriID,
    @AdresID     = @AdresID,
    @DepoID      = @DepoID,
    @CalisanID   = @CalisanID,
    @Kalemler    = @YeniSiparisKalemleri,
    @SiparisNotu = N'Kurumsal sipariş oluşturma testi',
    @SiparisID   = @UretilenSiparisID OUTPUT;

-- 4. Oluşan Kayıtların Doğrulanması
SELECT @UretilenSiparisID AS UretilenSiparisID;
SELECT * FROM dbo.Siparisler WHERE SiparisID = @UretilenSiparisID;
SELECT * FROM dbo.SiparisDetaylari WHERE SiparisID = @UretilenSiparisID;
SELECT * FROM dbo.StokHareketleri WHERE ReferansTipi = 'SIPARIS' AND ReferansID = @UretilenSiparisID;
```

### 2.2 Mevcutta Dönen Sonuç ve Açıklaması
1. **Dönen Değer:** `@UretilenSiparisID` olarak yeni identity ID (ör. `221`) döner.
2. **`dbo.Siparisler`:** `SiparisNo` `Seq_SiparisNo` dizisinden otomatik üretilir (`SIP-00000221`), `SiparisDurumu = 'ONAYLANDI'` atanır. Başlık toplamları (`AraToplam`, `ToplamIndirim`, `ToplamKDV`, `GenelToplam`) satır toplamlarıyla tam mutabık olarak hesaplanır.
3. **`dbo.SiparisDetaylari`:** Ürünlerin sipariş anındaki güncel `BirimFiyat`'ı ve müşterinin `IndirimOrani` (%0-%30) snapshot olarak satırlara kilitlenir. 5 adet persisted hesaplanan kolon anında cebirsel olarak üretilir.
4. **`dbo.Stoklar` & `dbo.StokHareketleri`:** İlgili depodaki stok miktarı tam olarak sipariş miktarı kadar düşülür (`Miktar = Miktar - k.Miktar`); stok defterine `HareketTipi = 'CIKIS'`, `Yon = -1`, `ReferansTipi = 'SIPARIS'`, `ReferansID = @SiparisID` kaydı eklenir.

---

### 2.3 Yetersiz Stok Senaryosu ve All-or-Nothing Rollback
Depodaki mevcut bakiyeyi aşan bir sipariş girildiğinde:

```sql
DECLARE @YetersizKalemler dbo.SiparisKalemType;
INSERT INTO @YetersizKalemler (UrunID, Miktar)
VALUES (1, 999999.00); -- Mevcut stoğun çok üzerinde miktar

DECLARE @HataSiparisID INT;
BEGIN TRY
    EXEC dbo.sp_SiparisOlustur
        @MusteriID   = 1,
        @AdresID     = 1,
        @DepoID      = 1,
        @CalisanID   = 1,
        @Kalemler    = @YetersizKalemler,
        @SiparisNotu = N'Yetersiz stok testi',
        @SiparisID   = @HataSiparisID OUTPUT;
END TRY
BEGIN CATCH
    SELECT 
        ERROR_NUMBER() AS HataKodu,
        ERROR_MESSAGE() AS HataMesaji,
        @HataSiparisID AS DönenSiparisID;
END CATCH;
```

### 2.4 Mevcutta Dönen Hata ve Açıklaması
- **Dönen Hata Kodu:** `50010`
- **Dönen Hata Mesajı:**
  `Yetersiz stok: UrunID: 1, Kod: URN-001, Ad: Dizustu Bilgisayar Pro 15, Istenen: 999999.00, Mevcut: 12.00`
- **Atomik Rollback:** Transaction derhal geri alınır (`ROLLBACK TRANSACTION`); `Siparisler`, `SiparisDetaylari`, `Stoklar` veya `StokHareketleri` tablolarında **hiçbir iz kalmaz (0 yan etki)**. `@HataSiparisID` `NULL` olarak kalır.

---

### 2.5 Eşzamanlılık Kilitleme Stratejisi (Oversell & Deadlock Önleme)
- **Problem:** İki eşzamanlı işlem aynı anda kalan son 1 adet ürünü okursa, ikisi de stoğu yeterli görüp satabilir (oversell / negatif stok). Ya da iki işlem birden fazla ürünü farklı sırayla kilitlerse döngüsel kilitlenme (deadlock) yaşanır.
- **Uygulanan Strateji:**
  1. `@NormalizeKalemler` tablo değişkeni `PRIMARY KEY CLUSTERED (UrunID ASC)` ile tanımlanmıştır.
  2. Kilit sorgusu:
     ```sql
     SELECT k.UrunID, k.Miktar, s.Miktar AS MevcutMiktar
     FROM @NormalizeKalemler k
     INNER JOIN dbo.Stoklar s WITH (UPDLOCK, HOLDLOCK, INDEX(PK_Stoklar))
         ON s.DepoID = @DepoID AND s.UrunID = k.UrunID
     ORDER BY k.UrunID ASC
     OPTION (FORCE ORDER, LOOP JOIN, MAXDOP 1);
     ```
  3. `UPDLOCK, HOLDLOCK` sayesinde okunan satırlar transaction sonuna kadar özel kilit altına alınır; ikinci oturum birinci oturum bitene kadar bekler ve güncel bakiyeyi okur.
  4. `ORDER BY k.UrunID ASC` ve `FORCE ORDER / LOOP JOIN / MAXDOP 1` ipuçları, SQL Server optimizer'ın satırları rastgele veya paralel sırada kilitlemesini engelleyerek zıt yönlü kilitlenmeleri (cycle deadlock) kesin olarak önler.

---

## 4. Madde 3: İş Kuralları Tetikleyicileri (Triggers)

### 4.1 `dbo.trg_Urunler_FiyatDegisim` (Fiyat Değişim Denetim İzi)

#### İlgili Sorgu:
```sql
-- 1. Fiyat Değişikliği Yapılması
UPDATE dbo.Urunler
SET BirimFiyat = 25000.0000
WHERE UrunID = 1;

-- 2. No-op Güncelleme (Fiyat Değişmiyor - Aynı Değer)
UPDATE dbo.Urunler
SET BirimFiyat = 25000.0000
WHERE UrunID = 1;

-- 3. Fiyat Geçmişi Tablosunun İncelenmesi
SELECT TOP 2 * 
FROM dbo.FiyatGecmisi 
WHERE UrunID = 1 
ORDER BY DegisimTarihi DESC;
```

#### Mevcutta Dönen Sonuç ve Açıklaması:
- **1. Güncellemede:** `dbo.FiyatGecmisi` tablosuna tam 1 satır denetim kaydı eklenir:
  `EskiFiyat: 22000.0000 | YeniFiyat: 25000.0000 | DegisimTarihi: 2026-11-30 15:00:00 (UTC+3) | DegistirenKullanici: sa`
- **2. Güncellemede (No-Op):** Fiyat değişmediği (`i.BirimFiyat = d.BirimFiyat`) için tetikleyici anında atlar ve **0 satır eklenir**.
- **Çoklu Satır Güvenliği:** 100 ürünün fiyatı tek `UPDATE` ile değiştiğinde 100 satır set-based olarak tek seferde loglanır.
- **Snapshot Güvenliği:** Eski sipariş satırlarındaki `BirimFiyat` değerleri asla değişmez.

---

### 4.2 `dbo.trg_Iadeler_StokIade` (İade ve Stok Restorasyonu)

#### İlgili Sorgu (Geçerli İade Girişi ve Onaylanması):
```sql
-- 1. Beklemede İade Girişi (Varsayılan BEKLEMEDE)
INSERT INTO dbo.Iadeler (SiparisID, SiparisDetayID, DepoID, IadeMiktari, IadeNedeni)
VALUES (1, 1, 1, 1.00, N'Müşteri beğenmedi - iade talebi');

DECLARE @IadeID INT = SCOPE_IDENTITY();

-- Kontrol: Beklemedeyken stoka dokunulmaz
SELECT Miktar FROM dbo.Stoklar WHERE DepoID = 1 AND UrunID = 1;

-- 2. İadenin Onaylanması (BEKLEMEDE -> ONAYLANDI)
UPDATE dbo.Iadeler
SET IadeDurumu = 'ONAYLANDI', OnayTarihi = DATEADD(HOUR, 3, SYSUTCDATETIME())
WHERE IadeID = @IadeID;

-- Kontrol: Stok ve Stok Hareketi
SELECT Miktar FROM dbo.Stoklar WHERE DepoID = 1 AND UrunID = 1;
SELECT * FROM dbo.StokHareketleri WHERE ReferansTipi = 'IADE' AND ReferansID = @IadeID;
```

#### Mevcutta Dönen Sonuç ve Açıklaması:
- **BEKLEMEDE Durumunda:** Stoka ve deftere dokunulmaz.
- **ONAYLANDI Geçişinde:** İlgili deponun stoğu otomatik olarak `+1.00` artar (`Miktar = Miktar + 1.00`).
- **Defter Kaydı:** `dbo.StokHareketleri` tablosuna `HareketTipi = 'IADE'`, `Yon = 1`, `ReferansTipi = 'IADE'`, `ReferansID = @IadeID` satırı eklenir. Defter mutabakatı eksiksiz korunur.

---

### 4.3 İade Aşım Engeli ve Terminal Durum Koruması

#### İlgili Sorgu (Satılan Miktarı Aşan İade):
```sql
-- Siparişte satılan miktar 2 adet ise, 5 adet iade edilmeye çalışıldığında:
BEGIN TRY
    INSERT INTO dbo.Iadeler (SiparisID, SiparisDetayID, DepoID, IadeMiktari, IadeNedeni, IadeDurumu)
    VALUES (1, 1, 1, 5.00, N'Aşırı iade denemesi', 'ONAYLANDI');
END TRY
BEGIN CATCH
    SELECT ERROR_NUMBER() AS HataKodu, ERROR_MESSAGE() AS HataMesaji;
END CATCH;
```

#### Mevcutta Dönen Sonuç:
- **Hata Kodu:** `50020`
- **Hata Mesajı:** `Iade miktari satilan miktari asamaz.` (İki ifadeli RCSI kilit deseniyle eşzamanlı oturumlarda dahi kümülatif kota korunur).

#### İlgili Sorgu (Terminal Kayıt Mutasyonu):
```sql
-- Daha önce ONAYLANDI veya REDDEDILDI olmuş bir iadeyi değiştirmeye çalışmak:
BEGIN TRY
    UPDATE dbo.Iadeler
    SET IadeMiktari = 10.00
    WHERE IadeID = @IadeID;
END TRY
BEGIN CATCH
    SELECT ERROR_NUMBER() AS HataKodu, ERROR_MESSAGE() AS HataMesaji;
END CATCH;
```

#### Mevcutta Dönen Sonuç:
- **Hata Kodu:** `50030`
- **Hata Mesajı:** `Onaylanmis iade kayitlari degistirilemez.` / `Terminal durumdaki (REDDEDILDI/IPTAL) iade kayitlari degistirilemez.`

---

## 5. Madde 4: Analitik Raporlama Sorgusu (`sql/05_query.sql`)

Bu sorgu, tek bir `WITH ... SELECT ... UNION ALL SELECT ... ORDER BY ...` ifadesi altında çalışarak 31 kolonluk tekil ve kanonik bir sonuç kümesi döndürür.

### 5.1 Raporun 1. Bölümü: Kategori × Şehir × Ay Analitiği (`1_KATEGORI_SEHIR_AY`)

#### Sorgu Mantığı ve Dönen Kolonlar:
- **Recursive Kategori Roll-up:** Kategori ağacındaki tüm yaprak ve ara kategoriler `CatHierarchy` recursive CTE'si ile en üstteki kök `AnaKategoriID`'ye bağlanır.
- **12 Aylık Kesintisiz Grid:** `Cal12Months` CTE'si dinamik olarak mevcut ay ve önceki 11 ayı üretir. `ActiveDimPairs CROSS JOIN Cal12Months` ile satış olmayan aylar da `0.0000` bakiye ile doldurularak `LAG()` fonksiyonunun ay atlaması önlenir.
- **Dönen Metrikler:**
  1. `RaporBolumu`: `'1_KATEGORI_SEHIR_AY'`
  2. `AnaKategoriID`, `AnaKategoriAdi`: Kök kategori bilgisi (ör. *Elektronik*, *Ev & Yaşam*).
  3. `SehirID`, `SehirAdi`: Teslimat adresi şehri (ör. *İstanbul*, *Ankara*).
  4. `YilAy`: `CHAR(7)` formatında dönem (ör. `2026-01`, `2026-02` .. `2026-11`).
  5. `BrutCiro`: KDV hariç indirim öncesi brüt satış tutarı (`SUM(Miktar * BirimFiyat)`).
  6. `IndirimTutari`: Müşteri indirimleri toplamı.
  7. `IadeTutari`: Onaylı iadelerin netleştirilmiş tutarı (`BrutIade - IndIade`).
  8. `NetCiro`: `BrutCiro - IndirimTutari - IadeTutari` (asla negatif olmaz; `0 <= NetCiro <= BrutCiro`).
  9. `OncekiAyNetCiro`: `LAG(NetCiro, 1)` ile aynı kategori ve şehrin bir önceki takvim ayındaki Net Cirosu.
  10. `MoMNetCiroDegisimYuzdesi`: Önceki aya göre % değişim (`((Net - Onceki)/Onceki)*100`). Önceki ay 0 veya NULL ise sıfıra bölme hatası vermez, güvenle `NULL` döner.
  11. `TekilMusteriSayisi`: `COUNT(DISTINCT MusteriID)` (fan-out korumalı).
  12. `SiparisSayisi`: `COUNT(DISTINCT SiparisID)`.
  13. `OrtalamaSepetTutari`: `NetCiro / SiparisSayisi`.
  14. `AnaKategoriEnCokSatanUrunID`, `StokKodu`, `UrunAdi`, `UrunNetCiro`, `UrunNetMiktar`: O ana kategoride 12 ay boyunca en çok ciro/miktar üreten 1 numaralı ürün (`ROW_NUMBER() = 1`).
  15. `OdenmemisSiparisSayisi`, `OdenmemisSiparisTutari`: Başarılı ödemesi genel toplamın altında kalan siparişlerin sayısı ve kategori payına düşen oransal tutarı (çarpma-önce bölme-sonra ile kuruş mutabakatlı).
  16. `KargolanmamisSiparisSayisi`, `KargolanmamisSiparisTutari`: Henüz kargolanmamış veya hazırlanıyor durumundaki siparişlerin sayısı ve oransal tutarı.
  17. `DepartmanID`..`CalisanNetCiro`: 1. Bölümde bu çalışan kolonları `NULL` döner.

#### Örnek Çıktı Satırı:
```
RaporBolumu: 1_KATEGORI_SEHIR_AY
AnaKategori: [1] Elektronik | Sehir: [1] İstanbul | YilAy: 2026-10
BrutCiro: 450,000.0000 TRY | Indirim: 22,500.0000 TRY | Iade: 15,000.0000 TRY | NetCiro: 412,500.0000 TRY
OncekiAyNet: 380,000.0000 TRY | MoM %: +8.55%
TekilMusteri: 42 | SiparisSayisi: 58 | OrtSepet: 7,112.0690 TRY
EnCokSatanUrun: [12] Akilli Telefon Pro Max (NetCiro: 185,000.0000 TRY, Miktar: 15.00)
Odenmemis: 2 adet (Tutari: 14,250.0000 TRY) | Kargolanmamis: 1 adet (Tutari: 8,100.0000 TRY)
```

---

### 5.2 Raporun 2. Bölümü: Departman Başına Top 3 Çalışan (`2_DEPARTMAN_TOP3_CALISAN`)

#### Sorgu Mantığı ve Dönen Kolonlar:
- Aynı 12 aylık pencerede sipariş alan çalışanların onaylı iade düşülmüş Net Cirosu hesaplanır.
- Departman bazında `ROW_NUMBER() OVER (PARTITION BY DepartmanID ORDER BY CalisanNetCiro DESC, CalisanID ASC) <= 3` filtresiyle her departmanın en çok satış yapan ilk 3 çalışanı seçilir.
- Kök yöneticiler (en üst amir / genel müdür) için `YoneticiAdSoyad = NULL` kuralı uygulanır.
- Tüm çalışanların Net Ciro toplamı, şirketin 12 aylık genel Net Cirosu ile **kuruşu kuruşuna (0.0000 TRY farkla)** mutabıktır.

#### Dönen Kolonlar:
- `RaporBolumu`: `'2_DEPARTMAN_TOP3_CALISAN'`
- `AnaKategoriID`..`KargolanmamisSiparisTutari`: 2. Bölümde kategori ve şehir alanları `NULL` döner.
- `DepartmanID`, `DepartmanAdi`: Çalışanın bağlı olduğu departman (ör. *Kurumsal Satış*, *Bireysel Satış*).
- `DeptSira`: Departman içi ciro sıralaması (`1`, `2` veya `3`).
- `CalisanID`, `CalisanAdSoyad`: Satış yapan personelin adı soyadı.
- `YoneticiAdSoyad`: Bağlı olduğu amirin adı soyadı (üst yönetici ise `NULL`).
- `CalisanNetCiro`: Çalışanın 12 aylık net satış cirosu.

#### Örnek Çıktı Satırları:
```
RaporBolumu: 2_DEPARTMAN_TOP3_CALISAN
Departman: [1] Kurumsal Satış | Sira: 1 | Calisan: [3] Can Demir | Yonetici: [1] Ahmet Karaca | NetCiro: 620,450.0000 TRY
Departman: [1] Kurumsal Satış | Sira: 2 | Calisan: [4] Merve Kaya | Yonetici: [1] Ahmet Karaca | NetCiro: 540,120.0000 TRY
Departman: [1] Kurumsal Satış | Sira: 3 | Calisan: [1] Ahmet Karaca (Müdür) | Yonetici: NULL | NetCiro: 310,000.0000 TRY
```

---

## 6. Madde 5: Bonus – İndeks Önerileri ve Execution Plan Analizi

Raporlama sorgusunun (`../sql/05_query.sql`) büyük veri hacimlerinde milisaniyeler seviyesinde çalışması için uygulanan optimizasyonlar [PERFORMANCE_NOTES.md](PERFORMANCE_NOTES.md) dokümanında analiz edilmiştir:

1. **`IX_Siparisler_Tarih_Durum`:**
   - Tanım: `(SiparisTarihi ASC, SiparisDurumu ASC) INCLUDE (MusteriID, AdresID, DepoID, CalisanID, GenelToplam, AraToplam, ToplamIndirim)`
   - **Plan Etkisi:** `s.SiparisTarihi >= @WinStart AND s.SiparisTarihi < @WinEnd` ifadesi kolon üzerinde fonksiyon çalıştırmadığı için tam sargable'dır; `Table Scan` yerine doğrudan **Range Index Seek** yapar. `INCLUDE` kolonları sayesinde tabloya `Key Lookup` gitmez (Covering Index).
2. **Anti-Fanout Pre-Aggregation Planı:**
   - Ödemeler ve kargolar sipariş düzeyinde `PayByOrder` ve `ShipByOrder` CTE'lerinde `GROUP BY SiparisID` ile toplanmıştır.
   - Execution planda detay satırlarıyla yapılan birleştirmede satır sayısı katlanmaz (kartezyen patlama önlenir); bellek tüketimi (memory grant) ve Sort/Hash Spill riski sıfırlanır.
3. **Persisted Computed Kolon İndeksleme:**
   - Kalem tutarları runtime anında hesaplanmaz; diskte fiziksel olarak saklandığı için CPU maliyeti düşer.
4. **Recursive CTE Döngü Koruması:**
   - Plan seviyesinde `OPTION (MAXRECURSION 100)` kullanılarak kategori ağacında sonsuz döngü ve CPU kilitlenmesi engellenmiştir.

---

## 7. Özet Tablo: İstenilen Özellikler ve Karşılayan Bileşenler

| Şartname Maddesi | Karşılayan SQL Bileşeni | Uygulanan Sözleşme & Güvenlik Kuralı | Doğrulama Durumu |
|---|---|---|:---:|
| **20 Tablo ve İlişkiler** | `sql/01_schema.sql` | 20 Tablo, 28 FK (`NO ACTION`), 28 UQ, 62 DEFAULT, 5 Persisted Kolon | **ONAYLANDI** |
| **En az 200 Sipariş Tohum Veri** | `sql/02_data.sql` | 220 Sipariş, %100 Stok-Defter mutabakatı (`Stoklar = SUM(Miktar * Yon)`) | **ONAYLANDI** |
| **sp_SiparisOlustur** | `sql/03_sp.sql` | TVP girişi, TOCTOU kontrolü, UPDLOCK/HOLDLOCK sıralı kilit, THROW 50010 | **ONAYLANDI** |
| **trg_Urunler_FiyatDegisim** | `sql/04_triggers.sql` | AFTER UPDATE, set-based multi-row, no-op filtreleme, SUSER_SNAME() | **ONAYLANDI** |
| **trg_Iadeler_StokIade** | `sql/04_triggers.sql` | AFTER INSERT/UPDATE, THROW 50030 terminal koruması, 2 ifadeli kilit, THROW 50020 | **ONAYLANDI** |
| **Analitik Raporlama Sorgusu** | `sql/05_query.sql` | Tek ifade, 31 kolonluk UNION ALL, recursive roll-up, kesintisiz LAG MoM %, Top 3 çalışan | **ONAYLANDI** |
| **İndeks & Plan Yorumu** | `PERFORMANCE_NOTES.md` | Sargability, covering seek, anti-fanout, deadlock ve bellek optimizasyonu | **ONAYLANDI** |
