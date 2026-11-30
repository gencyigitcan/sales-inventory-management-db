# Veritabanı Mimarisi (Database Architecture)
## Katmanlı Veri Bütünlüğü, Eşzamanlılık ve İşlem Sınırları

**Proje:** Satış ve Stok Yönetimi Veritabanı Sistemi  
**Veritabanı Motoru:** Microsoft SQL Server 2019+  

> **İngilizce Versiyon / English Version:** [Database Architecture (ARCHITECTURE.md)](../en/ARCHITECTURE.md)

---

## 1. Veritabanı Şemaları (Schemas)
Tüm veritabanı nesneleri için varsayılan olarak `dbo` şeması kullanılır. Gereksiz soyutlamalardan kaçınılmış, tüm nesneler kurumsal adlandırma standartlarına uygun şekilde tanımlanmıştır.

---

## 2. Veri Bütünlüğü Katmanları (Data Integrity Layers)
Sistemde veri bütünlüğü tek bir noktaya bırakılmamış, 5 seviyeli savunma mimarisiyle güvenceye alınmıştır:
1. **Bildirimsel Kısıtlar (Declarative Constraints):** PK, FK (`NO ACTION`), UNIQUE, CHECK ve DEFAULT değerleri.
2. **İşlemsel İş Mantığı (Transactional Business Logic):** `dbo.sp_SiparisOlustur` saklı yordamı ile atomik sipariş girişi ve deterministik kilit yönetimi.
3. **Küme Bazlı Tetikleyici Mantığı (Set-based Triggers):** Fiyat denetim izi (`trg_Urunler_FiyatDegisim`) ve iade stok restorasyonu (`trg_Iadeler_StokIade`).
4. **Tekrarlanabilir Test Suitleri:** Pozitif, negatif, çok satırlı ve eşzamanlı yarış testleri (`tests/`).
5. **Mutabakat Sorguları:** Stok defteri (`StokHareketleri`) ile anlık bakiye (`Stoklar`) arasında %100 kuruş mutabakatı.

---

## 3. İşlem ve Kilitleme Tasarımı (Transaction & Locking)
Sipariş prosedürü iki eşzamanlı oturumun aynı stok bakiyesini tüketmesini (oversell / negatif stok) ve karşılıklı kilitlenme yaşamasını (deadlock) kesin olarak önler:
- Karar vermeden önce transaction başlatılır (`BEGIN TRANSACTION`).
- Stok satırları üzerinde `UPDLOCK, HOLDLOCK, INDEX(PK_Stoklar)` kilitleri alınır ve commit/rollback anına kadar tutulur.
- Ürünler deterministik olarak `UrunID ASC` sırasında kilitlenir; ters kilitlenme engellenir.
- Kilit altında stok yeterliliği doğrulanır, yetersizse eksik ürünler listelenerek transaction geri alınır (`ROLLBACK`, `THROW 50010`).
- Başarılı siparişte stok düşülür ve çift kayıtlı deftere `CIKIS` (`Yon = -1`) hareketi yazılır.

---

## 4. Tetikleyici Mimarisi (Trigger Architecture)
- **`trg_Urunler_FiyatDegisim`:** `inserted` ve `deleted` sanal tablolarını PK üzerinden birleştirir; yalnızca fiyat gerçekten değiştiğinde `dbo.FiyatGecmisi` tablosuna UTC+3 zamanı ve `SUSER_SNAME()` ile kayıt ekler. No-op güncellemeleri atlar.
- **`trg_Iadeler_StokIade`:** İki aşamalı RCSI-güvenli kilit deseniyle çalışır; kümülatif onaylı iadelerin satılan miktarı aşmasını engeller (`THROW 50020`). Onaylanan iadeleri hedef depoya ekler ve deftere `IADE` (`Yon = 1`) kaydı düşer. Terminal durumdaki kayıtların mutasyonunu engeller (`THROW 50030`).

---

## 5. Raporlama Mimarisi (Reporting Architecture)
- Recursive CTE (`CatHierarchy`) ile tüm alt kategoriler en üst kök kategoriye toplanır.
- Dinamik 12 aylık takvim penceresi kesintisiz üretilir; satış olmayan aylar sıfır ile doldurularak `LAG()` fonksiyonunun ay atlaması önlenir.
- Ödemeler ve kargolar sipariş düzeyinde ön-toplanarak satır katlanması (fan-out) engellenir.
- Departman bazında satış cirosuna göre ilk 3 çalışan pencere fonksiyonları (`ROW_NUMBER()`) ile belirlenir.
