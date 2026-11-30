# Satış ve Stok Yönetimi Veritabanı Sistemi
## Microsoft SQL Server 2019+ Kurumsal İlişkisel Veritabanı Mimarisi

[![SQL Server](https://img.shields.io/badge/MS%20SQL%20Server-2019%2B%20%28Compat%20150%2B%29-blue.svg?logo=microsoftsqlserver)](https://www.microsoft.com/sql-server)
[![T-SQL](https://img.shields.io/badge/Language-T--SQL-blue.svg)](https://learn.microsoft.com/sql/t-sql/)
[![ACID Compliant](https://img.shields.io/badge/ACID-Strict%20%26%20Zero--NOLOCK-success.svg)]()
[![Schema](https://img.shields.io/badge/Tablolar-20%20İlişkisel-orange.svg)]()
[![Stok Defter Mutabakatı](https://img.shields.io/badge/Stok--Defter%20Mutabakatı-%25100%20Doğrulandı-brightgreen.svg)]()
[![Test Paketi](https://img.shields.io/badge/Testler-%25100%20Otomatik%20Doğrulama-green.svg)]()

> **Dizin Bağlantıları:** [Genel Bakış (README.md)](README.md) | [Gereksinimler & Kullanım Kılavuzu](docs/tr/GEREKSINIMLER_VE_KULLANIM_KILAVUZU.md) | [Dokümantasyon Dizini](docs/README.md)

Bu proje; birden fazla fiziksel depodan satış ve sevkiyat gerçekleştiren kurumsal bir dağıtım şirketi için geliştirilmiş, yüksek eşzamanlılık (concurrency) güvenliğine sahip, doğrulanabilir ve analitik raporlama yetenekleri optimize edilmiş bir Microsoft SQL Server ilişkisel veritabanı çözümüdür.

Sistem; sipariş yaşam döngüsünden stok hareket denetim izine, çok seviyeli kategori ağacından çalışan/yönetici hiyerarşisine, kümülatif iade yönetiminden 12 aylık dinamik analitik raporlamaya kadar tüm süreçleri kurumsal sınıf T-SQL standartlarıyla yönetir.

---

## 🧭 Proje Dizin Haritası (Repository Structure)

Projeyi ilk kez inceleyen bir mühendisin aradığı her şeyi eliyle koymuş gibi bulabilmesi için dosya yapısı sadeleştirilmiş ve kategorize edilmiştir:

```
├── sql/                                 # Üretime Hazır SQL Betikleri
│   ├── tr/                              # Türkçe Açıklamalı SQL Kodları (01..05)
│   ├── en/                              # English Commented SQL Scripts (01..05)
│   ├── 01_schema.sql                    # 1. Şema: 20 Tablo, PK, FK, CHECK, DEFAULT, UQ ve İndeksler
│   ├── 02_data.sql                      # 2. Tohum Veri: 20 Tablo, 220 Sipariş, %100 Defter Mutabakatı
│   ├── 03_sp.sql                        # 3. Saklı Yordam: dbo.sp_SiparisOlustur (TVP, Kilitleme, Rollback)
│   ├── 04_triggers.sql                  # 4. Tetikleyiciler: Fiyat Audit & İade Stok Restorasyonu
│   ├── 05_query.sql                     # 5. Analitik Rapor: 31 Kolonluk Recursive & Window Query
│   └── README.md                        # SQL Dağıtım Kılavuzu & Dil Portalı
│
├── docs/                                # Kapsamlı Mimari ve Teknik Dokümantasyon
│   ├── tr/                              # 🇹🇷 TÜRKÇE DOKÜMANTASYON SETİ (15 Doküman)
│   │   ├── README.md                    # Dokümantasyon Dizini & Hızlı Rehber
│   │   ├── CANLI_TEST_VE_DOGRULAMA_KILAVUZU.md # Canlı Test Sorguları, Hazır Senaryolar & Doğrulama Rehberi
│   │   ├── TASK_GEREKSINIMLERI_VE_SONUCLAR.md # Şartname Maddeleri, Doğrulama Sorguları & Çıktılar
│   │   ├── GEREKSINIMLER_VE_KULLANIM_KILAVUZU.md # Operasyonel Kullanım & Bileşen Kılavuzu
│   │   ├── VSCODE_MSSQL_KILAVUZU.md     # VS Code & MS SQL Kurulum ve Adım Adım Çalıştırma Rehberi
│   │   ├── DATA_DICTIONARY.md           # 20 Tablonun Veri Sözlüğü & Kolon Tip Sözleşmeleri
│   │   ├── DECISIONS.md                 # D01 - D20 Mimari ve Veritabanı Kararları (ADR)
│   │   ├── PERFORMANCE_NOTES.md         # İndeksleme, Sargability & Execution Plan Analizi
│   │   ├── REQUIREMENTS_TRACEABILITY.md # R01 - R25 Gereksinim İzlenebilirlik Matrisi
│   │   ├── TEST_STRATEGY.md             # Test Mimarisi ve Eşzamanlılık Stratejisi
│   │   ├── ACCEPTANCE_CRITERIA.md       # Kabul Kriterleri Doğrulama Kanıtları ([x] %100)
│   │   ├── DELIVERY_CHECKLIST.md        # Teslimat Kontrol Listesi & Bağımsız Onaylar
│   │   ├── WORKFLOW.md                  # Faz İlerleme Raporu ve Denetim Günlüğü
│   │   ├── ARCHITECTURE.md              # Veri Bütünlüğü ve Katmanlı Mimari Şablonu
│   │   └── PROJECT_OVERVIEW.md          # Proje Genel Bakış & Etki Alanı Sınırları
│   ├── en/                              # 🇬🇧 ENGLISH DOCUMENTATION SUITE (15 Documents)
│   └── README.md                        # İki Dilli Dokümantasyon Portalı
│
├── tests/                               # Otomatik Doğrulama ve Test Paketi
│   ├── tr/                              # 🇹🇷 Türkçe Test Kılavuzları & Eşzamanlılık Senaryoları
│   ├── en/                              # 🇬🇧 English Testing Guides & Concurrency Walkthroughs
│   ├── run_all_tests.sh                 # Tek Komutla Tüm Testleri Çalıştıran Bash Betiği
│   ├── 00_schema_assertions.sql         # Şema, Tablo, FK, CHECK ve İndeks İddiaları (13 Test)
│   ├── 01_seed_assertions.sql           # Tohum Veri ve Stok-Defter Mutabakat Doğrulaması (8 Test)
│   ├── 02_order_procedure_tests.sql     # Sipariş Saklı Yordamı ve Negatif Testler (12 Test)
│   ├── 03_price_trigger_tests.sql       # Fiyat Değişim Tetikleyicisi & No-Op Testleri (8 Test)
│   ├── 04_return_trigger_tests.sql      # İade Tetikleyicisi, Kota Aşımı ve Terminal Durum (16 Test)
│   ├── 05_reporting_reconciliation.sql  # Raporlama Matematiksel Mutabakat Testi (9 Test)
│   └── README.md                        # Test Paketi Çalıştırma Rehberi & Dil Portalı
│
├── README.md                            # Genel Proje Tanıtımı (English Master README)
├── README_TR.md                         # Ayrıntılı Türkçe Dokümantasyon (Bu Dosya)
└── .gitignore                           # Git Yoksayma Kuralları
```

---

## 1. Teslim Edilen SQL Dosyaları ve Çalıştırma Sırası

Veritabanı kurulumunun temiz ve bağımlılıklara uygun şekilde gerçekleşmesi için dosyalar **kesinlikle aşağıdaki sırayla** çalıştırılmalıdır:

| Sıra | Dosya | Faz | Açıklama |
|:---:|:---|:---|:---|
| **1** | [`sql/01_schema.sql`](sql/01_schema.sql) | Faz 1 (DDL) | 20 Tablo, `Seq_SiparisNo` dizisi, `SiparisKalemType` TVP tipi, 20 PK, 28 FK, 28 UQ, 5 Persisted Computed Kolon ve İndeksler. |
| **2** | [`sql/02_data.sql`](sql/02_data.sql) | Faz 2 (Seed) | 20 tabloda tutarlı kurumsal veri, 220 sipariş, %100 stok-defter mutabakatı (`Stoklar.Miktar = SUM(Miktar * Yon)`). |
| **3** | [`sql/03_sp.sql`](sql/03_sp.sql) | Faz 3 (SP) | `dbo.sp_SiparisOlustur` prosedürü; deterministik sıralı stok kilitleme, TOCTOU koruması ve all-or-nothing rollback. |
| **4** | [`sql/04_triggers.sql`](sql/04_triggers.sql) | Faz 4 (Trigger) | `trg_Urunler_FiyatDegisim` (fiyat denetim izi) ve `trg_Iadeler_StokIade` (terminal durum koruması, RCSI-safe 2 ifadeli kilit). |
| **5** | [`sql/05_query.sql`](sql/05_query.sql) | Faz 5 (Rapor) | Tek ifadeli 31 kolonluk kanonik rapor: 12 aylık grid, recursive kategori roll-up, kesintisiz LAG MoM %, Top 3 çalışan. |

---

## 2. Sistem Gereksinimleri ve Veritabanı Kurulumu

### 2.1 Veritabanı Motoru
- **Hedef Motor:** Microsoft SQL Server 2019 (15.x) veya üzeri (Linux / Windows / Docker)
- **Uyumluluk Seviyesi (Compatibility Level):** `150` veya üzeri
- **Tavsiye Edilen Oturum ve Veritabanı Ayarları:**
  - `READ_COMMITTED_SNAPSHOT ON` (RCSI: Okuma ve yazma işlemlerinin birbirini kilitlemesini önler)
  - `ANSI_NULLS ON` ve `QUOTED_IDENTIFIER ON` (Persisted computed kolonlar ve filtrelenmiş indeksler için zorunludur)

### 2.2 Veritabanı Oluşturma ve Yapılandırma
```sql
-- 1. Veritabanının Oluşturulması
IF DB_ID('SatisStokDB') IS NULL
BEGIN
    CREATE DATABASE SatisStokDB
    COLLATE Turkish_CI_AS;
END;
GO

USE SatisStokDB;
GO

-- 2. RCSI İzolasyonunun Aktif Edilmesi
ALTER DATABASE SatisStokDB SET READ_COMMITTED_SNAPSHOT ON WITH ROLLBACK IMMEDIATE;
GO
```

### 2.3 sqlcmd ile Komut Satırından Çalıştırma
Tüm betikler `-I` (Quoted Identifiers) parametresiyle sırayla çalıştırılabilir:

```bash
sqlcmd -S localhost -d SatisStokDB -U sa -P 'Parolaniz!' -I -i sql/01_schema.sql
sqlcmd -S localhost -d SatisStokDB -U sa -P 'Parolaniz!' -I -i sql/02_data.sql
sqlcmd -S localhost -d SatisStokDB -U sa -P 'Parolaniz!' -I -i sql/03_sp.sql
sqlcmd -S localhost -d SatisStokDB -U sa -P 'Parolaniz!' -I -i sql/04_triggers.sql
sqlcmd -S localhost -d SatisStokDB -U sa -P 'Parolaniz!' -I -i sql/05_query.sql
```

### 2.4 VS Code ve MS SQL Eklentisi ile Çalıştırma
Visual Studio Code üzerinde macOS (Docker) veya Windows ortamında veritabanını ayağa kaldırma, `mssql` eklentisiyle bağlanma ve betikleri çalıştırma adımları için hazırlanan ayrıntılı görsel rehber:
👉 **[VS Code & MS SQL Kurulum ve Çalıştırma Kılavuzu (docs/tr/VSCODE_MSSQL_KILAVUZU.md)](docs/tr/VSCODE_MSSQL_KILAVUZU.md)**

---

## 3. Temel Mimari Standartlar ve Tasarım Prensipleri

1. **Sıfır `NOLOCK` ve Tam Veri Bütünlüğü:** Tüm betiklerde kirli okuma (dirty read), hayali satır (phantom read) ve tutarsız bakiye riskleri tamamen elenmiştir. `NOLOCK` ipucu kesinlikle kullanılmamıştır.
2. **Deterministik Kilitleme ve Deadlock Önleme:**
   - Sipariş oluştururken stoklar `UrunID ASC` sırasında kilitlenir (`UPDLOCK, HOLDLOCK, INDEX(PK_Stoklar)` ve `OPTION (FORCE ORDER, LOOP JOIN, MAXDOP 1)`). İki eşzamanlı oturum asla zıt sırada kilit talep edemez; 1205 deadlock oluşmaz.
   - İade işlemlerinde `SiparisDetayID ASC` sırasında iki aşamalı RCSI-güvenli kilit uygulanır.
   - Alternatif depoda eksik stok kaydı açılırken bare `HOLDLOCK` veya `MERGE` yasaklanmış, `INSERT ... WHERE NOT EXISTS` deseni uygulanmıştır.
3. **Stok-Defter Tam Mutabakatı:** `Stoklar` tablosundaki anlık bakiye ile `StokHareketleri` tablosundaki append-only kayıtlar daima `%100` mutabıktır (`Stoklar.Miktar = SUM(Miktar * Yon)`).
4. **Persisted Hesaplanan Kolonlar:** `SiparisDetaylari` tablosunda `SatirBrutTutar`, `IndirimTutari`, `SatirNetTutar`, `KDVTutari` ve `SatirToplami` kolonları taban kolonlar cinsinden `PERSISTED NOT NULL` olarak tanımlanmıştır. CPU yükü azaltılmış ve `Msg 1759` hatası önlenmiştir.
5. **Snapshot Fiyat İzolasyonu:** Sipariş verildiği andaki liste fiyatı ve müşteri indirim oranı satıra snapshot olarak kilitlenir. Ürünün gelecekteki fiyat değişiklikleri geçmiş siparişleri etkilemez.
6. **Anti-Fanout Raporlama:** Analitik raporda ödeme, kargo ve iade tabloları sipariş düzeyinde ön-toplanarak birleştirilmiş; Kartezyen çarpım (satır katlanması) ve tutar şişmesi engellenmiştir.

---

## 4. Test Paketi ve Doğrulama Kılavuzu

Proje kapsamında geliştirilen bağımsız test süitleri ile veritabanının tüm işlevleri otomatik olarak doğrulanabilir:

```bash
# 1. Şema ve Kısıt Assertions (13 Test)
sqlcmd -S localhost -d SatisStokDB -U sa -P 'Parolaniz!' -I -i tests/00_schema_assertions.sql

# 2. Tohum Veri ve Stok-Defter Mutabakatı (8 Test)
sqlcmd -S localhost -d SatisStokDB -U sa -P 'Parolaniz!' -I -i tests/01_seed_assertions.sql

# 3. Sipariş Saklı Yordamı ve All-or-Nothing Rollback (12 Test)
sqlcmd -S localhost -d SatisStokDB -U sa -P 'Parolaniz!' -I -i tests/02_order_procedure_tests.sql

# 4. Fiyat Değişim Tetikleyicisi (8 Test)
sqlcmd -S localhost -d SatisStokDB -U sa -P 'Parolaniz!' -I -i tests/03_price_trigger_tests.sql

# 5. İade ve Stok Tetikleyicisi (16 Test)
sqlcmd -S localhost -d SatisStokDB -U sa -P 'Parolaniz!' -I -i tests/04_return_trigger_tests.sql

# 6. Analitik Raporlama Bağımsız Kontrol Mutabakatı (9 Test)
sqlcmd -S localhost -d SatisStokDB -U sa -P 'Parolaniz!' -I -i tests/05_reporting_reconciliation.sql
```

> **Eşzamanlılık Testleri (2 Oturum):** Gerçek iki eşzamanlı SSMS oturumu ile oversell ve yarış senaryolarını test etmek için [tests/tr/06_concurrency_test_instructions.md](tests/tr/06_concurrency_test_instructions.md) dosyasındaki adımları izleyebilirsiniz.

---

## 5. Proje Dokümantasyon Rehberi

- **[docs/tr/TASK_GEREKSINIMLERI_VE_SONUCLAR.md](docs/tr/TASK_GEREKSINIMLERI_VE_SONUCLAR.md):** Tüm şartname maddelerinin sorguları, mevcut tohum veritabanında dönen gerçek sonuç tabloları ve açıklamaları.
- **[docs/tr/GEREKSINIMLER_VE_KULLANIM_KILAVUZU.md](docs/tr/GEREKSINIMLER_VE_KULLANIM_KILAVUZU.md):** Sistem bileşenlerinin entegrasyonu, parametreleri, beklenen ve mevcutta dönen verileri ve çıktı analizleri.
- **[docs/tr/README.md](docs/tr/README.md):** Türkçe dokümantasyon seti ana dizini ve rehberi.
- **[docs/tr/DATA_DICTIONARY.md](docs/tr/DATA_DICTIONARY.md):** 20 tablonun kolon kolon veri sözlüğü, veri tipleri, kısıtları ve sözleşmeleri.
- **[docs/tr/DECISIONS.md](docs/tr/DECISIONS.md):** D01-D20 mimari karar kayıtları (ADR).
- **[docs/tr/PERFORMANCE_NOTES.md](docs/tr/PERFORMANCE_NOTES.md):** İndeksleme gerekçeleri, execution plan analizi, sargability ve bellek optimizasyonu.
- **[docs/tr/WORKFLOW.md](docs/tr/WORKFLOW.md):** Tamamlanan tüm fazların ve bağımsız denetim onaylarının canlı takip çizelgesi.
- **[tests/tr/06_concurrency_test_instructions.md](tests/tr/06_concurrency_test_instructions.md):** İki oturumlu eşzamanlılık ve oversell test protokolü.
