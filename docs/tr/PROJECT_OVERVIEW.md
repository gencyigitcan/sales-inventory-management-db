# Projeye Genel Bakış (Project Overview)
## İş Bağlamı, Etki Alanı Sınırları ve Modelleme Hedefleri

**Proje:** Satış ve Stok Yönetimi Veritabanı Sistemi  
**Veritabanı Motoru:** Microsoft SQL Server 2019+  

> **İngilizce Versiyon / English Version:** [Project Overview (PROJECT_OVERVIEW.md)](../en/PROJECT_OVERVIEW.md)

---

## 1. İş Bağlamı (Business Context)
Çok depolu bir dağıtım şirketi, farklı coğrafi bölgelerdeki müşterilere çeşitli depolardan ürün satışı gerçekleştirmektedir. Müşterilerin şehir ve ülkelerde kayıtlı adresleri bulunmaktadır. Ürünler hiyerarşik kategori ağacına ve markalara bağlıdır; birden fazla tedarikçiden temin edilebilir, güncel fiyatları ve fiyat geçmişleri mevcuttur.

Siparişler çalışanlar tarafından oluşturulur ve belirlenen bir depodan sevk edilir. Stok hareketleri denetlenebilir bir envanter defteri (ledger) sağlar. Ödeme, kargo ve iade süreçleri hem operasyonel akışı hem de analitik raporlama katmanını destekler.

---

## 2. Temel Etki Alanı Sınırları (Core Domain Boundaries)
- **Ana Veri (Master Data):** Ülkeler, şehirler, müşteriler, adresler, kategoriler, markalar, ürünler, tedarikçiler, depolar, departmanlar, çalışanlar.
- **Tedarik İlişkisi:** Ürün-tedarikçi çoka-çok ilişkisi ve alış koşulları.
- **Envanter:** Stok bakiyesi tablosu + çift kayıtlı stok hareket defteri.
- **Satış:** Sipariş başlıkları + sipariş detay satırları.
- **Yerleşim & Karşılama:** Ödemeler + kargolar + iadeler.
- **Denetim:** Ürün fiyat değişim geçmişi.

---

## 3. Modelleme Standartları
- Belgelenmiş özel bir gerekçe olmadıkça yapay tamsayı birincil anahtarlar (`INT IDENTITY`) kullanılır.
- Anlamlı doğal anahtarlarda tekillik kısıtları (`UNIQUE`) uygulanır (ör. Ülke kodu, SKU/Stok kodu, Depo kodu, Müşteri kodu).
- Sipariş anındaki birim fiyat ve indirim oranı satıra snapshot olarak kaydedilir.
- `StokHareketleri` tablosu yetkili defter kabul edilir ve `Stoklar` tablosuyla daima %100 mutabıktır.
- Referans verilen ana verilerin fiziksel silinmesi engellenir (`NO ACTION`); aktiflik bayrakları (`AktifMi`) kullanılır.
- Sipariş, ödeme ve kargo durumları `CHECK` kısıtları ile izin verilen durumlarla sınırlandırılır.

---

## 4. Kritik İlişkiler
- Ulkeler 1—N Sehirler
- Musteriler 1—N MusteriAdresleri
- Kategoriler 1—N Kategoriler (`UstKategoriID` ile hiyerarşik)
- Kategoriler 1—N Urunler; Markalar 1—N Urunler
- Urunler N—N Tedarikciler (`UrunTedarikci` üzerinden)
- Depolar N—N Urunler (`Stoklar` üzerinden)
- Stoklar 1—N StokHareketleri
- Departmanlar 1—N Calisanlar; Calisanlar 1—N Calisanlar (`YoneticiID` ile)
- Musteriler 1—N Siparisler; Depolar 1—N Siparisler; Calisanlar 1—N Siparisler
- Siparisler 1—N SiparisDetaylari
- Siparisler 1—N Odemeler / Kargolar / Iadeler
- Urunler 1—N FiyatGecmisi
