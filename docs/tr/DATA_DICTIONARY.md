# Veri Sözlüğü, İlişki Matrisi ve Şema Tasarım Sözleşmesi
## Satış ve Stok Yönetimi Veritabanı Sistemi (Microsoft SQL Server 2019+)

**Hedef Motor:** Microsoft SQL Server 2019+ (Uyumluluk Seviyesi `150+`)  
**Varsayılan Şema:** `dbo`  
**Sözleşme Durumu:** `UYGULAMA İÇİN DONDURULDU (FROZEN)` (`2026-11-30`)  
**Kapsam:** 20 zorunlu iş tablosu + 1 yardımcı sequence (`dbo.Seq_SiparisNo`) + 1 TVP tipi (`dbo.SiparisKalemType`)  

> **İngilizce Versiyon / English Version:** [Data Dictionary (DATA_DICTIONARY.md)](../en/DATA_DICTIONARY.md)

---

## 1. Global Modeling, Technical Standards & Delete Policy

1. **Veri Tipleri (D01, D20):**
   - Parasal alanlar: `DECIMAL(19,4)` (tek para birimi `TRY`).
   - Miktarlar (`Stoklar`, `StokHareketleri`, `SiparisDetaylari`, `Iadeler`, `UrunTedarikci`, `SiparisKalemType`): `DECIMAL(18,2)`.
   - Yüzde oranları (`IndirimOrani`, `KDVOrani`): `DECIMAL(5,2)`.
   - Tüm zaman damgaları: `DATETIME2(7)` ve `UTC+3` iş saati varsayılanı: `DATEADD(HOUR, 3, SYSUTCDATETIME())`.
   - Metin kolonları: Çok dilli/Türkçe karakter uyumu için tanımlayıcı/ad alanları `NVARCHAR(...)`, sabit durum/tip kodları `VARCHAR(...)` veya `CHAR(...)`.
2. **Silme ve Güncelleme Politikası (Delete / Update Policy):**
   - Tüm yabancı anahtarlarda (FK) **`ON DELETE NO ACTION`** ve **`ON UPDATE NO ACTION`** uygulanır.
   - **Gerekçe:**
     - SQL Server'da çoklu kaskad yolları (*multiple cascade paths*, Msg 1785 — ör. `Sehirler -> MusteriAdresleri -> Siparisler` ve `Sehirler -> Depolar -> Siparisler`; `Siparisler -> SiparisDetaylari -> Iadeler` ve `Siparisler -> Iadeler`) nedeniyle oluşacak DDL hatalarını kökten engellemek.
     - Sipariş, ödeme, kargo, iade, fiyat geçmişi ve stok hareket defteri gibi finansal/denetim verilerinin üst kayıt silinmesiyle kazara yok edilmesini önlemek.
     - Ana verilerde (müşteri, adres, ürün, kategori, marka, tedarikçi, depo, çalışan) fiziksel silme yerine `AktifMi = 0` yaşam döngüsü uygulanır.
3. **Yardımcı Sequence (`dbo.Seq_SiparisNo`):**
   - `CREATE SEQUENCE dbo.Seq_SiparisNo AS BIGINT START WITH 100001 INCREMENT BY 1 NO CYCLE;`
   - `Siparisler.SiparisNo` varsayılan değeri için kilitsiz ve eşzamanlılık-güvenli tekil sipariş numarası üretir (`'SIP-' + RIGHT('00000000' + CAST(NEXT VALUE FOR dbo.Seq_SiparisNo AS VARCHAR(12)), 8)`).
4. **Teknik Standartlar (`SET` Seçenekleri ve `Msg 1934` Koruması):**
   - Tüm DDL, DML, stored procedure, tetikleyici, rapor ve test betiklerinde (`sql/01_schema.sql`–`sql/05_query.sql` ve tüm kalıcı tablo/indeks/modül oluşturma batch'lerinde) **`SET ANSI_NULLS ON; SET QUOTED_IDENTIFIER ON;`** zorunludur.
   - **Gerekçe (`Msg 1934` Önleme):** Şemada tanımlanan filtreli indeksler (`UX_Musteriler_VergiNo`, `UX_MusteriAdresleri_Varsayilan`, `IX_Markalar_UlkeID`, `UX_Urunler_Barkod`, `UX_UrunTedarikci_Birincil`, `IX_StokHareketleri_Referans`, `IX_Calisanlar_YoneticiID`, `UX_Odemeler_ReferansNo`, `UX_Kargolar_TakipNo`) ve `dbo.SiparisDetaylari` üzerindeki `PERSISTED` hesaplanan kolonlar, hem oluşturulma anında hem de bu tablolara `INSERT`/`UPDATE`/`DELETE` yapan tüm kalıcı modüllerde (`dbo.sp_SiparisOlustur`, `dbo.trg_Urunler_FiyatDegisim`, `dbo.trg_Iadeler_StokIade`) bu iki ayarın `ON` olmasını gerektirir; aksi halde SQL Server çalışma zamanında **`Msg 1934`** hatası fırlatır.
   - Ayrıca `dbo.sp_SiparisOlustur` içinde `SET NOCOUNT ON; SET XACT_ABORT ON;`, tetikleyicilerde `SET NOCOUNT ON;` standart olarak zorunludur; doğruluk-kritik envanter/ciro/ödeme/iade sorgularında `NOLOCK` kullanımı yasaktır.

---

## 2. Entity-Relationship Diagram (ERD) & Relationship Matrix

### 2.1 Mermaid ERD

```mermaid
erDiagram
    Ulkeler ||--o{ Sehirler : "barindirir"
    Ulkeler ||--o{ Markalar : "mensei"
    Sehirler ||--o{ MusteriAdresleri : "konum"
    Sehirler ||--o{ Tedarikciler : "konum"
    Sehirler ||--o{ Depolar : "konum"

    Musteriler ||--o{ MusteriAdresleri : "sahiptir"
    Musteriler ||--o{ Siparisler : "verir"
    MusteriAdresleri ||--o{ Siparisler : "teslim_edilir"

    Kategoriler ||--o{ Kategoriler : "UstKategoriID"
    Kategoriler ||--o{ Urunler : "siniflandirir"
    Markalar ||--o{ Urunler : "uretir"
    Urunler ||--o{ FiyatGecmisi : "fiyat_izler"

    Urunler ||--o{ UrunTedarikci : "tedarik_edilir"
    Tedarikciler ||--o{ UrunTedarikci : "tedarik_eder"

    Depolar ||--o{ Stoklar : "bulundurur"
    Urunler ||--o{ Stoklar : "stoklanir"
    Stoklar ||--o{ StokHareketleri : "hareket_izler"

    Departmanlar ||--o{ Calisanlar : "istihdam_eder"
    Calisanlar ||--o{ Calisanlar : "YoneticiID"
    Calisanlar ||--o{ Siparisler : "olusturur"
    Depolar ||--o{ Siparisler : "sevk_eder"

    Siparisler ||--|{ SiparisDetaylari : "icerir"
    Urunler ||--o{ SiparisDetaylari : "satilir"
    Siparisler ||--o{ Odemeler : "tahsil_edilir"
    Siparisler ||--o{ Kargolar : "kargolanir"
    Siparisler ||--o{ Iadeler : "iade_baglami"
    SiparisDetaylari ||--o{ Iadeler : "iade_kalemi"
    Depolar ||--o{ Iadeler : "iade_kabul_eder"
```

### 2.2 Relationship Matrix (Tüm FK İlişkileri)

| FK Constraint Adı | Alt Tablo (Child) | Alt Kolon(lar) | Üst Tablo (Parent) | Üst Kolon(lar) | Kardinalite & Opsiyonellik | Delete / Update | İş Gerekçesi |
|---|---|---|---|---|---|---|---|
| `FK_Sehirler_Ulkeler` | `Sehirler` | `UlkeID` | `Ulkeler` | `UlkeID` | 1:N (Zorunlu) | `NO ACTION` | Her şehir bir ülkeye bağlıdır |
| `FK_MusteriAdresleri_Musteriler` | `MusteriAdresleri` | `MusteriID` | `Musteriler` | `MusteriID` | 1:N (Zorunlu) | `NO ACTION` | Her adres bir müşteriye aittir |
| `FK_MusteriAdresleri_Sehirler` | `MusteriAdresleri` | `SehirID` | `Sehirler` | `SehirID` | 1:N (Zorunlu) | `NO ACTION` | Adresin bulunduğu şehir (raporlama boyutu) |
| `FK_Kategoriler_UstKategori` | `Kategoriler` | `UstKategoriID` | `Kategoriler` | `KategoriID` | 1:N Self-FK (Opsiyonel) | `NO ACTION` | Çok seviyeli kategori ağacı; `NULL` kök kategori |
| `FK_Markalar_Ulkeler` | `Markalar` | `UlkeID` | `Ulkeler` | `UlkeID` | 1:N (Opsiyonel) | `NO ACTION` | Markanın menşe ülkesi |
| `FK_Urunler_Kategoriler` | `Urunler` | `KategoriID` | `Kategoriler` | `KategoriID` | 1:N (Zorunlu) | `NO ACTION` | Her ürün bir kategoriye atanır |
| `FK_Urunler_Markalar` | `Urunler` | `MarkaID` | `Markalar` | `MarkaID` | 1:N (Zorunlu) | `NO ACTION` | Her ürün bir markaya atanır |
| `FK_Tedarikciler_Sehirler` | `Tedarikciler` | `SehirID` | `Sehirler` | `SehirID` | 1:N (Zorunlu) | `NO ACTION` | Tedarikçinin bulunduğu şehir |
| `FK_UrunTedarikci_Urunler` | `UrunTedarikci` | `UrunID` | `Urunler` | `UrunID` | M:N Köprü (Zorunlu) | `NO ACTION` | Ürün-tedarikçi eşleşmesi |
| `FK_UrunTedarikci_Tedarikciler` | `UrunTedarikci` | `TedarikciID` | `Tedarikciler` | `TedarikciID` | M:N Köprü (Zorunlu) | `NO ACTION` | Tedarikçi-ürün eşleşmesi |
| `FK_Depolar_Sehirler` | `Depolar` | `SehirID` | `Sehirler` | `SehirID` | 1:N (Zorunlu) | `NO ACTION` | Deponun bulunduğu şehir |
| `FK_Stoklar_Depolar` | `Stoklar` | `DepoID` | `Depolar` | `DepoID` | M:N Bakiye (Zorunlu) | `NO ACTION` | Depo bazlı stok kaydı |
| `FK_Stoklar_Urunler` | `Stoklar` | `UrunID` | `Urunler` | `UrunID` | M:N Bakiye (Zorunlu) | `NO ACTION` | Ürün bazlı stok kaydı |
| `FK_StokHareketleri_Stoklar` | `StokHareketleri` | `DepoID, UrunID` | `Stoklar` | `DepoID, UrunID` | 1:N (Zorunlu) | `NO ACTION` | Her hareket mevcut bir `(DepoID, UrunID)` bakiyesine yazılır |
| `FK_Calisanlar_Departmanlar` | `Calisanlar` | `DepartmanID` | `Departmanlar` | `DepartmanID` | 1:N (Zorunlu) | `NO ACTION` | Çalışanın mevcut departmanı (D18) |
| `FK_Calisanlar_Yonetici` | `Calisanlar` | `YoneticiID` | `Calisanlar` | `CalisanID` | 1:N Self-FK (Opsiyonel) | `NO ACTION` | Çalışan-yönetici hiyerarşisi (`NULL` = tepe yönetici) |
| `FK_Siparisler_Musteriler` | `Siparisler` | `MusteriID` | `Musteriler` | `MusteriID` | 1:N (Zorunlu) | `NO ACTION` | Siparişi veren müşteri |
| `FK_Siparisler_MusteriAdresleri` | `Siparisler` | `MusteriID, AdresID` | `MusteriAdresleri` | `MusteriID, AdresID` | 1:N Bileşik (Zorunlu) | `NO ACTION` | Adresin siparişi veren müşteriye ait olmasını şema düzeyinde zorlar (D05) |
| `FK_Siparisler_Depolar` | `Siparisler` | `DepoID` | `Depolar` | `DepoID` | 1:N (Zorunlu) | `NO ACTION` | Siparişin sevk edildiği depo |
| `FK_Siparisler_Calisanlar` | `Siparisler` | `CalisanID` | `Calisanlar` | `CalisanID` | 1:N (Zorunlu) | `NO ACTION` | Satışı gerçekleştiren çalışan (D19) |
| `FK_SiparisDetaylari_Siparisler` | `SiparisDetaylari` | `SiparisID` | `Siparisler` | `SiparisID` | 1:N (Zorunlu) | `NO ACTION` | Kalemin bağlı olduğu sipariş |
| `FK_SiparisDetaylari_Urunler` | `SiparisDetaylari` | `UrunID` | `Urunler` | `UrunID` | 1:N (Zorunlu) | `NO ACTION` | Satılan ürün |
| `FK_Odemeler_Siparisler` | `Odemeler` | `SiparisID` | `Siparisler` | `SiparisID` | 1:N (Zorunlu) | `NO ACTION` | Siparişe ait kısmi/tam ödeme kaydı |
| `FK_Kargolar_Siparisler` | `Kargolar` | `SiparisID` | `Siparisler` | `SiparisID` | 1:N (Zorunlu) | `NO ACTION` | Siparişe ait kargo/gönderi kaydı |
| `FK_Iadeler_Siparisler` | `Iadeler` | `SiparisID` | `Siparisler` | `SiparisID` | 1:N (Zorunlu) | `NO ACTION` | İadenin bağlı olduğu sipariş |
| `FK_Iadeler_SiparisDetaylari` | `Iadeler` | `SiparisID, SiparisDetayID` | `SiparisDetaylari` | `SiparisID, SiparisDetayID` | 1:N Bileşik (Zorunlu) | `NO ACTION` | İade kaleminin sipariş başlığıyla tutarlılığını zorlar |
| `FK_Iadeler_Depolar` | `Iadeler` | `DepoID` | `Depolar` | `DepoID` | 1:N (Zorunlu) | `NO ACTION` | İade stoğunun kabul edildiği depo (D12) |
| `FK_FiyatGecmisi_Urunler` | `FiyatGecmisi` | `UrunID` | `Urunler` | `UrunID` | 1:N (Zorunlu) | `NO ACTION` | Fiyatı değişen ürün |

---

## 3. Detailed Table Specifications (20 Tables)

### 3.1 `dbo.Ulkeler`
**İş Açıklaması:** Müşteri, tedarikçi, depo ve marka menşei coğrafyasının üst seviye ülke ana tablosu.

| Kolon Adı | Veri Tipi | Nullability | DEFAULT | PK / FK / UNIQUE | CHECK Kuralları | İş Açıklaması |
|---|---|---|---|---|---|---|
| `UlkeID` | `INT IDENTITY(1,1)` | `NOT NULL` | — | `PK_Ulkeler` | — | Surrogate ülke birincil anahtarı |
| `UlkeKodu` | `CHAR(2)` | `NOT NULL` | — | `UQ_Ulkeler_UlkeKodu` | `LEN(LTRIM(RTRIM(UlkeKodu))) = 2 AND UlkeKodu = UPPER(UlkeKodu)` | ISO 3166-1 alpha-2 ülke kodu (örn. `TR`, `DE`) |
| `UlkeAdi` | `NVARCHAR(100)` | `NOT NULL` | — | `UQ_Ulkeler_UlkeAdi` | `LEN(LTRIM(RTRIM(UlkeAdi))) > 0` | Ülke adı |
| `AktifMi` | `BIT` | `NOT NULL` | `(1)` | — | — | Kullanımda mı bayrağı |
| `OlusturmaTarihi` | `DATETIME2(7)` | `NOT NULL` | `(DATEADD(HOUR, 3, SYSUTCDATETIME()))` | — | — | Kayıt zamanı (UTC+3) |

- **İndeksler:** `PK_Ulkeler` (Clustered on `UlkeID`), `UQ_Ulkeler_UlkeKodu` (Unique Nonclustered), `UQ_Ulkeler_UlkeAdi` (Unique Nonclustered). Ek indeks gerekmez.

---

### 3.2 `dbo.Sehirler`
**İş Açıklaması:** Ülkelere bağlı şehir/il ana tablosu; raporlama boyutlarından şehir kırılımının kaynağıdır.

| Kolon Adı | Veri Tipi | Nullability | DEFAULT | PK / FK / UNIQUE | CHECK Kuralları | İş Açıklaması |
|---|---|---|---|---|---|---|
| `SehirID` | `INT IDENTITY(1,1)` | `NOT NULL` | — | `PK_Sehirler` | — | Surrogate şehir birincil anahtarı |
| `UlkeID` | `INT` | `NOT NULL` | — | `FK_Sehirler_Ulkeler` -> `Ulkeler(UlkeID)`, `UQ_Sehirler_Ulke_SehirAdi` (1) | — | Bağlı olduğu ülke |
| `SehirKodu` | `NVARCHAR(20)` | `NULL` | — | — | — | Plaka/bölge kodu (örn. `34`, `06`) |
| `SehirAdi` | `NVARCHAR(100)` | `NOT NULL` | — | `UQ_Sehirler_Ulke_SehirAdi` (2) | `LEN(LTRIM(RTRIM(SehirAdi))) > 0` | Şehir adı |
| `AktifMi` | `BIT` | `NOT NULL` | `(1)` | — | — | Aktiflik durumu |
| `OlusturmaTarihi` | `DATETIME2(7)` | `NOT NULL` | `(DATEADD(HOUR, 3, SYSUTCDATETIME()))` | — | — | Kayıt zamanı (UTC+3) |

- **Kısıtlar:** `UQ_Sehirler_Ulke_SehirAdi UNIQUE (UlkeID, SehirAdi)`; `FK_Sehirler_Ulkeler ON DELETE NO ACTION`.
- **İndeksler:** `UQ_Sehirler_Ulke_SehirAdi` zaten `UlkeID` önde olacak şekilde indekslidir; `UlkeID` için ek yedek indeks açılmaz.

---

### 3.3 `dbo.Musteriler`
**İş Açıklaması:** Bireysel ve kurumsal müşterilerin ana kartı; sipariş anında kaleme kopyalanacak sabit müşteri indirim oranını (`IndirimOrani`) barındırır.

| Kolon Adı | Veri Tipi | Nullability | DEFAULT | PK / FK / UNIQUE | CHECK Kuralları | İş Açıklaması |
|---|---|---|---|---|---|---|
| `MusteriID` | `INT IDENTITY(1,1)` | `NOT NULL` | — | `PK_Musteriler` | — | Surrogate müşteri birincil anahtarı |
| `MusteriKodu` | `NVARCHAR(30)` | `NOT NULL` | — | `UQ_Musteriler_MusteriKodu` | `LEN(LTRIM(RTRIM(MusteriKodu))) > 0` | Benzersiz iş müşteri kodu |
| `MusteriTipi` | `VARCHAR(20)` | `NOT NULL` | `('BIREYSEL')` | — | `MusteriTipi IN ('BIREYSEL', 'KURUMSAL')` | Müşteri segmenti |
| `Ad` | `NVARCHAR(100)` | `NOT NULL` | — | — | `LEN(LTRIM(RTRIM(Ad))) > 0` | Müşteri/yetkili adı |
| `Soyad` | `NVARCHAR(100)` | `NULL` | — | — | `MusteriTipi = 'KURUMSAL' OR (Soyad IS NOT NULL AND LEN(LTRIM(RTRIM(Soyad))) > 0)` | Bireysel müşteride zorunlu soyad |
| `Unvan` | `NVARCHAR(200)` | `NULL` | — | — | `MusteriTipi = 'BIREYSEL' OR (Unvan IS NOT NULL AND LEN(LTRIM(RTRIM(Unvan))) > 0)` | Kurumsal müşteride zorunlu şirket unvanı |
| `Email` | `NVARCHAR(150)` | `NOT NULL` | — | `UQ_Musteriler_Email` | `Email LIKE '%_@__%.__%'` | Benzersiz e-posta |
| `Telefon` | `NVARCHAR(30)` | `NULL` | — | — | — | İletişim telefonu |
| `VergiNo` | `NVARCHAR(20)` | `NULL` | — | `UX_Musteriler_VergiNo` (filtered) | — | Vergi numarası / TCKN |
| `IndirimOrani` | `DECIMAL(5,2)` | `NOT NULL` | `(0.00)` | — | `IndirimOrani >= 0.00 AND IndirimOrani <= 30.00` | Sabit müşteri iskonto %'si (maks. %30, D03) |
| `AktifMi` | `BIT` | `NOT NULL` | `(1)` | — | — | Aktiflik durumu |
| `KayitTarihi` | `DATETIME2(7)` | `NOT NULL` | `(DATEADD(HOUR, 3, SYSUTCDATETIME()))` | — | — | Kayıt zamanı (UTC+3) |
| `GuncellemeTarihi` | `DATETIME2(7)` | `NULL` | — | — | `GuncellemeTarihi IS NULL OR GuncellemeTarihi >= KayitTarihi` | Son güncelleme zamanı |

- **İndeksler:**
  - `UX_Musteriler_VergiNo`: `CREATE UNIQUE NONCLUSTERED INDEX UX_Musteriler_VergiNo ON dbo.Musteriler(VergiNo) WHERE VergiNo IS NOT NULL;`

---

### 3.4 `dbo.MusteriAdresleri`
**İş Açıklaması:** Müşterilere ait çoklu teslimat/fatura adresleri. Sipariş şehir kırılımı siparişin teslim edildiği bu adres üzerinden (`SehirID`) belirlenir.

| Kolon Adı | Veri Tipi | Nullability | DEFAULT | PK / FK / UNIQUE | CHECK Kuralları | İş Açıklaması |
|---|---|---|---|---|---|---|
| `AdresID` | `INT IDENTITY(1,1)` | `NOT NULL` | — | `PK_MusteriAdresleri`, `UQ_MusteriAdresleri_Musteri_Adres` (2) | — | Surrogate adres anahtarı |
| `MusteriID` | `INT` | `NOT NULL` | — | `FK_MusteriAdresleri_Musteriler` -> `Musteriler(MusteriID)`, `UQ_MusteriAdresleri_Musteri_Adres` (1) | — | Adresin sahibi müşteri |
| `SehirID` | `INT` | `NOT NULL` | — | `FK_MusteriAdresleri_Sehirler` -> `Sehirler(SehirID)` | — | Adresin ili |
| `AdresBasligi` | `NVARCHAR(50)` | `NOT NULL` | — | — | `LEN(LTRIM(RTRIM(AdresBasligi))) > 0` | Adres etiketi (`Ev`, `Ofis`, vb.) |
| `AdresTipi` | `VARCHAR(20)` | `NOT NULL` | `('TESLIMAT')` | — | `AdresTipi IN ('TESLIMAT', 'FATURA', 'HER_IKISI')` | Kullanım amacı |
| `AcikAdres` | `NVARCHAR(500)` | `NOT NULL` | — | — | `LEN(LTRIM(RTRIM(AcikAdres))) > 0` | Açık sokak/mahalle adresi |
| `PostaKodu` | `NVARCHAR(20)` | `NULL` | — | — | — | Posta kodu |
| `VarsayilanMi` | `BIT` | `NOT NULL` | `(0)` | — | — | Varsayılan aktif adres bayrağı |
| `AktifMi` | `BIT` | `NOT NULL` | `(1)` | — | — | Siparişte kullanılabilirlik bayrağı (D05) |
| `OlusturmaTarihi` | `DATETIME2(7)` | `NOT NULL` | `(DATEADD(HOUR, 3, SYSUTCDATETIME()))` | — | — | Kayıt zamanı (UTC+3) |

- **Kısıtlar:** `UQ_MusteriAdresleri_Musteri_Adres UNIQUE (MusteriID, AdresID)` (`Siparisler` bileşik FK hedefi).
- **İndeksler:**
  - `UX_MusteriAdresleri_Varsayilan`: `CREATE UNIQUE NONCLUSTERED INDEX UX_MusteriAdresleri_Varsayilan ON dbo.MusteriAdresleri(MusteriID) WHERE VarsayilanMi = 1 AND AktifMi = 1;` (Müşteri başına en fazla 1 aktif varsayılan adres).
  - `IX_MusteriAdresleri_SehirID`: `ON dbo.MusteriAdresleri(SehirID) INCLUDE (MusteriID);` (Rapor şehir joinleri için).

---

### 3.5 `dbo.Kategoriler`
**İş Açıklaması:** Kendine referans veren (`UstKategoriID`) çok seviyeli ürün kategori ağacı. `UstKategoriID IS NULL` olan kayıtlar ana (kök) kategoridir (D15).

| Kolon Adı | Veri Tipi | Nullability | DEFAULT | PK / FK / UNIQUE | CHECK Kuralları | İş Açıklaması |
|---|---|---|---|---|---|---|
| `KategoriID` | `INT IDENTITY(1,1)` | `NOT NULL` | — | `PK_Kategoriler` | — | Surrogate kategori anahtarı |
| `UstKategoriID` | `INT` | `NULL` | — | `FK_Kategoriler_UstKategori` -> `Kategoriler(KategoriID)`, `UQ_Kategoriler_Ust_Ad` (1) | `UstKategoriID IS NULL OR UstKategoriID <> KategoriID` | Üst kategori (`NULL` = kök kategori) |
| `KategoriKodu` | `NVARCHAR(30)` | `NOT NULL` | — | `UQ_Kategoriler_KategoriKodu` | `LEN(LTRIM(RTRIM(KategoriKodu))) > 0` | Benzersiz kategori kodu |
| `KategoriAdi` | `NVARCHAR(100)` | `NOT NULL` | — | `UQ_Kategoriler_Ust_Ad` (2) | `LEN(LTRIM(RTRIM(KategoriAdi))) > 0` | Aynı üst kategori altında benzersiz ad |
| `Aciklama` | `NVARCHAR(300)` | `NULL` | — | — | — | Açıklama |
| `AktifMi` | `BIT` | `NOT NULL` | `(1)` | — | — | Aktiflik bayrağı |
| `OlusturmaTarihi` | `DATETIME2(7)` | `NOT NULL` | `(DATEADD(HOUR, 3, SYSUTCDATETIME()))` | — | — | Kayıt zamanı (UTC+3) |

- **Kısıtlar:** `CK_Kategoriler_KendineReferansYasak CHECK (UstKategoriID IS NULL OR UstKategoriID <> KategoriID)`; `UQ_Kategoriler_Ust_Ad UNIQUE (UstKategoriID, KategoriAdi)`.
- **Çok Adımlı Döngü Koruması (D15):** Tek adımlı kendi kendine referans (`UstKategoriID = KategoriID`) DDL `CHECK` kısıtı ile engellenir; çok adımlı döngüler (`A -> B -> C -> A`) ise satır bazlı DDL `CHECK` ile ifade edilemediğinden kontrollü veri girişi (`sql/02_data.sql` ve yönetim yazma kuralları), schema/seed assertions (`tests/00_schema_assertions.sql` içindeki **`T00.12` recursive CTE** tüm düğümlerden döngü/erişilemeyen kök taraması) ve rapor sorgusunda `OPTION (MAXRECURSION 100)` koruması ile önlenir.
- **İndeksler:** `IX_Kategoriler_UstKategoriID` on `(UstKategoriID) INCLUDE (KategoriAdi)` (Recursive CTE traversal desteği).

---

### 3.6 `dbo.Markalar`
**İş Açıklaması:** Ürün markalarının ana tablosu.

| Kolon Adı | Veri Tipi | Nullability | DEFAULT | PK / FK / UNIQUE | CHECK Kuralları | İş Açıklaması |
|---|---|---|---|---|---|---|
| `MarkaID` | `INT IDENTITY(1,1)` | `NOT NULL` | — | `PK_Markalar` | — | Surrogate marka anahtarı |
| `MarkaKodu` | `NVARCHAR(30)` | `NOT NULL` | — | `UQ_Markalar_MarkaKodu` | `LEN(LTRIM(RTRIM(MarkaKodu))) > 0` | Benzersiz marka kodu |
| `MarkaAdi` | `NVARCHAR(100)` | `NOT NULL` | — | `UQ_Markalar_MarkaAdi` | `LEN(LTRIM(RTRIM(MarkaAdi))) > 0` | Benzersiz marka adı |
| `UlkeID` | `INT` | `NULL` | — | `FK_Markalar_Ulkeler` -> `Ulkeler(UlkeID)` | — | Menşe ülke |
| `AktifMi` | `BIT` | `NOT NULL` | `(1)` | — | — | Aktiflik bayrağı |
| `OlusturmaTarihi` | `DATETIME2(7)` | `NOT NULL` | `(DATEADD(HOUR, 3, SYSUTCDATETIME()))` | — | — | Kayıt zamanı (UTC+3) |

- **İndeksler:** `IX_Markalar_UlkeID` on `(UlkeID) WHERE UlkeID IS NOT NULL`.

---

### 3.7 `dbo.Urunler`
**İş Açıklaması:** Satılabilir ürün kataloğu. `BirimFiyat` KDV hariç liste fiyatıdır; güncellendiğinde `trg_Urunler_FiyatDegisim` tetikleyicisi yalnızca gerçek fiyat değişimlerini `FiyatGecmisi`'ne yazar.

| Kolon Adı | Veri Tipi | Nullability | DEFAULT | PK / FK / UNIQUE | CHECK Kuralları | İş Açıklaması |
|---|---|---|---|---|---|---|
| `UrunID` | `INT IDENTITY(1,1)` | `NOT NULL` | — | `PK_Urunler` | — | Surrogate ürün anahtarı |
| `StokKodu` | `NVARCHAR(50)` | `NOT NULL` | — | `UQ_Urunler_StokKodu` | `LEN(LTRIM(RTRIM(StokKodu))) > 0` | Benzersiz SKU / Stok kodu |
| `Barkod` | `NVARCHAR(50)` | `NULL` | — | `UX_Urunler_Barkod` (filtered) | — | Opsiyonel EAN/barkod |
| `UrunAdi` | `NVARCHAR(200)` | `NOT NULL` | — | — | `LEN(LTRIM(RTRIM(UrunAdi))) > 0` | Ürün adı |
| `KategoriID` | `INT` | `NOT NULL` | — | `FK_Urunler_Kategoriler` -> `Kategoriler(KategoriID)` | — | Yaprak veya ara kategori |
| `MarkaID` | `INT` | `NOT NULL` | — | `FK_Urunler_Markalar` -> `Markalar(MarkaID)` | — | Ürün markası |
| `Birim` | `NVARCHAR(20)` | `NOT NULL` | `(N'ADET')` | — | `Birim IN (N'ADET', N'KG', N'LT', N'MT', N'KUTU', N'PAKET')` | Ölçü birimi |
| `BirimFiyat` | `DECIMAL(19,4)` | `NOT NULL` | — | — | `BirimFiyat >= 0.0000` | KDV hariç (Net) güncel liste satış fiyatı (D01, D02) |
| `KDVOrani` | `DECIMAL(5,2)` | `NOT NULL` | `(20.00)` | — | `KDVOrani >= 0.00 AND KDVOrani <= 100.00` | Varsayılan %20 KDV oranı (D02) |
| `Aciklama` | `NVARCHAR(1000)` | `NULL` | — | — | — | Ürün açıklaması |
| `AktifMi` | `BIT` | `NOT NULL` | `(1)` | — | — | Satışa açık mı bayrağı |
| `OlusturmaTarihi` | `DATETIME2(7)` | `NOT NULL` | `(DATEADD(HOUR, 3, SYSUTCDATETIME()))` | — | — | Kayıt zamanı (UTC+3) |
| `GuncellemeTarihi` | `DATETIME2(7)` | `NULL` | — | — | `GuncellemeTarihi IS NULL OR GuncellemeTarihi >= OlusturmaTarihi` | Son güncelleme zamanı |

- **İndeksler:**
  - `UX_Urunler_Barkod`: `UNIQUE (Barkod) WHERE Barkod IS NOT NULL`
  - `IX_Urunler_KategoriID`: `ON dbo.Urunler(KategoriID) INCLUDE (UrunAdi, BirimFiyat, KDVOrani, AktifMi)`
  - `IX_Urunler_MarkaID`: `ON dbo.Urunler(MarkaID)`

---

### 3.8 `dbo.Tedarikciler`
**İş Açıklaması:** Şirkete ürün tedarik eden firma ana tablosu.

| Kolon Adı | Veri Tipi | Nullability | DEFAULT | PK / FK / UNIQUE | CHECK Kuralları | İş Açıklaması |
|---|---|---|---|---|---|---|
| `TedarikciID` | `INT IDENTITY(1,1)` | `NOT NULL` | — | `PK_Tedarikciler` | — | Surrogate tedarikçi anahtarı |
| `TedarikciKodu` | `NVARCHAR(30)` | `NOT NULL` | — | `UQ_Tedarikciler_TedarikciKodu` | `LEN(LTRIM(RTRIM(TedarikciKodu))) > 0` | Benzersiz tedarikçi kodu |
| `Unvan` | `NVARCHAR(200)` | `NOT NULL` | — | — | `LEN(LTRIM(RTRIM(Unvan))) > 0` | Tedarikçi ticari unvanı |
| `VergiNo` | `NVARCHAR(20)` | `NOT NULL` | — | `UQ_Tedarikciler_VergiNo` | `LEN(LTRIM(RTRIM(VergiNo))) > 0` | Benzersiz vergi numarası |
| `IletisimKisisi` | `NVARCHAR(100)` | `NULL` | — | — | — | Müşteri temsilcisi adı |
| `Email` | `NVARCHAR(150)` | `NULL` | — | — | `Email IS NULL OR Email LIKE '%_@__%.__%'` | İletişim e-postası |
| `Telefon` | `NVARCHAR(30)` | `NULL` | — | — | — | İletişim telefonu |
| `SehirID` | `INT` | `NOT NULL` | — | `FK_Tedarikciler_Sehirler` -> `Sehirler(SehirID)` | — | Bulunduğu şehir |
| `Adres` | `NVARCHAR(500)` | `NULL` | — | — | — | Açık adres |
| `AktifMi` | `BIT` | `NOT NULL` | `(1)` | — | — | Aktiflik bayrağı |
| `OlusturmaTarihi` | `DATETIME2(7)` | `NOT NULL` | `(DATEADD(HOUR, 3, SYSUTCDATETIME()))` | — | — | Kayıt zamanı (UTC+3) |

- **İndeksler:** `IX_Tedarikciler_SehirID` on `(SehirID)`.

---

### 3.9 `dbo.UrunTedarikci`
**İş Açıklaması:** `Urunler` ve `Tedarikciler` arasındaki N:N (çoktan çoğa) tedarik sözleşmesi köprü tablosu.

| Kolon Adı | Veri Tipi | Nullability | DEFAULT | PK / FK / UNIQUE | CHECK Kuralları | İş Açıklaması |
|---|---|---|---|---|---|---|
| `UrunID` | `INT` | `NOT NULL` | — | `PK_UrunTedarikci` (1), `FK_UrunTedarikci_Urunler` -> `Urunler(UrunID)` | — | Ürün anahtarı |
| `TedarikciID` | `INT` | `NOT NULL` | — | `PK_UrunTedarikci` (2), `FK_UrunTedarikci_Tedarikciler` -> `Tedarikciler(TedarikciID)` | — | Tedarikçi anahtarı |
| `TedarikciStokKodu` | `NVARCHAR(50)` | `NULL` | — | — | — | Tedarikçideki SKU |
| `AlisFiyati` | `DECIMAL(19,4)` | `NOT NULL` | — | — | `AlisFiyati >= 0.0000` | KDV hariç tedarik alış fiyatı |
| `MinimumSiparisMiktari` | `DECIMAL(18,2)` | `NOT NULL` | `(1.00)` | — | `MinimumSiparisMiktari > 0.00` | MOQ (minimum sipariş miktarı) |
| `TeminSuresiGun` | `INT` | `NOT NULL` | `(3)` | — | `TeminSuresiGun >= 0` | Tedarik süresi (gün) |
| `BirincilTedarikciMi` | `BIT` | `NOT NULL` | `(0)` | — | — | Tercih edilen ana tedarikçi mi |
| `AktifMi` | `BIT` | `NOT NULL` | `(1)` | — | — | Aktiflik bayrağı |
| `OlusturmaTarihi` | `DATETIME2(7)` | `NOT NULL` | `(DATEADD(HOUR, 3, SYSUTCDATETIME()))` | — | — | Kayıt zamanı (UTC+3) |

- **İndeksler:**
  - `IX_UrunTedarikci_TedarikciID`: `ON dbo.UrunTedarikci(TedarikciID) INCLUDE (AlisFiyati, BirincilTedarikciMi)`
  - `UX_UrunTedarikci_Birincil`: `UNIQUE (UrunID) WHERE BirincilTedarikciMi = 1 AND AktifMi = 1` (Ürün başına en fazla 1 aktif birincil tedarikçi).

---

### 3.10 `dbo.Depolar`
**İş Açıklaması:** Çok depolu stok yönetimi için fiziksel depo ana tablosu.

| Kolon Adı | Veri Tipi | Nullability | DEFAULT | PK / FK / UNIQUE | CHECK Kuralları | İş Açıklaması |
|---|---|---|---|---|---|---|
| `DepoID` | `INT IDENTITY(1,1)` | `NOT NULL` | — | `PK_Depolar` | — | Surrogate depo anahtarı |
| `DepoKodu` | `NVARCHAR(30)` | `NOT NULL` | — | `UQ_Depolar_DepoKodu` | `LEN(LTRIM(RTRIM(DepoKodu))) > 0` | Benzersiz depo kodu |
| `DepoAdi` | `NVARCHAR(100)` | `NOT NULL` | — | `UQ_Depolar_DepoAdi` | `LEN(LTRIM(RTRIM(DepoAdi))) > 0` | Benzersiz depo adı |
| `SehirID` | `INT` | `NOT NULL` | — | `FK_Depolar_Sehirler` -> `Sehirler(SehirID)` | — | Deponun bulunduğu şehir |
| `Adres` | `NVARCHAR(500)` | `NULL` | — | — | — | Depo adresi |
| `Telefon` | `NVARCHAR(30)` | `NULL` | — | — | — | Depo telefonu |
| `AktifMi` | `BIT` | `NOT NULL` | `(1)` | — | — | Aktiflik bayrağı |
| `OlusturmaTarihi` | `DATETIME2(7)` | `NOT NULL` | `(DATEADD(HOUR, 3, SYSUTCDATETIME()))` | — | — | Kayıt zamanı (UTC+3) |

- **İndeksler:** `IX_Depolar_SehirID` on `(SehirID)`.

---

### 3.11 `dbo.Stoklar`
**İş Açıklaması:** Her `(DepoID, UrunID)` çifti için anlık fiziksel stok bakiyesi. Birincil anahtarın `(DepoID, UrunID)` clustered olması hem tekilliği sağlar hem de `sp_SiparisOlustur` içinde deterministik `UrunID ASC` kilitleme erişimini tek seek ile gerçekleştirir. Sıfır bakiyeli satırlar silinmez (D08).

| Kolon Adı | Veri Tipi | Nullability | DEFAULT | PK / FK / UNIQUE | CHECK Kuralları | İş Açıklaması |
|---|---|---|---|---|---|---|
| `DepoID` | `INT` | `NOT NULL` | — | `PK_Stoklar` (1), `FK_Stoklar_Depolar` -> `Depolar(DepoID)` | — | Depo anahtarı |
| `UrunID` | `INT` | `NOT NULL` | — | `PK_Stoklar` (2), `FK_Stoklar_Urunler` -> `Urunler(UrunID)` | — | Ürün anahtarı |
| `Miktar` | `DECIMAL(18,2)` | `NOT NULL` | `(0.00)` | — | `Miktar >= 0.00` | Mevcut kullanılabilir stok miktarı (negatif yasak) |
| `KritikStokSeviyesi` | `DECIMAL(18,2)` | `NOT NULL` | `(0.00)` | — | `KritikStokSeviyesi >= 0.00` | Uyarı eşiği |
| `SonGuncellemeTarihi` | `DATETIME2(7)` | `NOT NULL` | `(DATEADD(HOUR, 3, SYSUTCDATETIME()))` | — | — | Son stok değişiklik zamanı (UTC+3) |

- **İndeksler:**
  - `PK_Stoklar`: `PRIMARY KEY CLUSTERED (DepoID, UrunID)` (aynı zamanda unique `(DepoID, UrunID)` lookup yolu)
  - `IX_Stoklar_UrunID`: `ON dbo.Stoklar(UrunID, DepoID) INCLUDE (Miktar, KritikStokSeviyesi)` (ürün bazlı tüm depo stokları sorgusu için).

---

### 3.12 `dbo.StokHareketleri`
**İş Açıklaması:** Değiştirilemez (append-only) stok hareket defteri. `Stoklar.Miktar = SUM(Miktar * Yon)` eşitliği ile %100 mutabıktır (D07, D08).

| Kolon Adı | Veri Tipi | Nullability | DEFAULT | PK / FK / UNIQUE | CHECK Kuralları | İş Açıklaması |
|---|---|---|---|---|---|---|
| `HareketID` | `BIGINT IDENTITY(1,1)` | `NOT NULL` | — | `PK_StokHareketleri` | — | Surrogate hareket anahtarı |
| `DepoID` | `INT` | `NOT NULL` | — | `FK_StokHareketleri_Stoklar` (1) -> `Stoklar(DepoID, UrunID)` | — | İşlem gören depo |
| `UrunID` | `INT` | `NOT NULL` | — | `FK_StokHareketleri_Stoklar` (2) -> `Stoklar(DepoID, UrunID)` | — | İşlem gören ürün |
| `HareketTipi` | `VARCHAR(20)` | `NOT NULL` | — | — | `HareketTipi IN ('GIRIS', 'CIKIS', 'DUZELTME', 'IADE')` | Stok hareket sınıfı (D07) |
| `Yon` | `SMALLINT` | `NOT NULL` | — | — | `Yon IN (1, -1)` ve `CK_StokHareketleri_TipYon` (aşağıda) | `+1` stok artışı, `-1` stok azalışı |
| `Miktar` | `DECIMAL(18,2)` | `NOT NULL` | — | — | `Miktar > 0.00` | Pozitif hareket miktarı (D07) |
| `ReferansTipi` | `VARCHAR(30)` | `NOT NULL` | — | — | `ReferansTipi IN ('BASLANGIC', 'SATIN_ALMA', 'SIPARIS', 'IADE', 'SAYIM_DUZELTME', 'TRANSFER')` | Kaynak işlem türü |
| `ReferansID` | `INT` | `NULL` | — | — | — | Kaynak belge ID (`SiparisID`, `IadeID` vb.) |
| `Aciklama` | `NVARCHAR(300)` | `NULL` | — | — | — | Hareket açıklaması |
| `HareketTarihi` | `DATETIME2(7)` | `NOT NULL` | `(DATEADD(HOUR, 3, SYSUTCDATETIME()))` | — | — | Hareket zamanı (UTC+3) |
| `KayitOlusturan` | `NVARCHAR(128)` | `NOT NULL` | `(SUSER_SNAME())` | — | — | İşlemi yapan veritabanı kullanıcısı |

- **Ek Cross-Column CHECK:**
  `CK_StokHareketleri_TipYon`: `((HareketTipi IN ('GIRIS', 'IADE') AND Yon = 1) OR (HareketTipi = 'CIKIS' AND Yon = -1) OR (HareketTipi = 'DUZELTME' AND Yon IN (1, -1)))`
- **İndeksler:**
  - `IX_StokHareketleri_Depo_Urun_Tarih`: `ON dbo.StokHareketleri(DepoID, UrunID, HareketTarihi DESC) INCLUDE (HareketTipi, Yon, Miktar)` (mutabakat ve ekstre).
  - `IX_StokHareketleri_Referans`: `ON dbo.StokHareketleri(ReferansTipi, ReferansID) WHERE ReferansID IS NOT NULL`.

---

### 3.13 `dbo.Departmanlar`
**İş Açıklaması:** Şirket organizasyon birimleri ana tablosu.

| Kolon Adı | Veri Tipi | Nullability | DEFAULT | PK / FK / UNIQUE | CHECK Kuralları | İş Açıklaması |
|---|---|---|---|---|---|---|
| `DepartmanID` | `INT IDENTITY(1,1)` | `NOT NULL` | — | `PK_Departmanlar` | — | Surrogate departman anahtarı |
| `DepartmanKodu` | `NVARCHAR(30)` | `NOT NULL` | — | `UQ_Departmanlar_DepartmanKodu` | `LEN(LTRIM(RTRIM(DepartmanKodu))) > 0` | Benzersiz departman kodu |
| `DepartmanAdi` | `NVARCHAR(100)` | `NOT NULL` | — | `UQ_Departmanlar_DepartmanAdi` | `LEN(LTRIM(RTRIM(DepartmanAdi))) > 0` | Benzersiz departman adı |
| `AktifMi` | `BIT` | `NOT NULL` | `(1)` | — | — | Aktiflik bayrağı |
| `OlusturmaTarihi` | `DATETIME2(7)` | `NOT NULL` | `(DATEADD(HOUR, 3, SYSUTCDATETIME()))` | — | — | Kayıt zamanı (UTC+3) |

- **İndeksler:** `PK_Departmanlar`, `UQ_Departmanlar_DepartmanKodu`, `UQ_Departmanlar_DepartmanAdi`.

---

### 3.14 `dbo.Calisanlar`
**İş Açıklaması:** Satış ve operasyon çalışanları; departman atfı (`DepartmanID`) ve kendine referans veren yönetici hiyerarşisi (`YoneticiID`) içerir.

| Kolon Adı | Veri Tipi | Nullability | DEFAULT | PK / FK / UNIQUE | CHECK Kuralları | İş Açıklaması |
|---|---|---|---|---|---|---|
| `CalisanID` | `INT IDENTITY(1,1)` | `NOT NULL` | — | `PK_Calisanlar` | — | Surrogate çalışan anahtarı |
| `SicilNo` | `NVARCHAR(30)` | `NOT NULL` | — | `UQ_Calisanlar_SicilNo` | `LEN(LTRIM(RTRIM(SicilNo))) > 0` | Benzersiz personel sicil no |
| `Ad` | `NVARCHAR(100)` | `NOT NULL` | — | — | `LEN(LTRIM(RTRIM(Ad))) > 0` | Çalışan adı |
| `Soyad` | `NVARCHAR(100)` | `NOT NULL` | — | — | `LEN(LTRIM(RTRIM(Soyad))) > 0` | Çalışan soyadı |
| `Email` | `NVARCHAR(150)` | `NOT NULL` | — | `UQ_Calisanlar_Email` | `Email LIKE '%_@__%.__%'` | Kurumsal e-posta |
| `Telefon` | `NVARCHAR(30)` | `NULL` | — | — | — | Telefon numarası |
| `DepartmanID` | `INT` | `NOT NULL` | — | `FK_Calisanlar_Departmanlar` -> `Departmanlar(DepartmanID)` | — | Çalışanın mevcut departmanı (D18) |
| `YoneticiID` | `INT` | `NULL` | — | `FK_Calisanlar_Yonetici` -> `Calisanlar(CalisanID)` | `YoneticiID IS NULL OR YoneticiID <> CalisanID` | Bağlı olduğu yönetici (`NULL` = üst yönetici) |
| `Pozisyon` | `NVARCHAR(100)` | `NOT NULL` | — | — | `LEN(LTRIM(RTRIM(Pozisyon))) > 0` | Görev unvanı |
| `IseGirisTarihi` | `DATETIME2(7)` | `NOT NULL` | `(DATEADD(HOUR, 3, SYSUTCDATETIME()))` | — | — | İşe başlangıç tarihi (UTC+3) |
| `AktifMi` | `BIT` | `NOT NULL` | `(1)` | — | — | Aktiflik bayrağı |
| `OlusturmaTarihi` | `DATETIME2(7)` | `NOT NULL` | `(DATEADD(HOUR, 3, SYSUTCDATETIME()))` | — | — | Kayıt zamanı (UTC+3) |

- **Kısıtlar:** `CK_Calisanlar_KendineYoneticiYasak CHECK (YoneticiID IS NULL OR YoneticiID <> CalisanID)`.
- **Çok Adımlı Döngü Koruması (D15):** Tek adımlı kendi kendine referans (`YoneticiID = CalisanID`) DDL `CHECK` kısıtı ile engellenir; çok adımlı yönetici döngüleri (`A -> B -> C -> A`) ise kontrollü veri girişi (`sql/02_data.sql` ve kontrollü yönetim yazmaları) ve schema/seed assertions (`tests/00_schema_assertions.sql` içindeki **`T00.12` recursive CTE** döngü/erişilemeyen kök taraması) ile korunur.
- **İndeksler:**
  - `IX_Calisanlar_DepartmanID`: `ON dbo.Calisanlar(DepartmanID) INCLUDE (Ad, Soyad, YoneticiID, AktifMi)`
  - `IX_Calisanlar_YoneticiID`: `ON dbo.Calisanlar(YoneticiID) WHERE YoneticiID IS NOT NULL`

---

### 3.15 `dbo.Siparisler`
**İş Açıklaması:** Sipariş başlık tablosu. Teslimat adresi bileşik FK ile müşteri sahipliğini zorlar; parasal başlık toplamları `SiparisDetaylari` satır toplamlarıyla mutabık tutulur.

| Kolon Adı | Veri Tipi | Nullability | DEFAULT | PK / FK / UNIQUE | CHECK Kuralları | İş Açıklaması |
|---|---|---|---|---|---|---|
| `SiparisID` | `INT IDENTITY(1,1)` | `NOT NULL` | — | `PK_Siparisler` | — | Surrogate sipariş anahtarı |
| `SiparisNo` | `NVARCHAR(30)` | `NOT NULL` | `(CONCAT(N'SIP-', RIGHT('00000000' + CAST(NEXT VALUE FOR dbo.Seq_SiparisNo AS VARCHAR(12)), 8)))` | `UQ_Siparisler_SiparisNo` | `LEN(LTRIM(RTRIM(SiparisNo))) > 0` | Benzersiz sipariş numarası |
| `MusteriID` | `INT` | `NOT NULL` | — | `FK_Siparisler_Musteriler` -> `Musteriler(MusteriID)`, `FK_Siparisler_MusteriAdresleri` (1) | — | Siparişi veren müşteri |
| `AdresID` | `INT` | `NOT NULL` | — | `FK_Siparisler_MusteriAdresleri` (2) -> `MusteriAdresleri(MusteriID, AdresID)` | — | Müşteriye ait teslimat adresi (D05) |
| `DepoID` | `INT` | `NOT NULL` | — | `FK_Siparisler_Depolar` -> `Depolar(DepoID)` | — | Çıkış deposu |
| `CalisanID` | `INT` | `NOT NULL` | — | `FK_Siparisler_Calisanlar` -> `Calisanlar(CalisanID)` | — | Siparişi alan/yöneten çalışan (D19) |
| `SiparisTarihi` | `DATETIME2(7)` | `NOT NULL` | `(DATEADD(HOUR, 3, SYSUTCDATETIME()))` | — | — | Sipariş zamanı (UTC+3, D16, D20) |
| `SiparisDurumu` | `VARCHAR(20)` | `NOT NULL` | `('ONAYLANDI')` | — | `SiparisDurumu IN ('BEKLEMEDE', 'ONAYLANDI', 'HAZIRLANIYOR', 'KARGOLANDI', 'TESLIM_EDILDI', 'IPTAL')` | Sipariş durumu (`'IPTAL'` ciro dışı) |
| `ParaBirimi` | `CHAR(3)` | `NOT NULL` | `('TRY')` | — | `ParaBirimi = 'TRY'` | Tek para birimi `TRY` (D01) |
| `AraToplam` | `DECIMAL(19,4)` | `NOT NULL` | `(0.0000)` | — | `AraToplam >= 0.0000` | KDV hariç, indirim öncesi brüt toplam |
| `ToplamIndirim` | `DECIMAL(19,4)` | `NOT NULL` | `(0.0000)` | — | `ToplamIndirim >= 0.0000 AND ToplamIndirim <= AraToplam` | KDV hariç toplam müşteri indirimi |
| `ToplamKDV` | `DECIMAL(19,4)` | `NOT NULL` | `(0.0000)` | — | `ToplamKDV >= 0.0000` | İndirim sonrası matrahtan toplam KDV |
| `GenelToplam` | `DECIMAL(19,4)` | `NOT NULL` | `(0.0000)` | — | `GenelToplam >= 0.0000` ve `CK_Siparisler_TutarTutari` | KDV dahil ödenecek net toplam (`AraToplam - ToplamIndirim + ToplamKDV`) |
| `SiparisNotu` | `NVARCHAR(500)` | `NULL` | — | — | — | Opsiyonel sipariş açıklaması |
| `OlusturmaTarihi` | `DATETIME2(7)` | `NOT NULL` | `(DATEADD(HOUR, 3, SYSUTCDATETIME()))` | — | — | Oluşturulma zamanı (UTC+3) |
| `GuncellemeTarihi` | `DATETIME2(7)` | `NULL` | — | — | `GuncellemeTarihi IS NULL OR GuncellemeTarihi >= OlusturmaTarihi` | Son güncelleme zamanı |

- **Ek Cross-Column CHECK:** `CK_Siparisler_TutarTutari CHECK (GenelToplam = AraToplam - ToplamIndirim + ToplamKDV)`
- **İndeksler:**
  - `IX_Siparisler_Tarih_Durum`: `ON dbo.Siparisler(SiparisTarihi, SiparisDurumu) INCLUDE (MusteriID, AdresID, DepoID, CalisanID, GenelToplam)` (12 aylık rapor penceresi ve çalışan/şehir/müşteri birleştirmeleri için).
  - `IX_Siparisler_MusteriID`: `ON dbo.Siparisler(MusteriID, SiparisTarihi DESC)`
  - `IX_Siparisler_CalisanID`: `ON dbo.Siparisler(CalisanID, SiparisTarihi) INCLUDE (SiparisDurumu)`
  - `IX_Siparisler_DepoID`: `ON dbo.Siparisler(DepoID)`

---

### 3.16 `dbo.SiparisDetaylari`
**İş Açıklaması:** Sipariş kalemleri. Sipariş anındaki `BirimFiyat` (KDV hariç), `IndirimOrani` ve `KDVOrani` snapshot olarak saklanır; satır alt tutarları `PERSISTED` hesaplanan kolonlarla cebirsel olarak kilitlenir (D02, D03, D06).

| Kolon Adı | Veri Tipi | Nullability | DEFAULT | PK / FK / UNIQUE | CHECK Kuralları | İş Açıklaması |
|---|---|---|---|---|---|---|
| `SiparisDetayID` | `INT IDENTITY(1,1)` | `NOT NULL` | — | `PK_SiparisDetaylari`, `UQ_SiparisDetaylari_Siparis_Detay` (2) | — | Surrogate sipariş detay anahtarı |
| `SiparisID` | `INT` | `NOT NULL` | — | `FK_SiparisDetaylari_Siparisler` -> `Siparisler(SiparisID)`, `UQ_SiparisDetaylari_Siparis_Urun` (1), `UQ_SiparisDetaylari_Siparis_Detay` (1) | — | Bağlı sipariş |
| `UrunID` | `INT` | `NOT NULL` | — | `FK_SiparisDetaylari_Urunler` -> `Urunler(UrunID)`, `UQ_SiparisDetaylari_Siparis_Urun` (2) | — | Sipariş edilen ürün |
| `Miktar` | `DECIMAL(18,2)` | `NOT NULL` | — | — | `Miktar > 0.00` | Satış miktarı |
| `BirimFiyat` | `DECIMAL(19,4)` | `NOT NULL` | — | — | `BirimFiyat >= 0.0000` | Sipariş anı KDV hariç liste fiyat snapshot'ı |
| `IndirimOrani` | `DECIMAL(5,2)` | `NOT NULL` | `(0.00)` | — | `IndirimOrani >= 0.00 AND IndirimOrani <= 30.00` | Sipariş anı müşteri indirim oranı snapshot'ı |
| `KDVOrani` | `DECIMAL(5,2)` | `NOT NULL` | `(20.00)` | — | `KDVOrani >= 0.00 AND KDVOrani <= 100.00` | Sipariş anı KDV oranı snapshot'ı |
| `SatirBrutTutar` | `DECIMAL(19,4)` (`PERSISTED` Computed) | `NOT NULL` | — | — | (Taban kolonlardan türetilir >= 0) | `CAST(ROUND(Miktar * BirimFiyat, 4) AS DECIMAL(19,4))` (KDV hariç brüt) |
| `IndirimTutari` | `DECIMAL(19,4)` (`PERSISTED` Computed) | `NOT NULL` | — | — | — | `CAST(ROUND(SatirBrutTutar * IndirimOrani * 0.01, 4) AS DECIMAL(19,4))` (taban ifadeyle öz-yeterli) |
| `SatirNetTutar` | `DECIMAL(19,4)` (`PERSISTED` Computed) | `NOT NULL` | — | — | — | `SatirBrutTutar - IndirimTutari` (KDV hariç net matrah, taban ifadeyle öz-yeterli) |
| `KDVTutari` | `DECIMAL(19,4)` (`PERSISTED` Computed) | `NOT NULL` | — | — | — | `CAST(ROUND(SatirNetTutar * KDVOrani * 0.01, 4) AS DECIMAL(19,4))` (taban ifadeyle öz-yeterli) |
| `SatirToplami` | `DECIMAL(19,4)` (`PERSISTED` Computed) | `NOT NULL` | — | — | — | `SatirNetTutar + KDVTutari` (KDV dahil kalem toplamı, taban ifadeyle öz-yeterli) |

> **SQL Server Computed Column Notu (`Msg 1759` & `Msg 1934` Önleme):** SQL Server bir computed kolonu aynı tabloda başka bir computed kolona referans vermeye (`Msg 1759`) izin vermez. Bu nedenle `sql/01_schema.sql` içinde her `PERSISTED NOT NULL` kolon yalnızca taban kolonlar (`Miktar`, `BirimFiyat`, `IndirimOrani`, `KDVOrani`) cinsinden aşağıdaki **kanonik SQL Server 2019+ DDL ifadeleriyle** tanımlanır ve tablo/modüller `SET ANSI_NULLS ON; SET QUOTED_IDENTIFIER ON;` altında oluşturulup çalıştırılır:
>
> ```sql
> SatirBrutTutar AS CAST(ROUND(Miktar * BirimFiyat, 4) AS DECIMAL(19,4)) PERSISTED NOT NULL,
> IndirimTutari  AS CAST(ROUND(CAST(ROUND(Miktar * BirimFiyat, 4) AS DECIMAL(19,4)) * IndirimOrani * 0.01, 4) AS DECIMAL(19,4)) PERSISTED NOT NULL,
> SatirNetTutar  AS CAST(CAST(ROUND(Miktar * BirimFiyat, 4) AS DECIMAL(19,4)) - CAST(ROUND(CAST(ROUND(Miktar * BirimFiyat, 4) AS DECIMAL(19,4)) * IndirimOrani * 0.01, 4) AS DECIMAL(19,4)) AS DECIMAL(19,4)) PERSISTED NOT NULL,
> KDVTutari      AS CAST(ROUND((CAST(ROUND(Miktar * BirimFiyat, 4) AS DECIMAL(19,4)) - CAST(ROUND(CAST(ROUND(Miktar * BirimFiyat, 4) AS DECIMAL(19,4)) * IndirimOrani * 0.01, 4) AS DECIMAL(19,4))) * KDVOrani * 0.01, 4) AS DECIMAL(19,4)) PERSISTED NOT NULL,
> SatirToplami   AS CAST((CAST(ROUND(Miktar * BirimFiyat, 4) AS DECIMAL(19,4)) - CAST(ROUND(CAST(ROUND(Miktar * BirimFiyat, 4) AS DECIMAL(19,4)) * IndirimOrani * 0.01, 4) AS DECIMAL(19,4))) + CAST(ROUND((CAST(ROUND(Miktar * BirimFiyat, 4) AS DECIMAL(19,4)) - CAST(ROUND(CAST(ROUND(Miktar * BirimFiyat, 4) AS DECIMAL(19,4)) * IndirimOrani * 0.01, 4) AS DECIMAL(19,4))) * KDVOrani * 0.01, 4) AS DECIMAL(19,4)) AS DECIMAL(19,4)) PERSISTED NOT NULL
> ```

- **Kısıtlar:**
  - `UQ_SiparisDetaylari_Siparis_Urun UNIQUE (SiparisID, UrunID)`
  - `UQ_SiparisDetaylari_Siparis_Detay UNIQUE (SiparisID, SiparisDetayID)` (`Iadeler` bileşik FK hedefi)
- **İndeksler:**
  - `IX_SiparisDetaylari_UrunID`: `ON dbo.SiparisDetaylari(UrunID) INCLUDE (SiparisID, Miktar, SatirBrutTutar, IndirimTutari, SatirNetTutar, SatirToplami)` (ürün ve kategori raporlaması için).

---

### 3.17 `dbo.Odemeler`
**İş Açıklaması:** Siparişlere ait çoklu kısmi veya tam ödeme kayıtları (D13).

| Kolon Adı | Veri Tipi | Nullability | DEFAULT | PK / FK / UNIQUE | CHECK Kuralları | İş Açıklaması |
|---|---|---|---|---|---|---|
| `OdemeID` | `INT IDENTITY(1,1)` | `NOT NULL` | — | `PK_Odemeler` | — | Surrogate ödeme anahtarı |
| `SiparisID` | `INT` | `NOT NULL` | — | `FK_Odemeler_Siparisler` -> `Siparisler(SiparisID)` | — | Ödemenin yapıldığı sipariş |
| `OdemeTutari` | `DECIMAL(19,4)` | `NOT NULL` | — | — | `OdemeTutari > 0.0000` | Ödeme tutarı (TRY) |
| `ParaBirimi` | `CHAR(3)` | `NOT NULL` | `('TRY')` | — | `ParaBirimi = 'TRY'` | Tek para birimi `TRY` |
| `OdemeYontemi` | `VARCHAR(30)` | `NOT NULL` | — | — | `OdemeYontemi IN ('KREDI_KARTI', 'HAVALE_EFT', 'NAKIT', 'CEK', 'DIGER')` | Ödeme kanalı |
| `OdemeDurumu` | `VARCHAR(20)` | `NOT NULL` | `('BASARILI')` | — | `OdemeDurumu IN ('BEKLEMEDE', 'BASARILI', 'BASARISIZ', 'IPTAL', 'IADE_EDILDI')` | Yalnız `'BASARILI'` tutar tahsilata sayılır (D13) |
| `OdemeTarihi` | `DATETIME2(7)` | `NOT NULL` | `(DATEADD(HOUR, 3, SYSUTCDATETIME()))` | — | — | Ödeme işlem zamanı (UTC+3) |
| `IslemReferansNo` | `NVARCHAR(100)` | `NULL` | — | `UX_Odemeler_ReferansNo` (filtered) | — | Banka/POS işlem referansı |
| `Aciklama` | `NVARCHAR(300)` | `NULL` | — | — | — | Ödeme notu |
| `OlusturmaTarihi` | `DATETIME2(7)` | `NOT NULL` | `(DATEADD(HOUR, 3, SYSUTCDATETIME()))` | — | — | Kayıt zamanı (UTC+3) |

- **İndeksler:**
  - `UX_Odemeler_ReferansNo`: `UNIQUE (IslemReferansNo) WHERE IslemReferansNo IS NOT NULL`
  - `IX_Odemeler_Siparis_Durum`: `ON dbo.Odemeler(SiparisID, OdemeDurumu) INCLUDE (OdemeTutari, OdemeTarihi)` (R20 ödenmemiş sipariş agregasyonu).

---

### 3.18 `dbo.Kargolar`
**İş Açıklaması:** Siparişlerin kargo ve teslimat kayıtları; R20 kargolanmamış sipariş tespiti bu tablo üzerinden yapılır (D14).

| Kolon Adı | Veri Tipi | Nullability | DEFAULT | PK / FK / UNIQUE | CHECK Kuralları | İş Açıklaması |
|---|---|---|---|---|---|---|
| `KargoID` | `INT IDENTITY(1,1)` | `NOT NULL` | — | `PK_Kargolar` | — | Surrogate kargo anahtarı |
| `SiparisID` | `INT` | `NOT NULL` | — | `FK_Kargolar_Siparisler` -> `Siparisler(SiparisID)` | — | Gönderiye ait sipariş |
| `KargoFirmasi` | `NVARCHAR(100)` | `NOT NULL` | — | — | `LEN(LTRIM(RTRIM(KargoFirmasi))) > 0` | Taşıyıcı firma adı |
| `TakipNo` | `NVARCHAR(100)` | `NULL` | — | `UX_Kargolar_TakipNo` (filtered) | — | Taşıyıcı takip numarası |
| `KargoDurumu` | `VARCHAR(20)` | `NOT NULL` | `('HAZIRLANIYOR')` | — | `KargoDurumu IN ('HAZIRLANIYOR', 'KARGOLANDI', 'TESLIM_EDILDI', 'IPTAL')` | Kargo yaşam döngü durumu (D14) |
| `KargoUcreti` | `DECIMAL(19,4)` | `NOT NULL` | `(0.0000)` | — | `KargoUcreti >= 0.0000` | Taşıma bedeli |
| `GonderimTarihi` | `DATETIME2(7)` | `NULL` | — | — | `CK_Kargolar_DurumGonderim` | Kargoya verilme zamanı |
| `TeslimTarihi` | `DATETIME2(7)` | `NULL` | — | — | `CK_Kargolar_TarihSirasi`, `CK_Kargolar_DurumTeslim` | Teslim edilme zamanı |
| `OlusturmaTarihi` | `DATETIME2(7)` | `NOT NULL` | `(DATEADD(HOUR, 3, SYSUTCDATETIME()))` | — | — | Kayıt zamanı (UTC+3) |
| `GuncellemeTarihi` | `DATETIME2(7)` | `NULL` | — | — | `GuncellemeTarihi IS NULL OR GuncellemeTarihi >= OlusturmaTarihi` | Son güncelleme zamanı |

- **Ek Cross-Column CHECK Kuralları:**
  - `CK_Kargolar_TarihSirasi`: `TeslimTarihi IS NULL OR (GonderimTarihi IS NOT NULL AND TeslimTarihi >= GonderimTarihi)`
  - `CK_Kargolar_DurumGonderim`: `KargoDurumu NOT IN ('KARGOLANDI', 'TESLIM_EDILDI') OR GonderimTarihi IS NOT NULL`
  - `CK_Kargolar_DurumTeslim`: `KargoDurumu <> 'TESLIM_EDILDI' OR TeslimTarihi IS NOT NULL`
- **İndeksler:**
  - `UX_Kargolar_TakipNo`: `UNIQUE (KargoFirmasi, TakipNo) WHERE TakipNo IS NOT NULL`
  - `IX_Kargolar_Siparis_Durum`: `ON dbo.Kargolar(SiparisID, KargoDurumu) INCLUDE (GonderimTarihi, TeslimTarihi)` (R20 kargolanmamış sipariş tespiti).

---

### 3.19 `dbo.Iadeler`
**İş Açıklaması:** Sipariş kalemi bazında kısmi veya tam ürün iadeleri. Yalnızca `'ONAYLANDI'` iadeler `trg_Iadeler_StokIade` ile `DepoID` stoğunu artırır ve kümülatif toplam `SiparisDetaylari.Miktar` sınırını aşamaz (D10, D11, D12).

| Kolon Adı | Veri Tipi | Nullability | DEFAULT | PK / FK / UNIQUE | CHECK Kuralları | İş Açıklaması |
|---|---|---|---|---|---|---|
| `IadeID` | `INT IDENTITY(1,1)` | `NOT NULL` | — | `PK_Iadeler` | — | Surrogate iade anahtarı |
| `SiparisID` | `INT` | `NOT NULL` | — | `FK_Iadeler_Siparisler` -> `Siparisler(SiparisID)`, `FK_Iadeler_SiparisDetaylari` (1) | — | İade edilen sipariş |
| `SiparisDetayID` | `INT` | `NOT NULL` | — | `FK_Iadeler_SiparisDetaylari` (2) -> `SiparisDetaylari(SiparisID, SiparisDetayID)` | — | İade edilen sipariş satırı |
| `DepoID` | `INT` | `NOT NULL` | — | `FK_Iadeler_Depolar` -> `Depolar(DepoID)` | — | İadenin kabul edildiği depo (D12) |
| `IadeMiktari` | `DECIMAL(18,2)` | `NOT NULL` | — | — | `IadeMiktari > 0.00` | İade edilen ürün miktarı |
| `IadeTutari` | `DECIMAL(19,4)` | `NULL` | — | — | `IadeTutari IS NULL OR IadeTutari >= 0.0000` | Opsiyonel KDV hariç net iade tutar kaydı (raporda kanonik formül kullanılır) |
| `IadeNedeni` | `NVARCHAR(300)` | `NOT NULL` | — | — | `LEN(LTRIM(RTRIM(IadeNedeni))) > 0` | İade açıklaması |
| `IadeDurumu` | `VARCHAR(20)` | `NOT NULL` | `('BEKLEMEDE')` | — | `IadeDurumu IN ('BEKLEMEDE', 'ONAYLANDI', 'REDDEDILDI', 'IPTAL')` | İade onay durumu (D10) |
| `IadeTarihi` | `DATETIME2(7)` | `NOT NULL` | `(DATEADD(HOUR, 3, SYSUTCDATETIME()))` | — | — | İade talep/işlem zamanı (UTC+3) |
| `OnayTarihi` | `DATETIME2(7)` | `NULL` | — | — | `OnayTarihi IS NULL OR OnayTarihi >= IadeTarihi` | Onaylanma zamanı |
| `OlusturanKullanici` | `NVARCHAR(128)` | `NOT NULL` | `(SUSER_SNAME())` | — | — | İşlemi açan kullanıcı |

- **İndeksler:**
  - `IX_Iadeler_SiparisDetay_Durum`: `ON dbo.Iadeler(SiparisDetayID, IadeDurumu) INCLUDE (IadeMiktari, DepoID, IadeTarihi)` (kümülatif iade kontrolü ve raporlama).
  - `IX_Iadeler_SiparisID`: `ON dbo.Iadeler(SiparisID, IadeDurumu)`.

---

### 3.20 `dbo.FiyatGecmisi`
**İş Açıklaması:** `Urunler.BirimFiyat` değişikliklerinin denetim izi tablosu. `trg_Urunler_FiyatDegisim` tarafından yalnızca fiyat gerçekten değiştiğinde (`EskiFiyat <> YeniFiyat`) doldurulur.

| Kolon Adı | Veri Tipi | Nullability | DEFAULT | PK / FK / UNIQUE | CHECK Kuralları | İş Açıklaması |
|---|---|---|---|---|---|---|
| `FiyatGecmisID` | `BIGINT IDENTITY(1,1)` | `NOT NULL` | — | `PK_FiyatGecmisi` | — | Surrogate fiyat geçmiş anahtarı |
| `UrunID` | `INT` | `NOT NULL` | — | `FK_FiyatGecmisi_Urunler` -> `Urunler(UrunID)` | — | Fiyatı değişen ürün |
| `EskiFiyat` | `DECIMAL(19,4)` | `NOT NULL` | — | — | `EskiFiyat >= 0.0000` | Güncelleme öncesi KDV hariç fiyat |
| `YeniFiyat` | `DECIMAL(19,4)` | `NOT NULL` | — | — | `YeniFiyat >= 0.0000`, `CK_FiyatGecmisi_FarkliFiyat` | Güncelleme sonrası KDV hariç fiyat |
| `DegisimTarihi` | `DATETIME2(7)` | `NOT NULL` | `(DATEADD(HOUR, 3, SYSUTCDATETIME()))` | — | — | Değişiklik zamanı (UTC+3) |
| `DegistirenKullanici` | `NVARCHAR(128)` | `NOT NULL` | `(SUSER_SNAME())` | — | — | Değişikliği yapan SQL oturum kullanıcısı |
| `Aciklama` | `NVARCHAR(300)` | `NULL` | — | — | — | Opsiyonel değişiklik açıklaması |

- **Ek Cross-Column CHECK:** `CK_FiyatGecmisi_FarkliFiyat CHECK (EskiFiyat <> YeniFiyat)` (No-op kayıtların yazılmasını şema düzeyinde de yasaklar).
- **İndeksler:**
  - `IX_FiyatGecmisi_Urun_Tarih`: `ON dbo.FiyatGecmisi(UrunID, DegisimTarihi DESC) INCLUDE (EskiFiyat, YeniFiyat, DegistirenKullanici)`.

---

## 4. Cross-Script Contracts (TVP, Stored Procedure, Triggers, Report)

### 4.1 TVP Tipi: `dbo.SiparisKalemType` (`sql/03_sp.sql`)

```sql
CREATE TYPE dbo.SiparisKalemType AS TABLE
(
    UrunID INT NOT NULL,
    Miktar DECIMAL(18,2) NOT NULL
);
```

- **Tasarım Notu:** TVP tanımı üzerinde `PRIMARY KEY (UrunID)` veya `CHECK (Miktar > 0)` konmaz; böylece çağıran/QA testleri sıfır/negatif miktar veya yinelenen `UrunID` içeren TVP girdilerini doğrudan `dbo.sp_SiparisOlustur`'a geçirip SP içi doğrulama ve toplulaştırma davranışını test edebilir.

### 4.2 Sipariş Oluşturma Prosedürü: `dbo.sp_SiparisOlustur` (`sql/03_sp.sql`)

- **Modül Başlığı:** `SET ANSI_NULLS ON;` ve `SET QUOTED_IDENTIFIER ON;` açıkça ayarlanmış olmalıdır (`Msg 1934` önleme).
- **İmza:**
  ```sql
  CREATE OR ALTER PROCEDURE dbo.sp_SiparisOlustur
      @MusteriID   INT,
      @AdresID     INT,
      @DepoID      INT,
      @CalisanID   INT,
      @Kalemler    dbo.SiparisKalemType READONLY,
      @SiparisNotu NVARCHAR(500) = NULL,
      @SiparisID   INT OUTPUT
  ```
- **Zorunlu Çalışma Adımları:**
  1. `SET NOCOUNT ON; SET XACT_ABORT ON;`
  2. Başlangıçta `@SiparisID = NULL;` sıfırlanır.
  3. **Saf Girdi & Şekil Doğrulama (Transaction Öncesi, `THROW 50001..50003`):**
     - `@MusteriID IS NULL`, `@AdresID IS NULL`, `@DepoID IS NULL`, `@CalisanID IS NULL` reddedilir.
     - `@Kalemler` boş olamaz; `UrunID IS NULL`, `Miktar IS NULL` veya `Miktar <= 0` satır içeremez.
     - `@Kalemler` satırları, **`PRIMARY KEY CLUSTERED (UrunID ASC)`** tanımlı `@NormalizeKalemler` tablo değişkenine `UrunID` bazında toplanarak (`UrunID, SUM(Miktar)`) aktarılır:
       ```sql
       DECLARE @NormalizeKalemler TABLE (
           UrunID INT NOT NULL PRIMARY KEY CLUSTERED (UrunID ASC),
           Miktar DECIMAL(18,2) NOT NULL
       );
       ```
  4. `BEGIN TRANSACTION;`
  5. **TOCTOU-Güvenli Varlık & `AktifMi = 1` Doğrulamaları (Transaction İçinde, `THROW 50004..50009`):**
     - Kontrol-ile-yazma arası yarış (TOCTOU) açığını kapatmak için tüm ana tablo varlık ve `AktifMi = 1` kontrolleri **`BEGIN TRANSACTION` içinde** (okunan ana satırlarda tutarlı paylaşımlı okuma / `HOLDLOCK` stabilitesiyle) yapılır:
       - `Musteriler` (`MusteriID = @MusteriID`, `AktifMi = 1`)
       - `MusteriAdresleri` (`AdresID = @AdresID`, `MusteriID = @MusteriID`, `AktifMi = 1`)
       - `Depolar` (`DepoID = @DepoID`, `AktifMi = 1`)
       - `Calisanlar` (`CalisanID = @CalisanID`, `AktifMi = 1`)
       - `@NormalizeKalemler` içindeki tüm `UrunID` değerlerinin `Urunler` tablosunda mevcut ve `AktifMi = 1` olduğu.
  6. **Deterministik Stok Kilitleme (D09):**
     - `@NormalizeKalemler k` üzerinden `dbo.Stoklar s WITH (UPDLOCK, HOLDLOCK)` satırları **`ORDER BY k.UrunID ASC OPTION (FORCE ORDER, LOOP JOIN, MAXDOP 1)`** kuralı ile kilitlenerek mevcut bakiye ve ürün bilgileri okunur (`k` dış tablo olarak clustered `UrunID ASC` sırasını garanti eder; `LOOP JOIN` + `FORCE ORDER` + `MAXDOP 1` paralel/sırasız kilit alımını engeller).
  7. **All-or-Nothing Yetersiz Stok Kontrolü ve Taşma Korumalı `STRING_AGG` (D04):**
     - `Stoklar` satırı olmayan veya `s.Miktar < k.Miktar` olan **tüm ürünler** toplanır.
     - En az bir yetersiz ürün varsa `ROLLBACK TRANSACTION;` yapılır ve tüm yetersiz ürünlerin `UrunID`, `StokKodu`, `UrunAdi`, `IstenenMiktar`, `MevcutMiktar` bilgisini `STRING_AGG(CAST(... AS NVARCHAR(MAX)), N'; ') WITHIN GROUP (ORDER BY k.UrunID ASC)` ile birleştirip `LEFT(..., 1950)` ile kırparak 8000 byte (`Msg 9829`) ve `THROW` 2048 karakter taşma sınırından koruyarak `THROW 50010, @HataMesaji, 1;` fırlatılır.
  8. **Snapshot ve Yazma (D02, D03, D06, D08):**
     - `Urunler.BirimFiyat`, `Urunler.KDVOrani` ve `Musteriler.IndirimOrani` transaction içindeki tutarlı snapshot olarak okunur; `Siparisler` başlığı (`SiparisDurumu = 'ONAYLANDI'`) ve `SiparisDetaylari` satırları eklenir; başlık toplamları (`AraToplam`, `ToplamIndirim`, `ToplamKDV`, `GenelToplam`) eklenen detay satırlarından hesaplanarak güncellenir/yazılır.
     - `Stoklar.Miktar = Stoklar.Miktar - k.Miktar`, `SonGuncellemeTarihi = DATEADD(HOUR, 3, SYSUTCDATETIME())` güncellenir.
     - `StokHareketleri` tablosuna her kalem için `HareketTipi = 'CIKIS'`, `Yon = -1`, `Miktar = k.Miktar`, `ReferansTipi = 'SIPARIS'`, `ReferansID = @SiparisID` satırı eklenir.
  9. `COMMIT TRANSACTION;` ve `@SiparisID` OUTPUT olarak döndürülür.
  10. `CATCH` bloğu: `IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION; SET @SiparisID = NULL; THROW;`

### 4.3 Tetikleyiciler (`sql/04_triggers.sql`)

> **Modül Başlığı Zorunluluğu:** Her iki tetikleyici oluşturulmadan önce `SET ANSI_NULLS ON;` ve `SET QUOTED_IDENTIFIER ON;` açıkça ayarlanır (`Msg 1934` önleme).

1. **`dbo.trg_Urunler_FiyatDegisim` (`AFTER UPDATE` on `dbo.Urunler`):**
   - `SET NOCOUNT ON;`
   - İlk kontrol: `IF NOT UPDATE(BirimFiyat) RETURN;`
   - Set-based `INSERT INTO dbo.FiyatGecmisi (UrunID, EskiFiyat, YeniFiyat, DegisimTarihi, DegistirenKullanici)` komutu `inserted i INNER JOIN deleted d ON i.UrunID = d.UrunID WHERE i.BirimFiyat <> d.BirimFiyat` filtresiyle yalnız fiyatı gerçekten değişen satırları yazar (no-op güncelleme yoksayılır, çok satırlı `UPDATE` desteklenir).
2. **`dbo.trg_Iadeler_StokIade` (`AFTER INSERT, UPDATE` on `dbo.Iadeler`):**
   - `SET NOCOUNT ON;`
   - Çoklu satırlı `inserted` ve `deleted` tablolarını set-based işler; satır sırası varsayımı yapmaz.
   - **Durum Geçişleri ve Terminal Durum Kuralları (D10, `THROW 50030`):**
     - `'ONAYLANDI'`, `'REDDEDILDI'` ve `'IPTAL'` durumları **terminaldir (değiştirilemez)**.
     - `UPDATE` sırasında:
       - Daha önce `'ONAYLANDI'` olan bir satırın `IadeDurumu`, `IadeMiktari`, `SiparisDetayID`, `SiparisID` veya `DepoID` alanlarının değiştirilmesi yasaktır.
       - Daha önce `'REDDEDILDI'` veya `'IPTAL'` olan terminal bir satırın `IadeDurumu` değerinin değiştirilmesi (ör. `'REDDEDILDI' -> 'ONAYLANDI'`, `'IPTAL' -> 'BEKLEMEDE'`) yasaktır.
       - Stok artışı ve `StokHareketleri` yazımı `UPDATE` işleminde **yalnızca `'BEKLEMEDE' -> 'ONAYLANDI'`** geçişinde (ve `INSERT` işleminde doğrudan `'ONAYLANDI'` eklendiğinde) gerçekleşir. `'BEKLEMEDE' -> 'REDDEDILDI'` ve `'BEKLEMEDE' -> 'IPTAL'` geçişleri geçerlidir ancak stoğa dokunmaz.
       - Bu durum geçişi veya terminal değişmezlik kurallarına aykırı her `UPDATE` **`THROW 50030`** ile reddedilir.
   - **İki İfadeli RCSI-Güvenli Kilit ve Kümülatif İade Kontrolü (D09, D11):**
     - **Ayrı İlk İfade (Statement 1 — Kilit & İptal Sipariş Kontrolü):** `RCSI = 1` ortamında kümülatif aşımı engellemek için etkilenen `dbo.SiparisDetaylari` satırları **`WITH (UPDLOCK, HOLDLOCK)`** ile **`SiparisDetayID ASC`** sırasında ve **`OPTION (MAXDOP 1)`** ile ayrı ilk ifadede kilitlenir (ör. `@KilitliDetaylar` tablo değişkenine okunarak); bağlı `Siparisler.SiparisDurumu = 'IPTAL'` ise `THROW` ile reddedilir.
     - **Ayrı İkinci İfade (Statement 2 — Kümülatif Kota Kontrolü):** Statement 1 tamamlanıp tüm `SiparisDetayID` kilitleri alındıktan sonra **`dbo.Iadeler` üzerindeki kümülatif kontrol ikinci ayrı ifadede** çalıştırılır: her etkilenen `SiparisDetayID` için `IadeDurumu IN ('BEKLEMEDE', 'ONAYLANDI')` olan tüm iadelerin toplamı `SiparisDetaylari.Miktar`'dan büyükse `THROW` ile tüm DML ifadesi geri alınır.
   - **Hedef Depo Doğrulaması, Eksik `Stoklar` Satırı ve Stok Artışı (D09, D12):**
     - Yeni onaylanan satırlar (`INSERT` ile `'ONAYLANDI'` veya `UPDATE` ile `'BEKLEMEDE' -> 'ONAYLANDI'`) için hedef `Depolar.AktifMi = 1` doğrulaması yapılır.
     - Eksik `(DepoID, UrunID)` satırları için **bare `HOLDLOCK` veya `MERGE` kesinlikle yasaktır.** Hedef `(DepoID, UrunID)` çiftleri için **`(DepoID ASC, UrunID ASC)`** sırasında `WITH (UPDLOCK, HOLDLOCK)` altında **`INSERT ... WHERE NOT EXISTS`** deseni (`0.00` bakiye ile) zorunludur.
     - Ardından aynı `(DepoID ASC, UrunID ASC)` deterministik sırasında `dbo.Stoklar.Miktar += SUM(IadeMiktari)` (`SonGuncellemeTarihi = DATEADD(HOUR, 3, SYSUTCDATETIME())`) güncellenir ve her onaylanan iade satırı için `dbo.StokHareketleri` tablosuna `HareketTipi = 'IADE'`, `Yon = 1`, `ReferansTipi = 'IADE'`, `ReferansID = i.IadeID` kaydı eklenir.

### 4.4 Tek İfade Analitik Rapor Sorgusu (`sql/05_query.sql`)

- **Tek İfade & Oturum Ayarı:** Başlıkta `SET ANSI_NULLS ON; SET QUOTED_IDENTIFIER ON;` bulunur. Tüm CTE zinciri tek bir `WITH ... SELECT ... UNION ALL SELECT ...` ifadesi içinde çalışır (ayrı ayrı çoklu sonuç kümesi döndürülmez).
- **Dondurulmuş İş ve Tanım Kuralları:**
  1. **`ActiveDimPairs` Seçimi:** 12 aylık dinamik pencerede (`[WinStart, WinEnd)`, D16) en az bir iptal edilmemiş (`SiparisDurumu <> 'IPTAL'`) sipariş kalemi bulunan `DISTINCT (AnaKategoriID, AnaKategoriAdi, SehirID, SehirAdi)` çiftleri seçilir ve 12 aylık takvim serisi (`Cal12Months`) ile `CROSS JOIN` edilir (`AnaKategori × Sehir` başına tam 12 ardışık ay).
  2. **İade Net Tutar Formülü (D17):** `ApprovedReturnsByDetail` CTE'sinde `WHERE i.IadeDurumu = 'ONAYLANDI'` olan iadeler önce `SiparisDetayID` bazında `SUM(i.IadeMiktari)` olarak toplanır; ardından:
     - `BrutIade = CAST(ROUND(SUM(i.IadeMiktari) * sd.BirimFiyat, 4) AS DECIMAL(19,4))`
     - `IndIade = CAST(ROUND(BrutIade * sd.IndirimOrani / 100.00, 4) AS DECIMAL(19,4))`
     - `NetIade = BrutIade - IndIade`
     hesaplanır (hem Şube 1 kategori/ürün net ciro hesaplarında hem Şube 2 çalışan net cirosunda bu tek kanonik formül kullanılır).
  3. **Satış Yapan Çalışan Tanımı (D18, D19):** `'2_DEPARTMAN_TOP3_CALISAN'` bölümü, aynı 12 aylık pencerede en az bir iptal edilmemiş (`SiparisDurumu <> 'IPTAL'`) siparişi (`Siparisler.CalisanID`) bulunan çalışanları kapsar (`Calisanlar.AktifMi` durumuna bakılmaksızın tüm pencere siparişleri dahil edilir ki tüm çalışanların `NetCiro` toplamı şirket genel `NetCiro` ile kuruşuna dek mutabık kalsın). Pencerede 0 siparişi olan çalışanlar dahil edilmez. Sıralama `CAST(ROW_NUMBER() OVER (PARTITION BY DepartmanID ORDER BY CalisanNetCiro DESC, CalisanID ASC) AS INT) <= 3` ile yapılır.
  4. **`YoneticiAdSoyad` Kuralı:** `LEFT JOIN dbo.Calisanlar y ON c.YoneticiID = y.CalisanID` ile alınır; kök çalışan (`c.YoneticiID IS NULL`) için **`NULL`** döndürülür (`CASE WHEN y.CalisanID IS NULL THEN NULL ELSE CONCAT(y.Ad, N' ', y.Soyad) END`; yer tutucu metin döndürülmez).
- **`UNION ALL` Ortak Kolon Adları ve Tipleri Sözleşmesi (31 Kolon):**
  Her iki `SELECT` kolu aşağıdaki kolon sırasını, adlarını ve SQL Server tiplerini (ilgili olmayan kolda `CAST(NULL AS <Tip>)` ile) birebir korumak zorundadır:

| # | Kolon Adı | Veri Tipi | Şube 1 (`'1_KATEGORI_SEHIR_AY'`) | Şube 2 (`'2_DEPARTMAN_TOP3_CALISAN'`) |
|---|---|---|---|---|
| 1 | `RaporBolumu` | `VARCHAR(30) NOT NULL` | `CAST('1_KATEGORI_SEHIR_AY' AS VARCHAR(30))` | `CAST('2_DEPARTMAN_TOP3_CALISAN' AS VARCHAR(30))` |
| 2 | `AnaKategoriID` | `INT NULL` | Kök kategori ID | `CAST(NULL AS INT)` |
| 3 | `AnaKategoriAdi` | `NVARCHAR(100) NULL` | Kök kategori adı | `CAST(NULL AS NVARCHAR(100))` |
| 4 | `SehirID` | `INT NULL` | Teslimat adresi şehir ID | `CAST(NULL AS INT)` |
| 5 | `SehirAdi` | `NVARCHAR(100) NULL` | Şehir adı | `CAST(NULL AS NVARCHAR(100))` |
| 6 | `YilAy` | `CHAR(7) NULL` | `'YYYY-MM'` | `CAST(NULL AS CHAR(7))` |
| 7 | `BrutCiro` | `DECIMAL(19,4) NULL` | KDV/indirim/iade öncesi brüt | `CAST(NULL AS DECIMAL(19,4))` |
| 8 | `IndirimTutari` | `DECIMAL(19,4) NULL` | KDV hariç indirim tutarı | `CAST(NULL AS DECIMAL(19,4))` |
| 9 | `IadeTutari` | `DECIMAL(19,4) NULL` | D17 kanonik onaylı iade net tutarı | `CAST(NULL AS DECIMAL(19,4))` |
| 10 | `NetCiro` | `DECIMAL(19,4) NULL` | `BrutCiro - IndirimTutari - IadeTutari` | `CAST(NULL AS DECIMAL(19,4))` |
| 11 | `OncekiAyNetCiro` | `DECIMAL(19,4) NULL` | `LAG(NetCiro, 1) OVER (PARTITION BY AnaKategoriID, SehirID ORDER BY YilAy)` | `CAST(NULL AS DECIMAL(19,4))` |
| 12 | `MoMNetCiroDegisimYuzdesi` | `DECIMAL(19,2) NULL` | Önceki ay `0`/`NULL` ise `NULL`, değilse `CAST(ROUND(((NetCiro - OncekiAyNetCiro) / OncekiAyNetCiro) * 100.0, 2) AS DECIMAL(19,2))` | `CAST(NULL AS DECIMAL(19,2))` |
| 13 | `TekilMusteriSayisi` | `INT NULL` | İlgili dilimdeki `COUNT(DISTINCT MusteriID)` | `CAST(NULL AS INT)` |
| 14 | `SiparisSayisi` | `INT NULL` | İlgili dilimdeki `COUNT(DISTINCT SiparisID)` | `CAST(NULL AS INT)` |
| 15 | `OrtalamaSepetTutari` | `DECIMAL(19,4) NULL` | `SiparisSayisi > 0` ise `CAST(ROUND(NetCiro / SiparisSayisi, 4) AS DECIMAL(19,4))`, değilse `NULL` | `CAST(NULL AS DECIMAL(19,4))` |
| 16 | `AnaKategoriEnCokSatanUrunID` | `INT NULL` | Kök kategori top-1 `UrunID` (`ROW_NUMBER` = 1) | `CAST(NULL AS INT)` |
| 17 | `AnaKategoriEnCokSatanStokKodu` | `NVARCHAR(50) NULL` | Kök kategori top-1 `StokKodu` | `CAST(NULL AS NVARCHAR(50))` |
| 18 | `AnaKategoriEnCokSatanUrunAdi` | `NVARCHAR(200) NULL` | Kök kategori top-1 `UrunAdi` | `CAST(NULL AS NVARCHAR(200))` |
| 19 | `AnaKategoriEnCokSatanUrunNetCiro` | `DECIMAL(19,4) NULL` | Kök kategori top-1 ürün 12 aylık `NetCiro` | `CAST(NULL AS DECIMAL(19,4))` |
| 20 | `AnaKategoriEnCokSatanUrunNetMiktar` | `DECIMAL(18,2) NULL` | Kök kategori top-1 ürün 12 aylık net satış miktarı | `CAST(NULL AS DECIMAL(18,2))` |
| 21 | `OdenmemisSiparisSayisi` | `INT NULL` | Dilimdeki ödenmemiş/kısmi ödenmiş sipariş sayısı | `CAST(NULL AS INT)` |
| 22 | `OdenmemisSiparisTutari` | `DECIMAL(19,4) NULL` | Kategori payı oranlı ödenmemiş tutar | `CAST(NULL AS DECIMAL(19,4))` |
| 23 | `KargolanmamisSiparisSayisi` | `INT NULL` | Dilimdeki kargolanmamış sipariş sayısı | `CAST(NULL AS INT)` |
| 24 | `KargolanmamisSiparisTutari` | `DECIMAL(19,4) NULL` | Kategori payı oranlı kargolanmamış tutar | `CAST(NULL AS DECIMAL(19,4))` |
| 25 | `DepartmanID` | `INT NULL` | `CAST(NULL AS INT)` | Çalışanın güncel `DepartmanID` (D18) |
| 26 | `DepartmanAdi` | `NVARCHAR(100) NULL` | `CAST(NULL AS NVARCHAR(100))` | Departman adı |
| 27 | `DeptSira` | `INT NULL` | `CAST(NULL AS INT)` | `CAST(DeptSira AS INT)` (`1..3`) |
| 28 | `CalisanID` | `INT NULL` | `CAST(NULL AS INT)` | Çalışan ID (D19) |
| 29 | `CalisanAdSoyad` | `NVARCHAR(201) NULL` | `CAST(NULL AS NVARCHAR(201))` | `CAST(CONCAT(c.Ad, N' ', c.Soyad) AS NVARCHAR(201))` |
| 30 | `YoneticiAdSoyad` | `NVARCHAR(201) NULL` | `CAST(NULL AS NVARCHAR(201))` | `CAST(CASE WHEN y.CalisanID IS NULL THEN NULL ELSE CONCAT(y.Ad, N' ', y.Soyad) END AS NVARCHAR(201))` |
| 31 | `CalisanNetCiro` | `DECIMAL(19,4) NULL` | `CAST(NULL AS DECIMAL(19,4))` | Çalışanın 12 aylık iade düşülmüş net cirosu |

- **Sonuç Sıralaması:** `ORDER BY RaporBolumu ASC, AnaKategoriID ASC, SehirID ASC, YilAy ASC, DepartmanID ASC, DeptSira ASC`.

---

## 5. Simple `CHECK` Kısıtlarıyla İfade Edilemeyen Bütünlük Kuralları

Aşağıdaki iş kuralları tek satırlık deklaratif `CHECK` kısıtlarıyla ifade edilemez; bunların şema dışındaki zorlama ve doğrulama mekanizmaları aşağıda belgelenmiştir:

| Kural | Neden Basit `CHECK` ile İfade Edilemez? | Zorlama Mekanizması | Doğrulama Testi |
|---|---|---|---|
| **Çok Adımlı Hiyerarşi Döngüleri** (`Kategoriler`: `A -> B -> C -> A`; `Calisanlar`: yönetici döngüsü) | `CHECK` yalnızca aynı satırdaki kolonları görür; rastgele uzunluktaki parent zincirlerini gezemez. | Tek adım DDL `CHECK` (`UstKategoriID <> KategoriID`, `YoneticiID <> CalisanID`) + kontrollü veri girişi (`sql/02_data.sql` / yönetim yazmaları) + seed/schema assertions (`T00.12` recursive CTE döngü taraması) ve `OPTION (MAXRECURSION 100)`. | `tests/00_schema_assertions.sql` (`T00.12` recursive CTE döngü ve erişilemeyen kök taraması: `0` döngü). |
| **Sipariş Anında Adres, Müşteri, Depo, Çalışan ve Ürün `AktifMi = 1` Olması (TOCTOU Koruması)** | Adres/ürün sonradan pasife alınırsa eski siparişler bozulmamalıdır; ayrıca kontrol-yazma arasında eşzamanlı pasifleştirmeyi engellemek işlem kapsamı gerektirir. | Adres sahipliği `(MusteriID, AdresID)` bileşik FK ile sabitlenir; tüm varlık ve `AktifMi = 1` doğrulamaları `dbo.sp_SiparisOlustur` içinde `BEGIN TRANSACTION` kapsamında yürütülür. | `tests/02_order_procedure_tests.sql` (pasif adres/müşteri/depo/çalışan/ürün reddi). |
| **All-or-Nothing Çoklu Kalem Stok Yeterliliği ve Eşzamanlı Oversell Önleme** | Birden fazla ürün kaleminin tek atomik kararda değerlendirilmesi ve eşzamanlı oturumların seri hale getirilmesi `CHECK` ile yapılamaz. | `dbo.sp_SiparisOlustur` içinde `PRIMARY KEY CLUSTERED (UrunID ASC)` `@NormalizeKalemler` + `UPDLOCK, HOLDLOCK` + `ORDER BY k.UrunID ASC OPTION (FORCE ORDER, LOOP JOIN, MAXDOP 1)`, taşma korumalı `STRING_AGG`/`THROW 50010` ve rollback; `CK_Stoklar_Miktar_NonNeg` son savunmadır. | `tests/02_order_procedure_tests.sql` + iki oturumlu `tests/06_concurrency_test_instructions.md`. |
| **`Stoklar.Miktar = SUM(StokHareketleri.Miktar * Yon)` Mutabakatı** | İki farklı tablo arasında toplulaştırılmış miktar eşitliği (cross-table aggregate invariant). | `02_data.sql`, `dbo.sp_SiparisOlustur` ve `dbo.trg_Iadeler_StokIade` aynı transaction içinde birlikte yazar; eksik `Stoklar` satırı `(DepoID ASC, UrunID ASC)` `UPDLOCK, HOLDLOCK` altında `INSERT ... WHERE NOT EXISTS` ile açılır; `StokHareketleri` append-only tutulur. | Tüm faz testlerinde mutabakat sorgusu (`0` fark). |
| **Kümülatif İade Sınırı (`SUM(IadeMiktari) <= SiparisDetaylari.Miktar`), Terminal Statüler ve `'IPTAL'` Siparişe İade Yasağı** | Aynı `SiparisDetayID`'ye bağlı çok sayıda `Iadeler` satırının toplamının üst tablo miktarıyla kıyaslanması, durum geçişi kısıtları ve `Siparisler.SiparisDurumu` kontrolü satırlar/tablolar arasıdır. | `dbo.trg_Iadeler_StokIade` (`AFTER INSERT, UPDATE`): terminal `'ONAYLANDI'`/`'REDDEDILDI'`/`'IPTAL'` geçişleri `THROW 50030` ile engellenir; RCSI = 1 için ayrı ilk ifadede `SiparisDetaylari` (`WITH (UPDLOCK, HOLDLOCK)`, `SiparisDetayID ASC`, `OPTION (MAXDOP 1)`) kilitlenip ayrı ikinci ifadede `dbo.Iadeler` kümülatif sınırı doğrulanır. | `tests/04_return_trigger_tests.sql` + eşzamanlı iade yarış testi (`06_concurrency_test_instructions.md`). |
| **Sipariş Başlık ve Detay Toplam Mutabakatı** (`Siparisler.AraToplam/ToplamIndirim/ToplamKDV/GenelToplam = SUM(SiparisDetaylari.*)`) | Üst tablodaki özet alanların alt satırların toplamına eşitliği iki tablo arası aggregate kuralıdır. | `dbo.sp_SiparisOlustur` ve `sql/02_data.sql` başlık tutarlarını detay satırlarından hesaplar; başlık iç tutarlılığı ayrıca `CK_Siparisler_TutarTutari` ile kilitlenir. | `tests/01_seed_assertions.sql` + `tests/02_order_procedure_tests.sql`. |
| **Yalnızca Gerçek Fiyat Değişimlerinin Loglanması (`FiyatGecmisi`)** | Eski ve yeni satır değerlerinin kıyaslanması (`deleted` vs `inserted`) `UPDATE` olayına bağlıdır. | `dbo.trg_Urunler_FiyatDegisim` (`i.BirimFiyat <> d.BirimFiyat`); ek olarak `CK_FiyatGecmisi_FarkliFiyat` tabloyu korur. | `tests/03_price_trigger_tests.sql` (no-op + multi-row update). |
| **Kesin Kısmi Ödeme Üst Sınırı (Opsiyonel İş Politikası)** | Toplam başarılı ödeme kontrolü satırlar arası toplamdır; ancak iade/fazla ödeme/iade mahsubu senaryolarında iş esnekliği gerekir. | `Odemeler` birden fazla kısmi ödemeyi kabul eder; tam ödenmişlik D13 uyarınca `SUM(BASARILI) >= GenelToplam` ile raporlanır ve negatif açık bakiye engellenir. | `tests/05_reporting_reconciliation.sql`. |
