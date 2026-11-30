# SQL Üretim Kodları & Dağıtım Sırası
## SQL Production Scripts & Deployment Guide (Türkçe)

Bu dizin, **Satış ve Stok Yönetimi Veritabanı Sistemi (Microsoft SQL Server 2019+)** projesinin üretime hazır 5 temel T-SQL betiğini içerir.

Tüm betikler **idempotent (tekrar çalıştırılabilir)** olarak tasarlanmış, tam ANSI uyumluluğu (`SET ANSI_NULLS ON`, `SET QUOTED_IDENTIFIER ON`) sağlanmış ve bağımsız test suitleri ile doğrulanmıştır.

> **İngilizce Versiyon / English Version:** [SQL Deployment Guide (English)](../en/README.md)

---

## 🚀 Dağıtım Sırası (Execution Order)

Bettiklerin aşağıdaki sıralamaya tam uyularak çalıştırılması gerekmektedir:

```
01_schema.sql ──► 02_data.sql ──► 03_sp.sql ──► 04_triggers.sql ──► 05_query.sql
```

| No | Dosya Adı | Açıklama | Sözleşmeler | İlgili Test |
|---|---|---|---|---|
| **01** | **[01_schema.sql](01_schema.sql)** | Sequence, TVP türü, 20 ilişkisel tablo, 28 FK (`NO ACTION`), 28 UQ, CHECK kısıtları, 5 adet PERSISTED NOT NULL kolon ve örtücü indeksler. | [DECISIONS.md](../../docs/tr/DECISIONS.md) (D01–D05), [DATA_DICTIONARY.md](../../docs/tr/DATA_DICTIONARY.md) | `../../tests/tr/00_schema_assertions.sql` |
| **02** | **[02_data.sql](02_data.sql)** | 20 tablonun tamamı için deterministik tohum veriler, 220 adet sipariş (210 aktif, 10 iptal; 12 aya yayılmış) ve %100 stok-defter mutabakatı. | [DECISIONS.md](../../docs/tr/DECISIONS.md) (D07, D16, D20) | `../../tests/tr/01_seed_assertions.sql` |
| **03** | **[03_sp.sql](03_sp.sql)** | `dbo.sp_SiparisOlustur` saklı yordamı. TVP girişi, TOCTOU yarış durumu koruması, `UPDLOCK, HOLDLOCK` deterministik stok kilitleme (`UrunID ASC`) ve atomik rollback (`THROW 50010`). | [DECISIONS.md](../../docs/tr/DECISIONS.md) (D01–D09, D20) | `../../tests/tr/02_order_procedure_tests.sql`, `../../tests/tr/06_concurrency_test_instructions.md` |
| **04** | **[04_triggers.sql](04_triggers.sql)** | `dbo.trg_Urunler_FiyatDegisim` (set-based fiyat audit logu) ve `dbo.trg_Iadeler_StokIade` (terminal durum koruması, RCSI-safe 2 ifadeli kilit deseni ve stok iadesi). | [DECISIONS.md](../../docs/tr/DECISIONS.md) (D06, D08–D12) | `../../tests/tr/03_price_trigger_tests.sql`, `../../tests/tr/04_return_trigger_tests.sql` |
| **05** | **[05_query.sql](05_query.sql)** | Tek bir `WITH ... SELECT ... UNION ALL` ifadesi altında 31 kolonluk kanonik analitik rapor sorgusu (Recursive kategori ağacı, kesintisiz 12 ay, LAG MoM %, Top ürünler ve Top 3 çalışan). | [DECISIONS.md](../../docs/tr/DECISIONS.md) (D13–D20) | `../../tests/tr/05_reporting_reconciliation.sql` |

---

## 🛡️ Temel Tasarım Kuralları
1. **Sıfır Kirli Okuma (Zero Dirty Read Invariant):** Hiçbir betikte `NOLOCK` veya `READ UNCOMMITTED` kullanılmamıştır; tüm okumalar ACID ilkelerine ve RCSI / Snapshot uyumluluğuna dayanır.
2. **Deterministik Deadlock Koruması:** Saklı yordam ve tetikleyicilerde satırlar her zaman birincil anahtar sırasında (`UrunID ASC`, `SiparisDetayID ASC`) kilitlenir.
3. **Kuruş Mutabakatı:** Başlık toplamları satır toplamlarıyla (`Siparisler = SUM(SiparisDetaylari)`), anlık stoklar defter hareketleriyle (`Stoklar = SUM(StokHareketleri)`) her an tam eşittir.
