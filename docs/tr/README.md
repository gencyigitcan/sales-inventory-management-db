# Dokümantasyon Rehberi & Dizin Haritası
## Mimari, Veri Sözlüğü & Kullanım Kılavuzları İndeksi

Bu dizin, **Satış ve Stok Yönetimi Veritabanı Sistemi (Microsoft SQL Server 2019+)** projesine ait tüm mimari kararları, veri sözlüklerini, test stratejilerini ve operasyonel kullanım kılavuzlarını içerir. 

Projeyi ilk kez inceleyen bir mühendisin veya yöneticinin aradığı her konuyu doğrudan bulabilmesi için belgeler kategorize edilmiştir.

> **İngilizce Versiyon / English Version:** [Documentation Guide (README.md)](../en/README.md)

---

## 📌 Hızlı Erişim & Temel Kılavuzlar

| Doküman | Dil | Açıklama |
|---|---|---|
| **[CANLI_TEST_VE_DOGRULAMA_KILAVUZU.md](CANLI_TEST_VE_DOGRULAMA_KILAVUZU.md)** | TR | **Canlı Test & Doğrulama Kılavuzu:** `sp_SiparisOlustur`, tetikleyiciler ve raporlar için kopyala-yapıştır çalıştırılabilir test senaryoları, dinamik veri seçimi ve hata yakalama kılavuzu. |
| **[TASK_GEREKSINIMLERI_VE_SONUCLAR.md](TASK_GEREKSINIMLERI_VE_SONUCLAR.md)** | TR | **Şartname & Sonuçlar:** Her bir görev maddesinin çalıştırılabilir SQL sorguları, mevcut tohum veritabanında dönen gerçek sonuç tabloları ve açıklamaları. |
| **[GEREKSINIMLER_VE_KULLANIM_KILAVUZU.md](GEREKSINIMLER_VE_KULLANIM_KILAVUZU.md)** | TR | **Kullanım Kılavuzu:** Sistem bileşenlerinin entegrasyonu, parametreleri, beklenen ve mevcutta dönen verileri ve çıktı analizleri. |
| **[VSCODE_MSSQL_KILAVUZU.md](VSCODE_MSSQL_KILAVUZU.md)** | TR | **VS Code Kurulum & Çalıştırma Rehberi:** macOS (Docker) ve Windows ortamlarında SQL Server kurulumu, VS Code mssql eklentisi yapılandırması ve adım adım kod yürütme kılavuzu. |
| **[DATA_DICTIONARY.md](DATA_DICTIONARY.md)** | TR/EN | **Veri Sözlüğü:** 20 tablonun kolonları, veri tipleri, PK/FK ilişkileri, CHECK kısıtları, 5 adet hesaplanan (PERSISTED) kolon ve indeks tanımları. |
| **[DECISIONS.md](DECISIONS.md)** | TR/EN | **Mimari Kararlar (D01–D20):** Para birimi, bakiye-defter mutabakatı, eşzamanlı kilit sıralaması, iade kuralları ve ciro formülasyonu gibi 20 dondurulmuş karar. |
| **[PERFORMANCE_NOTES.md](PERFORMANCE_NOTES.md)** | TR | **Performans & İndeks Analizi:** Sargability, covering range seek indeksleri, anti-fanout bellek optimizasyonu ve execution plan incelemeleri. |

---

## 📂 Dizin İçerik Haritası

### 1. Sistem Tasarımı ve Veri Modeli
- **[DATA_DICTIONARY.md](DATA_DICTIONARY.md):**
  - Ulkeler, Sehirler, Musteriler, MusteriAdresleri, Kategoriler, Markalar, Urunler, Tedarikciler, UrunTedarikci, Depolar, Stoklar, StokHareketleri, Departmanlar, Calisanlar, Siparisler, SiparisDetaylari, Odemeler, Kargolar, Iadeler, FiyatGecmisi tablolarının detaylı teknik spesifikasyonları.
- **[ARCHITECTURE.md](ARCHITECTURE.md):**
  - Katmanlı veri bütünlüğü (Declarative Constraints -> Procedural Concurrency -> Set-based Triggers -> Reconciliation).
- **[PROJECT_OVERVIEW.md](PROJECT_OVERVIEW.md):**
  - Çok depolu dağıtım işletmesinin iş bağlamı, etki alanı sınırları ve kurumsal modelleme hedefleri.

### 2. Mimari Kararlar ve İş Kuralları
- **[DECISIONS.md](DECISIONS.md):**
  - `D01`–`D05`: Para birimi, hassasiyet, adres sahipliği, müşteri indirimleri (%0–%30) ve sipariş başlık toplamları.
  - `D06`–`D12`: Fiyat snapshot güvencesi, stok defteri (Ledger) yapısı, eşzamanlı `UPDLOCK, HOLDLOCK` kilit sırası, iade yaşam döngüsü ve aşım engelleri.
  - `D13`–`D20`: Tahsilat, sevkiyat, recursive kök kategori roll-up'ı, 12 aylık dinamik pencere, `LAG()` MoM formülü ve departman satış sıralaması kuralları.

### 3. Kullanım, Sorgular ve Çıktı Analizi
- **[GEREKSINIMLER_VE_KULLANIM_KILAVUZU.md](GEREKSINIMLER_VE_KULLANIM_KILAVUZU.md):**
  - **Madde 1 (DDL & Tohum Veri):** 20 tablo ve 220 sipariş doğrulama sorguları, %100 defter mutabakatı çıktısı.
  - **Madde 2 (`sp_SiparisOlustur`):** TVP ile sipariş oluşturma, yetersiz stok (`THROW 50010`) hata çıktısı, atomik rollback ve deadlock koruma açıklaması.
  - **Madde 3 (Tetikleyiciler):** `trg_Urunler_FiyatDegisim` no-op testleri, `trg_Iadeler_StokIade` stok restorasyonu ve aşırı iade (`THROW 50020`) test senaryoları.
  - **Madde 4 (Raporlama Sorgusu):** Tek sorguda 31 kolonluk `UNION ALL` çıktısı, Kategori x Şehir x Ay analitiği ve Departman bazında Top 3 çalışan tablosu.
  - **Madde 5 (Bonus İndeks & Plan):** İndeksleme stratejisi ve execution plan yorumu.

### 4. Kalite Güvencesi, Test ve İzlenebilirlik
- **[REQUIREMENTS_TRACEABILITY.md](REQUIREMENTS_TRACEABILITY.md):**
  - R01'den R25'e kadar tüm şartname gereksinimlerinin kod (`../sql/*.sql`) ve test (`../tests/*.sql`) karşılıkları.
- **[TEST_STRATEGY.md](TEST_STRATEGY.md):**
  - Şema iddiaları, tohum mutabakatı, prosedür doğrulamaları, tetikleyici yaşam döngüsü, raporlama kontrolleri ve çoklu oturumlu eşzamanlılık test protokolü.
- **[ACCEPTANCE_CRITERIA.md](ACCEPTANCE_CRITERIA.md):**
  - Tamamı tamamlanmış ve doğrulanmış kabul kriterleri listesi (`[x]`).
- **[DELIVERY_CHECKLIST.md](DELIVERY_CHECKLIST.md):**
  - Teslim edilen tüm dosyaların bağımsız denetim onayları ve doğrulama durumları.
- **[WORKFLOW.md](WORKFLOW.md):**
  - Faz 0'dan Faz 6'ya kadar yürütülen süreçlerin, revizyonların ve onayların kronolojik günlüğü.

---

## 🛠️ Kod ve Test İlişkileri

| SQL Kodu | İlgili Doküman | Doğrulayan Test Dosyası |
|---|---|---|
| **[sql/tr/01_schema.sql](../../sql/tr/01_schema.sql)** | [DATA_DICTIONARY.md](DATA_DICTIONARY.md) | `tests/00_schema_assertions.sql` |
| **[sql/tr/02_data.sql](../../sql/tr/02_data.sql)** | [GEREKSINIMLER_VE_KULLANIM_KILAVUZU.md](GEREKSINIMLER_VE_KULLANIM_KILAVUZU.md) §2 | `tests/01_seed_assertions.sql` |
| **[sql/tr/03_sp.sql](../../sql/tr/03_sp.sql)** | [GEREKSINIMLER_VE_KULLANIM_KILAVUZU.md](GEREKSINIMLER_VE_KULLANIM_KILAVUZU.md) §3 | `tests/02_order_procedure_tests.sql`, `tests/tr/06_concurrency_test_instructions.md` |
| **[sql/tr/04_triggers.sql](../../sql/tr/04_triggers.sql)** | [GEREKSINIMLER_VE_KULLANIM_KILAVUZU.md](GEREKSINIMLER_VE_KULLANIM_KILAVUZU.md) §4 | `tests/03_price_trigger_tests.sql`, `tests/04_return_trigger_tests.sql` |
| **[sql/tr/05_query.sql](../../sql/tr/05_query.sql)** | [GEREKSINIMLER_VE_KULLANIM_KILAVUZU.md](GEREKSINIMLER_VE_KULLANIM_KILAVUZU.md) §5 | `tests/05_reporting_reconciliation.sql` |
