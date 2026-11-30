# Mimari ve İş Kuralları Karar Günlüğü (ADR)
## Satış ve Stok Yönetimi Veritabanı Sistemi (Microsoft SQL Server 2019+)

Durum göstergeleri: `OPEN` (Açık), `PROPOSED` (Önerildi), `APPROVED` (Onaylandı), `REJECTED` (Reddedildi).

Tüm temel mimari ve iş kuralı kararları (`D01`–`D20`) incelenmiş ve **`APPROVED` (ONAYLANDI)** statüsüne getirilmiştir. `sql/01_schema.sql` .. `sql/05_query.sql` betikleri ve `tests/` test suitleri bu dondurulmuş sözleşmelere tam olarak uymak zorundadır.

> **İngilizce Versiyon / English Version:** [Architectural Decisions (DECISIONS.md)](../en/DECISIONS.md)

---

## Karar Özeti Matrisi

| ID | Decision | Approved Decision Summary | Status |
|---|---|---|---|
| D01 | Currency & Precision | Tek para birimi `TRY`; parasal alanlar `DECIMAL(19,4)`, miktarlar `DECIMAL(18,2)`, oranlar `DECIMAL(5,2)` | APPROVED |
| D02 | Tax & List Prices | Liste fiyatları (`Urunler.BirimFiyat`) KDV hariç (Net); varsayılan `KDVOrani = %20.00`; KDV tutarı indirim sonrası net tutar üzerinden kalem bazında hesaplanır | APPROVED |
| D03 | Customer Discount | `Musteriler.IndirimOrani` (`DECIMAL(5,2)`, `%0.00–%30.00` aralığı); sipariş anında `SiparisDetaylari` satırına snapshot alınır ve satır brüt tutarına uygulanır | APPROVED |
| D04 | Order Stock Policy | All-or-nothing (ya hep ya hiç); herhangi bir kalemin stoğu yetersizse tüm sipariş rollback edilir ve yetersiz tüm ürünlerin listesi `THROW` ile döndürülür | APPROVED |
| D05 | Address Validation | `Siparisler.AdresID`, siparişi veren `MusteriID`'ye ait ve `AktifMi = 1` olmalıdır; sahiplik bileşik FK ile, aktiflik SP içinde doğrulanır | APPROVED |
| D06 | Price & Discount Snapshot | `SiparisDetaylari.BirimFiyat`, `IndirimOrani` ve `KDVOrani` sipariş anında dondurulur; ana tablo güncellemeleri geçmiş siparişleri etkilemez | APPROVED |
| D07 | Stock Movement Convention | `StokHareketleri.Miktar > 0.00`, `HareketTipi IN ('GIRIS','CIKIS','DUZELTME','IADE')` ve yön bütünlüğü için `Yon IN (1, -1)` kullanılır | APPROVED |
| D08 | Stock Balance & Ledger Sync | `Stoklar.Miktar` ile `StokHareketleri` aynı transaction içinde güncellenir; `Stoklar.Miktar = SUM(Miktar * Yon)` ile %100 mutabık kalır | APPROVED |
| D09 | Concurrency & Locking | `UPDLOCK, HOLDLOCK` + deterministik kilit sırası (`UrunID ASC` `FORCE ORDER/LOOP JOIN/MAXDOP 1`, `SiparisDetayID ASC` iki ayrı ifadede RCSI-güvenli iade kilidi, `(DepoID ASC, UrunID ASC)` `INSERT ... WHERE NOT EXISTS`); `RCSI=0/1` ve `1205` retry | APPROVED |
| D10 | Return Eligibility & Lifecycle | `'REDDEDILDI'` ve `'IPTAL'` terminaldir (değiştirilemez); stok artışı yalnız doğrudan `'ONAYLANDI'` `INSERT` veya `'BEKLEMEDE' -> 'ONAYLANDI'` geçişinde olur (aksi halde `THROW 50030`) | APPROVED |
| D11 | Cumulative Return Cap | İki aşamalı RCSI-güvenli kilitleme (`SiparisDetaylari` ayrı ilk ifadede, `Iadeler` kümülatif `'BEKLEMEDE'+'ONAYLANDI'` kontrolü ayrı ikinci ifadede) ile toplam iade satış miktarını aşamaz | APPROVED |
| D12 | Return Warehouse | İade edilen ürünler `Iadeler.DepoID` deposuna (varsayılan olarak siparişin `Siparisler.DepoID` deposuna veya belirtilen alternatif aktif depoya) geri girer | APPROVED |
| D13 | Partial & Complete Payments | Siparişe birden fazla kısmi ödeme yapılabilir; `OdemeDurumu = 'BASARILI'` ödemelerin toplamı `Siparisler.GenelToplam` tutarına ulaştığında tam ödenmiş sayılır | APPROVED |
| D14 | Shipment Status & Unshipped | `Kargolar.KargoDurumu IN ('HAZIRLANIYOR','KARGOLANDI','TESLIM_EDILDI','IPTAL')`; kargo kaydı olmayan veya yalnızca `'HAZIRLANIYOR'`/`'IPTAL'` kaydı bulunan siparişler kargolanmamış sayılır | APPROVED |
| D15 | Category Hierarchy Root | `Kategoriler.UstKategoriID IS NULL` kök kategoridir; `Kategoriler` ve `Calisanlar` çok adımlı döngüleri DDL `CHECK` (tek adım) + kontrollü veri girişi / seed assertions (`T00.12` recursive CTE) ile önlenir | APPROVED |
| D16 | Dynamic 12-Month Window | Raporlama penceresi dinamik referans tarihine göre mevcut takvim ayı + önceki 11 takvim ayını (toplam 12 ay) kapsar; boş aylar `LAG` doğruluğu için takvim serisiyle tamamlanır | APPROVED |
| D17 | Revenue & KPI Definitions | İptal (`'IPTAL'`) siparişler hariç; `Brüt Ciro = SUM(Miktar * BirimFiyat)`, onaylı iadeler `SiparisDetayID` bazlı `SUM(IadeMiktari)` üzerinden `BrutIade - IndIade` ile netleştirilir | APPROVED |
| D18 | Employee Department Attribution | Çalışanın satışları `Calisanlar.DepartmanID` üzerindeki mevcut departmanına göre raporlanır | APPROVED |
| D19 | Employee Sales Attribution | Sipariş satışları `Siparisler.CalisanID`'ye atfedilir; sıralama iptal edilmemiş siparişlerin onaylı iade düşülmüş Net Ciro tutarına göre yapılır | APPROVED |
| D20 | Timestamp Type & Timezone | Tüm zaman damgaları `DATETIME2(7)` tipinde ve `UTC+3` (`DATEADD(HOUR, 3, SYSUTCDATETIME())`) iş saati bazında saklanır | APPROVED |

---

## Ayrıntılı Mimari Karar Kayıtları

### D01 — Para Birimi ve Sayısal Hassasiyet (Currency & Precision)
- **Date / Status**: 2026-11-30 — `APPROVED`
- **Chosen Option**: Sistem genelinde tek para birimi olarak Türk Lirası (`TRY`) kullanılır. Tüm parasal tutarlar `DECIMAL(19,4)`, ürün/stok/sipariş/iade miktarları `DECIMAL(18,2)`, yüzde oranları (`IndirimOrani`, `KDVOrani`) `DECIMAL(5,2)` tipindedir. `Siparisler` ve `Odemeler` tablolarında `ParaBirimi CHAR(3) NOT NULL DEFAULT ('TRY') CHECK (ParaBirimi = 'TRY')` ile sözleşme şema düzeyinde güvenceye alınır.
- **Reasoning / Alternatives Rejected**:
  - *Rejected `FLOAT`/`REAL`*: İkili kayan nokta yuvarlama hataları finansal mutabakatı bozar.
  - *Rejected `MONEY`*: T-SQL standardı olmayan özel tiptir; ara çarpım/bölüm işlemlerinde ölçek kaybı riski taşır. `DECIMAL(19,4)` aynı 4 haneli hassasiyeti ANSI standartlı ve öngörülebilir aritmetikle sağlar.
  - *Rejected Multi-currency FX*: Proje kapsamı 20 tablo ile sınırlıdır; döviz kuru tablosu eklemek kapsam dışı karmaşıklık yaratır.
  - *`DECIMAL(18,2)` for quantities*: `ADET` dışında `KG`, `LT`, `MT` gibi kesirli birimlere destek verir.
- **Impacted Objects**: `Urunler`, `UrunTedarikci`, `Stoklar`, `StokHareketleri`, `Musteriler`, `Siparisler`, `SiparisDetaylari`, `Odemeler`, `Kargolar`, `Iadeler`, `FiyatGecmisi`, `dbo.SiparisKalemType`, `dbo.sp_SiparisOlustur`, `sql/05_query.sql`.
- **Tests Required**: Katalog veri tipi denetimi (`sys.columns` üzerinden `DECIMAL(19,4)`, `DECIMAL(18,2)`, `DECIMAL(5,2)` doğrulaması); negatif/sıfır miktar ve `ParaBirimi <> 'TRY'` red testleri.

### D02 — KDV ve Liste Fiyatı Semantiği (Tax & Line Calculation)
- **Date / Status**: 2026-11-30 — `APPROVED`
- **Chosen Option**: `Urunler.BirimFiyat` KDV hariç (Net) liste satış fiyatıdır. `Urunler.KDVOrani` varsayılan `%20.00` olup `0.00`–`100.00` aralığındadır. Sipariş anında `KDVOrani` kaleme snapshot alınır. Kalem hesaplama sırası (4 ondalığa yuvarlanmış `DECIMAL(19,4)`):
  1. `SatirBrutTutar = ROUND(Miktar * BirimFiyat, 4)`
  2. `IndirimTutari = ROUND(SatirBrutTutar * (IndirimOrani / 100.00), 4)`
  3. `SatirNetTutar = SatirBrutTutar - IndirimTutari` (KDV matrahı)
  4. `KDVTutari = ROUND(SatirNetTutar * (KDVOrani / 100.00), 4)`
  5. `SatirToplami = SatirNetTutar + KDVTutari` (KDV dahil kalem tutarı)
- **Reasoning / Alternatives Rejected**:
  - *Rejected KDV-dahil liste fiyatı*: B2B/dağıtım operasyonlarında tedarik ve katalog fiyatları KDV hariç yönetilir; KDV oranı ürün bazında değişebildiğinden (`%1`, `%10`, `%20`) net fiyat + oran modeli daha doğrudur.
  - *Rejected indirim öncesi KDV*: Türk vergi mevzuatı gereği KDV, iskonto düşüldükten sonraki net matrah üzerinden hesaplanır.
  - *Persisted computed columns on `SiparisDetaylari`*: Kalem alt toplamlarının taban snapshot kolonlarla (`Miktar`, `BirimFiyat`, `IndirimOrani`, `KDVOrani`) her zaman %100 cebirsel tutarlılığını garanti eder.
- **Impacted Objects**: `Urunler`, `SiparisDetaylari`, `Siparisler` (`AraToplam`, `ToplamIndirim`, `ToplamKDV`, `GenelToplam`), `dbo.sp_SiparisOlustur`, `sql/02_data.sql`, `sql/05_query.sql`.
- **Tests Required**: KDV oranı varsayılan `%20.00` ve özel KDV oranlı ürünlerle satır/başlık toplam mutabakat testi.

### D03 — Müşteri İndirim Oranı ve Üst Sınır (Customer Discount Cap)
- **Date / Status**: 2026-11-30 — `APPROVED`
- **Chosen Option**: `Musteriler.IndirimOrani` (`DECIMAL(5,2) NOT NULL DEFAULT 0.00`) değeri `CHECK (IndirimOrani >= 0.00 AND IndirimOrani <= 30.00)` ile hem `%0`–`%100` sınırları hem de maksimum `%30.00` şirket politikası dahilinde kısıtlanır. Sipariş oluşturulurken müşterinin güncel `IndirimOrani` her `SiparisDetaylari` satırına kopyalanır ve satır brüt tutarına (`Miktar * BirimFiyat`) uygulanır.
- **Reasoning / Alternatives Rejected**:
  - *Rejected sipariş başlığında tek indirim*: Kalem bazında KDV oranları farklılaşabileceğinden satır bazında indirim snapshot'ı KDV ve iade hesaplamalarını deterministik yapar.
  - *Rejected > %30 indirim*: Zararına/kontrolsüz satış riskini declarative CHECK ile engeller.
- **Impacted Objects**: `Musteriler`, `SiparisDetaylari`, `dbo.sp_SiparisOlustur`, `sql/02_data.sql`.
- **Tests Required**: `IndirimOrani < 0` ve `IndirimOrani > 30.00` CHECK red testleri; müşteri indiriminin sipariş sonrası değiştirilmesinin eski siparişi etkilemediğinin doğrulanması.

### D04 — All-or-Nothing Sipariş Politikası ve Yetersiz Stok Bildirimi
- **Date / Status**: 2026-11-30 — `APPROVED`
- **Chosen Option**: `dbo.sp_SiparisOlustur` tam atomik (all-or-nothing) çalışır. İstek içindeki tüm kalemler aynı `DepoID` üzerinde kilitlenerek kontrol edilir; bir veya daha fazla ürünün stoğu yetersizse (veya `Stoklar` satırı yoksa) hiçbir kayıt yazılmaz, tüm transaction rollback edilir ve yetersiz tüm ürünlerin `UrunID`, `StokKodu`, `UrunAdi`, `IstenenMiktar`, `MevcutMiktar` bilgisini içeren toplu hata (`STRING_AGG` + `THROW`) döndürülür. TVP (`dbo.SiparisKalemType`) içinde aynı `UrunID` birden fazla satırda gelirse önce her satır `Miktar > 0` için doğrulanır, ardından deterministik olarak `UrunID` bazında toplanarak (`SUM(Miktar)`) tek kalem halinde işlenir.
- **Reasoning / Alternatives Rejected**:
  - *Rejected partial fulfillment (kısmi karşılama)*: Çoklu kalem siparişinde kısmi stok ayırma müşteri sözleşmesine ve sistem gereksinimine aykırıdır.
  - *Rejected tek ürün hata döndürme*: İlk yetersiz üründe kesmek yerine tüm yetersiz ürünleri tek seferde raporlamak operasyonel düzeltmeyi hızlandırır ve R07 gereksinimini tam karşılar.
  - *Aggregating duplicate `UrunID` in TVP*: `SiparisDetaylari(SiparisID, UrunID)` tekilliğini korur ve POS/sepet kaynaklı çift satır girişlerini toplam miktar üzerinden güvenli biçimde stokla karşılaştırır.
- **Impacted Objects**: `dbo.SiparisKalemType`, `dbo.sp_SiparisOlustur`, `Siparisler`, `SiparisDetaylari`, `Stoklar`, `StokHareketleri`.
- **Tests Required**: Çoklu kalemden yalnızca birinin veya birkaçının stoğu yetersizken tüm işlemin geri alındığı ve hata mesajında yetersiz tüm ürünlerin yer aldığı negatif test; yinelenen `UrunID` birleştirme testi.

### D05 — Teslimat Adresi Sahipliği ve Aktiflik Doğrulaması
- **Date / Status**: 2026-11-30 — `APPROVED`
- **Chosen Option**: `Siparisler.AdresID`, siparişi veren `Siparisler.MusteriID`'ye ait ve `MusteriAdresleri.AktifMi = 1` olmalıdır. Sahiplik kuralı şema düzeyinde `MusteriAdresleri(MusteriID, AdresID)` üzerindeki `UQ_MusteriAdresleri_Musteri_Adres` anahtarına bağlanan bileşik yabancı anahtar (`FK_Siparisler_MusteriAdresleri`) ile zorunlu kılınır; ayrıca `dbo.sp_SiparisOlustur` hem sahipliği hem `AktifMi = 1` koşulunu transaction başında doğrulayarak anlamlı `THROW` hatası üretir.
- **Reasoning / Alternatives Rejected**:
  - *Rejected yalnızca SP içi kontrol*: Doğrudan DML veya seed script hatalarının başka müşterinin adresini bağlamasını engelleyemez.
  - *Rejected `AktifMi = 1` statik FK/filtreli kısıt*: Müşteri adresini sonradan pasife aldığında geçmiş siparişler geçersiz kalmamalıdır; bu nedenle aktiflik sipariş anında doğrulanır.
- **Impacted Objects**: `MusteriAdresleri`, `Siparisler`, `dbo.sp_SiparisOlustur`.
- **Tests Required**: Başka müşteriye ait `AdresID` ile sipariş reddi testi; `AktifMi = 0` adres ile sipariş reddi testi.

### D06 — Sipariş Anında Fiyat ve İndirim Snapshot'ı
- **Date / Status**: 2026-11-30 — `APPROVED`
- **Chosen Option**: `dbo.sp_SiparisOlustur`, sipariş oluşturma anında `Urunler.BirimFiyat`, `Urunler.KDVOrani` ve `Musteriler.IndirimOrani` değerlerini okuyarak `SiparisDetaylari` satırına kopyalar (`snapshot`). TVP dışarıdan birim fiyat veya indirim oranı kabul etmez.
- **Reasoning / Alternatives Rejected**:
  - *Rejected TVP içinde fiyat parametresi*: İstemcinin fiyat manipülasyonu yapma riski doğar.
  - *Rejected güncel `Urunler` fiyatından dinamik hesaplama*: Fiyat güncellemeleri geçmiş fatura ve ciro raporlarını bozar.
- **Impacted Objects**: `dbo.SiparisKalemType`, `dbo.sp_SiparisOlustur`, `SiparisDetaylari`, `Urunler`, `Musteriler`, `FiyatGecmisi`.
- **Tests Required**: Sipariş sonrası `Urunler.BirimFiyat` ve `Musteriler.IndirimOrani` güncellendiğinde mevcut `SiparisDetaylari` ve `Siparisler` tutarlarının değişmediğinin doğrulanması.

### D07 — Stok Hareket İşaret Konvansiyonu ve Hareket Tipleri
- **Date / Status**: 2026-11-30 — `APPROVED`
- **Chosen Option**: `StokHareketleri.Miktar` her zaman kesin pozitif (`DECIMAL(18,2) CHECK (Miktar > 0.00)`) tutulur. Hareket türü `HareketTipi IN ('GIRIS', 'CIKIS', 'DUZELTME', 'IADE')` ile sınırlanır. Sayım/düzeltme (`'DUZELTME'`) işlemlerinin artı veya eksi yönde olabilmesi ve defter mutabakatının tek formülle hesaplanabilmesi için `Yon SMALLINT NOT NULL CHECK (Yon IN (1, -1))` kolonu kullanılır ve cross-column CHECK ile zorlanır: `'GIRIS'` ve `'IADE'` için `Yon = 1`, `'CIKIS'` için `Yon = -1`, `'DUZELTME'` için `Yon IN (1, -1)`.
- **Reasoning / Alternatives Rejected**:
  - *Rejected negatif `Miktar`*: İşaret hatalarına ve `Miktar > 0` kuralına aykırılığa yol açar.
  - *Rejected `Yon` kolonu olmadan `'DUZELTME'`*: `'DUZELTME'` hareketinin stoğu artırıp azalttığı belli olmayacağı için `Stoklar` vs `StokHareketleri` %100 mutabakatı matematiksel olarak kurulamaz.
- **Impacted Objects**: `StokHareketleri`, `dbo.sp_SiparisOlustur`, `dbo.trg_Iadeler_StokIade`, `sql/02_data.sql`, mutabakat doğrulama sorguları.
- **Tests Required**: Geçersiz `HareketTipi`, `Miktar <= 0`, veya tip-yön uyumsuz (`'CIKIS'` + `Yon = 1`) kayıtların CHECK tarafından reddedilmesi.

### D08 — Stok Bakiye ve Hareket Defteri Mutabakatı
- **Date / Status**: 2026-11-30 — `APPROVED`
- **Chosen Option**: `StokHareketleri` append-only stok defteridir; `Stoklar` ise her `(DepoID, UrunID)` için anlık bakiye özetidir (`Miktar >= 0.00`). Stok sıfıra düştüğünde `Stoklar` satırı silinmez (`Miktar = 0.00` olarak korunur). Stok değiştiren her işlem (`02_data.sql` başlangıç/tarihsel yüklemesi, `sp_SiparisOlustur`, `trg_Iadeler_StokIade`) aynı transaction içinde hem `Stoklar.Miktar`'ı hem `StokHareketleri`'ni günceller; tüm sistemde `Stoklar.Miktar = SUM(StokHareketleri.Miktar * StokHareketleri.Yon)` eşitliği %100 sağlanır.
- **Reasoning / Alternatives Rejected**:
  - *Rejected yalnızca `StokHareketleri` ile anlık sorgu*: Yüksek hacimde kilitleme ve performans maliyeti oluşturur.
  - *Rejected sıfır stok satırını silme*: `FK_StokHareketleri_Stoklar` bütünlüğünü bozar ve kilit hedeflerini ortadan kaldırır.
- **Impacted Objects**: `Stoklar`, `StokHareketleri`, `dbo.sp_SiparisOlustur`, `dbo.trg_Iadeler_StokIade`, `sql/02_data.sql`.
- **Tests Required**: Seed sonrası, başarılı sipariş sonrası, rollback sonrası ve iade sonrası `Stoklar` vs `StokHareketleri` tam mutabakat sorgusu (`0` satır fark).

### D09 — Eşzamanlılık (Concurrency) Kontrolü ve Deadlock Önleme
- **Date / Status**: 2026-11-30 — `APPROVED`
- **Chosen Option**:
  1. `dbo.sp_SiparisOlustur` içinde `SET XACT_ABORT ON` kullanılır; tüm varlık ve `AktifMi = 1` doğrulamaları TOCTOU açığını önlemek için `BEGIN TRANSACTION` içinde yürütülür. `@NormalizeKalemler` tablo değişkeni `PRIMARY KEY CLUSTERED (UrunID ASC)` olarak tanımlanır ve `@DepoID` için `dbo.Stoklar` satırları `WITH (UPDLOCK, HOLDLOCK)` ile `ORDER BY k.UrunID ASC OPTION (FORCE ORDER, LOOP JOIN, MAXDOP 1)` kullanılarak deterministik sırada okunup kilitlenir.
  2. İki eşzamanlı oturum aynı son stok için yarıştığında ikinci oturum birinci oturum commit/rollback edene kadar bekler, kilidi aldığında güncel bakiyeyi görür ve oversell (negatif stok) engellenir. `CK_Stoklar_Miktar_NonNeg` son savunma hattıdır.
  3. `dbo.trg_Iadeler_StokIade` içinde `READ_COMMITTED_SNAPSHOT = ON` (`RCSI = 1`) ortamında kümülatif aşımı engellemek için iki ayrı ifade zorunludur:
     - **Ayrı İlk İfade:** Etkilenen `dbo.SiparisDetaylari` satırları `WITH (UPDLOCK, HOLDLOCK)` ile `SiparisDetayID ASC` sırasında ve `OPTION (MAXDOP 1)` ile kilitlenir.
     - **Ayrı İkinci İfade:** `dbo.Iadeler` üzerindeki kümülatif toplam kontrolü ilk ifade tamamlanıp kilit elde edildikten sonra ayrı ikinci ifadede çalıştırılır; böylece `RCSI = 1` altında ikinci oturum beklemeden çıktıktan sonra yeni statement-level snapshot ile önceki oturumun commit ettiği iadeleri kesin olarak görür.
  4. Eksik `Stoklar` satırı oluşturulurken (D12 alternatif depo senaryosu) **bare `HOLDLOCK` veya `MERGE` kesinlikle yasaktır**; ilgili `(DepoID ASC, UrunID ASC)` sırasında `WITH (UPDLOCK, HOLDLOCK)` altında `INSERT ... WHERE NOT EXISTS` deseni zorunludur.
  5. **`RCSI = 0` vs `RCSI = 1` Eşzamanlı `INSERT` Davranışı ve `1205` Retry Politikası:**
     - `RCSI = 1` (`READ_COMMITTED_SNAPSHOT = ON`) ortamında İkinci İfade'deki `dbo.Iadeler` okuması row versioning kullandığından eşzamanlı diğer oturumun henüz commit edilmemiş `Iadeler` satırındaki `X` kilidine takılmaz; `SiparisDetaylari` kilidi + ayrı ikinci ifade kombinasyonu deadlocksız seri kontrol sağlar.
     - `RCSI = 0` (`READ_COMMITTED_SNAPSHOT = OFF`) ortamında iki bağımsız oturum aynı `SiparisDetayID` için eşzamanlı `INSERT INTO dbo.Iadeler` başlattığında, her iki oturum da trigger gövdesine girmeden önce kendi `Iadeler` satırına `X` kilidi koymuş olabilir; bu dar pencerede `SiparisDetaylari` kilidini alan oturum `dbo.Iadeler` taramasında diğer oturumun `X` kilidini beklerken **SQL Server Error `1205` (Deadlock)** oluşabilir. Veri bütünlüğü hiçbir durumda bozulmaz (kurban rollback edilir, kümülatif kota aşılmaz); `1205` deadlock hatasında yeniden deneme sorumluluğu çağıran uygulamaya aittir.
- **Reasoning / Alternatives Rejected**:
  - *Rejected `READ COMMITTED` kilitsiz okuma*: İki oturum aynı anda yeterli stok okuyup `UPDATE` aşamasında oversell veya negatif stok CHECK çökmesi yaşar.
  - *Rejected `NOLOCK`*: Dirty read nedeniyle hayali stok veya hatalı ciro üretir.
  - *Rejected tek ifadede `SiparisDetaylari` kilidi + `Iadeler` toplamı*: `RCSI = 1` altında ifade başlangıcındaki statement-level snapshot kilit beklemesi sonrası güncellenmediği için eşzamanlı kümülatif iade aşımına yol açar.
  - *Rejected bare `HOLDLOCK` veya `MERGE` ile eksik `Stoklar` ekleme*: İki oturumun aynı anda `RangeS-S` alıp `X`'e dönüşme çakışmasında conversion deadlock (`1205`) veya `2627` PK hatası üretir.
  - *Rejected tam `SERIALIZABLE` izolasyonu SP geneline yayma*: Yalnızca ilgili stok/detay satırlarına `UPDLOCK, HOLDLOCK` koymak diğer depo ve ürünlerde gereksiz kilitlemeyi azaltır.
- **Impacted Objects**: `dbo.sp_SiparisOlustur`, `dbo.trg_Iadeler_StokIade`, `Stoklar`, `SiparisDetaylari`, `Iadeler`.
- **Tests Required**: İki bağımsız SQL Server oturumuyla gerçek eşzamanlı son-stok yarış testi (`tests/06_concurrency_test_instructions.md`) ve `RCSI = 0` / `RCSI = 1` altında iki oturumlu eşzamanlı aşırı iade yarış testi.

### D10 — İade Durum Yaşam Döngüsü ve Stok Artışı
- **Date / Status**: 2026-11-30 — `APPROVED`
- **Chosen Option**: `Iadeler.IadeDurumu` değerleri `('BEKLEMEDE', 'ONAYLANDI', 'REDDEDILDI', 'IPTAL')` ile kısıtlanır (varsayılan `'BEKLEMEDE'`). Yalnızca `'ONAYLANDI'` durumundaki iadeler stoğu artırır ve `StokHareketleri` tablosuna `'IADE'` (`Yon = 1`) kaydı üretir. `dbo.trg_Iadeler_StokIade` (`AFTER INSERT, UPDATE`):
  - **Terminal Durumlar:** `'ONAYLANDI'`, `'REDDEDILDI'` ve `'IPTAL'` durumları **terminaldir (değiştirilemez)**. Bu üç terminal durumdan herhangi bir başka duruma geçiş (`UPDATE` ile durum değişikliği) ve ayrıca `'ONAYLANDI'` satırlarında `IadeMiktari`, `SiparisDetayID`, `SiparisID`, `DepoID` veya `IadeDurumu` mutasyonu **`THROW 50030`** ile reddedilir.
  - **Stok Artışı & Hareket Yazımı:** `INSERT` ile doğrudan `'ONAYLANDI'` eklenen satırlarda ve `UPDATE` sırasında **yalnızca `'BEKLEMEDE' -> 'ONAYLANDI'`** geçişi yapan satırlarda gerçekleşir; `'ONAYLANDI'` durumuna bunun dışındaki herhangi bir önceki durumdan (`'REDDEDILDI'`, `'IPTAL'` vb.) geçiş girişimi `THROW 50030` ile engellenir.
  - `'BEKLEMEDE'`, `'REDDEDILDI'`, `'IPTAL'` eklemelerinde ve `'BEKLEMEDE' -> 'REDDEDILDI'` / `'BEKLEMEDE' -> 'IPTAL'` geçişlerinde stoğa ve `StokHareketleri` defterine dokunulmaz (`'REDDEDILDI'` ve `'IPTAL'` kotayı serbest bırakır).
  - `'IPTAL'` durumundaki siparişlere (`Siparisler.SiparisDurumu = 'IPTAL'`) iade kaydı açılması reddedilir.
- **Reasoning / Alternatives Rejected**:
  - *Rejected tüm iade statülerinde stok artışı*: Müşteri talebi (`'BEKLEMEDE'`) veya reddedilen talep (`'REDDEDILDI'`) depoya fiilen girmemiş stoğu şişirir.
  - *Rejected yalnız `AFTER INSERT` trigger*: Onay akışı (`BEKLEMEDE -> ONAYLANDI`) desteklenmezdi.
  - *Rejected yalnız `'ONAYLANDI'` satırlarını kilitleyip `'REDDEDILDI'`/`'IPTAL'` geçişlerini açık bırakma*: Reddedilmiş veya iptal edilmiş eski iade talebinin sonradan `'ONAYLANDI'` veya `'BEKLEMEDE'` durumuna çevrilmesi denetim izini ve stok tutarlılığını bozar.
- **Impacted Objects**: `Iadeler`, `dbo.trg_Iadeler_StokIade`, `Stoklar`, `StokHareketleri`, `sql/05_query.sql`.
- **Tests Required**: `'BEKLEMEDE'`/`'REDDEDILDI'`/`'IPTAL'` iadenin stoğu artırmadığı, `'ONAYLANDI'` insert ve `'BEKLEMEDE' -> 'ONAYLANDI'` update işlemlerinin çoklu satırda (set-based) stoğu doğru artırdığı, `'REDDEDILDI'`/`'IPTAL'`/`'ONAYLANDI'` terminal durumlarından geçişin `THROW 50030` ile reddedildiği ve `'IPTAL'` siparişe iadenin reddedildiği testler.

### D11 — Kümülatif İade Miktarı Kontrolü
- **Date / Status**: 2026-11-30 — `APPROVED`
- **Chosen Option**: Herhangi bir `SiparisDetayID` satırı için `IadeDurumu IN ('BEKLEMEDE', 'ONAYLANDI')` olan tüm iade satırlarının kümülatif `SUM(IadeMiktari)` toplamı ilgili `SiparisDetaylari.Miktar` değerini aşamaz. `'REDDEDILDI'` ve `'IPTAL'` satırları iade kotasından düşülür. Kural `dbo.trg_Iadeler_StokIade` içinde set-based ve RCSI-güvenli iki ayrı ifade ile denetlenir: önce `SiparisDetaylari` satırları `WITH (UPDLOCK, HOLDLOCK)`, `SiparisDetayID ASC`, `OPTION (MAXDOP 1)` ile ayrı ilk ifadede kilitlenir; ardından `dbo.Iadeler` üzerindeki kümülatif toplam kontrolü ayrı ikinci ifadede yapılır. Tek satır veya çoklu satırlı tek DML ifadesinde sınır aşılırsa tüm ifade rollback edilir.
- **Reasoning / Alternatives Rejected**:
  - *Rejected yalnızca son insert satırını kontrol etme*: Birden fazla kısmi iade ile toplam satılan miktardan fazla iade geçilmesine izin verirdi.
  - *Rejected `'BEKLEMEDE'` satırlarını kotaya katmama*: Aynı sipariş kalemi için stoktan fazla sayıda bekleyen iade talebi açılmasına yol açardı.
- **Impacted Objects**: `Iadeler`, `SiparisDetaylari`, `dbo.trg_Iadeler_StokIade`.
- **Tests Required**: Tek seferde fazla iade reddi, birden çok kısmi iadenin kümülatif sınırda kabulü, kümülatif sınırı aşan çoklu-satır insert reddi, eşzamanlı iki oturumlu aşırı iade yarış testi.

### D12 — İade Deposu Politikası
- **Date / Status**: 2026-11-30 — `APPROVED`
- **Chosen Option**: `Iadeler.DepoID` (`INT NOT NULL`, FK -> `Depolar.DepoID`) iade edilen ürünlerin fiziksel olarak kabul edildiği hedef depoyu belirtir. Varsayılan iş akışında siparişin orijinal `Siparisler.DepoID` değeri verilir; istenirse başka bir aktif depo (`Depolar.AktifMi = 1`) belirtilebilir. Hedef `(DepoID, UrunID)` çifti `Stoklar` tablosunda henüz yoksa `dbo.trg_Iadeler_StokIade` bare `HOLDLOCK` veya `MERGE` kullanmaksızın **`(DepoID ASC, UrunID ASC)`** sırasında `WITH (UPDLOCK, HOLDLOCK)` altında **`INSERT ... WHERE NOT EXISTS`** deseniyle (`0.00` bakiye ile) satırı açar, ardından aynı deterministik sırada `Stoklar.Miktar` üzerine iade miktarını ekler ve `StokHareketleri` kaydını aynı `DepoID` ile oluşturur.
- **Reasoning / Alternatives Rejected**:
  - *Rejected iadenin her zaman çıkış deposuna zorlanması*: Çok depolu dağıtımda müşteri en yakın veya iade merkezine ürün gönderebilir.
  - *Rejected eksik `Stoklar` satırında hata verme*: Farklı depoya iade senaryosunda yeni depo-ürün stok kaydının açılabilmesi gerekir.
- **Impacted Objects**: `Iadeler`, `Stoklar`, `StokHareketleri`, `dbo.trg_Iadeler_StokIade`.
- **Tests Required**: Orijinal depoya iade testi ve farklı aktif depoya iade edildiğinde yeni/mevcut `Stoklar` satırının artması testi.

### D13 — Kısmi ve Tam Ödeme Politikası
- **Date / Status**: 2026-11-30 — `APPROVED`
- **Chosen Option**: Bir siparişe (`SiparisID`) birden fazla ödeme kaydı (`Odemeler`) girilebilir (`OdemeTutari > 0`). Yalnızca `OdemeDurumu = 'BASARILI'` olan kayıtlar tahsil edilmiş kabul edilir (`OdenenTutar = SUM(BASARILI OdemeTutari)`). `OdenenTutar >= Siparisler.GenelToplam` koşulunu sağlayan sipariş tam ödenmiş sayılır. İptal edilmemiş (`SiparisDurumu <> 'IPTAL'`) ve `OdenenTutar < Siparisler.GenelToplam` olan siparişler ödenmemiş/kısmi ödenmiş sayılır; ödenmemiş bakiye `CASE WHEN GenelToplam > OdenenTutar THEN GenelToplam - OdenenTutar ELSE 0 END` olarak hesaplanır.
- **Reasoning / Alternatives Rejected**:
  - *Rejected sipariş başına tek ödeme*: Kısmi ödeme, kapora + teslimatta ödeme veya çoklu kart senaryolarını desteklemez.
  - *Rejected `'BEKLEMEDE'`/`'BASARISIZ'` ödemeleri tahsilata sayma*: Tahsil edilmemiş tutarı ödenmiş gösterir.
- **Impacted Objects**: `Odemeler`, `Siparisler`, `sql/02_data.sql`, `sql/05_query.sql`.
- **Tests Required**: Sıfır ödemeli, tek kısmi ödemeli, çoklu kısmi ödeme toplamı tamamlanmış ve başarısız ödeme içeren siparişlerin rapor doğrulaması.

### D14 — Kargo Durumları ve Kargolanmamış Sipariş Tanımı
- **Date / Status**: 2026-11-30 — `APPROVED`
- **Chosen Option**: `Kargolar.KargoDurumu` değerleri `('HAZIRLANIYOR', 'KARGOLANDI', 'TESLIM_EDILDI', 'IPTAL')` ile kısıtlanır. Bir sipariş için birden fazla kargo kaydı olabilir (ör. iptal sonrası yeniden kargolama veya parçalı gönderim). İptal edilmemiş (`SiparisDurumu <> 'IPTAL'`) bir siparişin en az bir `'KARGOLANDI'` veya `'TESLIM_EDILDI'` kargo kaydı varsa kargolanmış; hiç kargo kaydı yoksa veya mevcut kayıtları yalnızca `'HAZIRLANIYOR'` / `'IPTAL'` durumundaysa **kargolanmamış** kabul edilir.
- **Reasoning / Alternatives Rejected**:
  - *Rejected kargo kaydı varlığını kargolanmış sayma*: `'HAZIRLANIYOR'` veya `'IPTAL'` kayıtlı siparişler henüz sevk edilmemiştir.
  - *Rejected sipariş başına 1 kargo kısıtı*: Yeniden gönderim veya çoklu koli kargo takibini engeller.
- **Impacted Objects**: `Kargolar`, `Siparisler`, `sql/02_data.sql`, `sql/05_query.sql`.
- **Tests Required**: Kargo kaydı olmayan, yalnızca `'HAZIRLANIYOR'` kaydı olan, bir `'IPTAL'` + bir `'KARGOLANDI'` kaydı olan siparişlerin R20 testleri.

### D15 — Kategori ve Çalışan Hiyerarşisi ile Döngü Koruması
- **Date / Status**: 2026-11-30 — `APPROVED`
- **Chosen Option**: `Kategoriler.UstKategoriID IS NULL` olan her kategori kendi kök (ana) kategorisidir (`AnaKategoriID = KategoriID`); benzer biçimde `Calisanlar.YoneticiID IS NULL` tepe yöneticiyi temsil eder. Alt kategoriler derinlik sınırı olmaksızın `UstKategoriID` üzerinden recursive CTE ile kök kategoriye bağlanır. Her iki self-FK tablosunda da:
  - **Tek adımlı kendi kendine referans** DDL `CHECK` kısıtlarıyla engellenir (`CK_Kategoriler_KendineReferansYasak: UstKategoriID IS NULL OR UstKategoriID <> KategoriID` ve `CK_Calisanlar_KendineYoneticiYasak: YoneticiID IS NULL OR YoneticiID <> CalisanID`).
  - **Çok adımlı hiyerarşi döngüleri (`A -> B -> C -> A`)** SQL Server'da satır bazlı DDL `CHECK` ile ifade edilemediğinden; **kontrollü veri girişi** (`sql/02_data.sql` ve kontrollü yönetim DML'i) + **schema/seed assertions (`tests/00_schema_assertions.sql` içindeki `T00.12` recursive CTE döngü ve erişilemeyen kök taraması)** ve rapor sorgusunda `OPTION (MAXRECURSION 100)` koruması ile güvence altına alınır.
- **Reasoning / Alternatives Rejected**:
  - *Rejected yalnızca 2 seviyeli (`AnaKategori` + `AltKategori`) yapı*: Derin ağaç hiyerarşisini (ör. `Elektronik -> Bilgisayar -> Dizüstü -> Oyuncu`) kısıtlar.
  - *Rejected denormalize `KokKategoriID` kolonu*: Taşıma işlemlerinde tutarsız kalma riski taşır; recursive CTE gereksinimiyle (R21) çelişir.
- **Impacted Objects**: `Kategoriler`, `Calisanlar`, `Urunler`, `sql/02_data.sql`, `sql/05_query.sql`, `tests/00_schema_assertions.sql` (`T00.12`).
- **Tests Required**: 3+ seviye alt kategori ürününün kök kategori altında toplanması; `UstKategoriID = KategoriID` ve `YoneticiID = CalisanID` CHECK reddi; `T00.12` recursive CTE ile hem `Kategoriler` hem `Calisanlar` üzerinde `0` çok adımlı döngü ve `0` erişilemeyen kök doğrulaması.

### D16 — Dinamik 12 Takvim Ayı Raporlama Penceresi
- **Date / Status**: 2026-11-30 — `APPROVED`
- **Chosen Option**: Raporlama penceresi, çalışma anındaki iş tarihini (`@RefTarih = DATEADD(HOUR, 3, SYSUTCDATETIME())`) baz alarak **mevcut takvim ayı ve önceki 11 takvim ayını** kapsar:
  - `@BaslangicTarihi = DATEADD(MONTH, -11, DATEFROMPARTS(YEAR(@RefTarih), MONTH(@RefTarih), 1))` (dahil)
  - `@BitisTarihi = DATEADD(MONTH, 1, DATEFROMPARTS(YEAR(@RefTarih), MONTH(@RefTarih), 1))` (hariç, yarı açık aralık `[Baslangic, Bitis)`)
  Raporda `AnaKategori × Sehir` kombinasyonları için ardışık 12 aylık tam takvim serisi üretilir; böylece `LAG` fonksiyonu bir önceki takvim ayıyla kesintisiz karşılaştırma yapar ve önceki ay cirosu `0` veya `NULL` olduğunda değişim yüzdesi `NULL` (sıfıra bölme hatasız) döner.
- **Reasoning / Alternatives Rejected**:
  - *Rejected `DATEADD(DAY, -365, ...)`*: İlk ve son aylarda eksik gün parçaları oluşturarak aylık karşılaştırmayı çarpıtır.
  - *Rejected takvim serisi olmadan `LAG`*: Satışsız bir ayı atlayıp iki ay önceki veriyi "önceki ay" gibi kıyaslar.
- **Impacted Objects**: `sql/05_query.sql`, `sql/02_data.sql`, `tests/05_reporting_reconciliation.sql`.
- **Tests Required**: Pencere sınırındaki (12. ay dışı vs 11 ay öncesi) siparişlerin dahil/hariç testi; önceki ayı sıfır olan ayda `LAG` değişim yüzdesinin hata vermediğinin doğrulanması.

### D17 — Ciro Tanımları, İptal/İade ve Fan-Out Önleme
- **Date / Status**: 2026-11-30 — `APPROVED`
- **Chosen Option**:
  - `SiparisDurumu = 'IPTAL'` olan siparişler tüm ciro, müşteri, sepet, ödeme ve kargo rapor metriklerinden hariç tutulur.
  - **Brüt Ciro**: `SUM(sd.Miktar * sd.BirimFiyat)` (KDV hariç, indirim ve iade öncesi).
  - **İndirimler**: `SUM(sd.IndirimTutari)` (KDV hariç müşteri indirimi).
  - **İadeler**: Yalnızca `IadeDurumu = 'ONAYLANDI'` olan iadelerin KDV hariç net tutarı hesaplanır. Kısmi iadelerde yuvarlama kaymasını ve tam iade sonrası negatif `NetCiro` riskini önlemek için **önce `SiparisDetayID` bazında `SUM(i.IadeMiktari)` toplanır**, ardından `Brut - Indirim` formülü uygulanır:
    - `BrutIade = CAST(ROUND(SUM(i.IadeMiktari) * sd.BirimFiyat, 4) AS DECIMAL(19,4))`
    - `IndIade = CAST(ROUND(BrutIade * sd.IndirimOrani / 100.00, 4) AS DECIMAL(19,4))`
    - `NetIade = BrutIade - IndIade`
    Bu formül `SUM(i.IadeMiktari) = sd.Miktar` olduğunda `BrutIade = sd.SatirBrutTutar`, `IndIade = sd.IndirimTutari` ve `NetIade = sd.SatirNetTutar` eşitliğini cebirsel olarak garanti eder. İade tutarı siparişin verildiği `Siparisler.SiparisTarihi` ayına (sipariş kohortuna) mahsup edilir; böylece her `AnaKategori × Sehir × Ay` hücresinde `0 <= Net Ciro <= Brüt Ciro` mutabakatı korunur.
  - **Net Ciro**: `Brüt Ciro - İndirimler - Onaylı İadeler`.
  - **Tekil Müşteri Sayısı**: İlgili `AnaKategori × Sehir × Ay` diliminde en az bir aktif kalemi bulunan `COUNT(DISTINCT s.MusteriID)`.
  - **Ortalama Sepet Tutarı**: `Net Ciro / NULLIF(SiparisSayisi, 0)` (sipariş varsa `DECIMAL(19,4)`, yoksa `NULL`).
  - **Ödenmemiş / Kargolanmamış Siparişler (R20)**: Çok kategorili siparişlerde çift sayımı (fan-out) önlemek için satış, iade, ödeme ve kargo CTE'leri ayrı ayrı toplanır. Siparişin ödenmemiş tutarı (`GenelToplam - OdenenTutar`), sipariş kalemlerinin kategori payı (`KategoriSatirToplami / NULLIF(SiparisGenelToplam, 0)`) oranında kategorilere dağıtılır; böylece rapor satırlarının toplamı şirket genel ödenmemiş tutarıyla kuruşu kuruşuna tutar.
- **Reasoning / Alternatives Rejected**:
  - *Rejected `SiparisDetaylari`, `Odemeler`, `Kargolar`, `Iadeler` tablolarını ön-toplama olmadan joinleme*: 1-N kartezyen çarpımı nedeniyle ciro ve müşteri sayısını katlar.
  - *Rejected KDV dahil iade tutarını KDV hariç cirodan düşme*: Vergi tabanlarını karıştırıp tam iadede negatif ciro üretirdi.
  - *Rejected her iade satırını ayrı ayrı `SUM(ROUND(i.IadeMiktari * sd.BirimFiyat * (1.0 - sd.IndirimOrani / 100.0), 4))` ile yuvarlama*: Çoklu kısmi iadelerde `0.0001` TRY yuvarlama kayması birikerek `SUM(NetIade) > sd.SatirNetTutar` ve negatif `NetCiro` üretebilir.
- **Impacted Objects**: `sql/05_query.sql`, `tests/05_reporting_reconciliation.sql`.
- **Tests Required**: Çok kalemli, çok ödemeli, çok kargolu ve kısmi iadeli siparişlerde ciro, ödenmemiş tutar ve müşteri sayısı bağımsız kontrol sorgusu mutabakatı.

### D18 — Çalışan Departman Atfı
- **Date / Status**: 2026-11-30 — `APPROVED`
- **Chosen Option**: Çalışanların satış performansı `Calisanlar.DepartmanID` üzerinden güncel departmanlarına göre raporlanır. Tarihsel departman değişikliği tablosu 20 tablo kapsamı dışındadır.
- **Reasoning / Alternatives Rejected**:
  - *Rejected `Siparisler.DepartmanID` denormalizasyonu veya ekstra tarihçe tablosu*: Zorunlu 20 tablo kapsamını değiştirir veya 3NF'yi bozar.
- **Impacted Objects**: `Calisanlar`, `Departmanlar`, `Siparisler`, `sql/05_query.sql`.
- **Tests Required**: Departman içi top 3 çalışan ve yönetici adının güncel `Calisanlar.DepartmanID` ile eşleşmesi.

### D19 — Çalışan Satış Atfı ve Performans Sıralaması
- **Date / Status**: 2026-11-30 — `APPROVED`
- **Chosen Option**: Sipariş satışları `Siparisler.CalisanID`'ye atfedilir. Departman bazında en iyi 3 çalışan sıralaması (R22), aynı 12 aylık penceredeki en az bir iptal edilmemiş siparişi bulunan ("satış yapan") çalışanların onaylı iadeler düşülmüş **Net Ciro** değerine göre `ROW_NUMBER() OVER (PARTITION BY DepartmanID ORDER BY CalisanNetCiro DESC, CalisanID ASC)` (deterministik eşitlik kırıcı ile) kullanılarak yapılır ve çalışanın yöneticisi (`Calisanlar.YoneticiID`) self-join (`LEFT JOIN`) ile rapora eklenir; kök çalışan (`YoneticiID IS NULL`) için `YoneticiAdSoyad` değeri **`NULL`** döndürülür.
- **Reasoning / Alternatives Rejected**:
  - *Rejected brüt ciroya göre sıralama*: Yüksek iadeli veya aşırı iskontolu satışları ödüllendirirdi.
- **Impacted Objects**: `Siparisler`, `Calisanlar`, `Departmanlar`, `sql/05_query.sql`.
- **Tests Required**: İade düşümü sonrası çalışan sıralaması ve üst yöneticisi `NULL` (Genel Müdür vb.) ile normal yöneticisi olan çalışanların ad kontrolü.

### D20 — Tarih/Saat Veri Tipi ve Saat Dilimi
- **Date / Status**: 2026-11-30 — `APPROVED`
- **Chosen Option**: Tüm tarih-zaman kolonları `DATETIME2(7)` tipinde ve Türkiye iş saati olan **UTC+3** (`DATEADD(HOUR, 3, SYSUTCDATETIME())`) baz alınarak saklanır.
- **Reasoning / Alternatives Rejected**:
  - *Rejected `DATETIME`*: Yalnızca 3.33 ms hassasiyete sahiptir ve legacy tiptir.
  - *Rejected çıplak `GETDATE()` / `SYSDATETIME()`*: Linux/Docker SQL Server konteynerlerinde sunucu varsayılanı UTC olduğundan Türkiye iş günü/ay sınırlarında (21:00–00:00 UTC) 3 saatlik kayma yaratır. `DATEADD(HOUR, 3, SYSUTCDATETIME())` işletim sistemi saat diliminden bağımsız deterministik `UTC+3` sağlar.
- **Impacted Objects**: Tüm 20 tablonun tarih kolonları ve DEFAULT kısıtları, `dbo.sp_SiparisOlustur`, `dbo.trg_Urunler_FiyatDegisim`, `dbo.trg_Iadeler_StokIade`, `sql/05_query.sql`.
- **Tests Required**: Tüm zaman kolonlarının `DATETIME2(7)` olduğu katalog kontrolü ve ay sınırı (`UTC+3`) pencere testi.
