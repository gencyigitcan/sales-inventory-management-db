# VS Code ile MS SQL Server Kurulum ve Çalıştırma Kılavuzu
## Satış ve Stok Yönetimi Veritabanı Sistemi

> **İngilizce Versiyon / English Version:** [VS Code & MS SQL Setup Guide (VSCODE_MSSQL_GUIDE.md)](../en/VSCODE_MSSQL_GUIDE.md)  
> **İlgili Kılavuzlar:** [Şartname & Canlı Çıktılar](TASK_GEREKSINIMLERI_VE_SONUCLAR.md) | [Kullanım Kılavuzu](GEREKSINIMLER_VE_KULLANIM_KILAVUZU.md) | [Veri Sözlüğü](DATA_DICTIONARY.md)

Bu kılavuz; **Visual Studio Code** ve **SQL Server (mssql)** eklentisini kullanarak, çok depolu Satış ve Stok Yönetimi Veritabanı Sistemini sıfırdan kurmanız, betikleri doğru sırayla çalıştırmanız, testleri yürütmeniz ve analitik raporları incelemeniz için gereken tüm adımları adım adım anlatmaktadır.

---

## 📋 Gereksinimler & Ön Hazırlık

1. **Visual Studio Code:** Yüklü değilse [code.visualstudio.com](https://code.visualstudio.com/) adresinden indirin.
2. **Çalışan bir SQL Server 2019+ Motoru:**
   - **macOS (Docker):** Mac üzerinde SQL Server çalıştırmanın en pratik yolu Docker'dır:
     ```bash
     # Apple Silicon (M1/M2/M3) veya Intel Mac için SQL Server 2022 / Edge container:
     docker run -e "ACCEPT_EULA=Y" -e "MSSQL_SA_PASSWORD=SatisStok2026!" \
       -p 1433:1433 --name sqlserver -d \
       mcr.microsoft.com/azure-sql-edge
     ```
     *(Intel Mac kullanıyorsanız `mcr.microsoft.com/mssql/server:2022-latest` imajını da kullanabilirsiniz).*
   - **Windows:** Yerel SQL Server 2019/2022 Instance (Developer veya Express Edition) veya Docker.
   - **Uzak Sunucu / Azure SQL:** Mevcut bir SQL Server bağlantı dizesi.

---

## 🛠️ Adım 1: VS Code'a "SQL Server (mssql)" Eklentisini Yükleme

1. VS Code'u açın.
2. Sol taraftaki kenar çubuğundan **Extensions** (Eklentiler) simgesine tıklayın (Kısayol: `Cmd + Shift + X` veya `Ctrl + Shift + X`).
3. Arama çubuğuna **`SQL Server (mssql)`** yazın.
4. Geliştiricisi **Microsoft** olan eklentiyi bulun ve **Install** (Yükle) butonuna tıklayın.

*(Yükleme tamamlandığında sol kenar çubuğunda SQL Server veritabanı simgesi belirecektir).*

---

## 🔌 Adım 2: Veritabanı Sunucusuna Bağlanma (Connection Profile)

1. Sol kenar çubuğundaki **SQL Server** simgesine tıklayın.
2. **CONNECTIONS** başlığının yanındaki **`+` (Add Connection)** simgesine tıklayın (veya `Cmd + Shift + P` basıp `MS SQL: Connect` yazın).
3. Açılan komut paletinde aşağıdaki bilgileri sırayla girin:
   - **Server name:** `localhost` *(veya uzak sunucu IP'si)*
   - **Database name:** Boş bırakın (`Enter` ile geçin, `master` bağlanacaktır)
   - **Authentication Type:** `SQL Login`
   - **User name:** `sa`
   - **Password:** Belirlediğiniz şifre *(örneğin: `SatisStok2026!`)*
   - **Save Password:** `Yes`
   - **Profile Name:** `SatisStok-Local` *(veya istediğiniz bir isim)*
   - **Trust Server Certificate:** `True` *(veya `Yes`)*

Bağlantı kurulduğunda sol panelde yeşil bir ikonla sunucunuz ve `Databases` ağacı listelenecektir.

---

## 🗄️ Adım 3: `SatisStokDB` Veritabanını Oluşturma

1. VS Code içinde `Cmd + N` (veya `Ctrl + N`) ile yeni bir dosya açın.
2. Sağ alttaki dil seçiciden dili **SQL** olarak ayarlayın.
3. Aşağıdaki T-SQL bloğunu yapıştırın:
   ```sql
   -- 1. Veritabanının Oluşturulması
   IF DB_ID('SatisStokDB') IS NULL
   BEGIN
       CREATE DATABASE SatisStokDB COLLATE Turkish_CI_AS;
   END;
   GO

   USE SatisStokDB;
   GO

   -- 2. RCSI İzolasyonunun Açılması (Okuma-yazma kilitlenmelerini önler)
   ALTER DATABASE SatisStokDB SET READ_COMMITTED_SNAPSHOT ON WITH ROLLBACK IMMEDIATE;
   GO
   ```
4. Sorguyu çalıştırmak için:
   - Mac: `Cmd + Shift + E` (veya sağ tıklayıp **Execute Query**)
   - Windows: `Ctrl + Shift + E`
5. Ekranın sağında çıkan **Results** (Sonuçlar) ve **Messages** penceresinde `Commands completed successfully.` mesajını görün.

---

## 🚀 Adım 4: SQL Üretim Betiklerini Sırayla Çalıştırma

> [!IMPORTANT]
> İlişkisel bütünlük ve yabancı anahtar bağımlılıkları nedeniyle betikler **kesinlikle aşağıdaki sırayla** çalıştırılmalıdır.

VS Code dosya gezgininde (`Cmd + Shift + E`) projenizi açın ve her betiği açıp **`Execute Query`** (`Cmd + Shift + E`) ile çalıştırın:

### 1. Şemanın Oluşturulması (`sql/tr/01_schema.sql` veya `sql/01_schema.sql`)
- **İçerik:** 20 tablo, PK, FK, CHECK, DEFAULT, UNIQUE kısıtları, TVP tipi (`dbo.SiparisKalemType`), `dbo.Seq_SiparisNo` dizisi ve covering indeksler.
- **Çalıştırma:** Dosyayı açın -> Sağ üstteki veritabanının `SatisStokDB` seçili olduğundan emin olun -> `Cmd + Shift + E`.
- **Beklenen Sonuç:** `Commands completed successfully.`

### 2. Tohum Verilerin Yüklenmesi (`sql/tr/02_data.sql` veya `sql/02_data.sql`)
- **İçerik:** 20 tablonun tamamına kurumsal anlamlı veri yüklemesi, 12 aya yayılmış **220 sipariş**, 432 sipariş satırı ve çift girişli stok defteri yüklemesi.
- **Çalıştırma:** Dosyayı açın -> `Cmd + Shift + E`.
- **Beklenen Sonuç:** `(X rows affected)` ve `Commands completed successfully.`

### 3. Sipariş Saklı Yordamı (`sql/tr/03_sp.sql` veya `sql/03_sp.sql`)
- **İçerik:** `dbo.sp_SiparisOlustur` prosedürü (TVP desteği, artan `UrunID` kilit sırası, TOCTOU koruması ve all-or-nothing rollback).
- **Çalıştırma:** Dosyayı açın -> `Cmd + Shift + E`.
- **Beklenen Sonuç:** `Commands completed successfully.`

### 4. İş Kuralı Tetikleyicileri (`sql/tr/04_triggers.sql` veya `sql/04_triggers.sql`)
- **İçerik:** `dbo.trg_Urunler_FiyatDegisim` (fiyat audit trail) ve `dbo.trg_Iadeler_StokIade` (onaylı iade stok geri yükleme ve aşırı iade engeli).
- **Çalıştırma:** Dosyayı açın -> `Cmd + Shift + E`.
- **Beklenen Sonuç:** `Commands completed successfully.`

### 5. Analitik Raporlama Sorgusu (`sql/tr/05_query.sql` veya `sql/05_query.sql`)
- **İçerik:** Kategori × Şehir × Ay kırılımında tek ifadeli 31 kolonluk kanonik analitik rapor.
- **Çalıştırma:** Dosyayı açın -> `Cmd + Shift + E`.
- **Beklenen Sonuç:** VS Code Results tablosunda 31 kolonluk analitik sonuç ızgarası görüntülenir!

---

## 🧪 Adım 5: Doğrulama ve Testlerin Çalıştırılması

Tüm kurulumun kusursuz çalıştığını doğrulamak için `tests/` klasöründeki doğrulama betiklerini VS Code içinde açıp çalıştırabilirsiniz:

1. **`tests/00_schema_assertions.sql`:**
   - 20 tablo, 28 FK, kısıtlar ve indekslerin mimari sözleşmelere uygunluğunu test eder.
   - Sonuç penceresinde tüm testlerin `PASS` olduğunu görün.
2. **`tests/01_seed_assertions.sql`:**
   - 220 siparişi ve `Stoklar` tablosunun `StokHareketleri` defteriyle %100 eşitliğini (`MutabikOlmayanDepoUrunSayisi = 0`) doğrular.
3. **`tests/02_order_procedure_tests.sql`:**
   - Sipariş oluşturma, yetersiz stok durumunda fırlatılan `50010` hatası ve rollback mekanizmasını test eder.
4. **`tests/03_price_trigger_tests.sql` & `tests/04_return_trigger_tests.sql`:**
   - Fiyat geçmişi denetim izini ve iadelerdeki `50020` kota aşımı ile `50030` terminal durum korumalarını test eder.
5. **`tests/05_reporting_reconciliation.sql`:**
   - Analitik raporun matematiksel tutarlılığını bağımsız kontrol setleriyle karşılaştırır.

---

## 💡 Pratik Kullanım İpuçları (VS Code)

- **Veritabanı Değiştirme:** Editörün sağ alt köşesindeki veritabanı ismine tıklayarak veya `Cmd + Shift + P` -> `MS SQL: Use Database` seçerek hızlıca `SatisStokDB`'ye geçebilirsiniz.
- **Seçili Kodu Çalıştırma:** Tüm dosyayı çalıştırmak yerine, sadece farenizle seçtiğiniz bir SQL bloğunu `Cmd + Shift + E` ile izole şekilde çalıştırabilirsiniz.
- **Sonuçları Dışa Aktarma:** Results penceresinin sağ üst köşesindeki butonlarla sorgu sonuçlarını doğrudan **CSV**, **JSON** veya **Excel** formatında kaydedebilirsiniz.

---

## ❓ Olası Hatalar ve Çözümleri

| Karşılaşılan Sorun | Olası Neden | Çözüm |
|---|---|---|
| **Cannot connect to localhost** | Docker container veya SQL Server servisi çalışmıyor | Terminalde `docker ps` ile container'ın ayakta olduğunu kontrol edin (`docker start sqlserver`). |
| **Login failed for user 'sa'** | Yanlış parola girildi | Bağlantı profilini silip doğru parola ile yeniden ekleyin. |
| **Certificate chain not trusted** | SSL sertifika doğrulama hatası | Bağlantı ayarlarında `Trust Server Certificate: True` seçeneğini aktif edin. |
| **Invalid object name 'dbo.Stoklar'** | Yanlış veritabanı aktif (`master` seçili) | Editörün en üstüne `USE SatisStokDB; GO` ekleyin veya sağ alttan `SatisStokDB` seçin. |
