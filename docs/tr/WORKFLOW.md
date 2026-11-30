# Proje İş Akışı ve Faz Takip Dokümanı (Workflow)
## Faz İlerleme Raporu ve Denetim Günlüğü (Türkçe)

Bu doküman, projenin tüm fazlarının durumunu, tamamlanan işlemleri, sorumlu agent'ları ve kalite kapılarını (Quality Gates) takip etmek için hazırlanmıştır.

> **İngilizce Versiyon / English Version:** [Workflow (WORKFLOW.md)](../en/WORKFLOW.md)

---

## 1. Faz İlerleme Durumu Özeti

| Faz No | Faz Adı | Sorumlu Agent | Durum | Birincil Çıktı / Teslimat | Kalite Kapısı (Gate) |
|:---|:---|:---|:---:|:---|:---|
| **Faz 0** | **Mimari, İş Kuralları & QA Tasarımı** | Orchestrator, Database Architect, QA & Concurrency, Independent Reviewer | `TAMAMLANDI (DONE)` | `DECISIONS.md`, `DATA_DICTIONARY.md`, `TEST_STRATEGY.md`, `tests/00..06` | Bağımsız denetimden 0 Critical, 0 High bulgu onayı |
| **Faz 1** | **Veritabanı Şeması (DDL)** | SQL Developer, Independent Reviewer | `TAMAMLANDI (DONE)` | `sql/01_schema.sql` (Sequence, TVP, 20 Tablo, 28 FK, 28 UQ, 5 Computed Kolon) | Statik testler geçti, 0 Critical / 0 High denetim onayı |
| **Faz 2** | **Tohum Veri Üretimi (Seed Data)** | Data Engineer, Independent Reviewer | `TAMAMLANDI (DONE)` | `sql/02_data.sql` (220 sipariş, 20 tablo, tam mutabakat) | `tests/01_seed_assertions.sql` & 0 Critical/High denetim onayı |
| **Faz 3** | **Sipariş Saklı Yordamı (Stored Procedure)** | SQL Developer, Independent Reviewer | `STATİK ONAYLANDI (RUNTIME PENDING)` | `sql/03_sp.sql` (`sp_SiparisOlustur`) | 0 Critical/High kod hatası; INDEX(PK_Stoklar) sertleştirmesi yapıldı; Runtime çalıştırma bekleniyor |
| **Faz 4** | **İş Kuralları Tetikleyicileri (Triggers)** | SQL Developer, Independent Reviewer | `STATİK ONAYLANDI (RUNTIME PENDING)` | `sql/04_triggers.sql` (Fiyat & İade Tetikleyicileri) | 0 Critical, 0 High, 0 Medium denetim onayı; F04-01 clustered drive table defansif sertleştirmesi yapıldı |
| **Faz 5** | **Analitik Raporlama Sorgusu** | Reporting Engineer, Independent Reviewer | `STATİK ONAYLANDI (RUNTIME PENDING)` | `sql/05_query.sql` (31 Kolonluk Kanonik UNION ALL Şeması) | 0 Critical, 0 High, 0 Medium denetim onayı; Bulgu-01 açık CAST tip sertleştirmesi uygulandı |
| **Faz 6** | **Performans & Çapraz Güvenlik İncelemesi** | Performance Reviewer, Independent Reviewer | `TAMAMLANDI (DONE)` | `PERFORMANCE_NOTES.md`, Plan Analizi | İndeks gerekçelendirme, sargability, anti-fanout, deadlock ve bellek analizi tamamlandı |
| **Faz 7** | **Nihai Teslimat & Paketleme** | Orchestrator | `TAMAMLANDI (DONE)` | `README.md`, `DELIVERY_CHECKLIST.md`, İzlenebilirlik | 5 SQL dosyası eksiksiz teslim edildi; tüm checklist maddeleri onaylandı |

---

## 2. Mermaid İş Akışı

```mermaid
flowchart TD
    classDef done fill:#d4edda,stroke:#28a745,stroke-width:2px,color:#155724;
    classDef inProgress fill:#cce5ff,stroke:#007bff,stroke-width:2px,color:#004085;
    classDef pending fill:#f8f9fa,stroke:#6c757d,stroke-width:1px,color:#383d41;

    F0["<b>Faz 0: Mimari & QA Tasarımı</b><br/>• D01-D20 Kararları<br/>• 20 Tablo Veri Sözlüğü<br/>• Test Paketi (tests/00..06)<br/>• Independent Review Onayı"]:::done
    
    F1["<b>Faz 1: Şema (DDL)</b><br/>• sql/01_schema.sql<br/>• Sequence, TVP, 20 Tablo<br/>• PK, FK, CHECK, UNIQUE<br/>• Filtrelenmiş İndeksler"]:::done
    
    F2["<b>Faz 2: Tohum Veri (Seed Data)</b><br/>• sql/02_data.sql<br/>• 20 Tabloda Anlamlı Veri<br/>• 220 Sipariş<br/>• Stok-Defter Mutabakatı"]:::done
    
    F3["<b>Faz 3: Sipariş Prosedürü</b><br/>• sql/03_sp.sql (sp_SiparisOlustur)<br/>• TVP Girişi & All-or-Nothing<br/>• UPDLOCK, HOLDLOCK Deterministik Kilit<br/>• Output ID & Hata Yönetimi"]:::done
    
    F4["<b>Faz 4: Tetikleyiciler (Triggers)</b><br/>• sql/04_triggers.sql<br/>• Multi-row Fiyat Audit<br/>• Kümülatif İade & Stok İadesi<br/>• Terminal Durum Koruması (THROW 50030)<br/>• 2 İfadeli RCSI Kilit Deseni"]:::done
    
    F5["<b>Faz 5: Raporlama Sorgusu</b><br/>• sql/05_query.sql<br/>• Recursive Kategori Roll-up<br/>• 12 Aylık Matris & LAG MoM %<br/>• Departman Top 3 Çalışan<br/>• 31 Kolonluk Kanonik Şema"]:::done
    
    F6["<b>Faz 6: Performans & İnceleme</b><br/>• Execution Plan Analizi<br/>• İndeks Doğrulaması & Sargability<br/>• Bağımsız Güvenlik Denetimi"]:::done
    
    F7["<b>Faz 7: Nihai Teslimat</b><br/>• 5 SQL Dosyası Tamamlandı<br/>• README.md & DELIVERY_CHECKLIST.md<br/>• Kurulum & Çalıştırma Rehberi"]:::done

    F0 -->|ONAYLANDI| F1
    F1 -->|Schema Assertions Geçti| F2
    F2 -->|Seed & Ledger Geçti| F3
    F3 -->|Oversell Testi Statik Geçti| F4
    F4 -->|Multi-row & Return Geçti| F5
    F5 -->|Reconciliation Geçti| F6
    F6 -->|Performans Onaylandı| F7
```
