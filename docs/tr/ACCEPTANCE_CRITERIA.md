# Kabul Kriterleri / Tamamlanma Tanımı (Definition of Done)

Aşağıdaki tüm kriterler eksiksiz olarak uygulanmış, bağımsız denetimden geçmiş ve Microsoft SQL Server 2019+ (Uyumluluk Seviyesi 150+) üzerinde otomatik test paketleri ile %100 doğrulanmıştır.

> **İngilizce Versiyon / English Version:** [Acceptance Criteria (ACCEPTANCE_CRITERIA.md)](../en/ACCEPTANCE_CRITERIA.md)

---

## Şema (`sql/01_schema.sql`)
- [x] İstenen 20 iş tablosunun tamamı mevcuttur.
- [x] Her tablonun birincil anahtarı (Clustered PK) tanımlıdır.
- [x] Tüm ilişkiler uygun yabancı anahtarlara (28 FK, `ON DELETE/UPDATE NO ACTION`) sahiptir.
- [x] CHECK, DEFAULT ve UNIQUE kısıtları belgelenmiş ve uygulanmıştır.
- [x] Kategori ve çalışan öz-referansları geçerlidir; kendine ebeveynlik/kendine yöneticilik yasaklanmıştır (`CHECK`).
- [x] Kategori döngü önleme kuralı şema kısıtı ve `OPTION (MAXRECURSION 100)` ile korunmuştur.
- [x] Depo ve ürün bazında stok tekilliği `(DepoID, UrunID)` ve negatif olmayan bakiye (`Miktar >= 0.00`) zorunludur.
- [x] Örtücü ve filtrelenmiş indeksler `PERFORMANCE_NOTES.md` gerekçeleriyle oluşturulmuştur.

## Tohum Veri (`sql/02_data.sql`)
- [x] Her tabloda anlamlı ve ilişkisel olarak geçerli test verisi bulunur.
- [x] En az 200 sipariş koşuluna karşılık **tam 220 sipariş** (210 aktif, 10 iptal) mevcuttur.
- [x] Tüm yabancı anahtar ilişkileri doğal iş kodlarına göre dinamik olarak çözülür.
- [x] Veriler birden fazla ayı, şehri, depoyu, kategoriyi ve departmanı kapsar.
- [x] Kısmi ödemeler, ödenmemiş siparişler, kargolanmış/kargolanmamış durumlar ve iadeler mevcuttur.
- [x] Deterministik veri üretimi; %100 stok-defter mutabakatı (`Stoklar = SUM(Miktar * Yon)`).

## Sipariş Saklı Yordamı (`sql/03_sp.sql`)
- [x] Müşteri, adres, depo, çalışan ve Table-Valued Parameter (`dbo.SiparisKalemType`) kabul eder.
- [x] Teslimat adresinin siparişi veren müşteriye ait olduğunu doğrular.
- [x] Pozitif miktarları denetler ve yinelenen ürün satırlarını `UrunID ASC` sırasında toplar.
- [x] Siparişi kaydetmeden önce depodaki stokları `UPDLOCK, HOLDLOCK, INDEX(PK_Stoklar)` ile kilitler.
- [x] Yetersiz stok durumunda eksik ürünlerin tamamını açıklayıcı hata mesajıyla fırlatır (`THROW 50010`).
- [x] Güncel birim fiyatı ve müşteri indirim oranını snapshot olarak satırlara kilitler.
- [x] Sipariş başlığını ve detay satırlarını tek transaction içinde atomik oluşturur.
- [x] Stok bakiyesini düşer ve çift kayıtlı deftere `CIKIS` (`Yon = -1`) hareketi yazar.
- [x] Üretilen SiparisID'yi `@SiparisID OUTPUT` parametresiyle döner.
- [x] TRY/CATCH ile hata yönetimi ve ROLLBACK (hata anında 0 yan etki).
- [x] Eşzamanlı siparişlerde negatif stok ve döngüsel kilitlenme (deadlock) matematiksel olarak önlenmiştir.

## Tetikleyiciler (`sql/04_triggers.sql`)
- [x] Fiyat tetikleyicisi çok satırlı güncelleştirmeleri küme bazlı (set-based) işler.
- [x] Fiyatı değişmeyen satırları denetim tablosuna eklemez (no-op skipping).
- [x] Fiyat denetim izi eski fiyatı, yeni fiyatı, UTC+3 zamanını ve kullanıcıyı (`SUSER_SNAME()`) kaydeder.
- [x] İade tetikleyicisi çok satırlı ekleme ve güncellemeleri güvenle işler.
- [x] Kümülatif iade miktarının satılan miktarı aşmasını engeller (`THROW 50020`).
- [x] Geçerli iadelerde ilgili deponun stoğunu artırır ve deftere `IADE` (`Yon = 1`) hareketi yazar.
- [x] Hatalı iade işlemlerinde transaction geri alınır; terminal durumdaki kayıtlar değiştirilemez (`THROW 50030`).

## Analitik Raporlama Sorgusu (`sql/05_query.sql`)
- [x] Kesintisiz 12 takvim ayını kapsar `[WinStart, WinEnd)`.
- [x] Çıktı seviyesi: Ana Kategori × Şehir × Ay (`1_KATEGORI_SEHIR_AY`).
- [x] Brüt ciro, onaylı iadeler düşülmüş net ciro, tekil müşteri sayısı ve ortalama sepet tutarı tam doğrudur.
- [x] Önceki aya göre net ciro değişim yüzdesi `LAG()` ile hesaplanır; sıfıra bölme güvenle yönetilir.
- [x] Her ana kategoride en çok satan 1 numaralı ürün `ROW_NUMBER() = 1` ile bulunur.
- [x] Ödenmemiş ve kargolanmamış siparişler kategoriye oransal dağıtılarak ayrı kolonlarda gösterilir.
- [x] Alt kategoriler recursive CTE (`CatHierarchy`) ile kök ana kategoriye toplanır.
- [x] Departman bazında satış cirosuna göre ilk 3 çalışan ve yöneticisi listelenir (`2_DEPARTMAN_TOP3_CALISAN`).
- [x] Anti-fanout tasarımı sayesinde tutar ve adet şişmesi (metrik enflasyonu) kesin olarak engellenmiştir.

## Teslimat & Kalite
- [x] Tüm betikler SQL Server 2019+ üzerinde belgelenen sırayla (`01` -> `02` -> `03` -> `04` -> `05`) çalışır.
- [x] README kurulum, mimari kararlar, çalıştırma sırası ve doğrulama adımlarını eksiksiz belgeler.
- [x] İzlenebilirlik matrisi (`REQUIREMENTS_TRACEABILITY.md`) tüm testlerle eşlenmiştir.
- [x] 20 mimari karar `DECISIONS.md` dosyasında dondurulmuş ve onaylanmıştır.
