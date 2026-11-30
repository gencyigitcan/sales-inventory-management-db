# Mimari ve İş Kuralları Karar Günlüğü (DECISIONS_TR)
## Architectural Decision Records (ADR) - Türkçe

Durum göstergeleri: `OPEN` (Açık), `PROPOSED` (Önerildi), `APPROVED` (Onaylandı), `REJECTED` (Reddedildi).

Tüm temel mimari ve iş kuralı kararları (`D01`–`D20`) incelenmiş ve **`APPROVED` (ONAYLANDI)** statüsüne getirilmiştir. `sql/01_schema.sql` .. `sql/05_query.sql` betikleri ve `tests/` test suitleri bu dondurulmuş sözleşmelere tam olarak uymak zorundadır.

> **İngilizce Versiyon / English Version:** [DECISIONS.md](DECISIONS.md)

---

## Karar Özeti Matrisi

| ID | Karar Konusu | Onaylanan Karar Özeti | Durum |
|---|---|---|:---:|
| **D01** | Para Birimi ve Hassasiyet | Tek para birimi `TRY`; parasal alanlar `DECIMAL(19,4)`, miktarlar `DECIMAL(18,2)`, oranlar `DECIMAL(5,2)` | **ONAYLANDI** |
| **D02** | Vergi ve Liste Fiyatları | Liste fiyatları (`Urunler.BirimFiyat`) KDV hariç (Net); varsayılan `KDVOrani = %20.00`; KDV tutarı indirim sonrası net tutar üzerinden kalem bazında hesaplanır | **ONAYLANDI** |
| **D03** | Müşteri İndirimi | `Musteriler.IndirimOrani` (`DECIMAL(5,2)`, `%0.00–%30.00` aralığı); sipariş anında `SiparisDetaylari` satırına snapshot alınır ve satır brüt tutarına uygulanır | **ONAYLANDI** |
| **D04** | Sipariş Stok Politikası | All-or-nothing (ya hep ya hiç); herhangi bir kalemin stoğu yetersizse tüm sipariş rollback edilir ve yetersiz tüm ürünlerin listesi `THROW` ile döndürülür | **ONAYLANDI** |
| **D05** | Adres Doğrulaması | `Siparisler.AdresID`, siparişi veren `MusteriID`'ye ait ve `AktifMi = 1` olmalıdır; sahiplik bileşik FK ile, aktiflik SP içinde doğrulanır | **ONAYLANDI** |
| **D06** | Fiyat ve İndirim Snapshot | `SiparisDetaylari.BirimFiyat`, `IndirimOrani` ve `KDVOrani` sipariş anında dondurulur; ana tablo güncellemeleri geçmiş siparişleri etkilemez | **ONAYLANDI** |
| **D07** | Stok Hareket Kuralı | `StokHareketleri.Miktar > 0.00`, `HareketTipi IN ('GIRIS','CIKIS','DUZELTME','IADE')` ve yön bütünlüğü için `Yon IN (1, -1)` kullanılır | **ONAYLANDI** |
| **D08** | Stok Bakiye ve Defter Eşleşmesi | `Stoklar.Miktar` ile `StokHareketleri` aynı transaction içinde güncellenir; `Stoklar.Miktar = SUM(Miktar * Yon)` ile %100 mutabık kalır | **ONAYLANDI** |
| **D09** | Eşzamanlılık ve Kilitleme | `UPDLOCK, HOLDLOCK` + deterministik kilit sırası (`UrunID ASC` `FORCE ORDER/LOOP JOIN/MAXDOP 1`, `SiparisDetayID ASC` iki ayrı ifadede RCSI-güvenli iade kilidi, `(DepoID ASC, UrunID ASC)` `INSERT ... WHERE NOT EXISTS`); `RCSI=0/1` ve `1205` retry | **ONAYLANDI** |
| **D10** | İade Yaşam Döngüsü | `'REDDEDILDI'` ve `'IPTAL'` terminaldir (değiştirilemez); stok artışı yalnız doğrudan `'ONAYLANDI'` `INSERT` veya `'BEKLEMEDE' -> 'ONAYLANDI'` geçişinde olur (aksi halde `THROW 50030`) | **ONAYLANDI** |
| **D11** | Kümülatif İade Sınırı | İki aşamalı RCSI-güvenli kilitleme (`SiparisDetaylari` ayrı ilk ifadede, `Iadeler` kümülatif `'BEKLEMEDE'+'ONAYLANDI'` kontrolü ayrı ikinci ifadede) ile toplam iade satış miktarını aşamaz | **ONAYLANDI** |
| **D12** | İade Edilen Depo | İade edilen ürünler `Iadeler.DepoID` deposuna (varsayılan olarak siparişin `Siparisler.DepoID` deposuna veya belirtilen alternatif aktif depoya) geri girer | **ONAYLANDI** |
| **D13** | Kısmi ve Tam Ödemeler | Siparişe birden fazla kısmi ödeme yapılabilir; `OdemeDurumu = 'BASARILI'` ödemelerin toplamı `Siparisler.GenelToplam` tutarına ulaştığında tam ödenmiş sayılır | **ONAYLANDI** |
| **D14** | Kargo Durumu | `Kargolar.KargoDurumu IN ('HAZIRLANIYOR','KARGOLANDI','TESLIM_EDILDI','IPTAL')`; kargo kaydı olmayan veya yalnızca `'HAZIRLANIYOR'`/`'IPTAL'` kaydı bulunan siparişler kargolanmamış sayılır | **ONAYLANDI** |
| **D15** | Kategori Kök Hiyerarşisi | `Kategoriler.UstKategoriID IS NULL` kök kategoridir; `Kategoriler` ve `Calisanlar` çok adımlı döngüleri DDL `CHECK` (tek adım) + kontrollü veri girişi / seed assertions (`T00.12` recursive CTE) ile önlenir | **ONAYLANDI** |
| **D16** | 12 Aylık Dinamik Pencere | Raporlama penceresi dinamik referans tarihine göre mevcut takvim ayı + önceki 11 takvim ayını (toplam 12 ay) kapsar; boş aylar `LAG` doğruluğu için takvim serisiyle tamamlanır | **ONAYLANDI** |
| **D17** | Ciro ve KPI Tanımları | İptal (`'IPTAL'`) siparişler hariç; `Brüt Ciro = SUM(Miktar * BirimFiyat)`, onaylı iadeler `SiparisDetayID` bazlı `SUM(IadeMiktari)` üzerinden `BrutIade - IndIade` ile netleştirilir | **ONAYLANDI** |
| **D18** | Çalışan Departman Atfı | Çalışanın satışları `Calisanlar.DepartmanID` üzerindeki mevcut departmanına göre raporlanır | **ONAYLANDI** |
| **D19** | Satış Performans Sıralaması | Sipariş satışları `Siparisler.CalisanID`'ye atfedilir; sıralama iptal edilmemiş siparişlerin onaylı iade düşülmüş Net Ciro tutarına göre yapılır | **ONAYLANDI** |
| **D20** | Zaman Damgası ve Saat Dilimi | Tüm zaman damgaları `DATETIME2(7)` tipinde ve `UTC+3` (`DATEADD(HOUR, 3, SYSUTCDATETIME())`) iş saati bazında saklanır | **ONAYLANDI** |
