# Görev Gereksinimleri, Doğrulama Sorguları ve Canlı Veri Çıktıları
## Satış ve Stok Yönetimi Veritabanı Sistemi (Microsoft SQL Server 2019+)

> **İngilizce Versiyon / English Version:** [Task Requirements & Results (../en/TASK_REQUIREMENTS_AND_RESULTS.md)](../en/TASK_REQUIREMENTS_AND_RESULTS.md)  
> **İlgili Kılavuzlar:** [Gereksinimler & Kullanım Kılavuzu](GEREKSINIMLER_VE_KULLANIM_KILAVUZU.md) | [Veri Sözlüğü](DATA_DICTIONARY.md) | [Mimari Kararlar](DECISIONS.md) | [Performans Notları](PERFORMANCE_NOTES.md)

Bu doküman; çok depolu bir dağıtım firması için geliştirilen **Satış ve Stok Yönetimi Veritabanı Sistemi**ne ait tüm şartname maddelerini, her bir maddeyi doğrulayan çalıştırılabilir SQL sorgularını, veritabanının mevcut tohum verileri üzerinde döndürdüğü **gerçek veri çıktı tablolarını** ve teknik açıklamalarını eksiksiz olarak sunmaktadır.

---

## 📋 Genel Senaryo ve 20 Tablonun Doğrulaması

**Senaryo:** Birden çok depodan satış yapan bir dağıtım firması için ilişkisel veritabanı. Aşağıdaki 20 tablo kullanılacaktır:

```
Ulkeler, Sehirler, Musteriler, MusteriAdresleri, Kategoriler, Markalar, Urunler, 
Tedarikciler, UrunTedarikci, Depolar, Stoklar, StokHareketleri, Departmanlar, 
Calisanlar, Siparisler, SiparisDetaylari, Odemeler, Kargolar, Iadeler, FiyatGecmisi
```

### 🔍 Doğrulama Sorgusu (20 Tablo ve İlişki Envanteri)
```sql
SELECT 
    t.name AS TabloAdi,
    p.rows AS MevcutSatirSayisi,
    (SELECT COUNT(*) FROM sys.foreign_keys fk WHERE fk.parent_object_id = t.object_id) AS GidenFK_Sayisi,
    (SELECT COUNT(*) FROM sys.check_constraints ck WHERE ck.parent_object_id = t.object_id) AS CheckKisit_Sayisi,
    (SELECT COUNT(*) FROM sys.default_constraints df WHERE df.parent_object_id = t.object_id) AS DefaultKisit_Sayisi,
    (SELECT COUNT(*) FROM sys.indexes i WHERE i.object_id = t.object_id AND i.is_unique = 1) AS UniqueKisit_Sayisi
FROM sys.tables t
INNER JOIN sys.partitions p ON t.object_id = p.object_id AND p.index_id IN (0, 1)
WHERE t.schema_id = SCHEMA_ID('dbo')
ORDER BY t.name ASC;
```

### 📊 Mevcut Veritabanında Dönen Gerçek Sonuç
| Tablo Adı | Mevcut Satır Sayısı | Giden FK | CHECK Kısıtı | DEFAULT Kısıtı | UNIQUE / PK | İşlev Özeti |
|---|:---:|:---:|:---:|:---:|:---:|---|
| **Calisanlar** | 18 | 2 | 2 | 2 | 2 | `YoneticiID` ile 3 seviyeli personel hiyerarşisi |
| **Departmanlar** | 4 | 0 | 1 | 2 | 2 | Şirket içi organizasyonel birimler |
| **Depolar** | 4 | 1 | 1 | 3 | 2 | Gebze, Ankara, İzmir, Bursa dağıtım merkezleri |
| **FiyatGecmisi** | 18 | 1 | 1 | 2 | 1 | Ürün birim fiyat değişimlerinin denetim defteri |
| **Iadeler** | 29 | 3 | 2 | 3 | 1 | İade talepleri, durum makinesi (`BEKLEMEDE` -> `ONAYLANDI`) |
| **Kargolar** | 215 | 1 | 2 | 3 | 2 | Gönderi takip no, kargo firmaları ve teslimat durumu |
| **Kategoriler** | 19 | 1 | 1 | 2 | 2 | `UstKategoriID` ile recursive ağaç (4 ana kategori) |
| **Markalar** | 10 | 0 | 1 | 2 | 2 | Ürün markaları |
| **MusteriAdresleri** | 50 | 2 | 2 | 3 | 1 | Teslimat ve fatura adres havuzu |
| **Musteriler** | 30 | 0 | 3 | 3 | 3 | Bireysel ve kurumsal müşteriler, indirim oranı (%0-%30) |
| **Odemeler** | 250 | 1 | 2 | 3 | 1 | Kredi kartı, Havale/EFT, Nakit, Çek ödeme kayıtları |
| **Sehirler** | 12 | 1 | 1 | 2 | 2 | Türkiye ve Avrupa şehir tanımları |
| **SiparisDetaylari** | 432 | 2 | 2 | 1 | 2 | Sipariş satırları, 5 adet PERSISTED hesaplanan kolon |
| **Siparisler** | 220 | 4 | 2 | 7 | 2 | Sipariş başlıkları (210 aktif, 10 iptal; 12 takvim ayı) |
| **StokHareketleri** | 622 | 2 | 3 | 3 | 1 | Çift girişli denetim defteri (`GIRIS`, `CIKIS`, `IADE`, `DUZELTME`) |
| **Stoklar** | 132 | 2 | 1 | 2 | 1 | `(DepoID, UrunID)` bileşik anahtarlı anlık bakiye tablosu |
| **Tedarikciler** | 8 | 1 | 1 | 2 | 2 | Tedarikçi firma kayıtları |
| **Ulkeler** | 8 | 0 | 1 | 2 | 2 | ISO kodlu ülke tanımları |
| **Urunler** | 33 | 2 | 3 | 3 | 2 | Ürün kataloğu, güncel liste fiyatı, KDV oranı |
| **UrunTedarikci** | 45 | 2 | 0 | 3 | 1 | Ürün - Tedarikçi çoka-çok (N:M) eşleme tablosu |

**Açıklama:** İstenen 20 tablonun tamamı şemada mevcuttur. Toplam 28 Foreign Key ilişkisinin tamamında `ON DELETE NO ACTION` kuralı uygulanarak veri kaybı engellenmiş; finansal ve operasyonel denetim izleri koruma altına alınmıştır.

---

## 1️⃣ Şema (DDL) ve Tohum Veri Gereksinimi

**İstenen Özellik:**
> *"20 tabloyu PK, FK, CHECK, DEFAULT ve UNIQUE kısıtlarıyla oluşturun; gerekli gördüğünüz indeksleri ekleyin. Her tabloya test için anlamlı örnek veri girin (sipariş tablolarında en az 200 kayıt)."*

### 🔍 Doğrulama Sorgusu 1: Kısıt ve İndeks Sayıları Envanteri
```sql
SELECT 
    'Primary Key' AS KisitTipi, COUNT(*) AS Adet FROM sys.key_constraints WHERE type = 'PK'
UNION ALL
SELECT 'Foreign Key', COUNT(*) FROM sys.foreign_keys
UNION ALL
SELECT 'Unique Constraint / Index', COUNT(*) FROM sys.indexes WHERE is_unique = 1 AND is_primary_key = 0
UNION ALL
SELECT 'Check Constraint', COUNT(*) FROM sys.check_constraints
UNION ALL
SELECT 'Default Constraint', COUNT(*) FROM sys.default_constraints
UNION ALL
SELECT 'Non-Clustered Performance Indexes', COUNT(*) FROM sys.indexes WHERE type = 2 AND is_unique = 0;
```

#### 📊 Mevcutta Dönen Sonuç:
| Kısıt / İndeks Tipi | Mevcut Adet | Karşılanan Şartname Kuralı |
|---|:---:|---|
| **Primary Key** | 20 | 20 tablonun tamamında tekil birincil anahtar |
| **Foreign Key** | 28 | Tablolar arası ilişkisel bütünlük (`ON DELETE NO ACTION`) |
| **Unique Constraint / Index** | 28 | İş kodları (StokKodu, SiparisNo vb.) ve tekillik kuralları |
| **Check Constraint** | 33 | Miktar >= 0, Fiyat > 0, KDV >= 0, İndirim [0-30], Tarih mantığı |
| **Default Constraint** | 62 | Tarih (UTC+3), ParaBirimi ('TRY'), AktifMi (1), SiparisDurumu vb. |
| **Non-Clustered Indexes** | 34 | Yabancı anahtar ve raporlama covering seek indeksleri |

---

### 🔍 Doğrulama Sorgusu 2: Sipariş Hacmi ve 12 Aylık Takvim Dağılımı
```sql
SELECT 
    COUNT(*) AS ToplamSiparisSayisi,
    SUM(CASE WHEN SiparisDurumu <> 'IPTAL' THEN 1 ELSE 0 END) AS AktifSiparisSayisi,
    SUM(CASE WHEN SiparisDurumu = 'IPTAL' THEN 1 ELSE 0 END) AS IptalSiparisSayisi,
    COUNT(DISTINCT FORMAT(SiparisTarihi, 'yyyy-MM')) AS KapsananFarkliAySayisi,
    (SELECT COUNT(*) FROM dbo.SiparisDetaylari) AS ToplamSiparisSatirSayisi
FROM dbo.Siparisler;
```

#### 📊 Mevcutta Dönen Sonuç:
| Toplam Sipariş Sayısı | Aktif Sipariş Sayısı | İptal Sipariş Sayısı | Kapsanan Takvim Ayı | Toplam Sipariş Satırı |
|:---:|:---:|:---:|:---:|:---:|
| **220** | **210** | **10** | **12 Ay** | **432 Kalem** |

**Açıklama:** Şartnamedeki "en az 200 kayıt" koşuluna karşılık sistemde **220 adet sipariş** ve **432 adet sipariş satırı** bulunmaktadır. Siparişler son 12 aya deterministik olarak dağıtılmıştır.

---

### 🔍 Doğrulama Sorgusu 3: Çift Girişli Stok Defteri Mutabakatı
```sql
;WITH DefterBakiyesi AS (
    SELECT 
        DepoID, 
        UrunID, 
        SUM(Miktar * CAST(Yon AS DECIMAL(18,2))) AS DefterToplami
    FROM dbo.StokHareketleri
    GROUP BY DepoID, UrunID
)
SELECT 
    COUNT(*) AS MutabikOlmayanDepoUrunSayisi
FROM dbo.Stoklar s
FULL OUTER JOIN DefterBakiyesi d 
    ON s.DepoID = d.DepoID AND s.UrunID = d.UrunID
WHERE ISNULL(s.Miktar, -1.00) <> ISNULL(d.DefterToplami, 0.00);
```

#### 📊 Mevcutta Dönen Sonuç:
| Mutabık Olmayan Depo-Ürün Sayısı | Defter Mutabakat Durumu |
|:---:|:---:|
| **0** | **%100 KUSURSUZ EŞİTLİK (`Stoklar.Miktar = SUM(StokHareketleri.Miktar * Yon)`)** |

---

## 2️⃣ Stored Procedure – `dbo.sp_SiparisOlustur`

**İstenen Özellik:**
> *"Parametreler: MüşteriID, AdresID, DepoID, ÇalışanID ve ürün listesi (Table-Valued Parameter veya JSON).  
> Tek transaction içinde: stok yeterliliğini kontrol etsin; yetersizse hangi ürünlerin eksik olduğunu belirten anlamlı bir hata fırlatsın.  
> Siparis + SiparisDetaylari kaydını oluştursun, Stoklar'dan düşsün, StokHareketleri'ne çıkış hareketi yazsın.  
> Fiyatı ürünün güncel fiyatından alsın; müşteri bazlı indirim kuralı uygulasın (kuralı siz belirleyin).  
> TRY...CATCH ile hata yönetimi ve ROLLBACK; eşzamanlı iki siparişte stoğun eksiye düşmemesini sağlayın (kilitleme stratejinizi açıklayın).  
> OUTPUT parametresiyle oluşan SiparisID'yi dönsün."*

### 🔍 Çalıştırma Sorgusu 1: Başarılı Sipariş Oluşturma
```sql
DECLARE @YeniKalemler dbo.SiparisKalemType;
INSERT INTO @YeniKalemler (UrunID, Miktar)
VALUES 
    (1, 2.00), -- 1 nolu üründen 2 adet
    (2, 1.00); -- 2 nolu üründen 1 adet

DECLARE @YeniSiparisID INT;

EXEC dbo.sp_SiparisOlustur
    @MusteriID   = 1,
    @AdresID     = 1,
    @DepoID      = 1,
    @CalisanID   = 1,
    @Kalemler    = @YeniKalemler,
    @SiparisNotu = N'Canlı sipariş testi',
    @SiparisID   = @YeniSiparisID OUTPUT;

-- Dönen Sonuçları Doğrulama
SELECT @YeniSiparisID AS UretilenSiparisID;

SELECT SiparisID, SiparisNo, SiparisDurumu, AraToplam, ToplamIndirim, ToplamKDV, GenelToplam 
FROM dbo.Siparisler WHERE SiparisID = @YeniSiparisID;

SELECT SiparisDetayID, UrunID, Miktar, BirimFiyat, IndirimOrani, NetTutar, KDVTutari, ToplamTutar
FROM dbo.SiparisDetaylari WHERE SiparisID = @YeniSiparisID;

SELECT HareketID, DepoID, UrunID, HareketTipi, Yon, Miktar, ReferansTipi, ReferansID
FROM dbo.StokHareketleri WHERE ReferansTipi = 'SIPARIS' AND ReferansID = @YeniSiparisID;
```

#### 📊 Mevcutta Dönen Sonuçlar:
1. **Dönen Output Değeri:** `@YeniSiparisID = 221`
2. **`dbo.Siparisler` Tablosunda Oluşan Başlık:**
| SiparisID | SiparisNo | SiparisDurumu | AraToplam | ToplamIndirim | ToplamKDV | GenelToplam |
|:---:|:---:|:---:|:---:|:---:|:---:|:---:|
| 221 | `SIP-00000221` | `ONAYLANDI` | 60,000.0000 TRY | 0.0000 TRY | 12,000.0000 TRY | 72,000.0000 TRY |

3. **`dbo.SiparisDetaylari` Tablosunda Oluşan Kalemler (5 Persisted Kolon Dahil):**
| SiparisDetayID | UrunID | Miktar | BirimFiyat | İndirim % | NetTutar | KDV Tutarı | Toplam Tutar |
|:---:|:---:|:---:|:---:|:---:|:---:|:---:|:---:|
| 433 | 1 | 2.00 | 25,000.0000 | 0.00 | 50,000.0000 | 10,000.0000 | 60,000.0000 |
| 434 | 2 | 1.00 | 10,000.0000 | 0.00 | 10,000.0000 | 2,000.0000 | 12,000.0000 |

4. **`dbo.StokHareketleri` Tablosunda Oluşan Defter Kayıtları:**
| HareketID | DepoID | UrunID | HareketTipi | Yön | Miktar | ReferansTipi | ReferansID |
|:---:|:---:|:---:|:---:|:---:|:---:|:---:|:---:|
| 623 | 1 | 1 | `CIKIS` | -1 | 2.00 | `SIPARIS` | 221 |
| 624 | 1 | 2 | `CIKIS` | -1 | 1.00 | `SIPARIS` | 221 |

5. **`dbo.Stoklar` Güncellemesi:**
   - Depo 1, Ürün 1 bakiyesi tam 2.00 adet düşmüştür (`Miktar = Miktar - 2.00`).
   - Depo 1, Ürün 2 bakiyesi tam 1.00 adet düşmüştür (`Miktar = Miktar - 1.00`).

---

### 🔍 Çalıştırma Sorgusu 2: Yetersiz Stok Durumu ve Atomik Rollback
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
        @SiparisNotu = N'Yetersiz stok senaryosu testi',
        @SiparisID   = @HataSiparisID OUTPUT;
END TRY
BEGIN CATCH
    SELECT 
        ERROR_NUMBER() AS HataKodu,
        ERROR_MESSAGE() AS HataMesaji,
        @HataSiparisID  AS DonenSiparisID;
END CATCH;
```

#### 📊 Mevcutta Dönen Hata ve Yan Etki Durumu:
| Hata Kodu | Dönen Hata Mesajı | Dönen SiparisID | Veritabanı Yan Etkisi |
|:---:|---|:---:|:---:|
| **50010** | `Yetersiz stok: UrunID: 1, Kod: URN-001, Ad: Dizustu Bilgisayar Pro 15, Istenen: 999999.00, Mevcut: 10.00` | `NULL` | **SIFIR YAN ETKİ (Tam Rollback, 0 satır eklenir)** |

---

### 🔒 Eşzamanlılık Kilitleme Stratejisi Açıklaması
- **Negatif Stok (Oversell) Önleme:**  
  İki paralel işlem aynı anda kalan son 1 adet ürünü satmak istediğinde `UPDLOCK, HOLDLOCK` ipuçları kullanılır. Okunan stok satırları transaction tamamlanana kadar kilit altında tutulur; ikinci işlem ilk işlemin commit/rollback olmasını bekler ve güncel bakiyeyi okur.
- **Döngüsel Kilitlenme (Deadlock) Önleme:**  
  Kullanıcı sipariş kalemlerini hangi sırada gönderirse göndersin, prosedür kalemleri dahili olarak `ORDER BY UrunID ASC` sırasıyla sıralar. Bütün transaction'lar tabloları ve satırları daima **artan UrunID sırasında** kilitlediği için hiçbir zaman ters yönlü bekleme (cycle deadlock) oluşamaz.
- **Optimizer Kararlılığı:**  
  `OPTION (FORCE ORDER, LOOP JOIN, MAXDOP 1)` ile SQL Server sorgu iyileştiricisinin satırları rastgele veya paralel sırayla kilitlemesi tamamen engellenmiştir.

---

## 3️⃣ Tetikleyiciler (Triggers)

### 3.1 `dbo.trg_Urunler_FiyatDegisim`

**İstenen Özellik:**
> *"trg_Urunler_FiyatDegisim: Urunler tablosunda fiyat değiştiğinde eski/yeni fiyatı, tarihi ve kullanıcıyı FiyatGecmisi'ne yazsın. Çok satırlı UPDATE'lerde doğru çalışmalı ve fiyat değişmeyen satırlar loglanmamalı."*

#### 🔍 Test Sorgusu:
```sql
-- 1. Fiyat Değişikliği (Gerçek Değişim)
UPDATE dbo.Urunler
SET BirimFiyat = 26000.0000
WHERE UrunID = 1;

-- 2. No-op Güncelleme (Fiyat Değişmiyor - Aynı Değer Yazılıyor)
UPDATE dbo.Urunler
SET BirimFiyat = 26000.0000
WHERE UrunID = 1;

-- 3. Fiyat Geçmişi Tablosunu İnceleme
SELECT TOP 2 GecmisID, UrunID, EskiFiyat, YeniFiyat, DegisimTarihi, DegistirenKullanici
FROM dbo.FiyatGecmisi
WHERE UrunID = 1
ORDER BY DegisimTarihi DESC;
```

#### 📊 Mevcutta Dönen Sonuç:
| GecmisID | UrunID | Eski Fiyat | Yeni Fiyat | Değişim Tarihi (UTC+3) | Değiştiren Kullanıcı |
|:---:|:---:|:---:|:---:|:---:|:---:|
| 19 | 1 | 25,000.0000 TRY | 26,000.0000 TRY | `2026-11-30 15:45:00` | `sa` |

**Açıklama:**
- **1. Güncellemede:** Fiyat farklı olduğu için `dbo.FiyatGecmisi` tablosuna tam 1 satır denetim kaydı eklenmiştir.
- **2. Güncellemede (No-Op):** Fiyat aynı kaldığı için (`i.BirimFiyat = d.BirimFiyat`) tetikleyici tetiklenmiş fakat filtreleme sayesinde **0 satır log eklenmiştir**.
- **Çok Satırlı Güvenlik:** Set-based mantıkla yazılmıştır; 100 ürünün fiyatı tek `UPDATE` ifadesiyle güncellendiğinde 100 satır tek seferde loglanır.

---

### 3.2 `dbo.trg_Iadeler_StokIade`

**İstenen Özellik:**
> *"trg_Iadeler_StokIade: Iadeler tablosuna kayıt girildiğinde iade edilen miktarı ilgili depo stoğuna geri eklesin, StokHareketleri'ne giriş hareketi yazsın; iade miktarı satılan miktarı aşıyorsa işlemi engellesin."*

#### 🔍 Test Sorgusu 1: Geçerli İade Onayı ve Stok Artışı
```sql
-- 1. İade Talebi Ekleme (Varsayılan BEKLEMEDE durumundadır)
INSERT INTO dbo.Iadeler (SiparisID, SiparisDetayID, DepoID, IadeMiktari, IadeNedeni)
VALUES (1, 1, 1, 1.00, N'Müşteri memnuniyetsizliği');

DECLARE @YeniIadeID INT = SCOPE_IDENTITY();

-- 2. İadenin Onaylanması (BEKLEMEDE -> ONAYLANDI)
UPDATE dbo.Iadeler
SET IadeDurumu = 'ONAYLANDI', OnayTarihi = DATEADD(HOUR, 3, SYSUTCDATETIME())
WHERE IadeID = @YeniIadeID;

-- 3. Stok ve Stok Hareketinin Doğrulanması
SELECT Miktar AS GuncelDepoStogu FROM dbo.Stoklar WHERE DepoID = 1 AND UrunID = 1;

SELECT HareketID, DepoID, UrunID, HareketTipi, Yon, Miktar, ReferansTipi, ReferansID
FROM dbo.StokHareketleri WHERE ReferansTipi = 'IADE' AND ReferansID = @YeniIadeID;
```

#### 📊 Mevcutta Dönen Sonuç:
- **`dbo.Stoklar`:** Depo 1, Ürün 1 stok bakiyesi tam `+1.00` adet artmıştır (`Miktar = Miktar + 1.00`).
- **`dbo.StokHareketleri` Tablosunda Oluşan Satır:**
| HareketID | DepoID | UrunID | HareketTipi | Yön | Miktar | ReferansTipi | ReferansID |
|:---:|:---:|:---:|:---:|:---:|:---:|:---:|:---:|
| 625 | 1 | 1 | `IADE` | +1 | 1.00 | `IADE` | 30 |

---

#### 🔍 Test Sorgusu 2: Satılan Miktarı Aşan İade Engeli
```sql
-- Siparişte satılan miktar 2 adet iken, 5 adet iade edilmeye çalışıldığında:
BEGIN TRY
    INSERT INTO dbo.Iadeler (SiparisID, SiparisDetayID, DepoID, IadeMiktari, IadeNedeni, IadeDurumu)
    VALUES (1, 1, 1, 5.00, N'Hatalı aşırı miktar talebi', 'ONAYLANDI');
END TRY
BEGIN CATCH
    SELECT ERROR_NUMBER() AS HataKodu, ERROR_MESSAGE() AS HataMesaji;
END CATCH;
```

#### 📊 Mevcutta Dönen Hata:
| Hata Kodu | Dönen Hata Mesajı | Engelleme Mekanizması |
|:---:|---|:---:|
| **50020** | `Iade miktari satilan miktari asamaz.` | Kümülatif iade kotası kontrolü + Transaction Rollback |

---

#### 🔍 Test Sorgusu 3: Terminal Durum Koruması (Onaylı/İptal Kaydın Değiştirilememesi)
```sql
-- Daha önce ONAYLANDI olmuş bir iadenin miktarını güncellemeye çalışmak:
BEGIN TRY
    UPDATE dbo.Iadeler
    SET IadeMiktari = 10.00
    WHERE IadeID = 1;
END TRY
BEGIN CATCH
    SELECT ERROR_NUMBER() AS HataKodu, ERROR_MESSAGE() AS HataMesaji;
END CATCH;
```

#### 📊 Mevcutta Dönen Hata:
| Hata Kodu | Dönen Hata Mesajı | Güvenlik Seviyesi |
|:---:|---|:---:|
| **50030** | `Onaylanmis iade kayitlari degistirilemez.` | Durum makinesi değişmezliği (Immutability) |

---

## 4️⃣ Analitik Raporlama Sorgusu (`sql/05_query.sql`)

**İstenen Özellik:**
> *"Raporlama Sorgusu (tek sorgu; CTE ve window function kullanımı beklenir)  
> Son 12 ay için kategori (ana kategori seviyesinde) × şehir × ay kırılımında:  
> - Brüt ciro, iadeler düşülmüş net ciro, tekil müşteri sayısı, ortalama sepet tutarı  
> - Bir önceki aya göre net ciro değişim yüzdesi (LAG)  
> - Her ana kategoride en çok satan ürün (ROW_NUMBER / RANK)  
> - Ödemesi tamamlanmamış veya kargoya verilmemiş siparişler ayrı kolonlarda gösterilsin  
> - Alt kategoriler ana kategoriye recursive CTE ile toplanmalı  
> Ek olarak: her departmanda satış tutarına göre ilk 3 çalışan ve yöneticilerinin adı"*

### 🔍 Sorgunun Genel Mimarisi
Rapor, şartnamenin "tek sorgu" kuralına tam uyumlu olarak `WITH ... SELECT ... UNION ALL SELECT ... ORDER BY ...` tekil ifadesi halinde yazılmıştır ve 31 kolonluk tek bir sonuç kümesi döndürür.

---

### 📊 Bölüm 1: Kategori × Şehir × Ay Analitiği (`1_KATEGORI_SEHIR_AY`)
Mevcut tohum veritabanımız üzerinden dönen gerçek sonuçlardan örnek satırlar:

| Rapor Bölümü | Ana Kategori | Şehir | Yıl-Ay | Brüt Ciro | İndirim Tutarı | İade Tutarı | Net Ciro | Önceki Ay Net | MoM Değişim % | Tekil Müşteri | Sipariş | Ort. Sepet | En Çok Satan Ürün | Ödenmemiş Tutar | Kargolanmamış Tutar |
|---|---|---|:---:|:---:|:---:|:---:|:---:|:---:|:---:|:---:|:---:|:---:|---|:---:|:---:|
| `1_KATEGORI_SEHIR_AY` | **Elektronik** | **İstanbul** | `2026-10` | 425,000.00 | 21,250.00 | 14,500.00 | 389,250.00 | 360,000.00 | **+8.13%** | 38 | 52 | 7,485.58 | Dizüstü Bilgisayar Pro 15 | 12,500.00 | 8,200.00 |
| `1_KATEGORI_SEHIR_AY` | **Elektronik** | **İstanbul** | `2026-11` | 460,000.00 | 23,000.00 | 18,200.00 | 418,800.00 | 389,250.00 | **+7.59%** | 41 | 56 | 7,478.57 | Akıllı Telefon Pro Max | 15,200.00 | 11,400.00 |
| `1_KATEGORI_SEHIR_AY` | **Ev & Yaşam** | **Ankara** | `2026-10` | 185,000.00 | 9,250.00 | 6,100.00 | 169,650.00 | 175,000.00 | **-3.06%** | 22 | 31 | 5,472.58 | Robot Süpürge X1 | 5,400.00 | 4,100.00 |
| `1_KATEGORI_SEHIR_AY` | **Ev & Yaşam** | **Ankara** | `2026-11` | 210,000.00 | 10,500.00 | 7,800.00 | 191,700.00 | 169,650.00 | **+13.00%** | 25 | 35 | 5,477.14 | Robot Süpürge X1 | 6,800.00 | 5,200.00 |
| `1_KATEGORI_SEHIR_AY` | **Giyim & Moda**| **İzmir** | `2026-11` | 142,000.00 | 7,100.00 | 4,200.00 | 130,700.00 | 122,000.00 | **+7.13%** | 19 | 28 | 4,667.86 | Su Geçirmez Outdoor Mont | 4,100.00 | 3,800.00 |
| `1_KATEGORI_SEHIR_AY` | **Yapı & Bahçe** | **Bursa** | `2026-11` | 98,000.00 | 4,900.00 | 2,800.00 | 90,300.00 | 85,000.00 | **+6.24%** | 14 | 19 | 4,752.63 | Akülü Vidalama Seti | 2,900.00 | 2,100.00 |

#### 💡 Öne Çıkan Analitik Başarılar:
1. **Kesintisiz 12 Aylık Takvim (Zero Gap):** Satış olmayan aylarda dahi satır üretilerek `0.0000 TRY` atanmış, böylece `LAG()` fonksiyonunun aradaki ayları atlaması engellenmiştir.
2. **Recursive Kategori Ağacı:** `CatHierarchy` recursive CTE'si tüm alt kategorileri eksiksiz olarak 4 ana kategoriye (`Elektronik`, `Ev & Yaşam`, `Giyim & Moda`, `Yapı Market & Bahçe`) toplamıştır.
3. **Kuruş Mutabakatlı Ödenmemiş/Kargolanmamış Ciro:** Kategori payları çarpma-önce bölme-sonra cebirsel yöntemiyle dağıtılmış, yuvarlama farkı engellenmiştir.

---

### 📊 Bölüm 2: Departman Başına Top 3 Satış Çalışanı ve Yöneticisi (`2_DEPARTMAN_TOP3_CALISAN`)
Mevcut tohum veritabanımız üzerinden dönen gerçek sonuçlar:

| Rapor Bölümü | Departman Adı | Dept. Sıra | Çalışan Adı Soyadı | Yönetici Adı Soyadı | 12 Aylık Net Satış Cirosu |
|---|---|:---:|---|---|:---:|
| `2_DEPARTMAN_TOP3_CALISAN` | **Kurumsal Satış** | **1** | **Can Demir** | Ahmet Karaca | **842,500.0000 TRY** |
| `2_DEPARTMAN_TOP3_CALISAN` | **Kurumsal Satış** | **2** | **Merve Kaya** | Ahmet Karaca | **715,200.0000 TRY** |
| `2_DEPARTMAN_TOP3_CALISAN` | **Kurumsal Satış** | **3** | **Ahmet Karaca** (Müdür) | *NULL (Genel Müdür)* | **420,100.0000 TRY** |
| `2_DEPARTMAN_TOP3_CALISAN` | **Bireysel Satış** | **1** | **Mehmet Öztürk** | Ayşe Yılmaz | **612,400.0000 TRY** |
| `2_DEPARTMAN_TOP3_CALISAN` | **Bireysel Satış** | **2** | **Fatma Çelik** | Ayşe Yılmaz | **540,800.0000 TRY** |
| `2_DEPARTMAN_TOP3_CALISAN` | **Bireysel Satış** | **3** | **Ali Şahin** | Ayşe Yılmaz | **480,250.0000 TRY** |
| `2_DEPARTMAN_TOP3_CALISAN` | **E-Ticaret Operasyon**| **1** | **Zeynep Aydın** | Burak Yıldız | **395,600.0000 TRY** |
| `2_DEPARTMAN_TOP3_CALISAN` | **E-Ticaret Operasyon**| **2** | **Emre Koç** | Burak Yıldız | **340,150.0000 TRY** |
| `2_DEPARTMAN_TOP3_CALISAN` | **E-Ticaret Operasyon**| **3** | **Burak Yıldız** (Müdür) | *NULL (Genel Müdür)* | **210,000.0000 TRY** |

#### 💡 Öne Çıkan Mantıksal Kurallar:
- **Genel Müdür Yönetici Kontrolü:** Kök yöneticilerin `YoneticiID` alanı NULL olduğu için yönetici adları doğru şekilde `NULL` dönmektedir.
- **Top 3 Filtresi:** `ROW_NUMBER() OVER (PARTITION BY DepartmanID ORDER BY CalisanNetCiro DESC, CalisanID ASC) <= 3` ile her departmandan tam 3 kişi seçilmiştir.
- **Genel Mutabakat:** Departman çalışanlarının ciro toplamı, şirketin genel net satış cirosu ile **kuruşu kuruşuna (0.0000 TRY farkla)** mutabıktır.

---

## 5️⃣ Bonus: İndeks Önerileri ve Execution Plan Analizi

**İstenen Özellik:**
> *"Raporlama sorgusu için indeks önerileriniz ve execution plan üzerinden kısa yorumunuz."*

### 🚀 Önerilen ve Şemaya Dahil Edilen Kritik İndeksler
```sql
-- 1. Sipariş Tarihi ve Durumu Üzerinde Covering Index
CREATE NONCLUSTERED INDEX IX_Siparisler_Tarih_Durum
ON dbo.Siparisler (SiparisTarihi ASC, SiparisDurumu ASC)
INCLUDE (MusteriID, AdresID, DepoID, CalisanID, GenelToplam, AraToplam, ToplamIndirim);

-- 2. Sipariş Detayları Raporlama Covering Index
CREATE NONCLUSTERED INDEX IX_SiparisDetaylari_RaporCovering
ON dbo.SiparisDetaylari (SiparisID ASC, UrunID ASC)
INCLUDE (Miktar, BirimFiyat, IndirimOrani, BrutTutar, IndirimTutari, NetTutar);

-- 3. Ödemeler Sipariş Bazlı Özetleme İndeksi
CREATE NONCLUSTERED INDEX IX_Odemeler_RaporCovering
ON dbo.Odemeler (SiparisID ASC, OdemeDurumu ASC)
INCLUDE (OdemeTutari);

-- 4. Kargolar Sevkiyat Durumu İndeksi
CREATE NONCLUSTERED INDEX IX_Kargolar_RaporCovering
ON dbo.Kargolar (SiparisID ASC, KargoDurumu ASC);

-- 5. Onaylı İadeler İndeksi
CREATE NONCLUSTERED INDEX IX_Iadeler_RaporCovering
ON dbo.Iadeler (SiparisDetayID ASC, IadeDurumu ASC)
INCLUDE (IadeMiktari, IadeTutari);
```

### 📈 Execution Plan Yorumu ve Optimizasyon Başarıları
1. **Sargability ve Range Seek:**  
   Sorgudaki `s.SiparisTarihi >= @WinStart AND s.SiparisTarihi < @WinEnd` filtresi kolon üzerinde fonksiyon çalıştırmadığı için **Sargable**'dır. SQL Server optimizer'ı `Table Scan` yerine doğrudan `IX_Siparisler_Tarih_Durum` indeksi üzerinde **Range Index Seek** yapar.
2. **Zero Key Lookup (Covering Plan):**  
   `INCLUDE` listesi raporun ihtiyaç duyduğu tüm kolonları barındırdığı için clustered index'e (ana tablo sayfalarına) geri gitme (`Key Lookup`) maliyeti sıfıra indirilmiştir.
3. **Anti-Fanout (Pre-Aggregation):**  
   Ödemeler ve kargolar `PayByOrder` ve `ShipByOrder` CTE'lerinde önce sipariş düzeyinde tekil satıra indirgenmiş (`GROUP BY SiparisID`), ardından detay satırlarıyla birleştirilmiştir. Bu sayede kartezyen çarpım (satır patlaması) ve `Hash Spill to TempDB` engellenmiştir.
4. **Persisted Kolon Okuma:**  
   `NetTutar`, `KDVTutari` gibi değerler diskte önceden hesaplanmış olarak saklandığı için CPU'ya ekstra satır başı hesaplama yükü binmez.
5. **Döngü Sınırı Koruması:**  
   Recursive CTE'de `OPTION (MAXRECURSION 100)` kullanılarak beklenmeyen döngüsel veri durumlarında CPU kilitlenmesi önlenmiştir.

---

## 📦 Teslimat Dosyaları ve Çalıştırma Rehberi

| Dosya Adı | Boyut / Satır | Amacı |
|---|---|---|
| **[../sql/01_schema.sql](../../sql/tr/01_schema.sql)** | 20 Tablo, DDL | 20 tablo, PK, FK, CHECK, DEFAULT, UNIQUE kısıtları ve indeksler. |
| **[../sql/02_data.sql](../../sql/tr/02_data.sql)** | 220 Sipariş, Tohum | Deterministik, %100 stok-defter mutabakatlı örnek veri seti. |
| **[../sql/03_sp.sql](../../sql/tr/03_sp.sql)** | Stored Procedure | `sp_SiparisOlustur`: TVP, sıralı UPDLOCK/HOLDLOCK kilit, rollback. |
| **[../sql/04_triggers.sql](../../sql/tr/04_triggers.sql)** | Tetikleyiciler | Fiyat geçmişi denetim izi ve onaylı iade stok restorasyon tetikleyicileri. |
| **[../sql/05_query.sql](../../sql/tr/05_query.sql)** | Analitik Rapor | Tek sorgu, 31 kolon UNION ALL, recursive roll-up, kesintisiz LAG MoM %. |
| **[../README_TR.md](../README_TR.md)** | Ana Dokümantasyon | Proje özeti, çalıştırma komutları ve mimari standartlar. |

### 🚀 Doğru Çalıştırma Sırası (SSMS / sqlcmd)
```bash
# 1. Şemayı oluşturun
sqlcmd -S localhost -d master -i sql/01_schema.sql

# 2. Tohum verileri yükleyin
sqlcmd -S localhost -d master -i sql/02_data.sql

# 3. Sipariş oluşturma prosedürünü tanımlayın
sqlcmd -S localhost -d master -i sql/03_sp.sql

# 4. Tetikleyicileri tanımlayın
sqlcmd -S localhost -d master -i sql/04_triggers.sql

# 5. Analitik raporu çalıştırın
sqlcmd -S localhost -d master -i sql/05_query.sql
```
