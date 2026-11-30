/*
===============================================================================
  02_data.sql
  Veritabanı Motoru : Microsoft SQL Server 2019+ (Uyumluluk Seviyesi: 150+)
  Proje             : Satış ve Stok Yönetimi (Sales & Inventory Management)
  Bileşen           : 02_data.sql (Deterministik Tohum Veri ve Mutabakat Yüklemesi)
  Bağımlılıklar     : sql/01_schema.sql (20 Tablo, Kısıtlar ve İndeksler)
  Sözleşmeler       : docs/DECISIONS.md (D01-D20), docs/DATA_DICTIONARY.md
  
  MİMARİ VE VERİ BÜTÜNLÜĞÜ İLKELERİ:
    1. Tekrar Çalıştırılabilirlik (Idempotent):
       - Tüm 20 tabloyu yabancı anahtar (FK) bağımlılık sırasına ters olarak temizler.
       - TRY/CATCH ve SET XACT_ABORT ON ile atomik tek transaction altında çalışır.
    2. Dinamik İş Anahtarı Eşleme:
       - Yabancı anahtarlar IDENTITY ID'lere göre değil, doğal iş kodlarına göre (StokKodu,
         MusteriKodu vb.) dinamik olarak çözümlenir (yeniden çalıştırmalarda güvenlidir).
    3. %100 Defter ve Başlık Mutabakatı:
       - Siparisler başlık toplamları, SiparisDetaylari hesaplanan kolon toplamlarına tam eşittir.
       - Stoklar.Miktar bakiyeleri, StokHareketleri defterindeki SUM(Miktar * Yon) ile
         kuruşu kuruşuna mutabıktır.
       - sql/04_triggers.sql dağıtımından önce de sonra da güvenle çalıştırılabilir.
===============================================================================
*/

USE SatisStokDB;
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET NOCOUNT ON;
SET XACT_ABORT ON;

IF OBJECT_ID('tempdb..#OrderSeed') IS NOT NULL DROP TABLE #OrderSeed;
IF OBJECT_ID('tempdb..#OrderLineSeed') IS NOT NULL DROP TABLE #OrderLineSeed;
IF OBJECT_ID('tempdb..#ReturnSeed') IS NOT NULL DROP TABLE #ReturnSeed;

BEGIN TRY
    BEGIN TRANSACTION;

    ---------------------------------------------------------------------------
    -- 1. Clean Rerunnable Delete (Reverse FK Dependency Order)
    ---------------------------------------------------------------------------
    DELETE FROM dbo.FiyatGecmisi;
    DELETE FROM dbo.Iadeler;
    DELETE FROM dbo.Kargolar;
    DELETE FROM dbo.Odemeler;
    DELETE FROM dbo.SiparisDetaylari;
    DELETE FROM dbo.Siparisler;
    UPDATE dbo.Calisanlar SET YoneticiID = NULL;
    DELETE FROM dbo.Calisanlar;
    DELETE FROM dbo.Departmanlar;
    DELETE FROM dbo.StokHareketleri;
    DELETE FROM dbo.Stoklar;
    DELETE FROM dbo.Depolar;
    DELETE FROM dbo.UrunTedarikci;
    DELETE FROM dbo.Tedarikciler;
    DELETE FROM dbo.Urunler;
    DELETE FROM dbo.Markalar;
    DELETE FROM dbo.Kategoriler;
    DELETE FROM dbo.MusteriAdresleri;
    DELETE FROM dbo.Musteriler;
    DELETE FROM dbo.Sehirler;
    DELETE FROM dbo.Ulkeler;

    ---------------------------------------------------------------------------
    -- 2. Dynamic UTC+3 Reference Dates (D16, D20)
    ---------------------------------------------------------------------------
    DECLARE @RefTarih       DATETIME2(7) = DATEADD(HOUR, 3, SYSUTCDATETIME());
    DECLARE @CurMonthStart  DATETIME2(7) = DATEFROMPARTS(YEAR(@RefTarih), MONTH(@RefTarih), 1);
    DECLARE @WinStart       DATETIME2(7) = DATEADD(MONTH, -11, @CurMonthStart);
    DECLARE @SeedUser       NVARCHAR(128) = SUSER_SNAME();

    ---------------------------------------------------------------------------
    -- 3. Ulkeler (8 rows)
    ---------------------------------------------------------------------------
    INSERT INTO dbo.Ulkeler (UlkeKodu, UlkeAdi, AktifMi, OlusturmaTarihi)
    VALUES

        ('TR', N'Türkiye', 1, DATEADD(DAY, -500, @RefTarih)),
        ('DE', N'Almanya', 1, DATEADD(DAY, -500, @RefTarih)),
        ('US', N'Amerika Birleşik Devletleri', 1, DATEADD(DAY, -500, @RefTarih)),
        ('GB', N'Birleşik Krallık', 1, DATEADD(DAY, -500, @RefTarih)),
        ('NL', N'Hollanda', 1, DATEADD(DAY, -500, @RefTarih)),
        ('FR', N'Fransa', 1, DATEADD(DAY, -500, @RefTarih)),
        ('JP', N'Japonya', 1, DATEADD(DAY, -500, @RefTarih)),
        ('IT', N'İtalya', 1, DATEADD(DAY, -500, @RefTarih));

    ---------------------------------------------------------------------------
    -- 4. Sehirler (12 rows)
    ---------------------------------------------------------------------------
    INSERT INTO dbo.Sehirler (UlkeID, SehirKodu, SehirAdi, AktifMi, OlusturmaTarihi)
    SELECT u.UlkeID, v.SehirKodu, v.SehirAdi, 1, DATEADD(DAY, -490, @RefTarih)
    FROM (VALUES

        ('TR', N'34', N'İstanbul'),
        ('TR', N'06', N'Ankara'),
        ('TR', N'35', N'İzmir'),
        ('TR', N'16', N'Bursa'),
        ('TR', N'07', N'Antalya'),
        ('TR', N'41', N'Kocaeli'),
        ('TR', N'01', N'Adana'),
        ('TR', N'27', N'Gaziantep'),
        ('DE', N'BE', N'Berlin'),
        ('DE', N'MU', N'Münih'),
        ('GB', N'LD', N'Londra'),
        ('NL', N'AM', N'Amsterdam')
    ) v(UlkeKodu, SehirKodu, SehirAdi)
    INNER JOIN dbo.Ulkeler u ON u.UlkeKodu = v.UlkeKodu;

    ---------------------------------------------------------------------------
    -- 5. Musteriler (30 rows: 18 BIREYSEL, 12 KURUMSAL)
    ---------------------------------------------------------------------------
    INSERT INTO dbo.Musteriler
        (MusteriKodu, MusteriTipi, Ad, Soyad, Unvan, Email, Telefon, VergiNo, IndirimOrani, AktifMi, KayitTarihi, GuncellemeTarihi)
    VALUES

        (N'MUS-001', 'BIREYSEL', N'Ahmet', N'Yılmaz', NULL, N'ahmet.yilmaz@bireysel.example.tr', N'+90 532 101 0001', N'10000000101', 0.00, 1, DATEADD(DAY, -420, @RefTarih), NULL),
        (N'MUS-002', 'BIREYSEL', N'Elif', N'Demirtaş', NULL, N'elif.demirtas@bireysel.example.tr', N'+90 532 101 0002', N'10000000102', 5.00, 1, DATEADD(DAY, -410, @RefTarih), NULL),
        (N'MUS-003', 'BIREYSEL', N'Murat', N'Şahin', NULL, N'murat.sahin@bireysel.example.tr', N'+90 532 101 0003', N'10000000103', 0.00, 1, DATEADD(DAY, -405, @RefTarih), NULL),
        (N'MUS-004', 'BIREYSEL', N'Zeynep', N'Kaya', NULL, N'zeynep.kaya@bireysel.example.tr', N'+90 532 101 0004', N'10000000104', 5.00, 1, DATEADD(DAY, -408, @RefTarih), NULL),
        (N'MUS-005', 'BIREYSEL', N'Emre', N'Çelik', NULL, N'emre.celik@bireysel.example.tr', N'+90 532 101 0005', N'10000000105', 10.00, 1, DATEADD(DAY, -406, @RefTarih), NULL),
        (N'MUS-006', 'BIREYSEL', N'Selin', N'Aydın', NULL, N'selin.aydin@bireysel.example.tr', N'+90 532 101 0006', N'10000000106', 0.00, 1, DATEADD(DAY, -404, @RefTarih), NULL),
        (N'MUS-007', 'BIREYSEL', N'Burak', N'Öztürk', NULL, N'burak.ozturk@bireysel.example.tr', N'+90 532 101 0007', N'10000000107', 7.50, 1, DATEADD(DAY, -402, @RefTarih), NULL),
        (N'MUS-008', 'BIREYSEL', N'Ceren', N'Arslan', NULL, N'ceren.arslan@bireysel.example.tr', N'+90 532 101 0008', N'10000000108', 0.00, 1, DATEADD(DAY, -401, @RefTarih), NULL),
        (N'MUS-009', 'BIREYSEL', N'Kaan', N'Koç', NULL, N'kaan.koc@bireysel.example.tr', N'+90 532 101 0009', N'10000000109', 5.00, 1, DATEADD(DAY, -409, @RefTarih), NULL),
        (N'MUS-010', 'BIREYSEL', N'Ece', N'Doğan', NULL, N'ece.dogan@bireysel.example.tr', N'+90 532 101 0010', N'10000000110', 10.00, 1, DATEADD(DAY, -411, @RefTarih), NULL),
        (N'MUS-011', 'BIREYSEL', N'Tolga', N'Kurt', NULL, N'tolga.kurt@bireysel.example.tr', N'+90 532 101 0011', N'10000000111', 0.00, 1, DATEADD(DAY, -412, @RefTarih), NULL),
        (N'MUS-012', 'BIREYSEL', N'İrem', N'Aksoy', NULL, N'irem.aksoy@bireysel.example.tr', N'+90 532 101 0012', N'10000000112', 5.00, 1, DATEADD(DAY, -414, @RefTarih), NULL),
        (N'MUS-013', 'BIREYSEL', N'Ozan', N'Yıldız', NULL, N'ozan.yildiz@bireysel.example.tr', N'+90 532 101 0013', N'10000000113', 0.00, 1, DATEADD(DAY, -416, @RefTarih), NULL),
        (N'MUS-014', 'BIREYSEL', N'Melis', N'Kara', NULL, N'melis.kara@bireysel.example.tr', N'+90 532 101 0014', N'10000000114', 12.50, 1, DATEADD(DAY, -418, @RefTarih), NULL),
        (N'MUS-015', 'BIREYSEL', N'Serkan', N'Polat', NULL, N'serkan.polat@bireysel.example.tr', N'+90 532 101 0015', N'10000000115', 0.00, 1, DATEADD(DAY, -422, @RefTarih), NULL),
        (N'MUS-016', 'BIREYSEL', N'Buse', N'Eren', NULL, N'buse.eren@bireysel.example.tr', N'+90 532 101 0016', N'10000000116', 5.00, 1, DATEADD(DAY, -424, @RefTarih), NULL),
        (N'MUS-017', 'BIREYSEL', N'Deniz', N'Taş', NULL, N'deniz.tas@bireysel.example.tr', N'+90 532 101 0017', NULL, 0.00, 1, DATEADD(DAY, -426, @RefTarih), NULL),
        (N'MUS-018', 'BIREYSEL', N'Volkan', N'Yavuz', NULL, N'volkan.yavuz@bireysel.example.tr', N'+90 532 101 0018', NULL, 0.00, 0, DATEADD(DAY, -450, @RefTarih), NULL),
        (N'MUS-019', 'KURUMSAL', N'Hakan', N'Özkan', N'Anadolu Teknoloji Çözümleri A.Ş.', N'satinalma@anadoluteknoloji.example.tr', N'+90 212 201 0019', N'2000000019', 15.00, 1, DATEADD(DAY, -430, @RefTarih), NULL),
        (N'MUS-020', 'KURUMSAL', N'Ayşe', N'Güneş', N'Başkent Mühendislik ve Bilişim Ltd. Şti.', N'finans@baskentmuh.example.tr', N'+90 312 201 0020', N'2000000020', 20.00, 1, DATEADD(DAY, -425, @RefTarih), NULL),
        (N'MUS-021', 'KURUMSAL', N'Kemal', N'Acar', N'Ege Lojistik ve Ticaret A.Ş.', N'tedarik@egeloji.example.tr', N'+90 232 201 0021', N'2000000021', 15.00, 1, DATEADD(DAY, -415, @RefTarih), NULL),
        (N'MUS-022', 'KURUMSAL', N'Nalan', N'Sarı', N'Marmara Otomotiv Yan Sanayi A.Ş.', N'siparis@marmaraoto.example.tr', N'+90 224 201 0022', N'2000000022', 25.00, 1, DATEADD(DAY, -405, @RefTarih), NULL),
        (N'MUS-023', 'KURUMSAL', N'Cem', N'Bulut', N'Akdeniz Turizm Yatırımları A.Ş.', N'satinalma@akdeniztur.example.tr', N'+90 242 201 0023', N'2000000023', 10.00, 1, DATEADD(DAY, -408, @RefTarih), NULL),
        (N'MUS-024', 'KURUMSAL', N'Seda', N'Yücel', N'Körfez Endüstriyel Sistemler Ltd. Şti.', N'info@korfezend.example.tr', N'+90 262 201 0024', N'2000000024', 20.00, 1, DATEADD(DAY, -410, @RefTarih), NULL),
        (N'MUS-025', 'KURUMSAL', N'Tarık', N'Aslan', N'Çukurova Tarım ve Gıda Sanayi A.Ş.', N'tedarik@cukurovagida.example.tr', N'+90 322 201 0025', N'2000000025', 12.50, 1, DATEADD(DAY, -412, @RefTarih), NULL),
        (N'MUS-026', 'KURUMSAL', N'Gül', N'Şen', N'İpekyolu Tekstil ve Dış Ticaret A.Ş.', N'satinalma@ipekyoluteks.example.tr', N'+90 342 201 0026', N'2000000026', 15.00, 1, DATEADD(DAY, -414, @RefTarih), NULL),
        (N'MUS-027', 'KURUMSAL', N'Levent', N'Korkmaz', N'Boğaziçi Finansal Yazılım A.Ş.', N'procurement@bogazicifin.example.tr', N'+90 216 201 0027', N'2000000027', 30.00, 1, DATEADD(DAY, -416, @RefTarih), NULL),
        (N'MUS-028', 'KURUMSAL', N'Yasemin', NULL, N'Kuzey Yıldızı Sağlık Hizmetleri A.Ş.', N'satinalma@kuzeyyildizi.example.tr', N'+90 212 201 0028', N'2000000028', 18.00, 1, DATEADD(DAY, -418, @RefTarih), NULL),
        (N'MUS-029', 'KURUMSAL', N'Onur', NULL, N'Delta Veri Merkezi Sistemleri A.Ş.', N'ops@deltaveri.example.tr', N'+90 312 201 0029', N'2000000029', 22.00, 1, DATEADD(DAY, -420, @RefTarih), NULL),
        (N'MUS-030', 'KURUMSAL', N'Ferhat', N'Kaplan', N'Eski Dönem Pazarlama Ltd. Şti.', N'arsiv@eskidonem.example.tr', N'+90 212 201 0030', N'2000000030', 10.00, 0, DATEADD(DAY, -460, @RefTarih), NULL);

    ---------------------------------------------------------------------------
    -- 6. MusteriAdresleri (50 rows across 8 Turkish cities)
    ---------------------------------------------------------------------------
    INSERT INTO dbo.MusteriAdresleri
        (MusteriID, SehirID, AdresBasligi, AdresTipi, AcikAdres, PostaKodu, VarsayilanMi, AktifMi, OlusturmaTarihi)
    SELECT m.MusteriID, s.SehirID, v.AdresBasligi, v.AdresTipi, v.AcikAdres, v.PostaKodu, v.VarsayilanMi, v.AktifMi, m.KayitTarihi
    FROM (VALUES

        (N'MUS-001', N'İstanbul', N'Ev', 'HER_IKISI', N'Bağdat Cad. No:112 Kadıköy', N'34728', 1, 1),
        (N'MUS-001', N'Kocaeli', N'Yazlık', 'TESLIMAT', N'Bayramoğlu Mah. Sahil Sok. No:8 Darıca', N'41700', 0, 1),
        (N'MUS-002', N'İstanbul', N'Ev', 'HER_IKISI', N'Nispetiye Cad. No:45 Beşiktaş', N'34340', 1, 1),
        (N'MUS-002', N'İstanbul', N'Ofis', 'TESLIMAT', N'Büyükdere Cad. No:185 Şişli', N'34394', 0, 1),
        (N'MUS-003', N'Ankara', N'Ev', 'HER_IKISI', N'Tunalı Hilmi Cad. No:76 Çankaya', N'06680', 1, 1),
        (N'MUS-003', N'Ankara', N'Fatura', 'FATURA', N'Atatürk Blv. No:142 Kavaklıdere', N'06690', 0, 1),
        (N'MUS-004', N'İzmir', N'Ev', 'HER_IKISI', N'Kıbrıs Şehitleri Cad. No:54 Alsancak', N'35220', 1, 1),
        (N'MUS-005', N'Bursa', N'Ev', 'HER_IKISI', N'FSM Bulvarı No:88 Nilüfer', N'16110', 1, 1),
        (N'MUS-005', N'İstanbul', N'Şube', 'TESLIMAT', N'Moda Cad. No:21 Kadıköy', N'34710', 0, 1),
        (N'MUS-006', N'Antalya', N'Ev', 'HER_IKISI', N'Konyaaltı Blv. No:32 Muratpaşa', N'07050', 1, 1),
        (N'MUS-007', N'Kocaeli', N'Ev', 'HER_IKISI', N'Yahya Kaptan Mah. No:19 İzmit', N'41050', 1, 1),
        (N'MUS-008', N'Adana', N'Ev', 'HER_IKISI', N'Ziyapaşa Blv. No:64 Seyhan', N'01120', 1, 1),
        (N'MUS-009', N'Gaziantep', N'Ev', 'HER_IKISI', N'İbrahimli Mah. No:28 Şehitkamil', N'27560', 1, 1),
        (N'MUS-010', N'İstanbul', N'Ev', 'HER_IKISI', N'Atatürk Cad. No:91 Bakırköy', N'34140', 1, 1),
        (N'MUS-010', N'İzmir', N'Yazlık', 'TESLIMAT', N'Çeşme Marina Sok. No:11 Çeşme', N'35930', 0, 1),
        (N'MUS-011', N'Ankara', N'Ev', 'HER_IKISI', N'Eskişehir Yolu No:210 Çankaya', N'06510', 1, 1),
        (N'MUS-012', N'İzmir', N'Ev', 'HER_IKISI', N'Bostanlı Mah. No:40 Karşıyaka', N'35590', 1, 1),
        (N'MUS-013', N'Bursa', N'Ev', 'HER_IKISI', N'Cumhuriyet Cad. No:15 Osmangazi', N'16020', 1, 1),
        (N'MUS-014', N'İstanbul', N'Ev', 'HER_IKISI', N'Acıbadem Cad. No:67 Üsküdar', N'34660', 1, 1),
        (N'MUS-014', N'Ankara', N'Aile Evi', 'TESLIMAT', N'Bahçelievler 7. Cad. No:33 Çankaya', N'06490', 0, 1),
        (N'MUS-015', N'Antalya', N'Ev', 'HER_IKISI', N'Lara Cad. No:118 Muratpaşa', N'07230', 1, 1),
        (N'MUS-016', N'Kocaeli', N'Ev', 'HER_IKISI', N'Yenişehir Mah. No:52 Gebze', N'41400', 1, 1),
        (N'MUS-017', N'Adana', N'Ev', 'HER_IKISI', N'Turgut Özal Blv. No:95 Çukurova', N'01170', 1, 1),
        (N'MUS-018', N'İstanbul', N'Eski Ev', 'HER_IKISI', N'Fevzipaşa Cad. No:44 Fatih', N'34080', 1, 1),
        (N'MUS-019', N'İstanbul', N'Merkez Ofis', 'HER_IKISI', N'Maslak Mah. Ahi Evran Cad. No:6 Sarıyer', N'34398', 1, 1),
        (N'MUS-019', N'Ankara', N'Ankara Şube', 'TESLIMAT', N'Söğütözü Cad. No:14 Çankaya', N'06510', 0, 1),
        (N'MUS-019', N'İstanbul', N'Eski Depo', 'TESLIMAT', N'İkitelli OSB 4. Cad. No:9 Başakşehir', N'34490', 0, 0),
        (N'MUS-020', N'Ankara', N'Merkez Ofis', 'HER_IKISI', N'ODTÜ Teknokent İkizler Binası No:35', N'06800', 1, 1),
        (N'MUS-020', N'İstanbul', N'İstanbul Şube', 'TESLIMAT', N'Teknopark Bulvarı No:1 Pendik', N'34906', 0, 1),
        (N'MUS-021', N'İzmir', N'Merkez Ofis', 'HER_IKISI', N'Atatürk OSB 10002 Sok. No:18 Çiğli', N'35620', 1, 1),
        (N'MUS-021', N'Antalya', N'Bölge Depo', 'TESLIMAT', N'Organize Sanayi 2. Kısım No:24', N'07190', 0, 1),
        (N'MUS-022', N'Bursa', N'Fabrika', 'HER_IKISI', N'NOSAB Minareliçavuş Mah. No:12 Nilüfer', N'16140', 1, 1),
        (N'MUS-022', N'Kocaeli', N'Gebze Tesis', 'TESLIMAT', N'GOSB İhsan Dede Cad. No:108 Gebze', N'41400', 0, 1),
        (N'MUS-023', N'Antalya', N'Merkez Ofis', 'HER_IKISI', N'Aspendos Blv. No:210 Muratpaşa', N'07200', 1, 1),
        (N'MUS-023', N'İzmir', N'Ege Ofis', 'TESLIMAT', N'Folkart Towers B Kule Bayraklı', N'35530', 0, 1),
        (N'MUS-024', N'Kocaeli', N'Merkez Tesis', 'HER_IKISI', N'TOSB 3. Cadde No:22 Çayırova', N'41420', 1, 1),
        (N'MUS-024', N'İstanbul', N'Fatura Adresi', 'FATURA', N'Kozyatağı Mah. Değirmen Sok. No:18 Kadıköy', N'34742', 0, 1),
        (N'MUS-025', N'Adana', N'Fabrika', 'HER_IKISI', N'Hacı Sabancı OSB Atatürk Blv. No:40', N'01350', 1, 1),
        (N'MUS-025', N'Gaziantep', N'Bölge Ofis', 'TESLIMAT', N'İncilipınar Mah. No:12 Şehitkamil', N'27090', 0, 1),
        (N'MUS-026', N'Gaziantep', N'Merkez Tesis', 'HER_IKISI', N'3. Organize Sanayi Bölgesi No:55', N'27600', 1, 1),
        (N'MUS-026', N'İstanbul', N'Showroom', 'TESLIMAT', N'Laleli Cad. No:78 Fatih', N'34130', 0, 1),
        (N'MUS-027', N'İstanbul', N'Genel Müdürlük', 'HER_IKISI', N'Barbaros Mah. Begonya Sok. No:3 Ataşehir', N'34746', 1, 1),
        (N'MUS-027', N'Ankara', N'Veri Merkezi', 'TESLIMAT', N'Mustafa Kemal Mah. No:48 Çankaya', N'06530', 0, 1),
        (N'MUS-027', N'Bursa', N'Bursa İrtibat', 'TESLIMAT', N'Odunluk Mah. Akademi Cad. No:6 Nilüfer', N'16110', 0, 1),
        (N'MUS-028', N'İstanbul', N'Merkez Hastane', 'HER_IKISI', N'Halaskargazi Cad. No:170 Şişli', N'34360', 1, 1),
        (N'MUS-028', N'İzmir', N'İzmir Klinikleri', 'TESLIMAT', N'Mithatpaşa Cad. No:230 Konak', N'35280', 0, 1),
        (N'MUS-029', N'Ankara', N'Veri Merkezi', 'HER_IKISI', N'Bilkent Cyberpark B Blok No:11', N'06800', 1, 1),
        (N'MUS-029', N'İstanbul', N'Yedek DC', 'TESLIMAT', N'Ümraniye Finans Merkezi Blok D', N'34768', 0, 1),
        (N'MUS-030', N'İstanbul', N'Eski Ofis', 'HER_IKISI', N'Mecidiyeköy Yolu No:10 Şişli', N'34387', 1, 1),
        (N'MUS-030', N'İstanbul', N'Kapalı Şube', 'TESLIMAT', N'Perpa Ticaret Merkezi Kat:5', N'34384', 0, 0)
    ) v(MusteriKodu, SehirAdi, AdresBasligi, AdresTipi, AcikAdres, PostaKodu, VarsayilanMi, AktifMi)
    INNER JOIN dbo.Musteriler m ON m.MusteriKodu = v.MusteriKodu
    INNER JOIN dbo.Sehirler s ON s.SehirAdi = v.SehirAdi;

    ---------------------------------------------------------------------------
    -- 7. Kategoriler (19 rows, 4 roots, hierarchy depth up to 4; zero cycles)
    ---------------------------------------------------------------------------
    -- Level 1 (Root categories)
    INSERT INTO dbo.Kategoriler (UstKategoriID, KategoriKodu, KategoriAdi, Aciklama, AktifMi, OlusturmaTarihi)
    VALUES

        (NULL, N'KAT-ELK', N'Elektronik', N'Bilgisayar, çevre birimleri ve ses/görüntü sistemleri', 1, DATEADD(DAY, -480, @RefTarih)),
        (NULL, N'KAT-OFS', N'Ofis ve Kırtasiye', N'Ofis mobilyaları, kağıt ve sarf malzemeleri', 1, DATEADD(DAY, -480, @RefTarih)),
        (NULL, N'KAT-EVY', N'Ev ve Yaşam', N'Küçük ev aletleri ve akıllı aydınlatma', 1, DATEADD(DAY, -480, @RefTarih)),
        (NULL, N'KAT-AG', N'Ağ ve Sunucu', N'Kurumsal ağ ekipmanları ve depolama', 1, DATEADD(DAY, -480, @RefTarih));

    -- Level 2
    INSERT INTO dbo.Kategoriler (UstKategoriID, KategoriKodu, KategoriAdi, Aciklama, AktifMi, OlusturmaTarihi)
    SELECT p.KategoriID, v.KategoriKodu, v.KategoriAdi, v.Aciklama, 1, DATEADD(DAY, -475, @RefTarih)
    FROM (VALUES
        (N'KAT-ELK', N'KAT-ELK-BLG', N'Bilgisayar Sistemleri', N'Dizüstü, masaüstü ve tablet sistemleri'),
        (N'KAT-ELK', N'KAT-ELK-CEV', N'Çevre Birimleri', N'Bağlantı istasyonları ve giriş birimleri'),
        (N'KAT-ELK', N'KAT-ELK-SES', N'Ses ve Görüntü', N'Kulaklık ve konferans sistemleri'),
        (N'KAT-OFS', N'KAT-OFS-MOB', N'Ofis Mobilyaları', N'Çalışma masaları, kesonlar ve koltuklar'),
        (N'KAT-OFS', N'KAT-OFS-SRF', N'Kırtasiye ve Sarf', N'Kağıt, toner ve dosyalama ürünleri'),
        (N'KAT-EVY', N'KAT-EVY-KUC', N'Küçük Ev Aletleri', N'Kahve, temizlik ve hava bakım cihazları'),
        (N'KAT-EVY', N'KAT-EVY-AYD', N'Akıllı Aydınlatma', N'Akıllı lamba ve armatürler'),
        (N'KAT-AG', N'KAT-AG-RTR', N'Router ve Switch', N'Kurumsal yönlendiriciler ve anahtarlar'),
        (N'KAT-AG', N'KAT-AG-NAS', N'Depolama ve NAS', N'Ağ depolama ve kurumsal diskler')
    ) v(UstKod, KategoriKodu, KategoriAdi, Aciklama)
    INNER JOIN dbo.Kategoriler p ON p.KategoriKodu = v.UstKod;

    -- Level 3
    INSERT INTO dbo.Kategoriler (UstKategoriID, KategoriKodu, KategoriAdi, Aciklama, AktifMi, OlusturmaTarihi)
    SELECT p.KategoriID, v.KategoriKodu, v.KategoriAdi, v.Aciklama, 1, DATEADD(DAY, -470, @RefTarih)
    FROM (VALUES
        (N'KAT-ELK-BLG', N'KAT-ELK-DIZ', N'Dizüstü Bilgisayar', N'İş ve profesyonel dizüstü bilgisayarlar'),
        (N'KAT-ELK-BLG', N'KAT-ELK-MAS', N'Masaüstü ve Monitör', N'İş istasyonları ve profesyonel monitörler'),
        (N'KAT-ELK-CEV', N'KAT-ELK-KLV', N'Klavye ve Fare', N'Mekanik klavye ve ergonomik fareler'),
        (N'KAT-OFS-MOB', N'KAT-OFS-KOL', N'Ergonomik Koltuk', N'Yönetici ve çalışma koltukları'),
        (N'KAT-EVY-KUC', N'KAT-EVY-KAH', N'Kahve Makineleri', N'Otomatik ve filtre kahve makineleri')
    ) v(UstKod, KategoriKodu, KategoriAdi, Aciklama)
    INNER JOIN dbo.Kategoriler p ON p.KategoriKodu = v.UstKod;

    -- Level 4
    INSERT INTO dbo.Kategoriler (UstKategoriID, KategoriKodu, KategoriAdi, Aciklama, AktifMi, OlusturmaTarihi)
    SELECT p.KategoriID, v.KategoriKodu, v.KategoriAdi, v.Aciklama, 1, DATEADD(DAY, -465, @RefTarih)
    FROM (VALUES
        (N'KAT-ELK-DIZ', N'KAT-ELK-OYN', N'Oyuncu Dizüstü', N'Yüksek performanslı grafik işlemcili dizüstü sistemler')
    ) v(UstKod, KategoriKodu, KategoriAdi, Aciklama)
    INNER JOIN dbo.Kategoriler p ON p.KategoriKodu = v.UstKod;

    ---------------------------------------------------------------------------
    -- 8. Markalar (10 rows)
    ---------------------------------------------------------------------------
    INSERT INTO dbo.Markalar (MarkaKodu, MarkaAdi, UlkeID, AktifMi, OlusturmaTarihi)
    SELECT v.MarkaKodu, v.MarkaAdi, u.UlkeID, 1, DATEADD(DAY, -460, @RefTarih)
    FROM (VALUES

        (N'MRK-TECH', N'TechPro', 'TR'),
        (N'MRK-BORE', N'BorealTech', 'DE'),
        (N'MRK-APEX', N'ApexCore', 'US'),
        (N'MRK-CAMB', N'CamBridge Audio', 'GB'),
        (N'MRK-LUXO', N'LuxoHome', 'NL'),
        (N'MRK-SAKU', N'SakuraPrint', 'JP'),
        (N'MRK-MILA', N'MilanoErgo', 'IT'),
        (N'MRK-ANAD', N'AnadoluOfis', 'TR'),
        (N'MRK-NETX', N'NetXis', 'US'),
        (N'MRK-KRAF', N'KraftWerk', 'DE')
    ) v(MarkaKodu, MarkaAdi, UlkeKodu)
    INNER JOIN dbo.Ulkeler u ON u.UlkeKodu = v.UlkeKodu;

    ---------------------------------------------------------------------------
    -- 9. Urunler (33 rows across 4 root category trees, KDV %20)
    ---------------------------------------------------------------------------
    INSERT INTO dbo.Urunler
        (StokKodu, Barkod, UrunAdi, KategoriID, MarkaID, Birim, BirimFiyat, KDVOrani, Aciklama, AktifMi, OlusturmaTarihi, GuncellemeTarihi)
    SELECT v.StokKodu, v.Barkod, v.UrunAdi, k.KategoriID, m.MarkaID, v.Birim, v.BirimFiyat, v.KDVOrani,
           CONCAT(v.UrunAdi, N' - Kurumsal/Bireysel katalog ürünü'), v.AktifMi, DATEADD(DAY, -450, @RefTarih), NULL
    FROM (VALUES

        (N'URN-001', N'8690000000011', N'ApexCore Titan 17 RTX Oyuncu Dizüstü', N'KAT-ELK-OYN', N'MRK-APEX', N'ADET', 48500.0000, 20.00, 1),
        (N'URN-002', N'8690000000028', N'BorealTech Storm 16 Pro Oyuncu Dizüstü', N'KAT-ELK-OYN', N'MRK-BORE', N'ADET', 42900.0000, 20.00, 1),
        (N'URN-003', N'8690000000035', N'TechPro UltraBook 14 İş Dizüstü', N'KAT-ELK-DIZ', N'MRK-TECH', N'ADET', 28400.0000, 20.00, 1),
        (N'URN-004', N'8690000000042', N'ApexCore AirMate 15 Kurumsal Laptop', N'KAT-ELK-DIZ', N'MRK-APEX', N'ADET', 31200.0000, 20.00, 1),
        (N'URN-005', N'8690000000059', N'BorealTech 27 4K IPS Profesyonel Monitör', N'KAT-ELK-MAS', N'MRK-BORE', N'ADET', 12800.0000, 20.00, 1),
        (N'URN-006', N'8690000000066', N'TechPro MiniWork i7 İş İstasyonu', N'KAT-ELK-MAS', N'MRK-TECH', N'ADET', 24500.0000, 20.00, 1),
        (N'URN-007', N'8690000000073', N'KraftWerk Mekanik Kablosuz Klavye', N'KAT-ELK-KLV', N'MRK-KRAF', N'ADET', 2450.0000, 20.00, 1),
        (N'URN-008', N'8690000000080', N'ApexCore ProGrip Kablosuz Mouse', N'KAT-ELK-KLV', N'MRK-APEX', N'ADET', 1350.0000, 20.00, 1),
        (N'URN-009', N'8690000000097', N'TechPro USB-C 11-in-1 Docking Station', N'KAT-ELK-CEV', N'MRK-TECH', N'ADET', 2890.0000, 20.00, 1),
        (N'URN-010', N'8690000000103', N'CamBridge Studio ANC Kulaklık', N'KAT-ELK-SES', N'MRK-CAMB', N'ADET', 6400.0000, 20.00, 1),
        (N'URN-011', N'8690000000110', N'CamBridge SoundBar Konferans Hoparlörü', N'KAT-ELK-SES', N'MRK-CAMB', N'ADET', 8900.0000, 20.00, 1),
        (N'URN-012', N'8690000000127', N'SakuraPrint Tab S11 Kurumsal Tablet', N'KAT-ELK-BLG', N'MRK-SAKU', N'ADET', 14600.0000, 20.00, 1),
        (N'URN-013', N'8690000000134', N'MilanoErgo Mesh Yönetici Koltuğu', N'KAT-OFS-KOL', N'MRK-MILA', N'ADET', 11200.0000, 20.00, 1),
        (N'URN-014', N'8690000000141', N'AnadoluOfis Prime Bel Destekli Koltuk', N'KAT-OFS-KOL', N'MRK-ANAD', N'ADET', 7850.0000, 20.00, 1),
        (N'URN-015', N'8690000000158', N'MilanoErgo Elektrikli Yükseklik Ayarlı Masa', N'KAT-OFS-MOB', N'MRK-MILA', N'ADET', 15400.0000, 20.00, 1),
        (N'URN-016', N'8690000000165', N'AnadoluOfis 3 Çekmeceli Keson', N'KAT-OFS-MOB', N'MRK-ANAD', N'ADET', 4200.0000, 20.00, 1),
        (N'URN-017', N'8690000000172', N'SakuraPrint A4 80gr Fotokopi Kağıdı (5 Paket)', N'KAT-OFS-SRF', N'MRK-SAKU', N'KUTU', 890.0000, 20.00, 1),
        (N'URN-018', N'8690000000189', N'SakuraPrint Lazer Toner Kartuş Seti', N'KAT-OFS-SRF', N'MRK-SAKU', N'PAKET', 3450.0000, 20.00, 1),
        (N'URN-019', N'8690000000196', N'AnadoluOfis Arşiv Klasör Seti (12li)', N'KAT-OFS-SRF', N'MRK-ANAD', N'KUTU', 620.0000, 20.00, 1),
        (N'URN-020', NULL, N'AnadoluOfis Manyetik Yazı Tahtası 120x200', N'KAT-OFS', N'MRK-ANAD', N'ADET', 3150.0000, 20.00, 1),
        (N'URN-021', N'8690000000219', N'MilanoErgo Barista Tam Otomatik Kahve Makinesi', N'KAT-EVY-KAH', N'MRK-MILA', N'ADET', 19800.0000, 20.00, 1),
        (N'URN-022', N'8690000000226', N'LuxoHome Filtre Kahve Demleme İstasyonu', N'KAT-EVY-KAH', N'MRK-LUXO', N'ADET', 4650.0000, 20.00, 1),
        (N'URN-023', N'8690000000233', N'LuxoHome HEPA-13 Akıllı Hava Temizleyici', N'KAT-EVY-KUC', N'MRK-LUXO', N'ADET', 7900.0000, 20.00, 1),
        (N'URN-024', N'8690000000240', N'KraftWerk Kablosuz Dikey Süpürge', N'KAT-EVY-KUC', N'MRK-KRAF', N'ADET', 11500.0000, 20.00, 1),
        (N'URN-025', N'8690000000257', N'LuxoHome Akıllı LED Masa Lambası', N'KAT-EVY-AYD', N'MRK-LUXO', N'ADET', 1850.0000, 20.00, 1),
        (N'URN-026', N'8690000000264', N'LuxoHome RGBW Akıllı Tavan Armatürü', N'KAT-EVY-AYD', N'MRK-LUXO', N'ADET', 2300.0000, 20.00, 1),
        (N'URN-027', N'8690000000271', N'NetXis Wi-Fi 6E Kurumsal Access Point', N'KAT-AG-RTR', N'MRK-NETX', N'ADET', 5800.0000, 20.00, 1),
        (N'URN-028', N'8690000000288', N'NetXis 24-Port PoE+ Yönetilebilir Switch', N'KAT-AG-RTR', N'MRK-NETX', N'ADET', 13900.0000, 20.00, 1),
        (N'URN-029', N'8690000000295', N'BorealTech Cat6A Zırhlı Patch Kablo', N'KAT-AG-RTR', N'MRK-BORE', N'MT', 95.0000, 20.00, 1),
        (N'URN-030', N'8690000000301', N'NetXis 4-Bay Kurumsal NAS Ünitesi', N'KAT-AG-NAS', N'MRK-NETX', N'ADET', 22600.0000, 20.00, 1),
        (N'URN-031', N'8690000000318', N'ApexCore 8TB Kurumsal NAS Disk', N'KAT-AG-NAS', N'MRK-APEX', N'ADET', 7400.0000, 20.00, 1),
        (N'URN-032', N'8690000000325', N'NetXis 19-Inc 12U Duvar Tipi Rack Kabinet', N'KAT-AG', N'MRK-NETX', N'ADET', 8400.0000, 20.00, 1),
        (N'URN-033', NULL, N'TechPro Eski Nesil VGA Adaptör (Arşiv)', N'KAT-ELK-CEV', N'MRK-TECH', N'ADET', 450.0000, 20.00, 0)
    ) v(StokKodu, Barkod, UrunAdi, KategoriKodu, MarkaKodu, Birim, BirimFiyat, KDVOrani, AktifMi)
    INNER JOIN dbo.Kategoriler k ON k.KategoriKodu = v.KategoriKodu
    INNER JOIN dbo.Markalar m ON m.MarkaKodu = v.MarkaKodu;

    ---------------------------------------------------------------------------
    -- 10. Tedarikciler (8 rows)
    ---------------------------------------------------------------------------
    INSERT INTO dbo.Tedarikciler
        (TedarikciKodu, Unvan, VergiNo, IletisimKisisi, Email, Telefon, SehirID, Adres, AktifMi, OlusturmaTarihi)
    SELECT v.TedarikciKodu, v.Unvan, v.VergiNo, v.IletisimKisisi, v.Email, v.Telefon, s.SehirID, v.Adres, 1, DATEADD(DAY, -455, @RefTarih)
    FROM (VALUES

        (N'TED-001', N'Penta Bilgisayar Dağıtım A.Ş.', N'3000000101', N'Serdar Tekin', N'siparis@pentadagitim.example.tr', N'+90 216 401 0101', N'İstanbul', N'Dudullu OSB Des Sanayi Sitesi Ümraniye'),
        (N'TED-002', N'Arena Bilişim Tedarik A.Ş.', N'3000000102', N'Müge Yalçın', N'tedarik@arenabilis.example.tr', N'+90 212 401 0102', N'İstanbul', N'Göktürk Merkez Mah. Eyüpsultan'),
        (N'TED-003', N'Anadolu Ofis Toptan Ticaret Ltd.', N'3000000103', N'Osman Güler', N'satis@anadoluofistedarik.example.tr', N'+90 312 401 0103', N'Ankara', N'İvedik OSB 1354. Cad. Yenimahalle'),
        (N'TED-004', N'Ege Ev Aletleri İthalat A.Ş.', N'3000000104', N'Sibel Tunç', N'ihracat@egeevtedarik.example.tr', N'+90 232 401 0104', N'İzmir', N'Kemalpaşa OSB Ankara Cad. No:42'),
        (N'TED-005', N'Marmara Kablo ve Ağ Sistemleri A.Ş.', N'3000000105', N'Cihan Erdem', N'satis@marmaraag.example.tr', N'+90 262 401 0105', N'Kocaeli', N'Gebze Plastikçiler OSB 5. Cad.'),
        (N'TED-006', N'Bursa Ergonomi Mobilya Sanayi A.Ş.', N'3000000106', N'Tuğba Ak', N'siparis@bursaergo.example.tr', N'+90 224 401 0106', N'Bursa', N'İnegöl Mobilya İhtisas OSB'),
        (N'TED-007', N'RheinTech GmbH', N'3000000107', N'Lukas Weber', N'export@rheintech.example.de', N'+49 30 901820', N'Berlin', N'Friedrichstrasse 110, 10117 Berlin'),
        (N'TED-008', N'NorthSea Distribution B.V.', N'3000000108', N'Emma de Vries', N'orders@northseadist.example.nl', N'+31 20 7940100', N'Amsterdam', N'Keizersgracht 452, Amsterdam')
    ) v(TedarikciKodu, Unvan, VergiNo, IletisimKisisi, Email, Telefon, SehirAdi, Adres)
    INNER JOIN dbo.Sehirler s ON s.SehirAdi = v.SehirAdi;

    ---------------------------------------------------------------------------
    -- 11. UrunTedarikci (N:N mapping: 1 primary + secondary backup suppliers)
    ---------------------------------------------------------------------------
    INSERT INTO dbo.UrunTedarikci
        (UrunID, TedarikciID, TedarikciStokKodu, AlisFiyati, MinimumSiparisMiktari, TeminSuresiGun, BirincilTedarikciMi, AktifMi, OlusturmaTarihi)
    SELECT u.UrunID, t.TedarikciID,
           CONCAT(v.TedarikciKodu, N'-', v.StokKodu),
           CAST(ROUND(u.BirimFiyat * v.AlisOran, 4) AS DECIMAL(19,4)),
           v.MinMiktar, v.TeminGun, v.BirincilMi, 1, DATEADD(DAY, -445, @RefTarih)
    FROM (VALUES

        (N'URN-001', N'TED-001', 0.6600, 2.00, 3, 1),
        (N'URN-001', N'TED-002', 0.7100, 5.00, 5, 0),
        (N'URN-002', N'TED-002', 0.6600, 2.00, 3, 1),
        (N'URN-002', N'TED-007', 0.7100, 5.00, 5, 0),
        (N'URN-003', N'TED-001', 0.6600, 2.00, 3, 1),
        (N'URN-003', N'TED-002', 0.7100, 5.00, 5, 0),
        (N'URN-004', N'TED-002', 0.6600, 2.00, 3, 1),
        (N'URN-004', N'TED-007', 0.7100, 5.00, 5, 0),
        (N'URN-005', N'TED-001', 0.6600, 2.00, 3, 1),
        (N'URN-005', N'TED-002', 0.7100, 5.00, 5, 0),
        (N'URN-006', N'TED-002', 0.6600, 2.00, 3, 1),
        (N'URN-006', N'TED-007', 0.7100, 5.00, 5, 0),
        (N'URN-007', N'TED-001', 0.6600, 2.00, 3, 1),
        (N'URN-007', N'TED-002', 0.7100, 5.00, 5, 0),
        (N'URN-008', N'TED-002', 0.6600, 2.00, 3, 1),
        (N'URN-008', N'TED-007', 0.7100, 5.00, 5, 0),
        (N'URN-009', N'TED-001', 0.6600, 2.00, 3, 1),
        (N'URN-009', N'TED-002', 0.7100, 5.00, 5, 0),
        (N'URN-010', N'TED-002', 0.6600, 2.00, 3, 1),
        (N'URN-010', N'TED-007', 0.7100, 5.00, 5, 0),
        (N'URN-011', N'TED-001', 0.6600, 2.00, 3, 1),
        (N'URN-011', N'TED-002', 0.7100, 5.00, 5, 0),
        (N'URN-012', N'TED-002', 0.6600, 2.00, 3, 1),
        (N'URN-012', N'TED-007', 0.7100, 5.00, 5, 0),
        (N'URN-013', N'TED-003', 0.6600, 2.00, 3, 1),
        (N'URN-014', N'TED-006', 0.6600, 2.00, 3, 1),
        (N'URN-014', N'TED-003', 0.7100, 5.00, 5, 0),
        (N'URN-015', N'TED-003', 0.6600, 2.00, 3, 1),
        (N'URN-015', N'TED-006', 0.7100, 5.00, 5, 0),
        (N'URN-016', N'TED-006', 0.6600, 2.00, 3, 1),
        (N'URN-017', N'TED-003', 0.6600, 2.00, 3, 1),
        (N'URN-017', N'TED-006', 0.7100, 5.00, 5, 0),
        (N'URN-018', N'TED-006', 0.6600, 2.00, 3, 1),
        (N'URN-018', N'TED-003', 0.7100, 5.00, 5, 0),
        (N'URN-019', N'TED-003', 0.6600, 2.00, 3, 1),
        (N'URN-020', N'TED-006', 0.6600, 2.00, 3, 1),
        (N'URN-020', N'TED-003', 0.7100, 5.00, 5, 0),
        (N'URN-021', N'TED-004', 0.6600, 2.00, 3, 1),
        (N'URN-021', N'TED-008', 0.7100, 5.00, 5, 0),
        (N'URN-022', N'TED-004', 0.6600, 2.00, 3, 1),
        (N'URN-023', N'TED-004', 0.6600, 2.00, 3, 1),
        (N'URN-023', N'TED-008', 0.7100, 5.00, 5, 0),
        (N'URN-024', N'TED-004', 0.6600, 2.00, 3, 1),
        (N'URN-024', N'TED-008', 0.7100, 5.00, 5, 0),
        (N'URN-025', N'TED-004', 0.6600, 2.00, 3, 1),
        (N'URN-026', N'TED-004', 0.6600, 2.00, 3, 1),
        (N'URN-026', N'TED-008', 0.7100, 5.00, 5, 0),
        (N'URN-027', N'TED-005', 0.6600, 2.00, 3, 1),
        (N'URN-027', N'TED-007', 0.7100, 5.00, 5, 0),
        (N'URN-028', N'TED-005', 0.6600, 2.00, 3, 1),
        (N'URN-028', N'TED-007', 0.7100, 5.00, 5, 0),
        (N'URN-029', N'TED-005', 0.6600, 2.00, 3, 1),
        (N'URN-029', N'TED-007', 0.7100, 5.00, 5, 0),
        (N'URN-030', N'TED-005', 0.6600, 2.00, 3, 1),
        (N'URN-030', N'TED-007', 0.7100, 5.00, 5, 0),
        (N'URN-031', N'TED-005', 0.6600, 2.00, 3, 1),
        (N'URN-031', N'TED-007', 0.7100, 5.00, 5, 0),
        (N'URN-032', N'TED-005', 0.6600, 2.00, 3, 1),
        (N'URN-032', N'TED-007', 0.7100, 5.00, 5, 0),
        (N'URN-033', N'TED-001', 0.6600, 2.00, 3, 1),
        (N'URN-033', N'TED-002', 0.7100, 5.00, 5, 0)
    ) v(StokKodu, TedarikciKodu, AlisOran, MinMiktar, TeminGun, BirincilMi)
    INNER JOIN dbo.Urunler u ON u.StokKodu = v.StokKodu
    INNER JOIN dbo.Tedarikciler t ON t.TedarikciKodu = v.TedarikciKodu;

    ---------------------------------------------------------------------------
    -- 12. Depolar (4 active warehouses: Gebze, Ankara, İzmir, Bursa)
    ---------------------------------------------------------------------------
    INSERT INTO dbo.Depolar (DepoKodu, DepoAdi, SehirID, Adres, Telefon, AktifMi, OlusturmaTarihi)
    SELECT v.DepoKodu, v.DepoAdi, s.SehirID, v.Adres, v.Telefon, v.AktifMi, DATEADD(DAY, -485, @RefTarih)
    FROM (VALUES

        (N'DEP-GBZ', N'Gebze Ana Dağıtım Deposu', N'Kocaeli', N'GOSB Tembelova Alanı 3200. Sok. No:14 Gebze', N'+90 262 501 0001', 1),
        (N'DEP-ANK', N'Ankara İç Anadolu Deposu', N'Ankara', N'Ankara Lojistik Üssü Blok C Kazan', N'+90 312 501 0002', 1),
        (N'DEP-IZM', N'İzmir Ege Bölge Deposu', N'İzmir', N'Pınarbaşı Kemalpaşa Cad. No:118 Bornova', N'+90 232 501 0003', 1),
        (N'DEP-BRS', N'Bursa Marmara Yedek Deposu', N'Bursa', N'Demirtaş OSB Mustafa Karaer Cad. No:29 Osmangazi', N'+90 224 501 0004', 1)
    ) v(DepoKodu, DepoAdi, SehirAdi, Adres, Telefon, AktifMi)
    INNER JOIN dbo.Sehirler s ON s.SehirAdi = v.SehirAdi;

    ---------------------------------------------------------------------------
    -- 13. Departmanlar (4 rows)
    ---------------------------------------------------------------------------
    INSERT INTO dbo.Departmanlar (DepartmanKodu, DepartmanAdi, AktifMi, OlusturmaTarihi)
    VALUES

        (N'DPT-KUR', N'Kurumsal Satış', 1, DATEADD(DAY, -500, @RefTarih)),
        (N'DPT-BIR', N'Bireysel Satış', 1, DATEADD(DAY, -500, @RefTarih)),
        (N'DPT-ETC', N'E-Ticaret', 1, DATEADD(DAY, -500, @RefTarih)),
        (N'DPT-OPR', N'Operasyon ve Lojistik', 1, DATEADD(DAY, -500, @RefTarih));

    ---------------------------------------------------------------------------
    -- 14. Calisanlar (18 rows, 3-level hierarchy, CAL-001 root YoneticiID IS NULL)
    ---------------------------------------------------------------------------
    -- Level 1: Root Director (YoneticiID IS NULL)

    INSERT INTO dbo.Calisanlar (SicilNo, Ad, Soyad, Email, Telefon, DepartmanID, YoneticiID, Pozisyon, IseGirisTarihi, AktifMi, OlusturmaTarihi)
    SELECT v.SicilNo, v.Ad, v.Soyad, v.Email, v.Telefon, d.DepartmanID, NULL, v.Pozisyon, DATEADD(DAY, -v.GirisGunOnce, @RefTarih), v.AktifMi, DATEADD(DAY, -v.GirisGunOnce, @RefTarih)
    FROM (VALUES
        (N'CAL-001', N'Ahmet', N'Kaya', N'ahmet.kaya@satisprojesi.example.tr', N'+90 530 100 0001', N'DPT-KUR', N'Satış Direktörü', 1, 1400)
    ) v(SicilNo, Ad, Soyad, Email, Telefon, DepartmanKodu, Pozisyon, AktifMi, GirisGunOnce)
    INNER JOIN dbo.Departmanlar d ON d.DepartmanKodu = v.DepartmanKodu;

    -- Level 2: Department Managers
    INSERT INTO dbo.Calisanlar (SicilNo, Ad, Soyad, Email, Telefon, DepartmanID, YoneticiID, Pozisyon, IseGirisTarihi, AktifMi, OlusturmaTarihi)
    SELECT v.SicilNo, v.Ad, v.Soyad, v.Email, v.Telefon, d.DepartmanID, y.CalisanID, v.Pozisyon, DATEADD(DAY, -v.GirisGunOnce, @RefTarih), v.AktifMi, DATEADD(DAY, -v.GirisGunOnce, @RefTarih)
    FROM (VALUES
        (N'CAL-002', N'Elif', N'Demir', N'elif.demir@satisprojesi.example.tr', N'+90 530 100 0002', N'DPT-KUR', N'CAL-001', N'Kurumsal Satış Müdürü', 1, 1100),
        (N'CAL-007', N'Caner', N'Aydın', N'caner.aydin@satisprojesi.example.tr', N'+90 530 100 0007', N'DPT-BIR', N'CAL-001', N'Bireysel Satış Müdürü', 1, 1050),
        (N'CAL-013', N'Defne', N'Yıldız', N'defne.yildiz@satisprojesi.example.tr', N'+90 530 100 0013', N'DPT-ETC', N'CAL-001', N'E-Ticaret Müdürü', 1, 980),
        (N'CAL-017', N'Hakan', N'Taş', N'hakan.tas@satisprojesi.example.tr', N'+90 530 100 0017', N'DPT-OPR', N'CAL-001', N'Operasyon Müdürü', 1, 1150)
    ) v(SicilNo, Ad, Soyad, Email, Telefon, DepartmanKodu, YoneticiSicil, Pozisyon, AktifMi, GirisGunOnce)
    INNER JOIN dbo.Departmanlar d ON d.DepartmanKodu = v.DepartmanKodu
    INNER JOIN dbo.Calisanlar y ON y.SicilNo = v.YoneticiSicil;

    -- Level 3: Sales & Ops Specialists
    INSERT INTO dbo.Calisanlar (SicilNo, Ad, Soyad, Email, Telefon, DepartmanID, YoneticiID, Pozisyon, IseGirisTarihi, AktifMi, OlusturmaTarihi)
    SELECT v.SicilNo, v.Ad, v.Soyad, v.Email, v.Telefon, d.DepartmanID, y.CalisanID, v.Pozisyon, DATEADD(DAY, -v.GirisGunOnce, @RefTarih), v.AktifMi, DATEADD(DAY, -v.GirisGunOnce, @RefTarih)
    FROM (VALUES
        (N'CAL-003', N'Mehmet', N'Yılmaz', N'mehmet.yilmaz@satisprojesi.example.tr', N'+90 530 100 0003', N'DPT-KUR', N'CAL-002', N'Kıdemli Kurumsal Satış Uzmanı', 1, 900),
        (N'CAL-004', N'Zeynep', N'Arslan', N'zeynep.arslan@satisprojesi.example.tr', N'+90 530 100 0004', N'DPT-KUR', N'CAL-002', N'Kurumsal Satış Uzmanı', 1, 820),
        (N'CAL-005', N'Burak', N'Çelik', N'burak.celik@satisprojesi.example.tr', N'+90 530 100 0005', N'DPT-KUR', N'CAL-002', N'Kurumsal Satış Uzmanı', 1, 720),
        (N'CAL-006', N'Selin', N'Şahin', N'selin.sahin@satisprojesi.example.tr', N'+90 530 100 0006', N'DPT-KUR', N'CAL-002', N'Kurumsal Satış Temsilcisi', 1, 600),
        (N'CAL-008', N'Ayşe', N'Öztürk', N'ayse.ozturk@satisprojesi.example.tr', N'+90 530 100 0008', N'DPT-BIR', N'CAL-007', N'Kıdemli Bireysel Satış Uzmanı', 1, 880),
        (N'CAL-009', N'Emre', N'Koç', N'emre.koc@satisprojesi.example.tr', N'+90 530 100 0009', N'DPT-BIR', N'CAL-007', N'Bireysel Satış Temsilcisi', 1, 750),
        (N'CAL-010', N'Deniz', N'Kurt', N'deniz.kurt@satisprojesi.example.tr', N'+90 530 100 0010', N'DPT-BIR', N'CAL-007', N'Bireysel Satış Temsilcisi', 1, 680),
        (N'CAL-011', N'Merve', N'Aksoy', N'merve.aksoy@satisprojesi.example.tr', N'+90 530 100 0011', N'DPT-BIR', N'CAL-007', N'Bireysel Satış Temsilcisi', 1, 560),
        (N'CAL-012', N'Kerem', N'Doğan', N'kerem.dogan@satisprojesi.example.tr', N'+90 530 100 0012', N'DPT-BIR', N'CAL-007', N'Eski Satış Temsilcisi', 0, 950),
        (N'CAL-014', N'Oğuzhan', N'Kara', N'oguzhan.kara@satisprojesi.example.tr', N'+90 530 100 0014', N'DPT-ETC', N'CAL-013', N'E-Ticaret Uzmanı', 1, 790),
        (N'CAL-015', N'Pınar', N'Polat', N'pinar.polat@satisprojesi.example.tr', N'+90 530 100 0015', N'DPT-ETC', N'CAL-013', N'E-Ticaret Uzmanı', 1, 640),
        (N'CAL-016', N'Tuna', N'Eren', N'tuna.eren@satisprojesi.example.tr', N'+90 530 100 0016', N'DPT-ETC', N'CAL-013', N'E-Ticaret Satış Temsilcisi', 1, 510),
        (N'CAL-018', N'Gamze', N'Yavuz', N'gamze.yavuz@satisprojesi.example.tr', N'+90 530 100 0018', N'DPT-OPR', N'CAL-017', N'Depo Planlama Uzmanı', 1, 620)
    ) v(SicilNo, Ad, Soyad, Email, Telefon, DepartmanKodu, YoneticiSicil, Pozisyon, AktifMi, GirisGunOnce)
    INNER JOIN dbo.Departmanlar d ON d.DepartmanKodu = v.DepartmanKodu
    INNER JOIN dbo.Calisanlar y ON y.SicilNo = v.YoneticiSicil;

    ---------------------------------------------------------------------------
    -- 15. FiyatGecmisi (18 realistic price change log rows)
    ---------------------------------------------------------------------------
    INSERT INTO dbo.FiyatGecmisi (UrunID, EskiFiyat, YeniFiyat, DegisimTarihi, DegistirenKullanici, Aciklama)
    SELECT u.UrunID, v.EskiFiyat, v.YeniFiyat, DATEADD(MONTH, v.MonthOff, @WinStart), @SeedUser, v.Aciklama
    FROM (VALUES

        (N'URN-001', 44500.0000, 46200.0000, 1, N'GPU tedarik maliyeti artışı'),
        (N'URN-001', 46200.0000, 48500.0000, 6, N'Yıl ortası döviz kuru revizyonu'),
        (N'URN-002', 39800.0000, 42900.0000, 5, N'Yeni sezon liste fiyat güncellemesi'),
        (N'URN-003', 26500.0000, 29200.0000, 2, N'Kurumsal seri fiyat revizyonu'),
        (N'URN-003', 29200.0000, 28400.0000, 8, N'Rekabetçi kampanya fiyat indirimi'),
        (N'URN-005', 11900.0000, 12800.0000, 4, N'Panel maliyet güncellemesi'),
        (N'URN-007', 2250.0000, 2450.0000, 3, N'İthalat vergi düzenlemesi'),
        (N'URN-010', 5950.0000, 6400.0000, 7, N'Üretici tavsiye fiyatı güncellemesi'),
        (N'URN-013', 10400.0000, 10900.0000, 2, N'Hammadde fiyat artışı'),
        (N'URN-013', 10900.0000, 11200.0000, 9, N'Son çeyrek liste güncellemesi'),
        (N'URN-015', 14200.0000, 15400.0000, 5, N'Motor bileşeni maliyet revizyonu'),
        (N'URN-017', 820.0000, 890.0000, 4, N'Kağıt hammadde artışı'),
        (N'URN-021', 18200.0000, 19100.0000, 3, N'Gümrük ve lojistik revizyonu'),
        (N'URN-021', 19100.0000, 19800.0000, 8, N'Döviz kuru uyarlaması'),
        (N'URN-024', 10900.0000, 11500.0000, 6, N'Batarya tedarik artışı'),
        (N'URN-027', 5400.0000, 5800.0000, 5, N'Wi-Fi 6E yonga seti revizyonu'),
        (N'URN-028', 12900.0000, 13900.0000, 7, N'Kurumsal ağ portföyü güncellemesi'),
        (N'URN-030', 21000.0000, 22600.0000, 6, N'NAS şasi maliyet revizyonu')
    ) v(StokKodu, EskiFiyat, YeniFiyat, MonthOff, Aciklama)
    INNER JOIN dbo.Urunler u ON u.StokKodu = v.StokKodu;

    ---------------------------------------------------------------------------
    -- 16. Stoklar Initial Skeleton (4 warehouses x 33 products = 132 rows)
    ---------------------------------------------------------------------------
    INSERT INTO dbo.Stoklar (DepoID, UrunID, Miktar, KritikStokSeviyesi, SonGuncellemeTarihi)
    SELECT d.DepoID, u.UrunID, 0.00,
           CASE WHEN u.StokKodu = N'URN-029' THEN 50.00 ELSE 15.00 END,
           DATEADD(MONTH, -13, @WinStart)
    FROM dbo.Depolar d
    CROSS JOIN dbo.Urunler u;

    ---------------------------------------------------------------------------
    -- 17. Initial BASLANGIC & Replenishment / Adjustment Movements
    ---------------------------------------------------------------------------
    INSERT INTO dbo.StokHareketleri
        (DepoID, UrunID, HareketTipi, Yon, Miktar, ReferansTipi, ReferansID, Aciklama, HareketTarihi, KayitOlusturan)
    SELECT d.DepoID, u.UrunID, 'GIRIS', 1, v.InitMiktar, 'BASLANGIC', NULL,
           N'Dönem başı devir stok girişi', DATEADD(MONTH, -13, @WinStart), @SeedUser
    FROM (VALUES

        (N'DEP-ANK', N'URN-001', 60.00),
        (N'DEP-ANK', N'URN-002', 60.00),
        (N'DEP-ANK', N'URN-003', 92.00),
        (N'DEP-ANK', N'URN-004', 61.00),
        (N'DEP-ANK', N'URN-005', 62.00),
        (N'DEP-ANK', N'URN-006', 60.00),
        (N'DEP-ANK', N'URN-007', 86.00),
        (N'DEP-ANK', N'URN-008', 62.00),
        (N'DEP-ANK', N'URN-009', 11.00),
        (N'DEP-ANK', N'URN-010', 61.00),
        (N'DEP-ANK', N'URN-011', 60.00),
        (N'DEP-ANK', N'URN-012', 60.00),
        (N'DEP-ANK', N'URN-013', 41.00),
        (N'DEP-ANK', N'URN-014', 61.00),
        (N'DEP-ANK', N'URN-015', 60.00),
        (N'DEP-ANK', N'URN-016', 61.00),
        (N'DEP-ANK', N'URN-017', 55.00),
        (N'DEP-ANK', N'URN-018', 60.00),
        (N'DEP-ANK', N'URN-019', 60.00),
        (N'DEP-ANK', N'URN-020', 61.00),
        (N'DEP-ANK', N'URN-021', 26.00),
        (N'DEP-ANK', N'URN-022', 60.00),
        (N'DEP-ANK', N'URN-023', 69.00),
        (N'DEP-ANK', N'URN-024', 60.00),
        (N'DEP-ANK', N'URN-025', 83.00),
        (N'DEP-ANK', N'URN-026', 60.00),
        (N'DEP-ANK', N'URN-027', 60.00),
        (N'DEP-ANK', N'URN-028', 64.00),
        (N'DEP-ANK', N'URN-029', 250.00),
        (N'DEP-ANK', N'URN-030', 60.00),
        (N'DEP-ANK', N'URN-031', 60.00),
        (N'DEP-ANK', N'URN-032', 60.00),
        (N'DEP-ANK', N'URN-033', 60.00),
        (N'DEP-BRS', N'URN-001', 60.00),
        (N'DEP-BRS', N'URN-002', 60.00),
        (N'DEP-BRS', N'URN-003', 68.00),
        (N'DEP-BRS', N'URN-004', 60.00),
        (N'DEP-BRS', N'URN-005', 60.00),
        (N'DEP-BRS', N'URN-006', 62.00),
        (N'DEP-BRS', N'URN-007', 68.00),
        (N'DEP-BRS', N'URN-008', 6.00),
        (N'DEP-BRS', N'URN-009', 61.00),
        (N'DEP-BRS', N'URN-010', 60.00),
        (N'DEP-BRS', N'URN-011', 60.00),
        (N'DEP-BRS', N'URN-012', 60.00),
        (N'DEP-BRS', N'URN-013', 64.00),
        (N'DEP-BRS', N'URN-014', 61.00),
        (N'DEP-BRS', N'URN-015', 61.00),
        (N'DEP-BRS', N'URN-016', 60.00),
        (N'DEP-BRS', N'URN-017', 8.00),
        (N'DEP-BRS', N'URN-018', 61.00),
        (N'DEP-BRS', N'URN-019', 63.00),
        (N'DEP-BRS', N'URN-020', 61.00),
        (N'DEP-BRS', N'URN-021', 64.00),
        (N'DEP-BRS', N'URN-022', 60.00),
        (N'DEP-BRS', N'URN-023', 60.00),
        (N'DEP-BRS', N'URN-024', 60.00),
        (N'DEP-BRS', N'URN-025', 67.00),
        (N'DEP-BRS', N'URN-026', 60.00),
        (N'DEP-BRS', N'URN-027', 63.00),
        (N'DEP-BRS', N'URN-028', 62.00),
        (N'DEP-BRS', N'URN-029', 250.00),
        (N'DEP-BRS', N'URN-030', 60.00),
        (N'DEP-BRS', N'URN-031', 60.00),
        (N'DEP-BRS', N'URN-032', 60.00),
        (N'DEP-BRS', N'URN-033', 60.00),
        (N'DEP-GBZ', N'URN-001', 38.00),
        (N'DEP-GBZ', N'URN-002', 61.00),
        (N'DEP-GBZ', N'URN-003', 11.00),
        (N'DEP-GBZ', N'URN-004', 62.00),
        (N'DEP-GBZ', N'URN-005', 71.00),
        (N'DEP-GBZ', N'URN-006', 61.00),
        (N'DEP-GBZ', N'URN-007', 80.00),
        (N'DEP-GBZ', N'URN-008', 62.00),
        (N'DEP-GBZ', N'URN-009', 71.00),
        (N'DEP-GBZ', N'URN-010', 62.00),
        (N'DEP-GBZ', N'URN-011', 61.00),
        (N'DEP-GBZ', N'URN-012', 8.00),
        (N'DEP-GBZ', N'URN-013', 63.00),
        (N'DEP-GBZ', N'URN-014', 63.00),
        (N'DEP-GBZ', N'URN-015', 64.00),
        (N'DEP-GBZ', N'URN-016', 62.00),
        (N'DEP-GBZ', N'URN-017', 77.00),
        (N'DEP-GBZ', N'URN-018', 64.00),
        (N'DEP-GBZ', N'URN-019', 66.00),
        (N'DEP-GBZ', N'URN-020', 63.00),
        (N'DEP-GBZ', N'URN-021', 82.00),
        (N'DEP-GBZ', N'URN-022', 60.00),
        (N'DEP-GBZ', N'URN-023', 64.00),
        (N'DEP-GBZ', N'URN-024', 60.00),
        (N'DEP-GBZ', N'URN-025', 85.00),
        (N'DEP-GBZ', N'URN-026', 60.00),
        (N'DEP-GBZ', N'URN-027', 64.00),
        (N'DEP-GBZ', N'URN-028', 61.00),
        (N'DEP-GBZ', N'URN-029', 250.00),
        (N'DEP-GBZ', N'URN-030', 60.00),
        (N'DEP-GBZ', N'URN-031', 60.00),
        (N'DEP-GBZ', N'URN-032', 60.00),
        (N'DEP-GBZ', N'URN-033', 62.00),
        (N'DEP-IZM', N'URN-001', 62.00),
        (N'DEP-IZM', N'URN-002', 4.00),
        (N'DEP-IZM', N'URN-003', 91.00),
        (N'DEP-IZM', N'URN-004', 61.00),
        (N'DEP-IZM', N'URN-005', 67.00),
        (N'DEP-IZM', N'URN-006', 62.00),
        (N'DEP-IZM', N'URN-007', 85.00),
        (N'DEP-IZM', N'URN-008', 64.00),
        (N'DEP-IZM', N'URN-009', 71.00),
        (N'DEP-IZM', N'URN-010', 60.00),
        (N'DEP-IZM', N'URN-011', 65.00),
        (N'DEP-IZM', N'URN-012', 63.00),
        (N'DEP-IZM', N'URN-013', 76.00),
        (N'DEP-IZM', N'URN-014', 63.00),
        (N'DEP-IZM', N'URN-015', 64.00),
        (N'DEP-IZM', N'URN-016', 65.00),
        (N'DEP-IZM', N'URN-017', 75.00),
        (N'DEP-IZM', N'URN-018', 64.00),
        (N'DEP-IZM', N'URN-019', 75.00),
        (N'DEP-IZM', N'URN-020', 63.00),
        (N'DEP-IZM', N'URN-021', 62.00),
        (N'DEP-IZM', N'URN-022', 60.00),
        (N'DEP-IZM', N'URN-023', 65.00),
        (N'DEP-IZM', N'URN-024', 60.00),
        (N'DEP-IZM', N'URN-025', 82.00),
        (N'DEP-IZM', N'URN-026', 60.00),
        (N'DEP-IZM', N'URN-027', 15.00),
        (N'DEP-IZM', N'URN-028', 66.00),
        (N'DEP-IZM', N'URN-029', 250.00),
        (N'DEP-IZM', N'URN-030', 60.00),
        (N'DEP-IZM', N'URN-031', 60.00),
        (N'DEP-IZM', N'URN-032', 60.00),
        (N'DEP-IZM', N'URN-033', 60.00)
    ) v(DepoKodu, StokKodu, InitMiktar)
    INNER JOIN dbo.Depolar d ON d.DepoKodu = v.DepoKodu
    INNER JOIN dbo.Urunler u ON u.StokKodu = v.StokKodu;

    INSERT INTO dbo.StokHareketleri
        (DepoID, UrunID, HareketTipi, Yon, Miktar, ReferansTipi, ReferansID, Aciklama, HareketTarihi, KayitOlusturan)
    SELECT d.DepoID, u.UrunID, v.HareketTipi, v.Yon, v.Miktar, v.ReferansTipi, NULL,
           v.Aciklama, DATEADD(MONTH, v.MonthOff, @WinStart), @SeedUser
    FROM (VALUES

        (N'DEP-GBZ', N'URN-001', 'GIRIS', 1, 25.00, 'SATIN_ALMA', 3, N'Tedarikçi stok takviyesi'),
        (N'DEP-GBZ', N'URN-003', 'GIRIS', 1, 30.00, 'SATIN_ALMA', 5, N'Kurumsal talep takviyesi'),
        (N'DEP-ANK', N'URN-013', 'GIRIS', 1, 30.00, 'SATIN_ALMA', 4, N'Ankara depo mobilya girişi'),
        (N'DEP-IZM', N'URN-021', 'GIRIS', 1, 20.00, 'SATIN_ALMA', 6, N'Ege bölge kahve makinesi girişi'),
        (N'DEP-GBZ', N'URN-007', 'DUZELTME', -1, 2.00, 'SAYIM_DUZELTME', 7, N'Dönemsel sayım eksiği düzeltmesi'),
        (N'DEP-ANK', N'URN-017', 'DUZELTME', 1, 5.00, 'SAYIM_DUZELTME', 8, N'Sayım fazlası stok düzeltmesi')
    ) v(DepoKodu, StokKodu, HareketTipi, Yon, Miktar, ReferansTipi, MonthOff, Aciklama)
    INNER JOIN dbo.Depolar d ON d.DepoKodu = v.DepoKodu
    INNER JOIN dbo.Urunler u ON u.StokKodu = v.StokKodu;

    ---------------------------------------------------------------------------
    -- 18. Staging Order Headers & Lines (220 Orders across -1..11 Month Offsets)
    ---------------------------------------------------------------------------
    CREATE TABLE #OrderSeed
    (
        SiparisNo     NVARCHAR(30)  COLLATE database_default NOT NULL PRIMARY KEY,
        MusteriKodu   NVARCHAR(30)  COLLATE database_default NOT NULL,
        AdresBasligi  NVARCHAR(50)  COLLATE database_default NOT NULL,
        DepoKodu      NVARCHAR(30)  COLLATE database_default NOT NULL,
        SicilNo       NVARCHAR(30)  COLLATE database_default NOT NULL,
        MonthOffset   INT           NOT NULL,
        DayOffset     INT           NOT NULL,
        HourOffset    INT           NOT NULL,
        SeqInMonth    INT           NOT NULL,
        SiparisDurumu VARCHAR(20)   COLLATE database_default NOT NULL,
        OdemeSenaryo  VARCHAR(30)   COLLATE database_default NOT NULL,
        KargoSenaryo  VARCHAR(30)   COLLATE database_default NOT NULL,
        SiparisNotu   NVARCHAR(500) COLLATE database_default NULL
    );

    CREATE TABLE #OrderLineSeed
    (
        SiparisNo     NVARCHAR(30)  COLLATE database_default NOT NULL,
        StokKodu      NVARCHAR(50)  COLLATE database_default NOT NULL,
        Miktar        DECIMAL(18,2) NOT NULL,
        SnapshotFiyat DECIMAL(19,4) NOT NULL,
        PRIMARY KEY (SiparisNo, StokKodu)
    );


    INSERT INTO #OrderSeed (SiparisNo, MusteriKodu, AdresBasligi, DepoKodu, SicilNo, MonthOffset, DayOffset, HourOffset, SeqInMonth, SiparisDurumu, OdemeSenaryo, KargoSenaryo, SiparisNotu)
    VALUES
        (N'SIP-00000001', N'MUS-018', N'Eski Ev', N'DEP-GBZ', N'CAL-012', -1, 18, 10, 1, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Rapor penceresi öncesi tarihsel sipariş'),
        (N'SIP-00000002', N'MUS-030', N'Eski Ofis', N'DEP-GBZ', N'CAL-003', -1, 15, 11, 2, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Rapor penceresi öncesi tarihsel sipariş'),
        (N'SIP-00000003', N'MUS-019', N'Merkez Ofis', N'DEP-GBZ', N'CAL-001', -1, 12, 14, 3, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Rapor penceresi öncesi tarihsel sipariş'),
        (N'SIP-00000004', N'MUS-020', N'Merkez Ofis', N'DEP-ANK', N'CAL-002', -1, 8, 16, 4, 'TESLIM_EDILDI', 'FULL_MULTI', 'TESLIM_SINGLE', N'Rapor penceresi öncesi tarihsel sipariş'),
        (N'SIP-00000005', N'MUS-001', N'Ev', N'DEP-GBZ', N'CAL-008', -1, 4, 15, 5, 'IPTAL', 'UNPAID_NONE', 'UNSHIPPED_NONE', N'Rapor penceresi öncesi tarihsel sipariş'),
        (N'SIP-00000006', N'MUS-028', N'İzmir Klinikleri', N'DEP-IZM', N'CAL-002', 0, 0, 15, 1, 'KARGOLANDI', 'PARTIAL_MULTI', 'KARGOLANDI_SINGLE', N'Ay-00 dönem siparişi (İzmir)'),
        (N'SIP-00000007', N'MUS-007', N'Ev', N'DEP-GBZ', N'CAL-009', 0, 3, 17, 2, 'KARGOLANDI', 'FULL_MULTI', 'KARGOLANDI_SINGLE', N'Ay-00 dönem siparişi (Kocaeli)'),
        (N'SIP-00000008', N'MUS-020', N'Merkez Ofis', N'DEP-ANK', N'CAL-009', 0, 6, 9, 3, 'KARGOLANDI', 'FULL_SINGLE', 'MULTI_CANCEL_THEN_SHIP', N'Ay-00 dönem siparişi (Ankara)'),
        (N'SIP-00000009', N'MUS-022', N'Fabrika', N'DEP-GBZ', N'CAL-004', 0, 9, 11, 4, 'TESLIM_EDILDI', 'PARTIAL_SINGLE', 'TESLIM_SINGLE', N'Ay-00 dönem siparişi (Bursa)'),
        (N'SIP-00000010', N'MUS-007', N'Ev', N'DEP-BRS', N'CAL-010', 0, 12, 13, 5, 'TESLIM_EDILDI', 'PARTIAL_MULTI', 'TESLIM_SINGLE', N'Ay-00 dönem siparişi (Kocaeli)'),
        (N'SIP-00000011', N'MUS-020', N'Merkez Ofis', N'DEP-ANK', N'CAL-005', 0, 15, 15, 6, 'TESLIM_EDILDI', 'FULL_MULTI', 'TESLIM_SINGLE', N'Ay-00 dönem siparişi (Ankara)'),
        (N'SIP-00000012', N'MUS-028', N'İzmir Klinikleri', N'DEP-IZM', N'CAL-013', 0, 18, 17, 7, 'IPTAL', 'UNPAID_CANCELLED', 'UNSHIPPED_CANCEL_ROW', N'Ay-00 dönem siparişi (İzmir)'),
        (N'SIP-00000013', N'MUS-007', N'Ev', N'DEP-GBZ', N'CAL-008', 0, 21, 9, 8, 'TESLIM_EDILDI', 'UNPAID_NONE', 'TESLIM_SINGLE', N'Ay-00 dönem siparişi (Kocaeli)'),
        (N'SIP-00000014', N'MUS-020', N'Merkez Ofis', N'DEP-ANK', N'CAL-006', 0, 24, 11, 9, 'TESLIM_EDILDI', 'UNPAID_FAILED', 'TESLIM_SINGLE', N'Ay-00 dönem siparişi (Ankara)'),
        (N'SIP-00000015', N'MUS-028', N'İzmir Klinikleri', N'DEP-IZM', N'CAL-003', 0, 1, 13, 10, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-00 dönem siparişi (İzmir)'),
        (N'SIP-00000016', N'MUS-007', N'Ev', N'DEP-GBZ', N'CAL-007', 0, 4, 15, 11, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-00 dönem siparişi (Kocaeli)'),
        (N'SIP-00000017', N'MUS-022', N'Fabrika', N'DEP-GBZ', N'CAL-003', 0, 7, 17, 12, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-00 dönem siparişi (Bursa)'),
        (N'SIP-00000018', N'MUS-028', N'İzmir Klinikleri', N'DEP-IZM', N'CAL-003', 0, 10, 9, 13, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-00 dönem siparişi (İzmir)'),
        (N'SIP-00000019', N'MUS-007', N'Ev', N'DEP-GBZ', N'CAL-009', 0, 13, 11, 14, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-00 dönem siparişi (Kocaeli)'),
        (N'SIP-00000020', N'MUS-020', N'Merkez Ofis', N'DEP-ANK', N'CAL-009', 0, 16, 13, 15, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-00 dönem siparişi (Ankara)'),
        (N'SIP-00000021', N'MUS-028', N'İzmir Klinikleri', N'DEP-IZM', N'CAL-002', 0, 19, 15, 16, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-00 dönem siparişi (İzmir)'),
        (N'SIP-00000022', N'MUS-007', N'Ev', N'DEP-GBZ', N'CAL-010', 0, 22, 17, 17, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-00 dönem siparişi (Kocaeli)'),
        (N'SIP-00000023', N'MUS-020', N'Merkez Ofis', N'DEP-ANK', N'CAL-004', 0, 25, 9, 18, 'TESLIM_EDILDI', 'FULL_SINGLE', 'MULTI_CANCEL_THEN_DELIVER', N'Ay-00 dönem siparişi (Ankara)'),
        (N'SIP-00000024', N'MUS-020', N'Merkez Ofis', N'DEP-ANK', N'CAL-001', 1, 1, 13, 1, 'HAZIRLANIYOR', 'PARTIAL_SINGLE', 'HAZIRLANIYOR_ONLY', N'Ay-01 dönem siparişi (Ankara)'),
        (N'SIP-00000025', N'MUS-014', N'Aile Evi', N'DEP-ANK', N'CAL-008', 1, 4, 15, 2, 'HAZIRLANIYOR', 'UNPAID_PENDING', 'HAZIRLANIYOR_ONLY', N'Ay-01 dönem siparişi (Ankara)'),
        (N'SIP-00000026', N'MUS-015', N'Ev', N'DEP-IZM', N'CAL-008', 1, 7, 17, 3, 'KARGOLANDI', 'PARTIAL_MULTI', 'KARGOLANDI_SINGLE', N'Ay-01 dönem siparişi (Antalya)'),
        (N'SIP-00000027', N'MUS-002', N'Ofis', N'DEP-GBZ', N'CAL-015', 1, 10, 9, 4, 'KARGOLANDI', 'FULL_MULTI', 'KARGOLANDI_SINGLE', N'Ay-01 dönem siparişi (İstanbul)'),
        (N'SIP-00000028', N'MUS-014', N'Aile Evi', N'DEP-ANK', N'CAL-007', 1, 13, 11, 5, 'KARGOLANDI', 'FULL_SINGLE', 'KARGOLANDI_SINGLE', N'Ay-01 dönem siparişi (Ankara)'),
        (N'SIP-00000029', N'MUS-026', N'Showroom', N'DEP-GBZ', N'CAL-006', 1, 16, 13, 6, 'TESLIM_EDILDI', 'PARTIAL_SINGLE', 'MULTI_SPLIT_DELIVER', N'Ay-01 dönem siparişi (İstanbul)'),
        (N'SIP-00000030', N'MUS-002', N'Ofis', N'DEP-BRS', N'CAL-013', 1, 19, 15, 7, 'TESLIM_EDILDI', 'PARTIAL_MULTI', 'TESLIM_SINGLE', N'Ay-01 dönem siparişi (İstanbul)'),
        (N'SIP-00000031', N'MUS-015', N'Ev', N'DEP-IZM', N'CAL-009', 1, 22, 17, 8, 'TESLIM_EDILDI', 'FULL_MULTI', 'TESLIM_SINGLE', N'Ay-01 dönem siparişi (Antalya)'),
        (N'SIP-00000032', N'MUS-026', N'Showroom', N'DEP-GBZ', N'CAL-009', 1, 25, 9, 9, 'TESLIM_EDILDI', 'FULL_AFTER_FAIL', 'TESLIM_SINGLE', N'Ay-01 dönem siparişi (İstanbul)'),
        (N'SIP-00000033', N'MUS-002', N'Ofis', N'DEP-GBZ', N'CAL-013', 1, 2, 11, 10, 'TESLIM_EDILDI', 'UNPAID_NONE', 'TESLIM_SINGLE', N'Ay-01 dönem siparişi (İstanbul)'),
        (N'SIP-00000034', N'MUS-014', N'Aile Evi', N'DEP-ANK', N'CAL-010', 1, 5, 13, 11, 'IPTAL', 'UNPAID_CANCELLED', 'UNSHIPPED_NONE', N'Ay-01 dönem siparişi (Ankara)'),
        (N'SIP-00000035', N'MUS-026', N'Showroom', N'DEP-BRS', N'CAL-002', 1, 8, 15, 12, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-01 dönem siparişi (İstanbul)'),
        (N'SIP-00000036', N'MUS-015', N'Ev', N'DEP-IZM', N'CAL-014', 1, 11, 17, 13, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-01 dönem siparişi (Antalya)'),
        (N'SIP-00000037', N'MUS-014', N'Aile Evi', N'DEP-ANK', N'CAL-008', 1, 14, 9, 14, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-01 dönem siparişi (Ankara)'),
        (N'SIP-00000038', N'MUS-026', N'Showroom', N'DEP-GBZ', N'CAL-004', 1, 17, 11, 15, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-01 dönem siparişi (İstanbul)'),
        (N'SIP-00000039', N'MUS-002', N'Ofis', N'DEP-GBZ', N'CAL-016', 1, 20, 13, 16, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-01 dönem siparişi (İstanbul)'),
        (N'SIP-00000040', N'MUS-014', N'Aile Evi', N'DEP-ANK', N'CAL-007', 1, 23, 15, 17, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-01 dönem siparişi (Ankara)'),
        (N'SIP-00000041', N'MUS-026', N'Showroom', N'DEP-GBZ', N'CAL-005', 1, 0, 17, 18, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-01 dönem siparişi (İstanbul)'),
        (N'SIP-00000042', N'MUS-010', N'Yazlık', N'DEP-IZM', N'CAL-013', 2, 2, 11, 1, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-02 dönem siparişi (İzmir)'),
        (N'SIP-00000043', N'MUS-021', N'Merkez Ofis', N'DEP-IZM', N'CAL-006', 2, 5, 13, 2, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-02 dönem siparişi (İzmir)'),
        (N'SIP-00000044', N'MUS-029', N'Yedek DC', N'DEP-GBZ', N'CAL-009', 2, 8, 15, 3, 'HAZIRLANIYOR', 'PARTIAL_SINGLE', 'MULTI_CANCEL_THEN_PREP', N'Ay-02 dönem siparişi (İstanbul)'),
        (N'SIP-00000045', N'MUS-022', N'Fabrika', N'DEP-GBZ', N'CAL-003', 2, 11, 17, 4, 'HAZIRLANIYOR', 'UNPAID_PENDING', 'HAZIRLANIYOR_ONLY', N'Ay-02 dönem siparişi (Bursa)'),
        (N'SIP-00000046', N'MUS-021', N'Merkez Ofis', N'DEP-IZM', N'CAL-003', 2, 14, 9, 5, 'KARGOLANDI', 'PARTIAL_MULTI', 'KARGOLANDI_SINGLE', N'Ay-02 dönem siparişi (İzmir)'),
        (N'SIP-00000047', N'MUS-029', N'Yedek DC', N'DEP-GBZ', N'CAL-003', 2, 17, 11, 6, 'KARGOLANDI', 'FULL_MULTI', 'KARGOLANDI_SINGLE', N'Ay-02 dönem siparişi (İstanbul)'),
        (N'SIP-00000048', N'MUS-010', N'Yazlık', N'DEP-IZM', N'CAL-015', 2, 20, 13, 7, 'KARGOLANDI', 'UNPAID_FAILED', 'KARGOLANDI_SINGLE', N'Ay-02 dönem siparişi (İzmir)'),
        (N'SIP-00000049', N'MUS-021', N'Merkez Ofis', N'DEP-IZM', N'CAL-002', 2, 23, 15, 8, 'TESLIM_EDILDI', 'PARTIAL_SINGLE', 'TESLIM_SINGLE', N'Ay-02 dönem siparişi (İzmir)'),
        (N'SIP-00000050', N'MUS-029', N'Yedek DC', N'DEP-BRS', N'CAL-002', 2, 0, 17, 9, 'TESLIM_EDILDI', 'PARTIAL_MULTI', 'TESLIM_SINGLE', N'Ay-02 dönem siparişi (İstanbul)');

    INSERT INTO #OrderSeed (SiparisNo, MusteriKodu, AdresBasligi, DepoKodu, SicilNo, MonthOffset, DayOffset, HourOffset, SeqInMonth, SiparisDurumu, OdemeSenaryo, KargoSenaryo, SiparisNotu)
    VALUES
        (N'SIP-00000051', N'MUS-010', N'Yazlık', N'DEP-IZM', N'CAL-013', 2, 3, 9, 10, 'TESLIM_EDILDI', 'FULL_MULTI', 'TESLIM_SINGLE', N'Ay-02 dönem siparişi (İzmir)'),
        (N'SIP-00000052', N'MUS-021', N'Merkez Ofis', N'DEP-IZM', N'CAL-007', 2, 6, 11, 11, 'TESLIM_EDILDI', 'FULL_AFTER_FAIL', 'TESLIM_SINGLE', N'Ay-02 dönem siparişi (İzmir)'),
        (N'SIP-00000053', N'MUS-022', N'Fabrika', N'DEP-GBZ', N'CAL-004', 2, 9, 13, 12, 'TESLIM_EDILDI', 'UNPAID_NONE', 'TESLIM_SINGLE', N'Ay-02 dönem siparişi (Bursa)'),
        (N'SIP-00000054', N'MUS-010', N'Yazlık', N'DEP-IZM', N'CAL-014', 2, 12, 15, 13, 'TESLIM_EDILDI', 'UNPAID_FAILED', 'TESLIM_SINGLE', N'Ay-02 dönem siparişi (İzmir)'),
        (N'SIP-00000055', N'MUS-021', N'Merkez Ofis', N'DEP-IZM', N'CAL-004', 2, 15, 17, 14, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-02 dönem siparişi (İzmir)'),
        (N'SIP-00000056', N'MUS-029', N'Yedek DC', N'DEP-GBZ', N'CAL-009', 2, 18, 9, 15, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-02 dönem siparişi (İstanbul)'),
        (N'SIP-00000057', N'MUS-010', N'Yazlık', N'DEP-IZM', N'CAL-015', 2, 21, 11, 16, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-02 dönem siparişi (İzmir)'),
        (N'SIP-00000058', N'MUS-021', N'Merkez Ofis', N'DEP-IZM', N'CAL-006', 2, 24, 13, 17, 'IPTAL', 'UNPAID_CANCELLED', 'UNSHIPPED_NONE', N'Ay-02 dönem siparişi (İzmir)'),
        (N'SIP-00000059', N'MUS-029', N'Yedek DC', N'DEP-GBZ', N'CAL-006', 2, 1, 15, 18, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-02 dönem siparişi (İstanbul)'),
        (N'SIP-00000060', N'MUS-019', N'Merkez Ofis', N'DEP-BRS', N'CAL-001', 3, 3, 9, 1, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-03 dönem siparişi (İstanbul)'),
        (N'SIP-00000061', N'MUS-027', N'Veri Merkezi', N'DEP-ANK', N'CAL-003', 3, 6, 11, 2, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-03 dönem siparişi (Ankara)'),
        (N'SIP-00000062', N'MUS-026', N'Merkez Tesis', N'DEP-ANK', N'CAL-003', 3, 9, 13, 3, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-03 dönem siparişi (Gaziantep)'),
        (N'SIP-00000063', N'MUS-019', N'Merkez Ofis', N'DEP-GBZ', N'CAL-003', 3, 12, 15, 4, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-03 dönem siparişi (İstanbul)'),
        (N'SIP-00000064', N'MUS-027', N'Veri Merkezi', N'DEP-ANK', N'CAL-007', 3, 15, 17, 5, 'HAZIRLANIYOR', 'PARTIAL_SINGLE', 'HAZIRLANIYOR_ONLY', N'Ay-03 dönem siparişi (Ankara)'),
        (N'SIP-00000065', N'MUS-004', N'Ev', N'DEP-IZM', N'CAL-007', 3, 18, 9, 6, 'HAZIRLANIYOR', 'UNPAID_PENDING', 'HAZIRLANIYOR_ONLY', N'Ay-03 dönem siparişi (İzmir)'),
        (N'SIP-00000066', N'MUS-019', N'Merkez Ofis', N'DEP-GBZ', N'CAL-002', 3, 21, 11, 7, 'KARGOLANDI', 'PARTIAL_MULTI', 'KARGOLANDI_SINGLE', N'Ay-03 dönem siparişi (İstanbul)'),
        (N'SIP-00000067', N'MUS-026', N'Merkez Tesis', N'DEP-ANK', N'CAL-002', 3, 24, 13, 8, 'KARGOLANDI', 'FULL_MULTI', 'KARGOLANDI_SINGLE', N'Ay-03 dönem siparişi (Gaziantep)'),
        (N'SIP-00000068', N'MUS-004', N'Ev', N'DEP-IZM', N'CAL-009', 3, 1, 15, 9, 'KARGOLANDI', 'FULL_SINGLE', 'KARGOLANDI_SINGLE', N'Ay-03 dönem siparişi (İzmir)'),
        (N'SIP-00000069', N'MUS-019', N'Merkez Ofis', N'DEP-GBZ', N'CAL-004', 3, 4, 17, 10, 'TESLIM_EDILDI', 'PARTIAL_SINGLE', 'MULTI_CANCEL_THEN_DELIVER', N'Ay-03 dönem siparişi (İstanbul)'),
        (N'SIP-00000070', N'MUS-027', N'Veri Merkezi', N'DEP-ANK', N'CAL-004', 3, 7, 9, 11, 'TESLIM_EDILDI', 'PARTIAL_MULTI', 'TESLIM_SINGLE', N'Ay-03 dönem siparişi (Ankara)'),
        (N'SIP-00000071', N'MUS-004', N'Ev', N'DEP-IZM', N'CAL-011', 3, 10, 11, 12, 'TESLIM_EDILDI', 'FULL_MULTI', 'TESLIM_SINGLE', N'Ay-03 dönem siparişi (İzmir)'),
        (N'SIP-00000072', N'MUS-026', N'Merkez Tesis', N'DEP-ANK', N'CAL-013', 3, 13, 13, 13, 'TESLIM_EDILDI', 'FULL_AFTER_FAIL', 'TESLIM_SINGLE', N'Ay-03 dönem siparişi (Gaziantep)'),
        (N'SIP-00000073', N'MUS-027', N'Veri Merkezi', N'DEP-ANK', N'CAL-006', 3, 16, 15, 14, 'TESLIM_EDILDI', 'UNPAID_NONE', 'TESLIM_SINGLE', N'Ay-03 dönem siparişi (Ankara)'),
        (N'SIP-00000074', N'MUS-004', N'Ev', N'DEP-IZM', N'CAL-008', 3, 19, 17, 15, 'TESLIM_EDILDI', 'UNPAID_FAILED', 'TESLIM_SINGLE', N'Ay-03 dönem siparişi (İzmir)'),
        (N'SIP-00000075', N'MUS-019', N'Merkez Ofis', N'DEP-BRS', N'CAL-003', 3, 22, 9, 16, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-03 dönem siparişi (İstanbul)'),
        (N'SIP-00000076', N'MUS-027', N'Veri Merkezi', N'DEP-ANK', N'CAL-012', 3, 25, 11, 17, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-03 dönem siparişi (Ankara)'),
        (N'SIP-00000077', N'MUS-004', N'Ev', N'DEP-IZM', N'CAL-007', 3, 2, 13, 18, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-03 dönem siparişi (İzmir)'),
        (N'SIP-00000078', N'MUS-023', N'Ege Ofis', N'DEP-IZM', N'CAL-003', 4, 4, 17, 1, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-04 dönem siparişi (İzmir)'),
        (N'SIP-00000079', N'MUS-001', N'Yazlık', N'DEP-GBZ', N'CAL-009', 4, 7, 9, 2, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-04 dönem siparişi (Kocaeli)'),
        (N'SIP-00000080', N'MUS-012', N'Ev', N'DEP-IZM', N'CAL-009', 4, 10, 11, 3, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-04 dönem siparişi (İzmir)'),
        (N'SIP-00000081', N'MUS-022', N'Fabrika', N'DEP-GBZ', N'CAL-002', 4, 13, 13, 4, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-04 dönem siparişi (Bursa)'),
        (N'SIP-00000082', N'MUS-001', N'Yazlık', N'DEP-GBZ', N'CAL-010', 4, 16, 15, 5, 'IPTAL', 'UNPAID_CANCELLED', 'UNSHIPPED_NONE', N'Ay-04 dönem siparişi (Kocaeli)'),
        (N'SIP-00000083', N'MUS-012', N'Ev', N'DEP-IZM', N'CAL-011', 4, 19, 17, 6, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-04 dönem siparişi (İzmir)'),
        (N'SIP-00000084', N'MUS-023', N'Ege Ofis', N'DEP-IZM', N'CAL-014', 4, 22, 9, 7, 'HAZIRLANIYOR', 'PARTIAL_SINGLE', 'MULTI_CANCEL_THEN_PREP', N'Ay-04 dönem siparişi (İzmir)'),
        (N'SIP-00000085', N'MUS-001', N'Yazlık', N'DEP-BRS', N'CAL-008', 4, 25, 11, 8, 'HAZIRLANIYOR', 'UNPAID_PENDING', 'HAZIRLANIYOR_ONLY', N'Ay-04 dönem siparişi (Kocaeli)'),
        (N'SIP-00000086', N'MUS-012', N'Ev', N'DEP-IZM', N'CAL-008', 4, 2, 13, 9, 'KARGOLANDI', 'PARTIAL_MULTI', 'KARGOLANDI_SINGLE', N'Ay-04 dönem siparişi (İzmir)'),
        (N'SIP-00000087', N'MUS-023', N'Ege Ofis', N'DEP-IZM', N'CAL-005', 4, 5, 15, 10, 'KARGOLANDI', 'FULL_MULTI', 'KARGOLANDI_SINGLE', N'Ay-04 dönem siparişi (İzmir)'),
        (N'SIP-00000088', N'MUS-001', N'Yazlık', N'DEP-GBZ', N'CAL-007', 4, 8, 17, 11, 'KARGOLANDI', 'FULL_SINGLE', 'MULTI_CANCEL_THEN_SHIP', N'Ay-04 dönem siparişi (Kocaeli)'),
        (N'SIP-00000089', N'MUS-022', N'Fabrika', N'DEP-GBZ', N'CAL-006', 4, 11, 9, 12, 'TESLIM_EDILDI', 'PARTIAL_SINGLE', 'TESLIM_SINGLE', N'Ay-04 dönem siparişi (Bursa)'),
        (N'SIP-00000090', N'MUS-023', N'Ege Ofis', N'DEP-IZM', N'CAL-003', 4, 14, 11, 13, 'TESLIM_EDILDI', 'PARTIAL_MULTI', 'TESLIM_SINGLE', N'Ay-04 dönem siparişi (İzmir)'),
        (N'SIP-00000091', N'MUS-001', N'Yazlık', N'DEP-GBZ', N'CAL-009', 4, 17, 13, 14, 'TESLIM_EDILDI', 'FULL_MULTI', 'TESLIM_SINGLE', N'Ay-04 dönem siparişi (Kocaeli)'),
        (N'SIP-00000092', N'MUS-012', N'Ev', N'DEP-IZM', N'CAL-009', 4, 20, 15, 15, 'TESLIM_EDILDI', 'FULL_AFTER_FAIL', 'MULTI_CANCEL_THEN_DELIVER', N'Ay-04 dönem siparişi (İzmir)'),
        (N'SIP-00000093', N'MUS-023', N'Ege Ofis', N'DEP-IZM', N'CAL-003', 4, 23, 17, 16, 'TESLIM_EDILDI', 'UNPAID_NONE', 'TESLIM_SINGLE', N'Ay-04 dönem siparişi (İzmir)'),
        (N'SIP-00000094', N'MUS-001', N'Yazlık', N'DEP-GBZ', N'CAL-010', 4, 0, 9, 17, 'TESLIM_EDILDI', 'UNPAID_FAILED', 'TESLIM_SINGLE', N'Ay-04 dönem siparişi (Kocaeli)'),
        (N'SIP-00000095', N'MUS-012', N'Ev', N'DEP-IZM', N'CAL-011', 4, 3, 11, 18, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-04 dönem siparişi (İzmir)'),
        (N'SIP-00000096', N'MUS-028', N'İzmir Klinikleri', N'DEP-IZM', N'CAL-001', 5, 5, 15, 1, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-05 dönem siparişi (İzmir)'),
        (N'SIP-00000097', N'MUS-007', N'Ev', N'DEP-GBZ', N'CAL-008', 5, 8, 17, 2, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-05 dönem siparişi (Kocaeli)'),
        (N'SIP-00000098', N'MUS-021', N'Bölge Depo', N'DEP-IZM', N'CAL-004', 5, 11, 9, 3, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-05 dönem siparişi (Antalya)'),
        (N'SIP-00000099', N'MUS-028', N'İzmir Klinikleri', N'DEP-IZM', N'CAL-004', 5, 14, 11, 4, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-05 dönem siparişi (İzmir)'),
        (N'SIP-00000100', N'MUS-007', N'Ev', N'DEP-BRS', N'CAL-007', 5, 17, 13, 5, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-05 dönem siparişi (Kocaeli)');

    INSERT INTO #OrderSeed (SiparisNo, MusteriKodu, AdresBasligi, DepoKodu, SicilNo, MonthOffset, DayOffset, HourOffset, SeqInMonth, SiparisDurumu, OdemeSenaryo, KargoSenaryo, SiparisNotu)
    VALUES
        (N'SIP-00000101', N'MUS-020', N'Merkez Ofis', N'DEP-ANK', N'CAL-005', 5, 20, 15, 6, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-05 dönem siparişi (Ankara)'),
        (N'SIP-00000102', N'MUS-028', N'İzmir Klinikleri', N'DEP-IZM', N'CAL-005', 5, 23, 17, 7, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-05 dönem siparişi (İzmir)'),
        (N'SIP-00000103', N'MUS-021', N'Bölge Depo', N'DEP-IZM', N'CAL-006', 5, 0, 9, 8, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-05 dönem siparişi (Antalya)'),
        (N'SIP-00000104', N'MUS-020', N'Merkez Ofis', N'DEP-ANK', N'CAL-009', 5, 3, 11, 9, 'HAZIRLANIYOR', 'PARTIAL_SINGLE', 'HAZIRLANIYOR_ONLY', N'Ay-05 dönem siparişi (Ankara)'),
        (N'SIP-00000105', N'MUS-028', N'İzmir Klinikleri', N'DEP-IZM', N'CAL-003', 5, 6, 13, 10, 'HAZIRLANIYOR', 'UNPAID_PENDING', 'HAZIRLANIYOR_ONLY', N'Ay-05 dönem siparişi (İzmir)'),
        (N'SIP-00000106', N'MUS-007', N'Ev', N'DEP-GBZ', N'CAL-010', 5, 9, 15, 11, 'IPTAL', 'UNPAID_CANCELLED', 'UNSHIPPED_NONE', N'Ay-05 dönem siparişi (Kocaeli)'),
        (N'SIP-00000107', N'MUS-020', N'Merkez Ofis', N'DEP-ANK', N'CAL-003', 5, 12, 17, 12, 'KARGOLANDI', 'FULL_MULTI', 'KARGOLANDI_SINGLE', N'Ay-05 dönem siparişi (Ankara)'),
        (N'SIP-00000108', N'MUS-021', N'Bölge Depo', N'DEP-IZM', N'CAL-015', 5, 15, 9, 13, 'KARGOLANDI', 'UNPAID_FAILED', 'KARGOLANDI_SINGLE', N'Ay-05 dönem siparişi (Antalya)'),
        (N'SIP-00000109', N'MUS-007', N'Ev', N'DEP-GBZ', N'CAL-008', 5, 18, 11, 14, 'TESLIM_EDILDI', 'PARTIAL_SINGLE', 'TESLIM_SINGLE', N'Ay-05 dönem siparişi (Kocaeli)'),
        (N'SIP-00000110', N'MUS-020', N'Merkez Ofis', N'DEP-ANK', N'CAL-002', 5, 21, 13, 15, 'TESLIM_EDILDI', 'PARTIAL_MULTI', 'TESLIM_SINGLE', N'Ay-05 dönem siparişi (Ankara)'),
        (N'SIP-00000111', N'MUS-028', N'İzmir Klinikleri', N'DEP-IZM', N'CAL-002', 5, 24, 15, 16, 'TESLIM_EDILDI', 'FULL_MULTI', 'TESLIM_SINGLE', N'Ay-05 dönem siparişi (İzmir)'),
        (N'SIP-00000112', N'MUS-007', N'Ev', N'DEP-GBZ', N'CAL-012', 5, 1, 17, 17, 'TESLIM_EDILDI', 'FULL_AFTER_FAIL', 'TESLIM_SINGLE', N'Ay-05 dönem siparişi (Kocaeli)'),
        (N'SIP-00000113', N'MUS-020', N'Merkez Ofis', N'DEP-ANK', N'CAL-004', 5, 4, 9, 18, 'TESLIM_EDILDI', 'UNPAID_NONE', 'TESLIM_SINGLE', N'Ay-05 dönem siparişi (Ankara)'),
        (N'SIP-00000114', N'MUS-002', N'Ofis', N'DEP-GBZ', N'CAL-014', 6, 6, 13, 1, 'TESLIM_EDILDI', 'UNPAID_FAILED', 'TESLIM_SINGLE', N'Ay-06 dönem siparişi (İstanbul)'),
        (N'SIP-00000115', N'MUS-014', N'Aile Evi', N'DEP-ANK', N'CAL-009', 6, 9, 15, 2, 'TESLIM_EDILDI', 'FULL_SINGLE', 'MULTI_CANCEL_THEN_DELIVER', N'Ay-06 dönem siparişi (Ankara)'),
        (N'SIP-00000116', N'MUS-026', N'Showroom', N'DEP-GBZ', N'CAL-009', 6, 12, 17, 3, 'TESLIM_EDILDI', 'FULL_SINGLE', 'MULTI_SPLIT_DELIVER', N'Ay-06 dönem siparişi (İstanbul)'),
        (N'SIP-00000117', N'MUS-022', N'Fabrika', N'DEP-GBZ', N'CAL-005', 6, 15, 9, 4, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-06 dönem siparişi (Bursa)'),
        (N'SIP-00000118', N'MUS-014', N'Aile Evi', N'DEP-ANK', N'CAL-010', 6, 18, 11, 5, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-06 dönem siparişi (Ankara)'),
        (N'SIP-00000119', N'MUS-026', N'Showroom', N'DEP-GBZ', N'CAL-006', 6, 21, 13, 6, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-06 dönem siparişi (İstanbul)'),
        (N'SIP-00000120', N'MUS-002', N'Ofis', N'DEP-BRS', N'CAL-013', 6, 24, 15, 7, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-06 dönem siparişi (İstanbul)'),
        (N'SIP-00000121', N'MUS-014', N'Aile Evi', N'DEP-ANK', N'CAL-008', 6, 1, 17, 8, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-06 dönem siparişi (Ankara)'),
        (N'SIP-00000122', N'MUS-026', N'Showroom', N'DEP-GBZ', N'CAL-003', 6, 4, 9, 9, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-06 dönem siparişi (İstanbul)'),
        (N'SIP-00000123', N'MUS-002', N'Ofis', N'DEP-GBZ', N'CAL-013', 6, 7, 11, 10, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-06 dönem siparişi (İstanbul)'),
        (N'SIP-00000124', N'MUS-014', N'Aile Evi', N'DEP-ANK', N'CAL-007', 6, 10, 13, 11, 'HAZIRLANIYOR', 'PARTIAL_SINGLE', 'MULTI_CANCEL_THEN_PREP', N'Ay-06 dönem siparişi (Ankara)'),
        (N'SIP-00000125', N'MUS-022', N'Fabrika', N'DEP-GBZ', N'CAL-002', 6, 13, 15, 12, 'HAZIRLANIYOR', 'UNPAID_PENDING', 'HAZIRLANIYOR_ONLY', N'Ay-06 dönem siparişi (Bursa)'),
        (N'SIP-00000126', N'MUS-002', N'Ofis', N'DEP-GBZ', N'CAL-014', 6, 16, 17, 13, 'KARGOLANDI', 'PARTIAL_MULTI', 'KARGOLANDI_SINGLE', N'Ay-06 dönem siparişi (İstanbul)'),
        (N'SIP-00000127', N'MUS-014', N'Aile Evi', N'DEP-ANK', N'CAL-009', 6, 19, 9, 14, 'KARGOLANDI', 'FULL_MULTI', 'KARGOLANDI_SINGLE', N'Ay-06 dönem siparişi (Ankara)'),
        (N'SIP-00000128', N'MUS-026', N'Showroom', N'DEP-GBZ', N'CAL-009', 6, 22, 11, 15, 'KARGOLANDI', 'FULL_SINGLE', 'KARGOLANDI_SINGLE', N'Ay-06 dönem siparişi (İstanbul)'),
        (N'SIP-00000129', N'MUS-002', N'Ofis', N'DEP-GBZ', N'CAL-016', 6, 25, 13, 16, 'TESLIM_EDILDI', 'PARTIAL_SINGLE', 'TESLIM_SINGLE', N'Ay-06 dönem siparişi (İstanbul)'),
        (N'SIP-00000130', N'MUS-014', N'Aile Evi', N'DEP-ANK', N'CAL-010', 6, 2, 15, 17, 'IPTAL', 'UNPAID_CANCELLED', 'UNSHIPPED_NONE', N'Ay-06 dönem siparişi (Ankara)'),
        (N'SIP-00000131', N'MUS-026', N'Showroom', N'DEP-GBZ', N'CAL-005', 6, 5, 17, 18, 'TESLIM_EDILDI', 'FULL_MULTI', 'TESLIM_SINGLE', N'Ay-06 dönem siparişi (İstanbul)'),
        (N'SIP-00000132', N'MUS-026', N'Merkez Tesis', N'DEP-ANK', N'CAL-001', 7, 7, 11, 1, 'TESLIM_EDILDI', 'FULL_AFTER_FAIL', 'TESLIM_SINGLE', N'Ay-07 dönem siparişi (Gaziantep)'),
        (N'SIP-00000133', N'MUS-021', N'Merkez Ofis', N'DEP-IZM', N'CAL-006', 7, 10, 13, 2, 'TESLIM_EDILDI', 'UNPAID_NONE', 'TESLIM_SINGLE', N'Ay-07 dönem siparişi (İzmir)'),
        (N'SIP-00000134', N'MUS-008', N'Ev', N'DEP-ANK', N'CAL-008', 7, 13, 15, 3, 'TESLIM_EDILDI', 'UNPAID_FAILED', 'TESLIM_SINGLE', N'Ay-07 dönem siparişi (Adana)'),
        (N'SIP-00000135', N'MUS-010', N'Yazlık', N'DEP-IZM', N'CAL-014', 7, 16, 17, 4, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-07 dönem siparişi (İzmir)'),
        (N'SIP-00000136', N'MUS-021', N'Merkez Ofis', N'DEP-IZM', N'CAL-007', 7, 19, 9, 5, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-07 dönem siparişi (İzmir)'),
        (N'SIP-00000137', N'MUS-029', N'Yedek DC', N'DEP-GBZ', N'CAL-003', 7, 22, 11, 6, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-07 dönem siparişi (İstanbul)'),
        (N'SIP-00000138', N'MUS-010', N'Yazlık', N'DEP-IZM', N'CAL-015', 7, 25, 13, 7, 'TESLIM_EDILDI', 'FULL_SINGLE', 'MULTI_CANCEL_THEN_DELIVER', N'Ay-07 dönem siparişi (İzmir)'),
        (N'SIP-00000139', N'MUS-008', N'Ev', N'DEP-ANK', N'CAL-009', 7, 2, 15, 8, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-07 dönem siparişi (Adana)'),
        (N'SIP-00000140', N'MUS-029', N'Yedek DC', N'DEP-BRS', N'CAL-009', 7, 5, 17, 9, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-07 dönem siparişi (İstanbul)'),
        (N'SIP-00000141', N'MUS-010', N'Yazlık', N'DEP-IZM', N'CAL-013', 7, 8, 9, 10, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-07 dönem siparişi (İzmir)'),
        (N'SIP-00000142', N'MUS-021', N'Merkez Ofis', N'DEP-IZM', N'CAL-002', 7, 11, 11, 11, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-07 dönem siparişi (İzmir)'),
        (N'SIP-00000143', N'MUS-029', N'Yedek DC', N'DEP-GBZ', N'CAL-004', 7, 14, 13, 12, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-07 dönem siparişi (İstanbul)'),
        (N'SIP-00000144', N'MUS-008', N'Ev', N'DEP-ANK', N'CAL-014', 7, 17, 15, 13, 'HAZIRLANIYOR', 'PARTIAL_SINGLE', 'HAZIRLANIYOR_ONLY', N'Ay-07 dönem siparişi (Adana)'),
        (N'SIP-00000145', N'MUS-021', N'Merkez Ofis', N'DEP-IZM', N'CAL-004', 7, 20, 17, 14, 'HAZIRLANIYOR', 'UNPAID_PENDING', 'HAZIRLANIYOR_ONLY', N'Ay-07 dönem siparişi (İzmir)'),
        (N'SIP-00000146', N'MUS-029', N'Yedek DC', N'DEP-GBZ', N'CAL-005', 7, 23, 9, 15, 'KARGOLANDI', 'PARTIAL_MULTI', 'KARGOLANDI_SINGLE', N'Ay-07 dönem siparişi (İstanbul)'),
        (N'SIP-00000147', N'MUS-010', N'Yazlık', N'DEP-IZM', N'CAL-015', 7, 0, 11, 16, 'KARGOLANDI', 'FULL_MULTI', 'KARGOLANDI_SINGLE', N'Ay-07 dönem siparişi (İzmir)'),
        (N'SIP-00000148', N'MUS-021', N'Merkez Ofis', N'DEP-IZM', N'CAL-007', 7, 3, 13, 17, 'KARGOLANDI', 'FULL_SINGLE', 'KARGOLANDI_SINGLE', N'Ay-07 dönem siparişi (İzmir)'),
        (N'SIP-00000149', N'MUS-029', N'Yedek DC', N'DEP-GBZ', N'CAL-006', 7, 6, 15, 18, 'TESLIM_EDILDI', 'PARTIAL_SINGLE', 'TESLIM_SINGLE', N'Ay-07 dönem siparişi (İstanbul)'),
        (N'SIP-00000150', N'MUS-019', N'Merkez Ofis', N'DEP-BRS', N'CAL-003', 8, 8, 9, 1, 'TESLIM_EDILDI', 'PARTIAL_MULTI', 'TESLIM_SINGLE', N'Ay-08 dönem siparişi (İstanbul)');

    INSERT INTO #OrderSeed (SiparisNo, MusteriKodu, AdresBasligi, DepoKodu, SicilNo, MonthOffset, DayOffset, HourOffset, SeqInMonth, SiparisDurumu, OdemeSenaryo, KargoSenaryo, SiparisNotu)
    VALUES
        (N'SIP-00000151', N'MUS-027', N'Veri Merkezi', N'DEP-ANK', N'CAL-003', 8, 11, 11, 2, 'TESLIM_EDILDI', 'FULL_MULTI', 'TESLIM_SINGLE', N'Ay-08 dönem siparişi (Ankara)'),
        (N'SIP-00000152', N'MUS-004', N'Ev', N'DEP-IZM', N'CAL-009', 8, 14, 13, 3, 'TESLIM_EDILDI', 'FULL_AFTER_FAIL', 'TESLIM_SINGLE', N'Ay-08 dönem siparişi (İzmir)'),
        (N'SIP-00000153', N'MUS-022', N'Fabrika', N'DEP-GBZ', N'CAL-003', 8, 17, 15, 4, 'TESLIM_EDILDI', 'UNPAID_NONE', 'TESLIM_SINGLE', N'Ay-08 dönem siparişi (Bursa)'),
        (N'SIP-00000154', N'MUS-027', N'Veri Merkezi', N'DEP-ANK', N'CAL-002', 8, 20, 17, 5, 'IPTAL', 'UNPAID_CANCELLED', 'UNSHIPPED_NONE', N'Ay-08 dönem siparişi (Ankara)'),
        (N'SIP-00000155', N'MUS-004', N'Ev', N'DEP-IZM', N'CAL-011', 8, 23, 9, 6, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-08 dönem siparişi (İzmir)'),
        (N'SIP-00000156', N'MUS-019', N'Merkez Ofis', N'DEP-GBZ', N'CAL-014', 8, 0, 11, 7, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-08 dönem siparişi (İstanbul)'),
        (N'SIP-00000157', N'MUS-027', N'Veri Merkezi', N'DEP-ANK', N'CAL-002', 8, 3, 13, 8, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-08 dönem siparişi (Ankara)'),
        (N'SIP-00000158', N'MUS-004', N'Ev', N'DEP-IZM', N'CAL-008', 8, 6, 15, 9, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-08 dönem siparişi (İzmir)'),
        (N'SIP-00000159', N'MUS-019', N'Merkez Ofis', N'DEP-GBZ', N'CAL-004', 8, 9, 17, 10, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-08 dönem siparişi (İstanbul)'),
        (N'SIP-00000160', N'MUS-027', N'Veri Merkezi', N'DEP-ANK', N'CAL-007', 8, 12, 9, 11, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-08 dönem siparişi (Ankara)'),
        (N'SIP-00000161', N'MUS-022', N'Fabrika', N'DEP-GBZ', N'CAL-005', 8, 15, 11, 12, 'TESLIM_EDILDI', 'FULL_SINGLE', 'MULTI_CANCEL_THEN_DELIVER', N'Ay-08 dönem siparişi (Bursa)'),
        (N'SIP-00000162', N'MUS-019', N'Merkez Ofis', N'DEP-GBZ', N'CAL-005', 8, 18, 13, 13, 'ONAYLANDI', 'UNPAID_NONE', 'UNSHIPPED_NONE', N'Ay-08 dönem siparişi (İstanbul)'),
        (N'SIP-00000163', N'MUS-027', N'Veri Merkezi', N'DEP-ANK', N'CAL-006', 8, 21, 15, 14, 'ONAYLANDI', 'PARTIAL_SINGLE', 'UNSHIPPED_NONE', N'Ay-08 dönem siparişi (Ankara)'),
        (N'SIP-00000164', N'MUS-004', N'Ev', N'DEP-IZM', N'CAL-009', 8, 24, 17, 15, 'HAZIRLANIYOR', 'PARTIAL_SINGLE', 'MULTI_CANCEL_THEN_PREP', N'Ay-08 dönem siparişi (İzmir)'),
        (N'SIP-00000165', N'MUS-019', N'Merkez Ofis', N'DEP-BRS', N'CAL-003', 8, 1, 9, 16, 'HAZIRLANIYOR', 'UNPAID_PENDING', 'HAZIRLANIYOR_ONLY', N'Ay-08 dönem siparişi (İstanbul)'),
        (N'SIP-00000166', N'MUS-027', N'Veri Merkezi', N'DEP-ANK', N'CAL-003', 8, 4, 11, 17, 'KARGOLANDI', 'PARTIAL_MULTI', 'KARGOLANDI_SINGLE', N'Ay-08 dönem siparişi (Ankara)'),
        (N'SIP-00000167', N'MUS-004', N'Ev', N'DEP-IZM', N'CAL-011', 8, 7, 13, 18, 'KARGOLANDI', 'FULL_MULTI', 'KARGOLANDI_SINGLE', N'Ay-08 dönem siparişi (İzmir)'),
        (N'SIP-00000168', N'MUS-023', N'Ege Ofis', N'DEP-IZM', N'CAL-001', 9, 9, 17, 1, 'KARGOLANDI', 'UNPAID_FAILED', 'MULTI_CANCEL_THEN_SHIP', N'Ay-09 dönem siparişi (İzmir)'),
        (N'SIP-00000169', N'MUS-001', N'Yazlık', N'DEP-GBZ', N'CAL-008', 9, 12, 9, 2, 'TESLIM_EDILDI', 'PARTIAL_SINGLE', 'TESLIM_SINGLE', N'Ay-09 dönem siparişi (Kocaeli)'),
        (N'SIP-00000170', N'MUS-025', N'Fabrika', N'DEP-ANK', N'CAL-002', 9, 15, 11, 3, 'TESLIM_EDILDI', 'PARTIAL_MULTI', 'TESLIM_SINGLE', N'Ay-09 dönem siparişi (Adana)'),
        (N'SIP-00000171', N'MUS-023', N'Ege Ofis', N'DEP-IZM', N'CAL-002', 9, 18, 13, 4, 'TESLIM_EDILDI', 'FULL_MULTI', 'TESLIM_SINGLE', N'Ay-09 dönem siparişi (İzmir)'),
        (N'SIP-00000172', N'MUS-001', N'Yazlık', N'DEP-GBZ', N'CAL-007', 9, 21, 15, 5, 'TESLIM_EDILDI', 'FULL_AFTER_FAIL', 'TESLIM_SINGLE', N'Ay-09 dönem siparişi (Kocaeli)'),
        (N'SIP-00000173', N'MUS-012', N'Ev', N'DEP-IZM', N'CAL-007', 9, 24, 17, 6, 'TESLIM_EDILDI', 'UNPAID_NONE', 'TESLIM_SINGLE', N'Ay-09 dönem siparişi (İzmir)'),
        (N'SIP-00000174', N'MUS-023', N'Ege Ofis', N'DEP-IZM', N'CAL-004', 9, 1, 9, 7, 'TESLIM_EDILDI', 'UNPAID_FAILED', 'MULTI_SPLIT_DELIVER', N'Ay-09 dönem siparişi (İzmir)'),
        (N'SIP-00000175', N'MUS-025', N'Fabrika', N'DEP-ANK', N'CAL-004', 9, 4, 11, 8, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-09 dönem siparişi (Adana)'),
        (N'SIP-00000176', N'MUS-012', N'Ev', N'DEP-IZM', N'CAL-009', 9, 7, 13, 9, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-09 dönem siparişi (İzmir)'),
        (N'SIP-00000177', N'MUS-023', N'Ege Ofis', N'DEP-IZM', N'CAL-005', 9, 10, 15, 10, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-09 dönem siparişi (İzmir)'),
        (N'SIP-00000178', N'MUS-001', N'Yazlık', N'DEP-GBZ', N'CAL-010', 9, 13, 17, 11, 'IPTAL', 'UNPAID_CANCELLED', 'UNSHIPPED_NONE', N'Ay-09 dönem siparişi (Kocaeli)'),
        (N'SIP-00000179', N'MUS-012', N'Ev', N'DEP-IZM', N'CAL-011', 9, 16, 9, 12, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-09 dönem siparişi (İzmir)'),
        (N'SIP-00000180', N'MUS-025', N'Fabrika', N'DEP-ANK', N'CAL-013', 9, 19, 11, 13, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-09 dönem siparişi (Adana)'),
        (N'SIP-00000181', N'MUS-001', N'Yazlık', N'DEP-GBZ', N'CAL-008', 9, 22, 13, 14, 'BEKLEMEDE', 'UNPAID_NONE', 'UNSHIPPED_NONE', N'Ay-09 dönem siparişi (Kocaeli)'),
        (N'SIP-00000182', N'MUS-012', N'Ev', N'DEP-IZM', N'CAL-008', 9, 25, 15, 15, 'ONAYLANDI', 'UNPAID_NONE', 'UNSHIPPED_NONE', N'Ay-09 dönem siparişi (İzmir)'),
        (N'SIP-00000183', N'MUS-023', N'Ege Ofis', N'DEP-IZM', N'CAL-003', 9, 2, 17, 16, 'ONAYLANDI', 'PARTIAL_SINGLE', 'UNSHIPPED_NONE', N'Ay-09 dönem siparişi (İzmir)'),
        (N'SIP-00000184', N'MUS-001', N'Yazlık', N'DEP-GBZ', N'CAL-007', 9, 5, 9, 17, 'HAZIRLANIYOR', 'PARTIAL_SINGLE', 'HAZIRLANIYOR_ONLY', N'Ay-09 dönem siparişi (Kocaeli)'),
        (N'SIP-00000185', N'MUS-012', N'Ev', N'DEP-IZM', N'CAL-007', 9, 8, 11, 18, 'HAZIRLANIYOR', 'UNPAID_PENDING', 'HAZIRLANIYOR_ONLY', N'Ay-09 dönem siparişi (İzmir)'),
        (N'SIP-00000186', N'MUS-028', N'İzmir Klinikleri', N'DEP-IZM', N'CAL-001', 10, 10, 15, 1, 'KARGOLANDI', 'PARTIAL_MULTI', 'KARGOLANDI_SINGLE', N'Ay-10 dönem siparişi (İzmir)'),
        (N'SIP-00000187', N'MUS-007', N'Ev', N'DEP-GBZ', N'CAL-009', 10, 13, 17, 2, 'KARGOLANDI', 'FULL_MULTI', 'KARGOLANDI_SINGLE', N'Ay-10 dönem siparişi (Kocaeli)'),
        (N'SIP-00000188', N'MUS-020', N'Merkez Ofis', N'DEP-ANK', N'CAL-009', 10, 16, 9, 3, 'KARGOLANDI', 'FULL_SINGLE', 'KARGOLANDI_SINGLE', N'Ay-10 dönem siparişi (Ankara)'),
        (N'SIP-00000189', N'MUS-022', N'Fabrika', N'DEP-GBZ', N'CAL-004', 10, 19, 11, 4, 'TESLIM_EDILDI', 'PARTIAL_SINGLE', 'TESLIM_SINGLE', N'Ay-10 dönem siparişi (Bursa)'),
        (N'SIP-00000190', N'MUS-007', N'Ev', N'DEP-BRS', N'CAL-010', 10, 22, 13, 5, 'TESLIM_EDILDI', 'PARTIAL_MULTI', 'TESLIM_SINGLE', N'Ay-10 dönem siparişi (Kocaeli)'),
        (N'SIP-00000191', N'MUS-020', N'Merkez Ofis', N'DEP-ANK', N'CAL-005', 10, 25, 15, 6, 'TESLIM_EDILDI', 'FULL_MULTI', 'TESLIM_SINGLE', N'Ay-10 dönem siparişi (Ankara)'),
        (N'SIP-00000192', N'MUS-028', N'İzmir Klinikleri', N'DEP-IZM', N'CAL-013', 10, 2, 17, 7, 'TESLIM_EDILDI', 'FULL_AFTER_FAIL', 'TESLIM_SINGLE', N'Ay-10 dönem siparişi (İzmir)'),
        (N'SIP-00000193', N'MUS-007', N'Ev', N'DEP-GBZ', N'CAL-008', 10, 5, 9, 8, 'TESLIM_EDILDI', 'UNPAID_NONE', 'TESLIM_SINGLE', N'Ay-10 dönem siparişi (Kocaeli)'),
        (N'SIP-00000194', N'MUS-020', N'Merkez Ofis', N'DEP-ANK', N'CAL-006', 10, 8, 11, 9, 'TESLIM_EDILDI', 'UNPAID_FAILED', 'TESLIM_SINGLE', N'Ay-10 dönem siparişi (Ankara)'),
        (N'SIP-00000195', N'MUS-028', N'İzmir Klinikleri', N'DEP-IZM', N'CAL-003', 10, 11, 13, 10, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-10 dönem siparişi (İzmir)'),
        (N'SIP-00000196', N'MUS-007', N'Ev', N'DEP-GBZ', N'CAL-007', 10, 14, 15, 11, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-10 dönem siparişi (Kocaeli)'),
        (N'SIP-00000197', N'MUS-022', N'Fabrika', N'DEP-GBZ', N'CAL-003', 10, 17, 17, 12, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-10 dönem siparişi (Bursa)'),
        (N'SIP-00000198', N'MUS-028', N'İzmir Klinikleri', N'DEP-IZM', N'CAL-003', 10, 20, 9, 13, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-10 dönem siparişi (İzmir)'),
        (N'SIP-00000199', N'MUS-007', N'Ev', N'DEP-GBZ', N'CAL-009', 10, 23, 11, 14, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-10 dönem siparişi (Kocaeli)'),
        (N'SIP-00000200', N'MUS-020', N'Merkez Ofis', N'DEP-ANK', N'CAL-009', 10, 0, 13, 15, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-10 dönem siparişi (Ankara)');

    INSERT INTO #OrderSeed (SiparisNo, MusteriKodu, AdresBasligi, DepoKodu, SicilNo, MonthOffset, DayOffset, HourOffset, SeqInMonth, SiparisDurumu, OdemeSenaryo, KargoSenaryo, SiparisNotu)
    VALUES
        (N'SIP-00000201', N'MUS-028', N'İzmir Klinikleri', N'DEP-IZM', N'CAL-002', 10, 3, 15, 16, 'BEKLEMEDE', 'UNPAID_NONE', 'UNSHIPPED_NONE', N'Ay-10 dönem siparişi (İzmir)'),
        (N'SIP-00000202', N'MUS-007', N'Ev', N'DEP-GBZ', N'CAL-010', 10, 6, 17, 17, 'IPTAL', 'UNPAID_CANCELLED', 'UNSHIPPED_NONE', N'Ay-10 dönem siparişi (Kocaeli)'),
        (N'SIP-00000203', N'MUS-020', N'Merkez Ofis', N'DEP-ANK', N'CAL-004', 10, 9, 9, 18, 'ONAYLANDI', 'PARTIAL_SINGLE', 'UNSHIPPED_NONE', N'Ay-10 dönem siparişi (Ankara)'),
        (N'SIP-00000204', N'MUS-002', N'Ofis', N'DEP-GBZ', N'CAL-014', 11, 11, 13, 1, 'BEKLEMEDE', 'UNPAID_NONE', 'UNSHIPPED_NONE', N'Ay-11 dönem siparişi (İstanbul)'),
        (N'SIP-00000205', N'MUS-014', N'Aile Evi', N'DEP-ANK', N'CAL-008', 11, 14, 15, 2, 'BEKLEMEDE', 'UNPAID_NONE', 'UNSHIPPED_NONE', N'Ay-11 dönem siparişi (Ankara)'),
        (N'SIP-00000206', N'MUS-015', N'Ev', N'DEP-IZM', N'CAL-008', 11, 17, 17, 3, 'BEKLEMEDE', 'UNPAID_PENDING', 'UNSHIPPED_NONE', N'Ay-11 dönem siparişi (Antalya)'),
        (N'SIP-00000207', N'MUS-002', N'Ofis', N'DEP-GBZ', N'CAL-015', 11, 20, 9, 4, 'BEKLEMEDE', 'UNPAID_PENDING', 'UNSHIPPED_NONE', N'Ay-11 dönem siparişi (İstanbul)'),
        (N'SIP-00000208', N'MUS-014', N'Aile Evi', N'DEP-ANK', N'CAL-007', 11, 23, 11, 5, 'ONAYLANDI', 'PARTIAL_SINGLE', 'UNSHIPPED_NONE', N'Ay-11 dönem siparişi (Ankara)'),
        (N'SIP-00000209', N'MUS-026', N'Showroom', N'DEP-GBZ', N'CAL-006', 11, 0, 13, 6, 'ONAYLANDI', 'UNPAID_FAILED', 'UNSHIPPED_NONE', N'Ay-11 dönem siparişi (İstanbul)'),
        (N'SIP-00000210', N'MUS-002', N'Ofis', N'DEP-BRS', N'CAL-013', 11, 3, 15, 7, 'ONAYLANDI', 'PARTIAL_SINGLE', 'UNSHIPPED_NONE', N'Ay-11 dönem siparişi (İstanbul)'),
        (N'SIP-00000211', N'MUS-015', N'Ev', N'DEP-IZM', N'CAL-009', 11, 6, 17, 8, 'ONAYLANDI', 'UNPAID_FAILED', 'UNSHIPPED_NONE', N'Ay-11 dönem siparişi (Antalya)'),
        (N'SIP-00000212', N'MUS-026', N'Showroom', N'DEP-GBZ', N'CAL-009', 11, 9, 9, 9, 'HAZIRLANIYOR', 'FULL_SINGLE', 'HAZIRLANIYOR_ONLY', N'Ay-11 dönem siparişi (İstanbul)'),
        (N'SIP-00000213', N'MUS-002', N'Ofis', N'DEP-GBZ', N'CAL-013', 11, 12, 11, 10, 'HAZIRLANIYOR', 'PARTIAL_MULTI', 'HAZIRLANIYOR_ONLY', N'Ay-11 dönem siparişi (İstanbul)'),
        (N'SIP-00000214', N'MUS-014', N'Aile Evi', N'DEP-ANK', N'CAL-010', 11, 15, 13, 11, 'HAZIRLANIYOR', 'FULL_SINGLE', 'HAZIRLANIYOR_ONLY', N'Ay-11 dönem siparişi (Ankara)'),
        (N'SIP-00000215', N'MUS-026', N'Showroom', N'DEP-BRS', N'CAL-002', 11, 18, 15, 12, 'HAZIRLANIYOR', 'PARTIAL_MULTI', 'HAZIRLANIYOR_ONLY', N'Ay-11 dönem siparişi (İstanbul)'),
        (N'SIP-00000216', N'MUS-015', N'Ev', N'DEP-IZM', N'CAL-014', 11, 21, 17, 13, 'KARGOLANDI', 'FULL_MULTI', 'KARGOLANDI_SINGLE', N'Ay-11 dönem siparişi (Antalya)'),
        (N'SIP-00000217', N'MUS-014', N'Aile Evi', N'DEP-ANK', N'CAL-008', 11, 24, 9, 14, 'KARGOLANDI', 'PARTIAL_SINGLE', 'KARGOLANDI_SINGLE', N'Ay-11 dönem siparişi (Ankara)'),
        (N'SIP-00000218', N'MUS-026', N'Showroom', N'DEP-GBZ', N'CAL-004', 11, 1, 11, 15, 'KARGOLANDI', 'PARTIAL_SINGLE', 'KARGOLANDI_SINGLE', N'Ay-11 dönem siparişi (İstanbul)'),
        (N'SIP-00000219', N'MUS-002', N'Ofis', N'DEP-GBZ', N'CAL-016', 11, 4, 13, 16, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-11 dönem siparişi (İstanbul)'),
        (N'SIP-00000220', N'MUS-014', N'Aile Evi', N'DEP-ANK', N'CAL-007', 11, 7, 15, 17, 'TESLIM_EDILDI', 'FULL_SINGLE', 'TESLIM_SINGLE', N'Ay-11 dönem siparişi (Ankara)');

    INSERT INTO #OrderLineSeed (SiparisNo, StokKodu, Miktar, SnapshotFiyat)
    VALUES
        (N'SIP-00000001', N'URN-033', 2.00, 450.0000),
        (N'SIP-00000001', N'URN-009', 1.00, 2890.0000),
        (N'SIP-00000002', N'URN-017', 5.00, 820.0000),
        (N'SIP-00000002', N'URN-018', 2.00, 3450.0000),
        (N'SIP-00000003', N'URN-003', 2.00, 26500.0000),
        (N'SIP-00000003', N'URN-028', 1.00, 12900.0000),
        (N'SIP-00000004', N'URN-013', 3.00, 10400.0000),
        (N'SIP-00000005', N'URN-022', 1.00, 4650.0000),
        (N'SIP-00000006', N'URN-007', 2.00, 2250.0000),
        (N'SIP-00000006', N'URN-017', 3.00, 820.0000),
        (N'SIP-00000006', N'URN-027', 1.00, 5400.0000),
        (N'SIP-00000007', N'URN-009', 1.00, 2890.0000),
        (N'SIP-00000008', N'URN-021', 2.00, 18200.0000),
        (N'SIP-00000008', N'URN-025', 2.00, 1850.0000),
        (N'SIP-00000009', N'URN-010', 1.00, 5950.0000),
        (N'SIP-00000009', N'URN-015', 1.00, 14200.0000),
        (N'SIP-00000010', N'URN-021', 2.00, 18200.0000),
        (N'SIP-00000010', N'URN-025', 2.00, 1850.0000),
        (N'SIP-00000011', N'URN-005', 1.00, 11900.0000),
        (N'SIP-00000012', N'URN-001', 1.00, 44500.0000),
        (N'SIP-00000012', N'URN-013', 1.00, 10400.0000),
        (N'SIP-00000012', N'URN-021', 1.00, 18200.0000),
        (N'SIP-00000013', N'URN-009', 1.00, 2890.0000),
        (N'SIP-00000014', N'URN-021', 2.00, 18200.0000),
        (N'SIP-00000014', N'URN-025', 2.00, 1850.0000),
        (N'SIP-00000015', N'URN-004', 1.00, 31200.0000),
        (N'SIP-00000015', N'URN-019', 3.00, 620.0000),
        (N'SIP-00000016', N'URN-021', 2.00, 18200.0000),
        (N'SIP-00000016', N'URN-025', 2.00, 1850.0000),
        (N'SIP-00000017', N'URN-005', 1.00, 11900.0000),
        (N'SIP-00000018', N'URN-007', 2.00, 2250.0000),
        (N'SIP-00000018', N'URN-017', 3.00, 820.0000),
        (N'SIP-00000018', N'URN-027', 1.00, 5400.0000),
        (N'SIP-00000019', N'URN-009', 1.00, 2890.0000),
        (N'SIP-00000020', N'URN-021', 2.00, 18200.0000),
        (N'SIP-00000020', N'URN-025', 2.00, 1850.0000),
        (N'SIP-00000021', N'URN-010', 1.00, 5950.0000),
        (N'SIP-00000021', N'URN-015', 1.00, 14200.0000),
        (N'SIP-00000022', N'URN-021', 2.00, 18200.0000),
        (N'SIP-00000022', N'URN-025', 2.00, 1850.0000),
        (N'SIP-00000023', N'URN-005', 1.00, 11900.0000),
        (N'SIP-00000024', N'URN-003', 3.00, 26500.0000),
        (N'SIP-00000024', N'URN-028', 2.00, 12900.0000),
        (N'SIP-00000024', N'URN-013', 4.00, 10400.0000),
        (N'SIP-00000025', N'URN-023', 1.00, 7900.0000),
        (N'SIP-00000026', N'URN-003', 2.00, 26500.0000),
        (N'SIP-00000026', N'URN-007', 2.00, 2250.0000),
        (N'SIP-00000027', N'URN-005', 1.00, 11900.0000),
        (N'SIP-00000027', N'URN-020', 1.00, 3150.0000),
        (N'SIP-00000028', N'URN-003', 2.00, 26500.0000),
        (N'SIP-00000028', N'URN-007', 2.00, 2250.0000),
        (N'SIP-00000029', N'URN-025', 1.00, 1850.0000),
        (N'SIP-00000030', N'URN-008', 2.00, 1350.0000),
        (N'SIP-00000030', N'URN-018', 1.00, 3450.0000),
        (N'SIP-00000030', N'URN-027', 1.00, 5400.0000),
        (N'SIP-00000031', N'URN-023', 1.00, 7900.0000),
        (N'SIP-00000032', N'URN-003', 2.00, 26500.0000),
        (N'SIP-00000032', N'URN-007', 2.00, 2250.0000),
        (N'SIP-00000033', N'URN-011', 1.00, 8900.0000),
        (N'SIP-00000033', N'URN-016', 1.00, 4200.0000),
        (N'SIP-00000034', N'URN-003', 2.00, 26500.0000),
        (N'SIP-00000034', N'URN-007', 2.00, 2250.0000),
        (N'SIP-00000035', N'URN-025', 1.00, 1850.0000),
        (N'SIP-00000036', N'URN-002', 1.00, 39800.0000),
        (N'SIP-00000036', N'URN-014', 1.00, 7850.0000),
        (N'SIP-00000036', N'URN-021', 1.00, 18200.0000),
        (N'SIP-00000037', N'URN-023', 1.00, 7900.0000),
        (N'SIP-00000038', N'URN-003', 2.00, 26500.0000),
        (N'SIP-00000038', N'URN-007', 2.00, 2250.0000),
        (N'SIP-00000039', N'URN-005', 1.00, 11900.0000),
        (N'SIP-00000039', N'URN-020', 1.00, 3150.0000),
        (N'SIP-00000040', N'URN-003', 2.00, 26500.0000),
        (N'SIP-00000040', N'URN-007', 2.00, 2250.0000),
        (N'SIP-00000041', N'URN-025', 1.00, 1850.0000),
        (N'SIP-00000042', N'URN-009', 2.00, 2890.0000),
        (N'SIP-00000042', N'URN-019', 3.00, 620.0000),
        (N'SIP-00000042', N'URN-027', 1.00, 5400.0000),
        (N'SIP-00000043', N'URN-009', 1.00, 2890.0000),
        (N'SIP-00000044', N'URN-021', 2.00, 18200.0000),
        (N'SIP-00000044', N'URN-025', 2.00, 1850.0000),
        (N'SIP-00000045', N'URN-012', 1.00, 14600.0000),
        (N'SIP-00000045', N'URN-017', 3.00, 820.0000),
        (N'SIP-00000046', N'URN-021', 2.00, 18200.0000),
        (N'SIP-00000046', N'URN-025', 2.00, 1850.0000),
        (N'SIP-00000047', N'URN-005', 1.00, 11900.0000),
        (N'SIP-00000048', N'URN-003', 1.00, 29200.0000),
        (N'SIP-00000048', N'URN-015', 1.00, 14200.0000),
        (N'SIP-00000048', N'URN-021', 1.00, 18200.0000),
        (N'SIP-00000049', N'URN-009', 1.00, 2890.0000),
        (N'SIP-00000050', N'URN-021', 2.00, 18200.0000),
        (N'SIP-00000050', N'URN-025', 2.00, 1850.0000),
        (N'SIP-00000051', N'URN-006', 1.00, 24500.0000),
        (N'SIP-00000051', N'URN-013', 1.00, 10900.0000),
        (N'SIP-00000052', N'URN-021', 2.00, 18200.0000),
        (N'SIP-00000052', N'URN-025', 2.00, 1850.0000),
        (N'SIP-00000053', N'URN-005', 1.00, 11900.0000),
        (N'SIP-00000054', N'URN-009', 2.00, 2890.0000),
        (N'SIP-00000054', N'URN-019', 3.00, 620.0000),
        (N'SIP-00000054', N'URN-027', 1.00, 5400.0000),
        (N'SIP-00000055', N'URN-009', 1.00, 2890.0000);

    INSERT INTO #OrderLineSeed (SiparisNo, StokKodu, Miktar, SnapshotFiyat)
    VALUES
        (N'SIP-00000056', N'URN-021', 2.00, 18200.0000),
        (N'SIP-00000056', N'URN-025', 2.00, 1850.0000),
        (N'SIP-00000057', N'URN-012', 1.00, 14600.0000),
        (N'SIP-00000057', N'URN-017', 3.00, 820.0000),
        (N'SIP-00000058', N'URN-021', 2.00, 18200.0000),
        (N'SIP-00000058', N'URN-025', 2.00, 1850.0000),
        (N'SIP-00000059', N'URN-005', 1.00, 11900.0000),
        (N'SIP-00000060', N'URN-003', 3.00, 29200.0000),
        (N'SIP-00000060', N'URN-028', 2.00, 12900.0000),
        (N'SIP-00000060', N'URN-013', 4.00, 10900.0000),
        (N'SIP-00000061', N'URN-023', 1.00, 7900.0000),
        (N'SIP-00000062', N'URN-003', 2.00, 29200.0000),
        (N'SIP-00000062', N'URN-007', 2.00, 2450.0000),
        (N'SIP-00000063', N'URN-007', 2.00, 2450.0000),
        (N'SIP-00000063', N'URN-014', 1.00, 7850.0000),
        (N'SIP-00000064', N'URN-003', 2.00, 29200.0000),
        (N'SIP-00000064', N'URN-007', 2.00, 2450.0000),
        (N'SIP-00000065', N'URN-025', 1.00, 1850.0000),
        (N'SIP-00000066', N'URN-010', 1.00, 5950.0000),
        (N'SIP-00000066', N'URN-020', 1.00, 3150.0000),
        (N'SIP-00000066', N'URN-027', 1.00, 5400.0000),
        (N'SIP-00000067', N'URN-023', 1.00, 7900.0000),
        (N'SIP-00000068', N'URN-003', 2.00, 29200.0000),
        (N'SIP-00000068', N'URN-007', 2.00, 2450.0000),
        (N'SIP-00000069', N'URN-001', 1.00, 46200.0000),
        (N'SIP-00000069', N'URN-018', 1.00, 3450.0000),
        (N'SIP-00000070', N'URN-003', 2.00, 29200.0000),
        (N'SIP-00000070', N'URN-007', 2.00, 2450.0000),
        (N'SIP-00000071', N'URN-025', 1.00, 1850.0000),
        (N'SIP-00000072', N'URN-004', 1.00, 31200.0000),
        (N'SIP-00000072', N'URN-016', 1.00, 4200.0000),
        (N'SIP-00000072', N'URN-021', 1.00, 19100.0000),
        (N'SIP-00000073', N'URN-023', 1.00, 7900.0000),
        (N'SIP-00000074', N'URN-003', 2.00, 29200.0000),
        (N'SIP-00000074', N'URN-007', 2.00, 2450.0000),
        (N'SIP-00000075', N'URN-007', 2.00, 2450.0000),
        (N'SIP-00000075', N'URN-014', 1.00, 7850.0000),
        (N'SIP-00000076', N'URN-003', 2.00, 29200.0000),
        (N'SIP-00000076', N'URN-007', 2.00, 2450.0000),
        (N'SIP-00000077', N'URN-025', 1.00, 1850.0000),
        (N'SIP-00000078', N'URN-011', 1.00, 8900.0000),
        (N'SIP-00000078', N'URN-013', 1.00, 10900.0000),
        (N'SIP-00000078', N'URN-027', 1.00, 5400.0000),
        (N'SIP-00000079', N'URN-009', 1.00, 2890.0000),
        (N'SIP-00000080', N'URN-021', 2.00, 19100.0000),
        (N'SIP-00000080', N'URN-025', 2.00, 1850.0000),
        (N'SIP-00000081', N'URN-002', 1.00, 39800.0000),
        (N'SIP-00000081', N'URN-019', 3.00, 620.0000),
        (N'SIP-00000082', N'URN-021', 2.00, 19100.0000),
        (N'SIP-00000082', N'URN-025', 2.00, 1850.0000),
        (N'SIP-00000083', N'URN-005', 1.00, 12800.0000),
        (N'SIP-00000084', N'URN-005', 1.00, 12800.0000),
        (N'SIP-00000084', N'URN-017', 3.00, 890.0000),
        (N'SIP-00000084', N'URN-021', 1.00, 19100.0000),
        (N'SIP-00000085', N'URN-009', 1.00, 2890.0000),
        (N'SIP-00000086', N'URN-021', 2.00, 19100.0000),
        (N'SIP-00000086', N'URN-025', 2.00, 1850.0000),
        (N'SIP-00000087', N'URN-008', 2.00, 1350.0000),
        (N'SIP-00000087', N'URN-015', 1.00, 14200.0000),
        (N'SIP-00000088', N'URN-021', 2.00, 19100.0000),
        (N'SIP-00000088', N'URN-025', 2.00, 1850.0000),
        (N'SIP-00000089', N'URN-005', 1.00, 12800.0000),
        (N'SIP-00000090', N'URN-011', 1.00, 8900.0000),
        (N'SIP-00000090', N'URN-013', 1.00, 10900.0000),
        (N'SIP-00000090', N'URN-027', 1.00, 5400.0000),
        (N'SIP-00000091', N'URN-009', 1.00, 2890.0000),
        (N'SIP-00000092', N'URN-021', 2.00, 19100.0000),
        (N'SIP-00000092', N'URN-025', 2.00, 1850.0000),
        (N'SIP-00000093', N'URN-002', 1.00, 39800.0000),
        (N'SIP-00000093', N'URN-019', 3.00, 620.0000),
        (N'SIP-00000094', N'URN-021', 2.00, 19100.0000),
        (N'SIP-00000094', N'URN-025', 2.00, 1850.0000),
        (N'SIP-00000095', N'URN-005', 1.00, 12800.0000),
        (N'SIP-00000096', N'URN-003', 3.00, 29200.0000),
        (N'SIP-00000096', N'URN-028', 2.00, 12900.0000),
        (N'SIP-00000096', N'URN-013', 4.00, 10900.0000),
        (N'SIP-00000097', N'URN-023', 1.00, 7900.0000),
        (N'SIP-00000098', N'URN-003', 2.00, 29200.0000),
        (N'SIP-00000098', N'URN-007', 2.00, 2450.0000),
        (N'SIP-00000099', N'URN-009', 2.00, 2890.0000),
        (N'SIP-00000099', N'URN-016', 1.00, 4200.0000),
        (N'SIP-00000100', N'URN-003', 2.00, 29200.0000),
        (N'SIP-00000100', N'URN-007', 2.00, 2450.0000),
        (N'SIP-00000101', N'URN-025', 1.00, 1850.0000),
        (N'SIP-00000102', N'URN-012', 1.00, 14600.0000),
        (N'SIP-00000102', N'URN-014', 1.00, 7850.0000),
        (N'SIP-00000102', N'URN-027', 1.00, 5800.0000),
        (N'SIP-00000103', N'URN-023', 1.00, 7900.0000),
        (N'SIP-00000104', N'URN-003', 2.00, 29200.0000),
        (N'SIP-00000104', N'URN-007', 2.00, 2450.0000),
        (N'SIP-00000105', N'URN-003', 1.00, 29200.0000),
        (N'SIP-00000105', N'URN-020', 1.00, 3150.0000),
        (N'SIP-00000106', N'URN-003', 2.00, 29200.0000),
        (N'SIP-00000106', N'URN-007', 2.00, 2450.0000),
        (N'SIP-00000107', N'URN-025', 1.00, 1850.0000),
        (N'SIP-00000108', N'URN-006', 1.00, 24500.0000),
        (N'SIP-00000108', N'URN-018', 1.00, 3450.0000),
        (N'SIP-00000108', N'URN-021', 1.00, 19100.0000),
        (N'SIP-00000109', N'URN-023', 1.00, 7900.0000),
        (N'SIP-00000110', N'URN-003', 2.00, 29200.0000);

    INSERT INTO #OrderLineSeed (SiparisNo, StokKodu, Miktar, SnapshotFiyat)
    VALUES
        (N'SIP-00000110', N'URN-007', 2.00, 2450.0000),
        (N'SIP-00000111', N'URN-009', 2.00, 2890.0000),
        (N'SIP-00000111', N'URN-016', 1.00, 4200.0000),
        (N'SIP-00000112', N'URN-003', 2.00, 29200.0000),
        (N'SIP-00000112', N'URN-007', 2.00, 2450.0000),
        (N'SIP-00000113', N'URN-025', 1.00, 1850.0000),
        (N'SIP-00000114', N'URN-001', 1.00, 48500.0000),
        (N'SIP-00000114', N'URN-015', 1.00, 15400.0000),
        (N'SIP-00000114', N'URN-027', 1.00, 5800.0000),
        (N'SIP-00000115', N'URN-009', 1.00, 2890.0000),
        (N'SIP-00000116', N'URN-021', 2.00, 19100.0000),
        (N'SIP-00000116', N'URN-025', 2.00, 1850.0000),
        (N'SIP-00000117', N'URN-004', 1.00, 31200.0000),
        (N'SIP-00000117', N'URN-013', 1.00, 10900.0000),
        (N'SIP-00000118', N'URN-021', 2.00, 19100.0000),
        (N'SIP-00000118', N'URN-025', 2.00, 1850.0000),
        (N'SIP-00000119', N'URN-005', 1.00, 12800.0000),
        (N'SIP-00000120', N'URN-007', 2.00, 2450.0000),
        (N'SIP-00000120', N'URN-019', 3.00, 620.0000),
        (N'SIP-00000120', N'URN-021', 1.00, 19100.0000),
        (N'SIP-00000121', N'URN-009', 1.00, 2890.0000),
        (N'SIP-00000122', N'URN-021', 2.00, 19100.0000),
        (N'SIP-00000122', N'URN-025', 2.00, 1850.0000),
        (N'SIP-00000123', N'URN-010', 1.00, 5950.0000),
        (N'SIP-00000123', N'URN-017', 3.00, 890.0000),
        (N'SIP-00000124', N'URN-021', 2.00, 19100.0000),
        (N'SIP-00000124', N'URN-025', 2.00, 1850.0000),
        (N'SIP-00000125', N'URN-005', 1.00, 12800.0000),
        (N'SIP-00000126', N'URN-001', 1.00, 48500.0000),
        (N'SIP-00000126', N'URN-015', 1.00, 15400.0000),
        (N'SIP-00000126', N'URN-027', 1.00, 5800.0000),
        (N'SIP-00000127', N'URN-009', 1.00, 2890.0000),
        (N'SIP-00000128', N'URN-021', 2.00, 19100.0000),
        (N'SIP-00000128', N'URN-025', 2.00, 1850.0000),
        (N'SIP-00000129', N'URN-004', 1.00, 31200.0000),
        (N'SIP-00000129', N'URN-013', 1.00, 10900.0000),
        (N'SIP-00000130', N'URN-021', 2.00, 19100.0000),
        (N'SIP-00000130', N'URN-025', 2.00, 1850.0000),
        (N'SIP-00000131', N'URN-005', 1.00, 12800.0000),
        (N'SIP-00000132', N'URN-003', 3.00, 29200.0000),
        (N'SIP-00000132', N'URN-028', 2.00, 13900.0000),
        (N'SIP-00000132', N'URN-013', 4.00, 10900.0000),
        (N'SIP-00000133', N'URN-023', 1.00, 7900.0000),
        (N'SIP-00000134', N'URN-003', 2.00, 29200.0000),
        (N'SIP-00000134', N'URN-007', 2.00, 2450.0000),
        (N'SIP-00000135', N'URN-011', 1.00, 8900.0000),
        (N'SIP-00000135', N'URN-018', 1.00, 3450.0000),
        (N'SIP-00000136', N'URN-003', 2.00, 29200.0000),
        (N'SIP-00000136', N'URN-007', 2.00, 2450.0000),
        (N'SIP-00000137', N'URN-025', 1.00, 1850.0000),
        (N'SIP-00000138', N'URN-002', 1.00, 42900.0000),
        (N'SIP-00000138', N'URN-016', 1.00, 4200.0000),
        (N'SIP-00000138', N'URN-027', 1.00, 5800.0000),
        (N'SIP-00000139', N'URN-023', 1.00, 7900.0000),
        (N'SIP-00000140', N'URN-003', 2.00, 29200.0000),
        (N'SIP-00000140', N'URN-007', 2.00, 2450.0000),
        (N'SIP-00000141', N'URN-005', 1.00, 12800.0000),
        (N'SIP-00000141', N'URN-014', 1.00, 7850.0000),
        (N'SIP-00000142', N'URN-003', 2.00, 29200.0000),
        (N'SIP-00000142', N'URN-007', 2.00, 2450.0000),
        (N'SIP-00000143', N'URN-025', 1.00, 1850.0000),
        (N'SIP-00000144', N'URN-008', 2.00, 1350.0000),
        (N'SIP-00000144', N'URN-020', 1.00, 3150.0000),
        (N'SIP-00000144', N'URN-021', 1.00, 19100.0000),
        (N'SIP-00000145', N'URN-023', 1.00, 7900.0000),
        (N'SIP-00000146', N'URN-003', 2.00, 29200.0000),
        (N'SIP-00000146', N'URN-007', 2.00, 2450.0000),
        (N'SIP-00000147', N'URN-011', 1.00, 8900.0000),
        (N'SIP-00000147', N'URN-018', 1.00, 3450.0000),
        (N'SIP-00000148', N'URN-003', 2.00, 29200.0000),
        (N'SIP-00000148', N'URN-007', 2.00, 2450.0000),
        (N'SIP-00000149', N'URN-025', 1.00, 1850.0000),
        (N'SIP-00000150', N'URN-003', 1.00, 28400.0000),
        (N'SIP-00000150', N'URN-017', 3.00, 890.0000),
        (N'SIP-00000150', N'URN-027', 1.00, 5800.0000),
        (N'SIP-00000151', N'URN-009', 1.00, 2890.0000),
        (N'SIP-00000152', N'URN-021', 2.00, 19800.0000),
        (N'SIP-00000152', N'URN-025', 2.00, 1850.0000),
        (N'SIP-00000153', N'URN-006', 1.00, 24500.0000),
        (N'SIP-00000153', N'URN-015', 1.00, 15400.0000),
        (N'SIP-00000154', N'URN-021', 2.00, 19800.0000),
        (N'SIP-00000154', N'URN-025', 2.00, 1850.0000),
        (N'SIP-00000155', N'URN-005', 1.00, 12800.0000),
        (N'SIP-00000156', N'URN-009', 2.00, 2890.0000),
        (N'SIP-00000156', N'URN-013', 1.00, 10900.0000),
        (N'SIP-00000156', N'URN-021', 1.00, 19800.0000),
        (N'SIP-00000157', N'URN-009', 1.00, 2890.0000),
        (N'SIP-00000158', N'URN-021', 2.00, 19800.0000),
        (N'SIP-00000158', N'URN-025', 2.00, 1850.0000),
        (N'SIP-00000159', N'URN-012', 1.00, 14600.0000),
        (N'SIP-00000159', N'URN-019', 3.00, 620.0000),
        (N'SIP-00000160', N'URN-021', 2.00, 19800.0000),
        (N'SIP-00000160', N'URN-025', 2.00, 1850.0000),
        (N'SIP-00000161', N'URN-005', 1.00, 12800.0000),
        (N'SIP-00000162', N'URN-003', 1.00, 28400.0000),
        (N'SIP-00000162', N'URN-017', 3.00, 890.0000),
        (N'SIP-00000162', N'URN-027', 1.00, 5800.0000),
        (N'SIP-00000163', N'URN-009', 1.00, 2890.0000),
        (N'SIP-00000164', N'URN-021', 2.00, 19800.0000),
        (N'SIP-00000164', N'URN-025', 2.00, 1850.0000);

    INSERT INTO #OrderLineSeed (SiparisNo, StokKodu, Miktar, SnapshotFiyat)
    VALUES
        (N'SIP-00000165', N'URN-006', 1.00, 24500.0000),
        (N'SIP-00000165', N'URN-015', 1.00, 15400.0000),
        (N'SIP-00000166', N'URN-021', 2.00, 19800.0000),
        (N'SIP-00000166', N'URN-025', 2.00, 1850.0000),
        (N'SIP-00000167', N'URN-005', 1.00, 12800.0000),
        (N'SIP-00000168', N'URN-003', 3.00, 28400.0000),
        (N'SIP-00000168', N'URN-028', 2.00, 13900.0000),
        (N'SIP-00000168', N'URN-013', 4.00, 11200.0000),
        (N'SIP-00000169', N'URN-023', 1.00, 7900.0000),
        (N'SIP-00000170', N'URN-003', 2.00, 28400.0000),
        (N'SIP-00000170', N'URN-007', 2.00, 2450.0000),
        (N'SIP-00000171', N'URN-001', 1.00, 48500.0000),
        (N'SIP-00000171', N'URN-020', 1.00, 3150.0000),
        (N'SIP-00000172', N'URN-003', 2.00, 28400.0000),
        (N'SIP-00000172', N'URN-007', 2.00, 2450.0000),
        (N'SIP-00000173', N'URN-025', 1.00, 1850.0000),
        (N'SIP-00000174', N'URN-004', 1.00, 31200.0000),
        (N'SIP-00000174', N'URN-018', 1.00, 3450.0000),
        (N'SIP-00000174', N'URN-027', 1.00, 5800.0000),
        (N'SIP-00000175', N'URN-023', 1.00, 7900.0000),
        (N'SIP-00000176', N'URN-003', 2.00, 28400.0000),
        (N'SIP-00000176', N'URN-007', 2.00, 2450.0000),
        (N'SIP-00000177', N'URN-007', 2.00, 2450.0000),
        (N'SIP-00000177', N'URN-016', 1.00, 4200.0000),
        (N'SIP-00000178', N'URN-003', 2.00, 28400.0000),
        (N'SIP-00000178', N'URN-007', 2.00, 2450.0000),
        (N'SIP-00000179', N'URN-025', 1.00, 1850.0000),
        (N'SIP-00000180', N'URN-010', 1.00, 6400.0000),
        (N'SIP-00000180', N'URN-014', 1.00, 7850.0000),
        (N'SIP-00000180', N'URN-021', 1.00, 19800.0000),
        (N'SIP-00000181', N'URN-023', 1.00, 7900.0000),
        (N'SIP-00000182', N'URN-003', 2.00, 28400.0000),
        (N'SIP-00000182', N'URN-007', 2.00, 2450.0000),
        (N'SIP-00000183', N'URN-001', 1.00, 48500.0000),
        (N'SIP-00000183', N'URN-020', 1.00, 3150.0000),
        (N'SIP-00000184', N'URN-003', 2.00, 28400.0000),
        (N'SIP-00000184', N'URN-007', 2.00, 2450.0000),
        (N'SIP-00000185', N'URN-025', 1.00, 1850.0000),
        (N'SIP-00000186', N'URN-003', 3.00, 28400.0000),
        (N'SIP-00000186', N'URN-028', 2.00, 13900.0000),
        (N'SIP-00000186', N'URN-013', 4.00, 11200.0000),
        (N'SIP-00000187', N'URN-009', 1.00, 2890.0000),
        (N'SIP-00000188', N'URN-021', 2.00, 19800.0000),
        (N'SIP-00000188', N'URN-025', 2.00, 1850.0000),
        (N'SIP-00000189', N'URN-008', 2.00, 1350.0000),
        (N'SIP-00000189', N'URN-017', 3.00, 890.0000),
        (N'SIP-00000190', N'URN-021', 2.00, 19800.0000),
        (N'SIP-00000190', N'URN-025', 2.00, 1850.0000),
        (N'SIP-00000191', N'URN-005', 1.00, 12800.0000),
        (N'SIP-00000192', N'URN-011', 1.00, 8900.0000),
        (N'SIP-00000192', N'URN-015', 1.00, 15400.0000),
        (N'SIP-00000192', N'URN-021', 1.00, 19800.0000),
        (N'SIP-00000193', N'URN-009', 1.00, 2890.0000),
        (N'SIP-00000194', N'URN-021', 2.00, 19800.0000),
        (N'SIP-00000194', N'URN-025', 2.00, 1850.0000),
        (N'SIP-00000195', N'URN-002', 1.00, 42900.0000),
        (N'SIP-00000195', N'URN-013', 1.00, 11200.0000),
        (N'SIP-00000196', N'URN-021', 2.00, 19800.0000),
        (N'SIP-00000196', N'URN-025', 2.00, 1850.0000),
        (N'SIP-00000197', N'URN-005', 1.00, 12800.0000),
        (N'SIP-00000198', N'URN-005', 1.00, 12800.0000),
        (N'SIP-00000198', N'URN-019', 3.00, 620.0000),
        (N'SIP-00000198', N'URN-027', 1.00, 5800.0000),
        (N'SIP-00000199', N'URN-009', 1.00, 2890.0000),
        (N'SIP-00000200', N'URN-021', 2.00, 19800.0000),
        (N'SIP-00000200', N'URN-025', 2.00, 1850.0000),
        (N'SIP-00000201', N'URN-008', 2.00, 1350.0000),
        (N'SIP-00000201', N'URN-017', 3.00, 890.0000),
        (N'SIP-00000202', N'URN-021', 2.00, 19800.0000),
        (N'SIP-00000202', N'URN-025', 2.00, 1850.0000),
        (N'SIP-00000203', N'URN-005', 1.00, 12800.0000),
        (N'SIP-00000204', N'URN-012', 1.00, 14600.0000),
        (N'SIP-00000204', N'URN-016', 1.00, 4200.0000),
        (N'SIP-00000204', N'URN-021', 1.00, 19800.0000),
        (N'SIP-00000205', N'URN-023', 1.00, 7900.0000),
        (N'SIP-00000206', N'URN-003', 2.00, 28400.0000),
        (N'SIP-00000206', N'URN-007', 2.00, 2450.0000),
        (N'SIP-00000207', N'URN-003', 1.00, 28400.0000),
        (N'SIP-00000207', N'URN-014', 1.00, 7850.0000),
        (N'SIP-00000208', N'URN-003', 2.00, 28400.0000),
        (N'SIP-00000208', N'URN-007', 2.00, 2450.0000),
        (N'SIP-00000209', N'URN-025', 1.00, 1850.0000),
        (N'SIP-00000210', N'URN-006', 1.00, 24500.0000),
        (N'SIP-00000210', N'URN-020', 1.00, 3150.0000),
        (N'SIP-00000210', N'URN-027', 1.00, 5800.0000),
        (N'SIP-00000211', N'URN-023', 1.00, 7900.0000),
        (N'SIP-00000212', N'URN-003', 2.00, 28400.0000),
        (N'SIP-00000212', N'URN-007', 2.00, 2450.0000),
        (N'SIP-00000213', N'URN-009', 2.00, 2890.0000),
        (N'SIP-00000213', N'URN-018', 1.00, 3450.0000),
        (N'SIP-00000214', N'URN-003', 2.00, 28400.0000),
        (N'SIP-00000214', N'URN-007', 2.00, 2450.0000),
        (N'SIP-00000215', N'URN-025', 1.00, 1850.0000),
        (N'SIP-00000216', N'URN-012', 1.00, 14600.0000),
        (N'SIP-00000216', N'URN-016', 1.00, 4200.0000),
        (N'SIP-00000216', N'URN-021', 1.00, 19800.0000),
        (N'SIP-00000217', N'URN-023', 1.00, 7900.0000),
        (N'SIP-00000218', N'URN-003', 2.00, 28400.0000),
        (N'SIP-00000218', N'URN-007', 2.00, 2450.0000),
        (N'SIP-00000219', N'URN-003', 1.00, 28400.0000);

    INSERT INTO #OrderLineSeed (SiparisNo, StokKodu, Miktar, SnapshotFiyat)
    VALUES
        (N'SIP-00000219', N'URN-014', 1.00, 7850.0000),
        (N'SIP-00000220', N'URN-003', 2.00, 28400.0000),
        (N'SIP-00000220', N'URN-007', 2.00, 2450.0000);

    ---------------------------------------------------------------------------
    -- 19. Insert dbo.Siparisler (Resolve FKs & Compute UTC+3 Order Timestamps)
    ---------------------------------------------------------------------------
    INSERT INTO dbo.Siparisler
        (SiparisNo, MusteriID, AdresID, DepoID, CalisanID, SiparisTarihi, SiparisDurumu, ParaBirimi,
         AraToplam, ToplamIndirim, ToplamKDV, GenelToplam, SiparisNotu, OlusturmaTarihi, GuncellemeTarihi)
    SELECT
        os.SiparisNo,
        m.MusteriID,
        ma.AdresID,
        d.DepoID,
        c.CalisanID,
        dt.SiparisTarihi,
        os.SiparisDurumu,
        'TRY',
        0.0000, 0.0000, 0.0000, 0.0000,
        os.SiparisNotu,
        dt.SiparisTarihi,
        NULL
    FROM #OrderSeed os
    INNER JOIN dbo.Musteriler m ON m.MusteriKodu = os.MusteriKodu
    INNER JOIN dbo.MusteriAdresleri ma ON ma.MusteriID = m.MusteriID AND ma.AdresBasligi = os.AdresBasligi
    INNER JOIN dbo.Depolar d ON d.DepoKodu = os.DepoKodu
    INNER JOIN dbo.Calisanlar c ON c.SicilNo = os.SicilNo
    CROSS APPLY (
        SELECT
            CASE
                WHEN os.MonthOffset < 0
                    THEN DATEADD(HOUR, os.HourOffset, DATEADD(DAY, -os.DayOffset, @WinStart))
                WHEN os.MonthOffset < 11
                    THEN DATEADD(HOUR, os.HourOffset, DATEADD(DAY, os.DayOffset, DATEADD(MONTH, os.MonthOffset, @WinStart)))
                ELSE
                    CASE
                        WHEN DATEADD(HOUR, os.HourOffset, DATEADD(DAY, os.DayOffset, @CurMonthStart)) <= @RefTarih
                            THEN DATEADD(HOUR, os.HourOffset, DATEADD(DAY, os.DayOffset, @CurMonthStart))
                        WHEN DATEDIFF(MINUTE, @CurMonthStart, @RefTarih) >= 40
                            THEN DATEADD(MINUTE, -((os.SeqInMonth % 30) + 1), @RefTarih)
                        ELSE @CurMonthStart
                    END
            END AS SiparisTarihi
    ) dt;

    ---------------------------------------------------------------------------
    -- 20. Insert dbo.SiparisDetaylari & Reconcile Siparisler Header Totals (T01.05)
    ---------------------------------------------------------------------------
    INSERT INTO dbo.SiparisDetaylari (SiparisID, UrunID, Miktar, BirimFiyat, IndirimOrani, KDVOrani)
    SELECT
        s.SiparisID,
        u.UrunID,
        ols.Miktar,
        ols.SnapshotFiyat,
        m.IndirimOrani,
        u.KDVOrani
    FROM #OrderLineSeed ols
    INNER JOIN dbo.Siparisler s ON s.SiparisNo = ols.SiparisNo
    INNER JOIN dbo.Musteriler m ON m.MusteriID = s.MusteriID
    INNER JOIN dbo.Urunler u ON u.StokKodu = ols.StokKodu;

    ;WITH LineTotals AS (
        SELECT
            sd.SiparisID,
            SUM(sd.SatirBrutTutar) AS SumBrut,
            SUM(sd.IndirimTutari)  AS SumIndirim,
            SUM(sd.KDVTutari)      AS SumKDV,
            SUM(sd.SatirToplami)   AS SumGenel
        FROM dbo.SiparisDetaylari sd
        GROUP BY sd.SiparisID
    )
    UPDATE s
    SET s.AraToplam     = lt.SumBrut,
        s.ToplamIndirim = lt.SumIndirim,
        s.ToplamKDV     = lt.SumKDV,
        s.GenelToplam   = lt.SumGenel
    FROM dbo.Siparisler s
    INNER JOIN LineTotals lt ON lt.SiparisID = s.SiparisID;

    ---------------------------------------------------------------------------
    -- 21. Sales Outbound Movements (SIPARIS, CIKIS, Yon=-1) & Pre-Return Stock Sync
    ---------------------------------------------------------------------------
    INSERT INTO dbo.StokHareketleri
        (DepoID, UrunID, HareketTipi, Yon, Miktar, ReferansTipi, ReferansID, Aciklama, HareketTarihi, KayitOlusturan)
    SELECT
        s.DepoID,
        sd.UrunID,
        'CIKIS',
        -1,
        sd.Miktar,
        'SIPARIS',
        s.SiparisID,
        CONCAT(N'Sipariş çıkışı: ', s.SiparisNo),
        s.SiparisTarihi,
        @SeedUser
    FROM dbo.Siparisler s
    INNER JOIN dbo.SiparisDetaylari sd ON sd.SiparisID = s.SiparisID
    WHERE s.SiparisDurumu <> 'IPTAL';

    ;WITH LedgerPreReturn AS (
        SELECT
            DepoID,
            UrunID,
            SUM(Miktar * CAST(Yon AS DECIMAL(18,2))) AS NetMiktar
        FROM dbo.StokHareketleri
        GROUP BY DepoID, UrunID
    )
    UPDATE st
    SET st.Miktar = ISNULL(lpr.NetMiktar, 0.00),
        st.SonGuncellemeTarihi = @RefTarih
    FROM dbo.Stoklar st
    LEFT JOIN LedgerPreReturn lpr ON lpr.DepoID = st.DepoID AND lpr.UrunID = st.UrunID;

    ---------------------------------------------------------------------------
    -- 22. Odemeler (Full, Partial, Multi-Installment, Failed/Pending/Cancelled)
    ---------------------------------------------------------------------------
    -- Primary / First Payment Row
    INSERT INTO dbo.Odemeler
        (SiparisID, OdemeTutari, ParaBirimi, OdemeYontemi, OdemeDurumu, OdemeTarihi, IslemReferansNo, Aciklama, OlusturmaTarihi)
    SELECT
        s.SiparisID,
        CASE os.OdemeSenaryo
            WHEN 'FULL_SINGLE'      THEN s.GenelToplam
            WHEN 'FULL_MULTI'       THEN CAST(ROUND(s.GenelToplam * 0.40, 2) AS DECIMAL(19,4))
            WHEN 'FULL_AFTER_FAIL'  THEN s.GenelToplam
            WHEN 'PARTIAL_SINGLE'   THEN CAST(ROUND(s.GenelToplam * 0.50, 2) AS DECIMAL(19,4))
            WHEN 'PARTIAL_MULTI'    THEN CAST(ROUND(s.GenelToplam * 0.25, 2) AS DECIMAL(19,4))
            WHEN 'UNPAID_PENDING'   THEN s.GenelToplam
            WHEN 'UNPAID_FAILED'    THEN s.GenelToplam
            WHEN 'UNPAID_CANCELLED' THEN s.GenelToplam
        END,
        'TRY',
        CASE (s.SiparisID % 5)
            WHEN 0 THEN 'KREDI_KARTI'
            WHEN 1 THEN 'HAVALE_EFT'
            WHEN 2 THEN 'NAKIT'
            WHEN 3 THEN 'CEK'
            ELSE 'DIGER'
        END,
        CASE os.OdemeSenaryo
            WHEN 'FULL_SINGLE'      THEN 'BASARILI'
            WHEN 'FULL_MULTI'       THEN 'BASARILI'
            WHEN 'FULL_AFTER_FAIL'  THEN 'BASARISIZ'
            WHEN 'PARTIAL_SINGLE'   THEN 'BASARILI'
            WHEN 'PARTIAL_MULTI'    THEN 'BASARILI'
            WHEN 'UNPAID_PENDING'   THEN 'BEKLEMEDE'
            WHEN 'UNPAID_FAILED'    THEN 'BASARISIZ'
            WHEN 'UNPAID_CANCELLED' THEN CASE WHEN s.SiparisID % 2 = 0 THEN 'IPTAL' ELSE 'IADE_EDILDI' END
        END,
        s.SiparisTarihi,
        CASE WHEN (s.SiparisID % 5) = 2 THEN NULL ELSE CONCAT(N'PAY1-', os.SiparisNo) END,
        CONCAT(N'Birincil ödeme kaydı (', os.OdemeSenaryo, N')'),
        s.SiparisTarihi
    FROM dbo.Siparisler s
    INNER JOIN #OrderSeed os ON os.SiparisNo = s.SiparisNo
    WHERE os.OdemeSenaryo <> 'UNPAID_NONE';

    -- Second Payment Row for FULL_MULTI, PARTIAL_MULTI, FULL_AFTER_FAIL
    INSERT INTO dbo.Odemeler
        (SiparisID, OdemeTutari, ParaBirimi, OdemeYontemi, OdemeDurumu, OdemeTarihi, IslemReferansNo, Aciklama, OlusturmaTarihi)
    SELECT
        s.SiparisID,
        CASE os.OdemeSenaryo
            WHEN 'FULL_MULTI'      THEN s.GenelToplam - CAST(ROUND(s.GenelToplam * 0.40, 2) AS DECIMAL(19,4))
            WHEN 'FULL_AFTER_FAIL' THEN s.GenelToplam
            WHEN 'PARTIAL_MULTI'   THEN CAST(ROUND(s.GenelToplam * 0.25, 2) AS DECIMAL(19,4))
        END,
        'TRY',
        CASE (s.SiparisID % 2) WHEN 0 THEN 'HAVALE_EFT' ELSE 'KREDI_KARTI' END,
        'BASARILI',
        CASE WHEN DATEADD(MINUTE, 30, s.SiparisTarihi) <= @RefTarih THEN DATEADD(MINUTE, 30, s.SiparisTarihi) ELSE s.SiparisTarihi END,
        CONCAT(N'PAY2-', os.SiparisNo),
        CONCAT(N'Tamamlayıcı / ikinci ödeme kaydı (', os.OdemeSenaryo, N')'),
        CASE WHEN DATEADD(MINUTE, 30, s.SiparisTarihi) <= @RefTarih THEN DATEADD(MINUTE, 30, s.SiparisTarihi) ELSE s.SiparisTarihi END
    FROM dbo.Siparisler s
    INNER JOIN #OrderSeed os ON os.SiparisNo = s.SiparisNo
    WHERE os.OdemeSenaryo IN ('FULL_MULTI', 'FULL_AFTER_FAIL', 'PARTIAL_MULTI');

    ---------------------------------------------------------------------------
    -- 23. Kargolar (Shipped, Unshipped-NoRow, Unshipped-PrepOnly, Multi-Shipment)
    ---------------------------------------------------------------------------
    -- Primary shipment row (all except UNSHIPPED_NONE)
    INSERT INTO dbo.Kargolar
        (SiparisID, KargoFirmasi, TakipNo, KargoDurumu, KargoUcreti, GonderimTarihi, TeslimTarihi, OlusturmaTarihi, GuncellemeTarihi)
    SELECT
        s.SiparisID,
        CASE (s.SiparisID % 5)
            WHEN 0 THEN N'Yurtiçi Kargo'
            WHEN 1 THEN N'Aras Kargo'
            WHEN 2 THEN N'MNG Kargo'
            WHEN 3 THEN N'UPS Türkiye'
            ELSE N'Kolay Gelsin'
        END,
        CASE
            WHEN os.KargoSenaryo IN ('TESLIM_SINGLE', 'KARGOLANDI_SINGLE', 'MULTI_SPLIT_DELIVER')
                THEN CONCAT(N'TRK1-', os.SiparisNo)
            ELSE NULL
        END,
        CASE os.KargoSenaryo
            WHEN 'TESLIM_SINGLE'            THEN 'TESLIM_EDILDI'
            WHEN 'KARGOLANDI_SINGLE'        THEN 'KARGOLANDI'
            WHEN 'HAZIRLANIYOR_ONLY'        THEN 'HAZIRLANIYOR'
            WHEN 'UNSHIPPED_CANCEL_ROW'     THEN 'IPTAL'
            WHEN 'MULTI_CANCEL_THEN_DELIVER' THEN 'IPTAL'
            WHEN 'MULTI_CANCEL_THEN_SHIP'   THEN 'IPTAL'
            WHEN 'MULTI_CANCEL_THEN_PREP'   THEN 'IPTAL'
            WHEN 'MULTI_SPLIT_DELIVER'      THEN 'TESLIM_EDILDI'
        END,
        CASE WHEN s.GenelToplam >= 5000.0000 THEN 0.0000 ELSE 79.9000 END,
        CASE
            WHEN os.KargoSenaryo IN ('TESLIM_SINGLE', 'KARGOLANDI_SINGLE', 'MULTI_SPLIT_DELIVER')
                THEN dt.GonderimDt
            ELSE NULL
        END,
        CASE
            WHEN os.KargoSenaryo IN ('TESLIM_SINGLE', 'MULTI_SPLIT_DELIVER')
                THEN dt.TeslimDt
            ELSE NULL
        END,
        s.SiparisTarihi,
        NULL
    FROM dbo.Siparisler s
    INNER JOIN #OrderSeed os ON os.SiparisNo = s.SiparisNo
    CROSS APPLY (
        SELECT
            CASE WHEN DATEADD(HOUR, 4, s.SiparisTarihi) <= @RefTarih
                 THEN DATEADD(HOUR, 4, s.SiparisTarihi) ELSE s.SiparisTarihi END AS GonderimDt,
            CASE WHEN DATEADD(DAY, 2, s.SiparisTarihi) <= @RefTarih
                 THEN DATEADD(DAY, 2, s.SiparisTarihi) ELSE @RefTarih END AS TeslimDt
    ) dt
    WHERE os.KargoSenaryo <> 'UNSHIPPED_NONE';

    -- Second shipment row for MULTI_* scenarios
    INSERT INTO dbo.Kargolar
        (SiparisID, KargoFirmasi, TakipNo, KargoDurumu, KargoUcreti, GonderimTarihi, TeslimTarihi, OlusturmaTarihi, GuncellemeTarihi)
    SELECT
        s.SiparisID,
        N'UPS Türkiye',
        CASE
            WHEN os.KargoSenaryo IN ('MULTI_CANCEL_THEN_DELIVER', 'MULTI_CANCEL_THEN_SHIP', 'MULTI_SPLIT_DELIVER')
                THEN CONCAT(N'TRK2-', os.SiparisNo)
            ELSE NULL
        END,
        CASE os.KargoSenaryo
            WHEN 'MULTI_CANCEL_THEN_DELIVER' THEN 'TESLIM_EDILDI'
            WHEN 'MULTI_CANCEL_THEN_SHIP'    THEN 'KARGOLANDI'
            WHEN 'MULTI_CANCEL_THEN_PREP'    THEN 'HAZIRLANIYOR'
            WHEN 'MULTI_SPLIT_DELIVER'       THEN 'TESLIM_EDILDI'
        END,
        49.9000,
        CASE
            WHEN os.KargoSenaryo IN ('MULTI_CANCEL_THEN_DELIVER', 'MULTI_CANCEL_THEN_SHIP', 'MULTI_SPLIT_DELIVER')
                THEN dt.GonderimDt2
            ELSE NULL
        END,
        CASE
            WHEN os.KargoSenaryo IN ('MULTI_CANCEL_THEN_DELIVER', 'MULTI_SPLIT_DELIVER')
                THEN dt.TeslimDt2
            ELSE NULL
        END,
        dt.OlusDt2,
        NULL
    FROM dbo.Siparisler s
    INNER JOIN #OrderSeed os ON os.SiparisNo = s.SiparisNo
    CROSS APPLY (
        SELECT
            CASE WHEN DATEADD(HOUR, 2, s.SiparisTarihi) <= @RefTarih
                 THEN DATEADD(HOUR, 2, s.SiparisTarihi) ELSE s.SiparisTarihi END AS OlusDt2,
            CASE WHEN DATEADD(HOUR, 6, s.SiparisTarihi) <= @RefTarih
                 THEN DATEADD(HOUR, 6, s.SiparisTarihi) ELSE s.SiparisTarihi END AS GonderimDt2,
            CASE WHEN DATEADD(DAY, 3, s.SiparisTarihi) <= @RefTarih
                 THEN DATEADD(DAY, 3, s.SiparisTarihi) ELSE @RefTarih END AS TeslimDt2
    ) dt
    WHERE os.KargoSenaryo IN ('MULTI_CANCEL_THEN_DELIVER', 'MULTI_CANCEL_THEN_SHIP', 'MULTI_CANCEL_THEN_PREP', 'MULTI_SPLIT_DELIVER');

    ---------------------------------------------------------------------------
    -- 24. Iadeler (Approved, Pending, Rejected, Cancelled; Zero on IPTAL orders)
    ---------------------------------------------------------------------------
    CREATE TABLE #ReturnSeed
    (
        SiparisNo     NVARCHAR(30)  COLLATE database_default NOT NULL,
        StokKodu      NVARCHAR(50)  COLLATE database_default NOT NULL,
        ReturnDepo    NVARCHAR(30)  COLLATE database_default NOT NULL,
        IadeMiktari   DECIMAL(18,2) NOT NULL,
        IadeNedeni    NVARCHAR(300) COLLATE database_default NOT NULL,
        IadeDurumu    VARCHAR(20)   COLLATE database_default NOT NULL,
        DaysAfter     INT           NOT NULL,
        OnayDaysAfter INT           NULL
    );

    INSERT INTO #ReturnSeed (SiparisNo, StokKodu, ReturnDepo, IadeMiktari, IadeNedeni, IadeDurumu, DaysAfter, OnayDaysAfter)
    VALUES

        (N'SIP-00000010', N'URN-021', N'DEP-BRS', 0.50, N'Kısmi iade - ilk parti kabul', 'ONAYLANDI', 4, 2),
        (N'SIP-00000010', N'URN-021', N'DEP-BRS', 0.50, N'Kısmi iade - ikinci parti kabul', 'ONAYLANDI', 7, 1),
        (N'SIP-00000014', N'URN-021', N'DEP-ANK', 0.50, N'Kısmi iade - ilk parti kabul', 'ONAYLANDI', 4, 2),
        (N'SIP-00000014', N'URN-021', N'DEP-ANK', 0.50, N'Kısmi iade - ikinci parti kabul', 'ONAYLANDI', 7, 1),
        (N'SIP-00000016', N'URN-021', N'DEP-BRS', 1.00, N'Bursa aktarma deposuna iade kabulü', 'ONAYLANDI', 5, 2),
        (N'SIP-00000022', N'URN-021', N'DEP-BRS', 1.00, N'Bursa aktarma deposuna iade kabulü', 'ONAYLANDI', 5, 2),
        (N'SIP-00000009', N'URN-010', N'DEP-GBZ', 1.00, N'Sipariş kalemi tam iade', 'ONAYLANDI', 3, 2),
        (N'SIP-00000011', N'URN-005', N'DEP-ANK', 1.00, N'Kargo paketinde ezilme', 'ONAYLANDI', 4, 2),
        (N'SIP-00000013', N'URN-009', N'DEP-GBZ', 1.00, N'Model uyumsuzluğu nedeniyle iade', 'ONAYLANDI', 4, 2),
        (N'SIP-00000015', N'URN-004', N'DEP-IZM', 1.00, N'Müşteri cayma hakkı', 'ONAYLANDI', 4, 2),
        (N'SIP-00000017', N'URN-005', N'DEP-GBZ', 1.00, N'Teknik özellik beklentiyi karşılamadı', 'ONAYLANDI', 4, 2),
        (N'SIP-00000018', N'URN-007', N'DEP-IZM', 1.00, N'Stok fazlası kurumsal iade', 'ONAYLANDI', 4, 2),
        (N'SIP-00000019', N'URN-009', N'DEP-GBZ', 1.00, N'Kargo paketinde ezilme', 'ONAYLANDI', 4, 2),
        (N'SIP-00000020', N'URN-021', N'DEP-ANK', 1.00, N'Model uyumsuzluğu nedeniyle iade', 'ONAYLANDI', 4, 2),
        (N'SIP-00000021', N'URN-010', N'DEP-IZM', 1.00, N'Müşteri cayma hakkı', 'ONAYLANDI', 4, 2),
        (N'SIP-00000023', N'URN-005', N'DEP-ANK', 1.00, N'Teknik özellik beklentiyi karşılamadı', 'ONAYLANDI', 4, 2),
        (N'SIP-00000029', N'URN-025', N'DEP-GBZ', 1.00, N'Stok fazlası kurumsal iade', 'ONAYLANDI', 4, 2),
        (N'SIP-00000030', N'URN-008', N'DEP-BRS', 1.00, N'İlk kısmi onaylı iade', 'ONAYLANDI', 3, 2),
        (N'SIP-00000030', N'URN-008', N'DEP-BRS', 1.00, N'İkinci kalem inceleme bekliyor', 'BEKLEMEDE', 6, NULL),
        (N'SIP-00000032', N'URN-003', N'DEP-GBZ', 1.00, N'İlk kısmi onaylı iade', 'ONAYLANDI', 3, 2),
        (N'SIP-00000032', N'URN-003', N'DEP-GBZ', 1.00, N'İkinci kalem inceleme bekliyor', 'BEKLEMEDE', 6, NULL),
        (N'SIP-00000031', N'URN-023', N'DEP-IZM', 1.00, N'Teknik servis ön incelemede', 'BEKLEMEDE', 5, NULL),
        (N'SIP-00000033', N'URN-011', N'DEP-GBZ', 1.00, N'Teknik servis ön incelemede', 'BEKLEMEDE', 5, NULL),
        (N'SIP-00000035', N'URN-025', N'DEP-BRS', 1.00, N'Onaylı tam iade', 'ONAYLANDI', 3, 2),
        (N'SIP-00000035', N'URN-025', N'DEP-BRS', 1.00, N'Mükerrer talep reddedildi', 'REDDEDILDI', 6, NULL),
        (N'SIP-00000036', N'URN-002', N'DEP-IZM', 1.00, N'Ambalaj hasarlı - iade reddedildi', 'REDDEDILDI', 5, NULL),
        (N'SIP-00000037', N'URN-023', N'DEP-ANK', 1.00, N'Ambalaj hasarlı - iade reddedildi', 'REDDEDILDI', 5, NULL),
        (N'SIP-00000038', N'URN-003', N'DEP-GBZ', 1.00, N'Müşteri iade talebinden vazgeçti', 'IPTAL', 4, NULL),
        (N'SIP-00000039', N'URN-005', N'DEP-GBZ', 1.00, N'Müşteri iade talebinden vazgeçti', 'IPTAL', 4, NULL);

    INSERT INTO dbo.Iadeler
        (SiparisID, SiparisDetayID, DepoID, IadeMiktari, IadeTutari, IadeNedeni, IadeDurumu, IadeTarihi, OnayTarihi, OlusturanKullanici)
    SELECT
        s.SiparisID,
        sd.SiparisDetayID,
        d.DepoID,
        rs.IadeMiktari,
        CAST(
            CAST(ROUND(rs.IadeMiktari * sd.BirimFiyat, 4) AS DECIMAL(19,4))
            - CAST(ROUND(CAST(ROUND(rs.IadeMiktari * sd.BirimFiyat, 4) AS DECIMAL(19,4)) * sd.IndirimOrani * 0.01, 4) AS DECIMAL(19,4))
            AS DECIMAL(19,4)
        ),
        rs.IadeNedeni,
        rs.IadeDurumu,
        DATEADD(DAY, rs.DaysAfter, s.SiparisTarihi),
        CASE WHEN rs.OnayDaysAfter IS NULL THEN NULL ELSE DATEADD(DAY, rs.DaysAfter + rs.OnayDaysAfter, s.SiparisTarihi) END,
        @SeedUser
    FROM #ReturnSeed rs
    INNER JOIN dbo.Siparisler s ON s.SiparisNo = rs.SiparisNo
    INNER JOIN dbo.Urunler u ON u.StokKodu = rs.StokKodu
    INNER JOIN dbo.SiparisDetaylari sd ON sd.SiparisID = s.SiparisID AND sd.UrunID = u.UrunID
    INNER JOIN dbo.Depolar d ON d.DepoKodu = rs.ReturnDepo;

    ---------------------------------------------------------------------------
    -- 25. Approved Return Stock Ledger Posting (Trigger-Safe for Reruns!)
    --     If sql/04_triggers.sql is not yet deployed, writes IADE movements and
    --     updates Stoklar.Miktar. If trg_Iadeler_StokIade already fired above,
    --     NOT EXISTS prevents duplicate movements or double-counting.
    ---------------------------------------------------------------------------
    ;WITH MissingApprovedReturns AS (
        SELECT
            i.IadeID,
            i.DepoID,
            sd.UrunID,
            i.IadeMiktari,
            ISNULL(i.OnayTarihi, i.IadeTarihi) AS HareketTarihi
        FROM dbo.Iadeler i
        INNER JOIN dbo.SiparisDetaylari sd ON sd.SiparisDetayID = i.SiparisDetayID
        WHERE i.IadeDurumu = 'ONAYLANDI'
          AND NOT EXISTS (
              SELECT 1
              FROM dbo.StokHareketleri sh
              WHERE sh.ReferansTipi = 'IADE'
                AND sh.ReferansID = i.IadeID
          )
    )
    INSERT INTO dbo.StokHareketleri
        (DepoID, UrunID, HareketTipi, Yon, Miktar, ReferansTipi, ReferansID, Aciklama, HareketTarihi, KayitOlusturan)
    SELECT
        mar.DepoID,
        mar.UrunID,
        'IADE',
        1,
        mar.IadeMiktari,
        'IADE',
        mar.IadeID,
        CONCAT(N'Onaylı müşteri iadesi: IadeID=', mar.IadeID),
        mar.HareketTarihi,
        @SeedUser
    FROM MissingApprovedReturns mar;

    -- Final full reconciliation of Stoklar.Miktar = SUM(StokHareketleri.Miktar * Yon)
    ;WITH FinalLedger AS (
        SELECT
            DepoID,
            UrunID,
            SUM(Miktar * CAST(Yon AS DECIMAL(18,2))) AS NetMiktar
        FROM dbo.StokHareketleri
        GROUP BY DepoID, UrunID
    )
    UPDATE st
    SET st.Miktar = ISNULL(fl.NetMiktar, 0.00),
        st.SonGuncellemeTarihi = @RefTarih
    FROM dbo.Stoklar st
    LEFT JOIN FinalLedger fl ON fl.DepoID = st.DepoID AND fl.UrunID = st.UrunID
    WHERE st.Miktar <> ISNULL(fl.NetMiktar, 0.00);

    DROP TABLE #ReturnSeed;
    DROP TABLE #OrderLineSeed;
    DROP TABLE #OrderSeed;

    COMMIT TRANSACTION;
    PRINT N'02_data.sql: All 20 tables populated and reconciled successfully.';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0
        ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
