# Performans Notları & Yürütme Planı (Execution Plan) Analizi
## Performance Notes & Execution Plan Analysis (Türkçe)

**Proje:** Satış ve Stok Yönetimi Veritabanı Sistemi  
**Veritabanı Motoru:** Microsoft SQL Server 2019+ (Enterprise / Standard / Developer)  
**Referans Dokümanlar:** [DECISIONS.md](DECISIONS.md) (D01–D20), [DATA_DICTIONARY.md](DATA_DICTIONARY.md), `../sql/01_schema.sql` .. `../sql/05_query.sql`  
**Durum:** Faz 6 Performans ve Eşzamanlılık Denetimi — ONAYLANDI  

> **İngilizce Versiyon / English Version:** [Performance Notes (PERFORMANCE_NOTES.md)](../en/PERFORMANCE_NOTES.md)

---

## 1. Yönetici Performans Özeti

Sistem mimarisi, yüksek eşzamanlı OLTP işlem hacmi (sipariş oluşturma, stok hareketi ve iade onayları) ile analitik raporlama sorgularının (12 aylık pencereleme, MoM analizi, departman sıralaması) aynı veritabanı motoru üzerinde kilitlenmesiz ve kirlenmesiz çalışması için optimize edilmiştir.

### Temel Performans & Güvenlik Değişmezleri (Invariants)
1. **Sıfır `NOLOCK` (Zero Dirty Reads):** Projedeki 5 SQL betiğinde (`01_schema.sql` .. `05_query.sql`) hiçbir yerde `NOLOCK` veya `READUNCOMMITTED` ipucu kullanılmamıştır. Tüm okumalar ACID ilkelerine ve `RCSI = 1` (Read Committed Snapshot Isolation) standartlarına uygundur.
2. **Sıfır Cursor ve Sıfır Dinamik SQL:** Döngüsel işlem maliyetleri, plan önbelleği şişmesi (plan cache bloat) ve SQL enjeksiyon riskleri tamamen ortadan kaldırılmıştır; tüm işlemler set-based (küme bazlı) T-SQL ile yürütülür.
3. **Deterministik Kilit Sırası:** Çoklu satır kilitlemelerinde (`UrunID ASC`, `SiparisDetayID ASC`, `(DepoID ASC, UrunID ASC)`) mutlak sıra hiyerarşisi uygulanarak 1205 Deadlock olasılığı minimize edilmiştir.
4. **Anti-Fanout Pre-Aggregation:** Çoka-çok veya bire-çok ilişkilerde (ödeme, kargo, iade) fatura ve kalem tutarlarının şişmesini (fan-out) önlemek için sipariş düzeyinde ön-toplulaştırma uygulanmıştır.

---

## 2. İndeks Mimarisi ve Gerekçelendirme Matrisi

Tüm indeksler doğrudan sorgu desenleri, birleştirme (JOIN) yolları ve kapsama (covering) ihtiyaçları doğrultusunda tasarlanmıştır:

| Tablo Adı | İndeks Adı | İndeks Tipi | Anahtar Kolonlar | INCLUDE Kolonları / Filtre | Tasarım Gerekçesi & Hedef İş Yükü |
|---|---|---|---|---|---|
| `dbo.Siparisler` | `IX_Siparisler_Tarih_Durum` | Non-Clustered | `(SiparisTarihi ASC, SiparisDurumu ASC)` | `(MusteriID, AdresID, DepoID, CalisanID, GenelToplam, AraToplam, ToplamIndirim)` | `05_query.sql` 12 aylık pencere filtrelemesi (`[WinStart, WinEnd)`) için tam sargable Index Seek sağlar; Key Lookup maliyetini sıfırlar. |
| `dbo.Siparisler` | `IX_Siparisler_MusteriID` | Non-Clustered | `(MusteriID ASC, SiparisTarihi DESC)` | — | Müşteri sipariş geçmişi ve müşteri silme/güncelleme FK doğrulaması. |
| `dbo.Siparisler` | `IX_Siparisler_CalisanID` | Non-Clustered | `(CalisanID ASC, SiparisTarihi ASC)` | `(SiparisDurumu)` | Departman Top 3 çalışan ciro agregasyonu (D18, D19). |
| `dbo.Siparisler` | `IX_Siparisler_DepoID` | Non-Clustered | `(DepoID ASC)` | — | FK referans kontrolü ve depo bazlı sipariş taramaları. |
| `dbo.SiparisDetaylari` | `PK_SiparisDetaylari` | Clustered | `(SiparisDetayID ASC)` | — | Surrogate PK; deterministik kilit hedefi (`INDEX(PK_SiparisDetaylari)`). |
| `dbo.SiparisDetaylari` | `UQ_SiparisDetaylari_Siparis_Urun` | Unique Non-Clustered | `(SiparisID ASC, UrunID ASC)` | — | Bir siparişte aynı ürünün iki kez geçmesini şemada engeller. |
| `dbo.SiparisDetaylari` | `UQ_SiparisDetaylari_Siparis_Detay` | Unique Non-Clustered | `(SiparisID ASC, SiparisDetayID ASC)` | — | `dbo.Iadeler` tablosunun bileşik FK hedefi (satırın o siparişe ait olduğunu kilitler). |
| `dbo.SiparisDetaylari` | `IX_SiparisDetaylari_UrunID` | Non-Clustered | `(UrunID ASC)` | `(SiparisID, Miktar, SatirBrutTutar, IndirimTutari, SatirNetTutar, SatirToplami)` | Kategori ve en çok satan ürün (`TopProductPerCategory`) analitiğinde covering tarama. |
| `dbo.Stoklar` | `PK_Stoklar` | Clustered | `(DepoID ASC, UrunID ASC)` | — | Stok bakiye tablosu; `sp_SiparisOlustur` ve `trg_Iadeler_StokIade` doğrudan bu clustered key üzerinden `UPDLOCK, HOLDLOCK` alır. |
| `dbo.StokHareketleri` | `IX_StokHareketleri_Depo_Urun_Tarih` | Non-Clustered | `(DepoID ASC, UrunID ASC, HareketTarihi ASC)` | `(HareketTipi, Yon, Miktar, ReferansTipi, ReferansID)` | Stok defter mutabakatı (`SUM(Miktar * Yon)`) ve kronolojik denetim sorguları için covering seek. |
| `dbo.Iadeler` | `IX_Iadeler_SiparisDetay_Durum` | Non-Clustered | `(SiparisDetayID ASC, IadeDurumu ASC)` | `(IadeMiktari, DepoID, IadeTarihi)` | Kümülatif iade kontrolü (`Statement 2`) ve onaylı iade netleştirme (`D17`) için anında index seek. |
| `dbo.Iadeler` | `IX_Iadeler_SiparisID` | Non-Clustered | `(SiparisID ASC, IadeDurumu ASC)` | — | Sipariş bazlı iade durumu kontrolleri ve iptal sipariş taramaları. |
| `dbo.Odemeler` | `IX_Odemeler_Siparis_Durum` | Non-Clustered | `(SiparisID ASC, OdemeDurumu ASC)` | `(OdemeTutari, OdemeTarihi)` | `PayByOrder` CTE'sinde `BASARILI` ödemelerin sipariş bazında toplanmasında covering seek. |
| `dbo.Odemeler` | `UX_Odemeler_ReferansNo` | Unique Filtered | `(IslemReferansNo ASC)` | `WHERE IslemReferansNo IS NOT NULL` | Banka işlem referans no tekilliği (NULL'lara izin veren filtrelenmiş indeks). |
| `dbo.Kargolar` | `IX_Kargolar_Siparis_Durum` | Non-Clustered | `(SiparisID ASC, KargoDurumu ASC)` | `(GonderimTarihi, TeslimTarihi)` | `ShipByOrder` CTE'sinde kargolanmamış siparişlerin tespiti için covering seek. |
| `dbo.Kargolar` | `UX_Kargolar_TakipNo` | Unique Filtered | `(KargoFirmasi ASC, TakipNo ASC)` | `WHERE TakipNo IS NOT NULL` | Kargo firması bazında takip no tekilliği. |
| `dbo.FiyatGecmisi` | `IX_FiyatGecmisi_Urun_Tarih` | Non-Clustered | `(UrunID ASC, DegisimTarihi DESC)` | `(EskiFiyat, YeniFiyat, DegistirenKullanici)` | Ürün fiyat değişim denetim izi ve geriye dönük fiyat arama. |
| `dbo.Calisanlar` | `IX_Calisanlar_DepartmanID` | Non-Clustered | `(DepartmanID ASC)` | `(Ad, Soyad, YoneticiID, AktifMi)` | Departman çalışan listeleri ve self-join yönetici hiyerarşisi. |
| `dbo.Calisanlar` | `IX_Calisanlar_YoneticiID` | Filtered Non-Clustered | `(YoneticiID ASC)` | `WHERE YoneticiID IS NOT NULL` | Hiyerarşik çalışan taramaları ve yöneticiye bağlı ekip sorguları. |
| `dbo.MusteriAdresleri` | `IX_MusteriAdresleri_SehirID` | Non-Clustered | `(SehirID ASC)` | `(MusteriID, AktifMi)` | Şehir bazlı müşteri ve ciro dağılımı. |

---

## 3. Sargability (Arama Uygunluğu) ve Predicate Analizi

SQL Server sorgu iyileştiricisinin (Query Optimizer) indeksleri Index Seek (b-tree arama) olarak kullanabilmesi için arama koşullarının sargable olması zorunludur:

### 3.1 12 Aylık Dinamik Tarih Penceresi (`sql/05_query.sql`)
- **Uygulanan Tasarım:**
  ```sql
  DECLARE @RefTarih DATETIME2(7) = DATEADD(HOUR, 3, SYSUTCDATETIME());
  DECLARE @WinStart DATETIME2(7) = DATEADD(MONTH, -11, DATEFROMPARTS(YEAR(@RefTarih), MONTH(@RefTarih), 1));
  DECLARE @WinEnd   DATETIME2(7) = DATEADD(MONTH, 1, DATEFROMPARTS(YEAR(@RefTarih), MONTH(@RefTarih), 1));

  WHERE s.SiparisTarihi >= @WinStart AND s.SiparisTarihi < @WinEnd
  ```
- **Sargability Analizi:**
  - `YEAR(s.SiparisTarihi) = 2026` veya `CONVERT(VARCHAR, s.SiparisTarihi, 112) ...` gibi kolon üzerinde fonksiyon çalıştıran non-sargable ifadeler **kesinlikle reddedilmiştir**. Kolon üzerinde hiçbir fonksiyon çalıştırılmadığından sorgu doğrudan `IX_Siparisler_Tarih_Durum` indeksi üzerinde **Range Index Seek** yapar.
  - Sınırlar yarı-açık (`>= @WinStart AND < @WinEnd`) tanımlanarak ayın son gününün mikrosaniye/nanosaniye yuvarlama kayıpları engellenmiştir.

### 3.2 İptal Sipariş Eleme (`SiparisDurumu <> 'IPTAL'`)
- İndeks tanımı `(SiparisTarihi ASC, SiparisDurumu ASC)` şeklinde leading-column olarak `SiparisTarihi`'ni aldığından, tarih aralığı seek edildikten sonra `SiparisDurumu` indeks seviyesinde filtrelenir; tabloya gitmeye gerek kalmaz.

---

## 4. Eşzamanlılık, Kilitleme & Deadlock Önleme Mimarisi

Eşzamanlı OLTP işlemlerinde en büyük risk kilit dönüşümü (conversion deadlock) ve zıt yönlü kilit alımı (lock inversion) kaynaklıdır. Projede uygulanan çözümler:

### 4.1 Sipariş Saklı Yordamı (`sql/03_sp.sql` — `dbo.sp_SiparisOlustur`)
1. **Deterministik Stok Kilitleme Sırası:**
   - Sipariş kalemleri `@NormalizeKalemler` tablosunda `PRIMARY KEY CLUSTERED (UrunID ASC)` ile sıralanır.
   - Stok satırları `dbo.Stoklar s WITH (UPDLOCK, HOLDLOCK, INDEX(PK_Stoklar))` ipucuyla ve `ORDER BY k.UrunID ASC OPTION (FORCE ORDER, LOOP JOIN, MAXDOP 1)` ile kilitlenir.
   - **Neden FORCE ORDER + LOOP JOIN + MAXDOP 1?** SQL Server optimizer'ın paralel yürütme planında satırları sırasız okuması veya Hash Join / Merge Join seçerek kilitleri rastgele sırada talep etmesi engellenir. İki eşzamanlı işlem asla zıt sırada kilit alamaz; bu sayede döngüsel deadlock (cycle deadlock) matematiksel olarak imkansızdır.
   - **Neden INDEX(PK_Stoklar)?** Non-clustered indeks kilitleriyle clustered index kilitleri arasında oluşabilecek kilit dönüşüm çakışmaları engellenir.

### 4.2 İade İş Kuralları Tetikleyicisi (`sql/04_triggers.sql` — `dbo.trg_Iadeler_StokIade`)
1. **İki İfadeli RCSI-Güvenli Kilit Deseni (D09, D11):**
   - **Statement 1:** `@EtkilenenDetaylar` tablosu `PRIMARY KEY CLUSTERED (SiparisDetayID ASC)` üzerinden sıralanır. `dbo.SiparisDetaylari` satırları `WITH (UPDLOCK, HOLDLOCK, INDEX(PK_SiparisDetaylari))` ile deterministik sırada kilitlenir.
   - **Statement 2:** Kümülatif iade kontrolü (`BEKLEMEDE + ONAYLANDI`) ayrı ikinci ifadede yürütülür. `RCSI = 1` altında kilit beklemesinden çıkan işlem güncel statement snapshot ile önceki oturumun commit ettiği satırları kesin olarak görür; hayali aşım engellenir.
2. **Alternatif Depo Eksik Stok Ekleme (D09, D12):**
   - `MERGE` ve bare `HOLDLOCK` yasaklanmıştır (`1205 conversion deadlock` üretir).
   - `(DepoID ASC, UrunID ASC)` deterministik sırasında `INSERT INTO dbo.Stoklar ... WHERE NOT EXISTS (SELECT 1 FROM dbo.Stoklar WITH (UPDLOCK, HOLDLOCK, INDEX(PK_Stoklar)))` deseni kullanılmıştır.

---

## 5. Anti-Fanout ve Veri Bütünlüğü Mimarisi

İlişkisel raporlamada sipariş başlığı ile detay, ödeme, kargo ve iade tabloları kontrolsüz `INNER/LEFT JOIN` edildiğinde Kartezyen çarpım (Cartesian fan-out) oluşur:

```
[Siparisler] 1 ──< [SiparisDetaylari] (N kalem)
     │
     ├──< [Odemeler] (P ödeme)
     ├──< [Kargolar] (K kargo)
     └──< [Iadeler] (R iade)
```

Eğer bu tablolar doğrudan tek `FROM` bloğunda birleştirilirse satır sayısı `N * P * K * R` katına çıkar ve `SUM(GenelToplam)` veya `SUM(OdemeTutari)` katlanarak şişer.

### Uygulanan Koruma:
1. **`PayByOrder` CTE:** Ödemeler `SiparisID` bazında önceden toplanarak sipariş başına tek satıra indirgenmiştir.
2. **`ShipByOrder` CTE:** Kargo durumu `SiparisID` bazında boolean bayrağa (`MAX(IsShipped)`) indirgenmiştir.
3. **`ApprovedReturnsByDetail` CTE:** İadeler `SiparisDetayID` bazında ön-toplanarak sipariş kalemiyle birebir ilişkilendirilmiştir.
4. **Oransal Dağıtım:** Ödenmemiş ve kargolanmamış tutarlar ana kategoriye dağıtılırken:
   $$\text{OransalTutar} = \frac{(\text{GenelToplam} - \text{OdenenTutar}) \times \text{CatSatirToplami}}{\text{GenelToplam}}$$
   formülü uygulanmış ve çarpma-önce bölme-sonra deseniyle ara yuvarlama kayıpları engellenmiştir.

---

## 6. Bellek (Memory), Tempdb ve CPU Optimizasyonu

1. **Tablo Değişkeni (Table Variable) Kullanımı:**
   - Prosedür ve tetikleyici içindeki `@NormalizeKalemler`, `@KilitliDetaylar`, `@YeniOnaylananlar`, `@EksikStoklar` yapıları az sayıda (genellikle 1–50 satır) kayıt barındırır.
   - Tablo değişkenleri SQL Server 2019+ motorunda Tempdb I/O yükü üretmeden bellek içinde çalışır ve geçici tablo oluşturma/silme kaynaklı DDL kilitlemelerini önler.
   - SQL Server 2019 ile gelen **Table Variable Deferred Compilation** özelliği sayesinde tablo değişkenlerinde cardinality tahmini 1 yerine çalışma anındaki gerçek satır sayısına göre optimize edilir.
2. **Computed Column Optimizasyonu:**
   - `dbo.SiparisDetaylari` tablosundaki 5 adet hesaplanan kolon (`SatirBrutTutar`, `IndirimTutari`, `SatirNetTutar`, `KDVTutari`, `SatirToplami`) `PERSISTED NOT NULL` olarak işaretlenmiştir.
   - Bu sayede her satır okunduğunda cebirsel formüller CPU tarafından tekrar tekrar hesaplanmaz; doğrudan disk/bellekten okunur ve indekslenebilir.
3. **Recursive CTE Döngü Koruması:**
   - Kategori hiyerarşisi sorgusunda hem `ch.Depth < 100` hem de statement sonunda `OPTION (MAXRECURSION 100)` kullanılarak olası sonsuz döngü ve CPU kilitlenmesi donanımsal olarak engellenmiştir.

---

## 7. SQL Server 2019+ İleri Düzey Yetenekleri ile Uyum

| SQL Server 2019+ Yeteneği | Projedeki Uygulama Alanı | Sağlanan Performans & Mimari Katkı |
|---|---|---|
| **Batch Mode on Rowstore** | `05_query.sql` analitik rapor sorgusu | Büyük veri kümelerinde satır satır işleme yerine vektörel batch mode işleme (CPU döngülerinde 4-10 kat hızlanma). |
| **Scalar UDF Inlining** | Fonksiyon kullanılmadı, doğrudan inline persisted/CTE ifadeleri | SQL Server'da scalar UDF'lerin yarattığı satır bazlı bağlam geçişi (context switching) tamamen önlenmiştir. |
| **Approximate / Exact Aggregations** | `COUNT(DISTINCT MusteriID)`, `COUNT(DISTINCT SiparisID)` | Tam mutabakat için kesin (exact) agregasyonlar optimize edilmiş covering indeksler üzerinden çalıştırılmıştır. |
| **UTF-8 & Natively Persisted Formats** | `decimal(19,4)`, `datetime2(7)` | 8 baytlık kompakt zaman ve parasal depolama; I/O sayfa yoğunluğu en üst düzeye çıkarılmıştır. |

---

## 8. Sonuç

Mimari, DDL şeması, tohum verisi, saklı yordam, tetikleyiciler ve analitik raporlama sorgusu baştan sona **kurumsal sınıf (enterprise-grade) performans, deterministik eşzamanlılık güvenliği ve sıfır dirty-read prensibiyle** doğrulanmıştır. Performans ve Güvenlik İnceleme Kapısı (Faz 6) başarıyla tamamlanmıştır.
