# Doğrulama Paketi & Test Kılavuzu (tests/)
## Verification Suite & Concurrency Test Instructions (Türkçe)

Satış ve Stok Yönetimi Veritabanı Sistemi (**Microsoft SQL Server 2019+**, uyumluluk seviyesi `150+`) için tekrarlanabilir T-SQL doğrulama betikleri ve eşzamanlılık test talimatları.

> **Kritik Kurallar**
> - Yalnızca bir **test veritabanı** üzerinde çalıştırınız.
> - Doğrulama betiklerini çalıştırmadan önce `sql/01_schema.sql` .. `sql/05_query.sql` dosyalarının kurulu olduğundan emin olunuz.
> - **Eşzamanlılık testleri kesinlikle iki bağımsız SQL Server oturumu ile yapılmalıdır.** Ardışık tek oturumlu bir betik asla yarış koşulu güvenliğinin kanıtı sayılamaz.

> **İngilizce Versiyon / English Version:** [Testing Guide (README.md)](README.md)

Test dokümantasyonu **Türkçe (`tests/tr/`)** ve **İngilizce (`tests/en/`)** bağımsız klasörler halinde yapılandırılmıştır:
- 🇹🇷 **[Türkçe Test Dokümantasyonu (tests/tr/)](tr/README.md)**: Test çalıştırma rehberi ve iki oturumlu eşzamanlılık talimatları.
- 🇬🇧 **[English Testing Guide (tests/en/)](en/README.md)**: Automated suite inventory and two-session concurrency walkthroughs.

---

## 1. Test Envanteri

| Dosya | Faz / Hedef | Çalışma Şekli | Yan Etki / İzolasyon |
|---|---|---|---|
| `00_schema_assertions.sql` | `sql/01_schema.sql` (Şema, 20 tablo, 28 FK, tipler, indeksler, döngüler) | Tek oturum | Yan etkisiz; `T00.13` sondajları daima `ROLLBACK` yapar. |
| `01_seed_assertions.sql` | `sql/02_data.sql` (Satır sayıları, 220 sipariş, stok-defter mutabakatı) | Tek oturum | %100 Salt-okunur (`#TestResults`, `#SeedRowCounts`). |
| `02_order_procedure_tests.sql` | `sql/03_sp.sql` (`dbo.SiparisKalemType`, `dbo.sp_SiparisOlustur`) | Tek oturum | İzole `QA02_*` verileri test başında ve sonunda temizlenir. |
| `03_price_trigger_tests.sql` | `sql/04_triggers.sql` (`dbo.trg_Urunler_FiyatDegisim`) | Tek oturum | İzole `QA03_*` verileri test başında ve sonunda temizlenir. |
| `04_return_trigger_tests.sql` | `sql/04_triggers.sql` (`dbo.trg_Iadeler_StokIade`) | Tek oturum | `03_sp.sql` + `04_triggers.sql` gerektirir; `QA04_*` temizlenir. |
| `05_reporting_reconciliation.sql` | `sql/05_query.sql` (Kontrol toplamları ve uç senaryo mutabakatı) | Tek oturum | Bölüm A salt-okunur; Bölüm B (`T05.08`) daima `ROLLBACK` yapar. |
| [`tests/tr/06_concurrency_test_instructions.md`](tr/06_concurrency_test_instructions.md) | `sp_SiparisOlustur` ve `trg_Iadeler_StokIade` yarış testleri | **İki+ oturum** (`Oturum A`, `Oturum B`, `Oturum C`) | İzole `QA06_*` verileri ile özel Kurulum & Temizlik adımları. |

---

## 2. Tavsiye Edilen Çalıştırma Sırası

### Faz Bazında Aşamalı Doğrulama:
1. `sql/01_schema.sql` çalıştır -> `tests/00_schema_assertions.sql` ile doğrula.
2. `sql/02_data.sql` çalıştır -> `tests/01_seed_assertions.sql` ile doğrula.
3. `sql/03_sp.sql` çalıştır -> `tests/02_order_procedure_tests.sql` ile doğrula.
4. `sql/04_triggers.sql` çalıştır -> `tests/03_price_trigger_tests.sql` ve `tests/04_return_trigger_tests.sql` ile doğrula.
5. `sql/05_query.sql` ve `tests/05_reporting_reconciliation.sql` çalıştır -> kontrol toplamlarını rapor çıktılarıyla karşılaştır.
6. `tests/06_concurrency_test_instructions.md` dosyasındaki senaryoları **iki bağımsız oturum** ile yürüt.

### Otomatik Toplu Çalıştırma:
Tüm testleri tek seferde çalıştırmak için terminalden runner betiğini çalıştırabilirsiniz:
```bash
./tests/run_all_tests.sh
```
