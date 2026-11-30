# Test Stratejisi ve Doğrulama Mimarisi (Test Strategy)
## Kurumsal Test Katmanları ve Eşzamanlılık Doğrulama Protokolü (Türkçe)

> **Sözleşme Uyumu:** `INTENT.md`, [DECISIONS.md](DECISIONS.md) (`D01`–`D20`), [DATA_DICTIONARY.md](DATA_DICTIONARY.md), [ACCEPTANCE_CRITERIA.md](ACCEPTANCE_CRITERIA.md), [REQUIREMENTS_TRACEABILITY.md](REQUIREMENTS_TRACEABILITY.md).  
> **Doğrulama İlkesi:** Yalnızca kod incelemesine dayanarak asla çalışma zamanı (runtime) doğrulaması iddia edilmez; ardışık tek oturumlu testlerle eşzamanlılık güvenliği kanıtlanmış sayılamaz.

> **İngilizce Versiyon / English Version:** [Test Strategy (TEST_STRATEGY.md)](../en/TEST_STRATEGY.md)

---

## 1. Test Katmanları (Test Layers)

1. **Statik Kod İncelemesi:** Nesne adlandırma, şema belirteçleri (`dbo.*`), `SET XACT_ABORT ON`, açık `INSERT` kolon listeleri, SQL Server 2019 (`150+`) sözdizimi uyumu ve sıfır `NOLOCK` kullanımı.
2. **Şema & Kısıt Doğrulaması (`tests/00_schema_assertions.sql`):** Veritabanı motoru uyumluluğu, 20 tablo envanteri, `DECIMAL`/`DATETIME2(7)` hassasiyet sözleşmeleri, `PERSISTED` hesaplanan kolonlar, PK'lar, 28 FK (`NO ACTION` ve bileşik sahiplik FK'ları), UNIQUE ve filtrelenmiş indeksler, CHECK/DEFAULT kısıtları (`UTC+3`), döngü tespiti ve rollback izolasyonlu DML kısıt sondajları.
3. **Tohum Veri Bütünlüğü (`tests/01_seed_assertions.sql`):** 20 tablonun tamamında dolu satırlar, `>= 200` sipariş, 28 FK üzerinde 0 yetim kayıt, `Stoklar` vs `StokHareketleri` mutabakatı, başlık/detay cebirsel mutabakatı ve iade kotaları.
4. **Saklı Yordam Doğrulaması (`tests/02_order_procedure_tests.sql`):** Başarılı sipariş oluşturma, fiyat/indirim/KDV matematiği, `@SiparisID` OUTPUT, master güncellemelerinden etkilenmeme (snapshot güvencesi), mükerrer TVP `UrunID` toplamı, yetersiz stok durumunda tüm eksik ürünleri listeleyen hata (`THROW 50010`) ve rollback güvencesi.
5. **Tetikleyici Doğrulaması (`tests/03_price_trigger_tests.sql`, `tests/04_return_trigger_tests.sql`):**
   - Fiyat tetikleyicisi: Tek satırlı, no-op güncelleme filtreleme, fiyat dışı kolon güncelleme filtreleme, karma çok satırlı güncelleme ve denetim izi.
   - İade tetikleyicisi: `BEKLEMEDE` vs `ONAYLANDI` yaşam döngüsü, kümülatif kota aşım engeli, çok satırlı ekleme ve atomik rollback, alternatif depoda güvenli stok açma, iptal edilmiş siparişe iade yasağı ve terminal durum koruması (`THROW 50030`).
6. **İki Oturumlu Gerçek Eşzamanlılık Doğrulaması (`tests/06_concurrency_test_instructions.md`):** İki bağımsız SQL Server oturumu ile son birim stok satışı yarış testi (`sp_SiparisOlustur`), eşzamanlı aşırı iade yarışı (`trg_Iadeler_StokIade`) ve ters sıralı kilit deadlock direnci.
7. **Analitik Raporlama Mutabakatı (`tests/05_reporting_reconciliation.sql`):** Bağımsız kontrol toplamları, recursive roll-up doğrulaması, kesintisiz 12 aylık grid, `LAG()` sıfıra bölme koruması, kök kategoride en çok satan ürün, anti-fanout oransal dağıtım ve departman ilk 3 çalışan sıralaması.
8. **Performans ve Yürütme Planı ([PERFORMANCE_NOTES.md](PERFORMANCE_NOTES.md)):** Sargability analizi, covering range seek planları ve bellek optimizasyonu.

---

## 2. Test Dosyaları ve Kapsam Tablosu

Tüm test betikleri (`00`–`05`), `#TestResults (TestSeq, TestID, Area, Scenario, Status, Expected, Actual)` tablosuna yapılandırılmış sonuçlar yazar ve herhangi bir başarısızlık durumunda `THROW 59000` fırlatır.

| Test Dosyası | Faz / Hedef | Çalışma Modu | İzolasyon / Yan Etki |
|---|---|---|---|
| `tests/00_schema_assertions.sql` | `sql/01_schema.sql` (20 tablo, 28 FK, kısıtlar, döngüler) | Tek oturum | Yan etkisiz; `T00.13` sondajları daima `ROLLBACK` yapar. |
| `tests/01_seed_assertions.sql` | `sql/02_data.sql` (Satır sayıları, 220 sipariş, stok-defter mutabakatı) | Tek oturum | %100 Salt-okunur (Yalnızca `#TestResults` geçici tablosu). |
| `tests/02_order_procedure_tests.sql` | `sql/03_sp.sql` (`sp_SiparisOlustur`) | Tek oturum | İzole `QA02_*` verileri test başında ve sonunda temizlenir. |
| `tests/03_price_trigger_tests.sql` | `sql/04_triggers.sql` (`trg_Urunler_FiyatDegisim`) | Tek oturum | İzole `QA03_*` verileri test sonunda temizlenir. |
| `tests/04_return_trigger_tests.sql` | `sql/04_triggers.sql` (`trg_Iadeler_StokIade`) | Tek oturum | `03_sp.sql` + `04_triggers.sql` gerektirir; `QA04_*` temizlenir. |
| `tests/05_reporting_reconciliation.sql` | `sql/05_query.sql` (Raporlama kontrol toplamları) | Tek oturum | Bölüm A salt-okunur; Bölüm B (`T05.08`) daima `ROLLBACK` yapar. |
| `tests/06_concurrency_test_instructions.md` | Yarış ve deadlock testleri | **İki+ bağımsız oturum** | İzole `QA06_*` verileriyle iki terminal oturumunda yürütülür. |
