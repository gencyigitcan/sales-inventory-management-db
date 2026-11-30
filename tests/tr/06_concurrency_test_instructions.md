# İki Oturumlu Eşzamanlılık Doğrulama Talimatları (`tests/06_concurrency_test_instructions_TR.md`)
## Two-Session Concurrency Verification Guide (Türkçe)

> **Zorunlu Kural:** Tek oturumlu ardışık testler (`02_order_procedure_tests.sql` ve `04_return_trigger_tests.sql`) eşzamanlılık güvenliğini kanıtlamaz. Aşağıdaki senaryolar kesinlikle **en az iki bağımsız SQL Server oturumu** (örneğin iki ayrı SSMS/Azure Data Studio sekmesi veya iki ayrı `sqlcmd` terminali) ve isteğe bağlı kilit izleme sekmesi (`Oturum C`) ile yürütülmelidir.
>
> **Güvenlik Uyarısı:** Yalnızca `sql/01_schema.sql`, `sql/02_data.sql`, `sql/03_sp.sql` ve `sql/04_triggers.sql` kurulmuş bir **test veritabanında** çalıştırınız.

> **İngilizce Versiyon / English Version:** [06_concurrency_test_instructions.md](../en/06_concurrency_test_instructions.md)

---

## 0. Kapsam, Sözleşmeler ve Ortam Temeli

| Alan | Hedef Nesneler | Kararlar & Gereksinimler | Test Edilen Eşzamanlılık Güvencesi |
|---|---|---|---|
| **Senaryo 1** | `dbo.sp_SiparisOlustur`, `dbo.Stoklar`, `dbo.StokHareketleri` | `D04`, `D08`, `D09`, `R11` | `Stoklar` üzerindeki `UPDLOCK, HOLDLOCK` yarışan oturumlarda aşırı satışı (oversell) ve negatif stoku kesin olarak engeller (RCSI aktif olsa dahi). |
| **Senaryo 2** | `dbo.trg_Iadeler_StokIade`, `dbo.SiparisDetaylari`, `dbo.Iadeler`, `dbo.Stoklar` | `D08`, `D09`, `D10`, `D11`, `R15` | `SiparisDetaylari` üzerindeki `UPDLOCK, HOLDLOCK` aynı kalem için eşzamanlı iadeleri sıralar; kümülatif `'BEKLEMEDE' + 'ONAYLANDI'` asla satılan miktarı aşamaz. |
| **Senaryo 3** | `dbo.sp_SiparisOlustur` | `D09`, `R11` | Deterministik `(DepoID, UrunID ASC)` kilit sırası, rakip oturumlar TVP'de ürünleri zıt sırada gönderse dahi ters kilit deadlock'unu (`1205`) engeller. |

---

## 1. Senaryo 1: Stok Aşımı (Oversell) Yarış Testi

### Amaç:
Depoda yalnızca 1 adet kalan bir ürün için iki oturum aynı anda 1'er adet sipariş verdiğinde, tam olarak birinin başarılı olması (`ONAYLANDI`), diğerinin ise `THROW 50010` (Yetersiz stok) alarak güvenle geri alınması (`ROLLBACK`) ve stok bakiyesinin `0.00` kalması doğrulanır.

### Kurulum (Herhangi bir sekmede 1 kez çalıştırın):
```sql
USE SatisStokDB;
GO

-- İzole test fikstürü: 1 adet stok
DECLARE @DepoID INT = 1;
DECLARE @UrunID INT = 1;

UPDATE dbo.Stoklar
SET Miktar = 1.00
WHERE DepoID = @DepoID AND UrunID = @UrunID;
```

### Yürütme:
1. **Oturum A Sekmesinde:**
   ```sql
   DECLARE @TVP dbo.SiparisKalemType;
   INSERT INTO @TVP (UrunID, Miktar) VALUES (1, 1.00);
   DECLARE @OID INT;

   EXEC dbo.sp_SiparisOlustur
       @MusteriID = 1, @AdresID = 1, @DepoID = 1, @CalisanID = 1,
       @Kalemler = @TVP, @SiparisID = @OID OUTPUT;

   SELECT 'Oturum A Tamamlandi' AS Sonuc, @OID AS SiparisID;
   ```
2. **Oturum B Sekmesinde (Tamamen eşzamanlı olarak çalıştırın):**
   ```sql
   DECLARE @TVP dbo.SiparisKalemType;
   INSERT INTO @TVP (UrunID, Miktar) VALUES (1, 1.00);
   DECLARE @OID INT;

   EXEC dbo.sp_SiparisOlustur
       @MusteriID = 2, @AdresID = 3, @DepoID = 1, @CalisanID = 2,
       @Kalemler = @TVP, @SiparisID = @OID OUTPUT;

   SELECT 'Oturum B Tamamlandi' AS Sonuc, @OID AS SiparisID;
   ```

### Beklenen Sonuç:
- Oturumlardan biri başarıyla tamamlanır ve yeni bir `SiparisID` üretir.
- Diğer oturum kilit beklemesinden sonra `Msg 50010, Level 16, State 1: Yetersiz stok` hatası alır ve 0 kayıt eklenir.
- `SELECT Miktar FROM dbo.Stoklar WHERE DepoID = 1 AND UrunID = 1;` sorgusu **kesinlikle `0.00`** döner (asla negatif olmaz).

---

## 2. Senaryo 2: Eşzamanlı Kümülatif İade Aşım Yarışı

### Amaç:
Siparişte satılan toplam miktar 2 adet iken, iki oturum aynı anda 2'şer adet iade girmeye çalıştığında toplam iadenin 4 adede çıkmasını engellemek; birinin kabul edilmesi, diğerinin `THROW 50020` ile engellenmesi.

### Yürütme:
- **Oturum A:** Kalem #1 için 2 adet iade girer.
- **Oturum B:** Aynı anda Kalem #1 için 2 adet iade girer.

### Beklenen Sonuç:
- İki ifadeli RCSI kilit deseni sayesinde bir oturum başarılı olur, diğeri `50020 (Iade miktari satilan miktari asamaz)` hatasıyla reddedilir.
- Kümülatif onaylı iade miktarı satılan miktar olan 2 adedi asla aşamaz.

---

## 3. Senaryo 3: Zıt Sıralı TVP Deadlock Direnci

### Amaç:
Oturum A `(UrunID: 1, 2)` sırasıyla sipariş verirken, Oturum B aynı anda `(UrunID: 2, 1)` sırasıyla sipariş verdiğinde sistemin 1205 Deadlock yaşamaması.

### Beklenen Sonuç:
- Her iki oturum da `@NormalizeKalemler` tablosunda satırları `UrunID ASC` sırasında kilitlediği için döngüsel kilitlenme (cycle deadlock) oluşmaz; işlemler birbirini sırayla bekler ve başarıyla tamamlanır.
