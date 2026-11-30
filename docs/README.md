# Documentation Guide & Architecture Catalog
## Sales and Inventory Management Database System (Microsoft SQL Server 2019+)

> **Turkish Version / Türkçe Versiyon:** [Dokümantasyon Rehberi (README_TR.md)](README_TR.md)

This directory contains the complete technical specifications, architectural decision records (ADRs), data dictionary, test strategy, and operational usage guides. To ensure immediate clarity on GitHub, documentation is organized into dedicated **English (`en/`)** and **Turkish (`tr/`)** folders:

- 🇬🇧 **[English Documentation Folder (docs/en/)](en/README.md)**: Full technical specifications, data dictionary, and operational guides.
- 🇹🇷 **[Türkçe Dokümantasyon Klasörü (docs/tr/)](tr/README.md)**: Tüm teknik spesifikasyonlar, veri sözlüğü ve kullanım rehberi.

---

## 🇬🇧 English Documentation Suite (`docs/en/`)

| Document | Purpose |
|---|---|
| **[docs/en/LIVE_TEST_AND_VERIFICATION_GUIDE.md](en/LIVE_TEST_AND_VERIFICATION_GUIDE.md)** | **Live Test & Verification Guide:** Ready-to-execute copy-paste scripts for `sp_SiparisOlustur`, triggers, and analytical reports with dynamic entity binding. |
| **[docs/en/TASK_REQUIREMENTS_AND_RESULTS.md](en/TASK_REQUIREMENTS_AND_RESULTS.md)** | **Task Requirements & Results:** Item-by-item breakdown of specifications, executable SQL queries, actual returned live data tables, and analysis. |
| **[docs/en/REQUIREMENTS_AND_USAGE_GUIDE.md](en/REQUIREMENTS_AND_USAGE_GUIDE.md)** | **Usage Guide:** Full requirement breakdown, verification queries, parameter examples, expected vs. live returned outputs, and business logic analysis. |
| **[docs/en/VSCODE_MSSQL_GUIDE.md](en/VSCODE_MSSQL_GUIDE.md)** | **VS Code Setup & Execution Guide:** SQL Server setup on macOS (Docker) and Windows, VS Code mssql extension configuration, and step-by-step query execution manual. |
| **[docs/en/DATA_DICTIONARY.md](en/DATA_DICTIONARY.md)** | **Data Dictionary:** Complete specifications for all 20 tables: column types, PK/FK relationships, CHECK constraints, 5 PERSISTED computed columns, and indexes. |
| **[docs/en/DECISIONS.md](en/DECISIONS.md)** | **Architectural Decisions (D01–D20):** Frozen design decisions covering currency, ledger reconciliation, deterministic locking order, return rules, and revenue formulation. |
| **[docs/en/PERFORMANCE_NOTES.md](en/PERFORMANCE_NOTES.md)** | **Performance & Execution Plan:** Sargability analysis, covering range index seek designs, anti-fanout memory optimization, and query execution plan reviews. |
| **[docs/en/REQUIREMENTS_TRACEABILITY.md](en/REQUIREMENTS_TRACEABILITY.md)** | **Requirements Traceability:** Complete matrix mapping R01–R25 functional requirements to implementation scripts and test suites. |
| **[docs/en/TEST_STRATEGY.md](en/TEST_STRATEGY.md)** | **Test Strategy:** Automated verification suite architecture, assertions, reporting reconciliation, and two-session concurrency testing protocols. |
| **[docs/en/ACCEPTANCE_CRITERIA.md](en/ACCEPTANCE_CRITERIA.md)** | **Acceptance Criteria:** Fully completed and validated definition of done evidence ([x] 100%). |
| **[docs/en/DELIVERY_CHECKLIST.md](en/DELIVERY_CHECKLIST.md)** | **Delivery Checklist:** Independent audit sign-offs and production readiness verifications for all deliverables. |
| **[docs/en/WORKFLOW.md](en/WORKFLOW.md)** | **Workflow Log:** Chronological phase log tracking revisions, independent validations, and completion gates from Phase 0 to Phase 6. |
| **[docs/en/ARCHITECTURE.md](en/ARCHITECTURE.md)** | **Database Architecture:** Layered data integrity model (Declarative Constraints -> Procedural Concurrency -> Set-based Triggers -> Reconciliation). |
| **[docs/en/PROJECT_OVERVIEW.md](en/PROJECT_OVERVIEW.md)** | **Project Overview:** Multi-warehouse distribution business domain context and enterprise relational modeling objectives. |

---

## 🇹🇷 Türkçe Dokümantasyon Dizini (`docs/tr/`)

| Doküman | Açıklama |
|---|---|
| **[docs/tr/CANLI_TEST_VE_DOGRULAMA_KILAVUZU.md](tr/CANLI_TEST_VE_DOGRULAMA_KILAVUZU.md)** | **Canlı Test & Doğrulama Kılavuzu:** `sp_SiparisOlustur`, tetikleyiciler ve analitik rapor için kopyala-yapıştır çalıştırılabilir hazır test sorguları ve hata senaryoları. |
| **[docs/tr/TASK_GEREKSINIMLERI_VE_SONUCLAR.md](tr/TASK_GEREKSINIMLERI_VE_SONUCLAR.md)** | **Şartname & Canlı Sonuçlar:** Her bir görev maddesinin sorgusu, 220 siparişlik tohum veritabanında dönen gerçek sonuç tabloları ve açıklamaları. |
| **[docs/tr/GEREKSINIMLER_VE_KULLANIM_KILAVUZU.md](tr/GEREKSINIMLER_VE_KULLANIM_KILAVUZU.md)** | **Kullanım Kılavuzu:** Sistem bileşenlerinin entegrasyonu, prosedür parametreleri, tetikleyici davranışları ve analitik rapor çıktı analizleri. |
| **[docs/tr/VSCODE_MSSQL_KILAVUZU.md](tr/VSCODE_MSSQL_KILAVUZU.md)** | **VS Code Kurulum & Çalıştırma Rehberi:** macOS (Docker) ve Windows ortamlarında SQL Server kurulumu, VS Code mssql eklentisi yapılandırması ve adım adım kod yürütme kılavuzu. |
| **[docs/tr/DATA_DICTIONARY.md](tr/DATA_DICTIONARY.md)** | **Veri Sözlüğü:** 20 tablonun kolonları, veri tipleri, PK/FK ilişkileri, CHECK kuralları, 5 adet PERSISTED hesaplanan kolon ve indeks tanımları. |
| **[docs/tr/DECISIONS.md](tr/DECISIONS.md)** | **Mimari Kararlar (D01–D20):** Para birimi, stok defteri mutabakatı, eşzamanlı kilit sıralaması, iade kuralları ve ciro formülasyonu kararları. |
| **[docs/tr/PERFORMANCE_NOTES.md](tr/PERFORMANCE_NOTES.md)** | **Performans & İndeks Analizi:** Sargability, covering range seek indeksleri, anti-fanout bellek optimizasyonu ve execution plan incelemeleri. |
| **[docs/tr/REQUIREMENTS_TRACEABILITY.md](tr/REQUIREMENTS_TRACEABILITY.md)** | **Gereksinim İzlenebilirlik Matrisi:** R01–R25 şartname gereksinimlerinin kod ve test karşılıkları. |
| **[docs/tr/TEST_STRATEGY.md](tr/TEST_STRATEGY.md)** | **Test Mimarisi & Stratejisi:** Şema iddiaları, tohum mutabakatı, saklı yordam testleri, tetikleyici yaşam döngüsü ve eşzamanlılık test protokolü. |
| **[docs/tr/ACCEPTANCE_CRITERIA.md](tr/ACCEPTANCE_CRITERIA.md)** | **Kabul Kriterleri:** Tamamı doğrulanmış kabul kriterleri listesi ([x] %100). |
| **[docs/tr/DELIVERY_CHECKLIST.md](tr/DELIVERY_CHECKLIST.md)** | **Teslimat Kontrol Listesi:** Teslim edilen tüm dosyaların bağımsız denetim onayları ve doğrulama durumları. |
| **[docs/tr/WORKFLOW.md](tr/WORKFLOW.md)** | **İş Akışı ve Fazlar:** Faz 0'dan Faz 6'ya kadar yürütülen süreçlerin, revizyonların ve onayların günlüğü. |
| **[docs/tr/ARCHITECTURE.md](tr/ARCHITECTURE.md)** | **Veritabanı Mimarisi:** Katmanlı veri bütünlüğü (Kısıtlar -> Eşzamanlılık -> Tetikleyiciler -> Mutabakat). |
| **[docs/tr/PROJECT_OVERVIEW.md](tr/PROJECT_OVERVIEW.md)** | **Proje Genel Bakış:** Çok depolu dağıtım işletmesinin etki alanı sınırları ve kurumsal modelleme hedefleri. |
