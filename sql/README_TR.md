# SQL Üretim Kodları & Dağıtım Sırası
## Satış ve Stok Yönetimi Veritabanı Sistemi (Microsoft SQL Server 2019+)

> **İngilizce Versiyon / English Version:** [SQL Deployment Guide (README.md)](README.md)

Bu dizin, projenin üretime hazır 5 temel T-SQL betiğini içerir. Kodlar, açıklama satırları açısından **Türkçe (`sql/tr/`)** ve **İngilizce (`sql/en/`)** bağımsız klasörler halinde yapılandırılmıştır:

- 🇹🇷 **[Türkçe Açıklamalı SQL Kodları (sql/tr/)](tr/README.md)**: Her adımın detaylı Türkçe yorum satırlarını içeren üretim betikleri.
- 🇬🇧 **[English Commented SQL Scripts (sql/en/)](en/README.md)**: Production scripts with comprehensive English comments and architecture notes.

---

## 🚀 Dağıtım Sırası (Execution Order)

Bettiklerin aşağıdaki sıralamaya tam uyularak çalıştırılması gerekmektedir:

| Sıra | Dosya (Türkçe) | Dosya (İngilizce) | Açıklama |
|:---:|---|---|---|
| **1** | [`sql/tr/01_schema.sql`](tr/01_schema.sql) | [`sql/en/01_schema.sql`](en/01_schema.sql) | 20 Tablo, TVP Tipi, Sequence, PK, 28 FK, CHECK, DEFAULT, UNIQUE ve İndeksler. |
| **2** | [`sql/tr/02_data.sql`](tr/02_data.sql) | [`sql/en/02_data.sql`](en/02_data.sql) | 20 tabloda tutarlı veri, 220 sipariş, %100 stok-defter mutabakatı. |
| **3** | [`sql/tr/03_sp.sql`](tr/03_sp.sql) | [`sql/en/03_sp.sql`](en/03_sp.sql) | `dbo.sp_SiparisOlustur`: TVP, sıralı kilit, TOCTOU ve all-or-nothing rollback. |
| **4** | [`sql/tr/04_triggers.sql`](tr/04_triggers.sql) | [`sql/en/04_triggers.sql`](en/04_triggers.sql) | `trg_Urunler_FiyatDegisim` ve `trg_Iadeler_StokIade` tetikleyicileri. |
| **5** | [`sql/tr/05_query.sql`](tr/05_query.sql) | [`sql/en/05_query.sql`](en/05_query.sql) | Tek ifadeli 31 kolonluk kanonik analitik rapor sorgusu. |
