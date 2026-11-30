/*
===============================================================================
  00_schema_assertions.sql
  Purpose : Phase 1 & Regression Schema Verification for SQL Server 2019+
  Contract: docs/DECISIONS.md (D01-D20), docs/DATA_DICTIONARY.md
  Safety  : Non-destructive. Behavioral constraint probes execute inside an
            isolated transaction that ALWAYS rolls back. Safe to run both
            immediately after sql/01_schema.sql (empty tables) and after
            sql/02_data.sql (populated tables).
===============================================================================
*/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET NOCOUNT ON;
SET XACT_ABORT OFF;

IF OBJECT_ID('tempdb..#TestResults') IS NOT NULL
    DROP TABLE #TestResults;

CREATE TABLE #TestResults
(
    TestSeq      INT IDENTITY(1,1) PRIMARY KEY,
    TestID       VARCHAR(20)   NOT NULL,
    Area         NVARCHAR(60)  NOT NULL,
    Scenario     NVARCHAR(200) NOT NULL,
    Status       VARCHAR(10)   NOT NULL, -- PASS / FAIL
    Expected     NVARCHAR(300) NOT NULL,
    Actual       NVARCHAR(500) NOT NULL
);

DECLARE
    @MajorVersion INT = TRY_CAST(SERVERPROPERTY('ProductMajorVersion') AS INT),
    @CompatLevel  INT,
    @EngineInfo   NVARCHAR(300);

SELECT @CompatLevel = compatibility_level
FROM sys.databases
WHERE name = DB_NAME();

SET @EngineInfo = CONCAT(
    N'Version=', CAST(SERVERPROPERTY('ProductVersion') AS NVARCHAR(50)),
    N', Edition=', CAST(SERVERPROPERTY('Edition') AS NVARCHAR(100)),
    N', Compat=', ISNULL(CAST(@CompatLevel AS NVARCHAR(10)), N'NULL')
);

-------------------------------------------------------------------------------
-- T00.01: Engine Version & Compatibility Level (R23)
-------------------------------------------------------------------------------
INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T00.01',
    N'Compatibility',
    N'SQL Server 2019+ (Major >= 15) and Database Compatibility >= 150',
    CASE WHEN @MajorVersion >= 15 AND @CompatLevel >= 150 THEN 'PASS' ELSE 'FAIL' END,
    N'ProductMajorVersion >= 15 AND compatibility_level >= 150',
    @EngineInfo
);

-------------------------------------------------------------------------------
-- T00.02: Exactly 20 Required Business Tables in dbo (R01)
-------------------------------------------------------------------------------
DECLARE @RequiredTables TABLE (TableName SYSNAME NOT NULL PRIMARY KEY);
INSERT INTO @RequiredTables (TableName)
VALUES
    (N'Ulkeler'), (N'Sehirler'), (N'Musteriler'), (N'MusteriAdresleri'),
    (N'Kategoriler'), (N'Markalar'), (N'Urunler'), (N'Tedarikciler'),
    (N'UrunTedarikci'), (N'Depolar'), (N'Stoklar'), (N'StokHareketleri'),
    (N'Departmanlar'), (N'Calisanlar'), (N'Siparisler'), (N'SiparisDetaylari'),
    (N'Odemeler'), (N'Kargolar'), (N'Iadeler'), (N'FiyatGecmisi');

DECLARE @MissingTables NVARCHAR(MAX);
DECLARE @ExtraTables   NVARCHAR(MAX);
DECLARE @FoundCount    INT;

SELECT @FoundCount = COUNT(*)
FROM sys.tables t
INNER JOIN @RequiredTables r ON t.name = r.TableName
WHERE t.schema_id = SCHEMA_ID(N'dbo') AND t.is_ms_shipped = 0;

SELECT @MissingTables = STRING_AGG(CAST(r.TableName AS NVARCHAR(MAX)), N', ')
FROM @RequiredTables r
LEFT JOIN sys.tables t
    ON t.name = r.TableName AND t.schema_id = SCHEMA_ID(N'dbo') AND t.is_ms_shipped = 0
WHERE t.object_id IS NULL;

SELECT @ExtraTables = STRING_AGG(CAST(t.name AS NVARCHAR(MAX)), N', ')
FROM sys.tables t
LEFT JOIN @RequiredTables r ON t.name = r.TableName
WHERE t.schema_id = SCHEMA_ID(N'dbo')
  AND t.is_ms_shipped = 0
  AND t.name <> N'sysdiagrams'
  AND r.TableName IS NULL;

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T00.02',
    N'Schema Inventory',
    N'Exactly 20 required tables exist in dbo with zero missing or extra business tables',
    CASE WHEN @FoundCount = 20 AND @MissingTables IS NULL AND @ExtraTables IS NULL THEN 'PASS' ELSE 'FAIL' END,
    N'Found=20, Missing=NULL, Extra=NULL',
    LEFT(CONCAT(N'Found=', @FoundCount, N', Missing=', ISNULL(@MissingTables, N'NONE'), N', Extra=', ISNULL(@ExtraTables, N'NONE')), 500)
);

-------------------------------------------------------------------------------
-- T00.03: Auxiliary Sequence dbo.Seq_SiparisNo Exists
-------------------------------------------------------------------------------
DECLARE @SeqExists BIT = CASE WHEN OBJECT_ID(N'dbo.Seq_SiparisNo', N'SO') IS NOT NULL THEN 1 ELSE 0 END;
INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T00.03',
    N'Schema Objects',
    N'Sequence dbo.Seq_SiparisNo exists for concurrency-safe order numbering',
    CASE WHEN @SeqExists = 1 THEN 'PASS' ELSE 'FAIL' END,
    N'OBJECT_ID(dbo.Seq_SiparisNo, SO) IS NOT NULL',
    CASE WHEN @SeqExists = 1 THEN N'Exists' ELSE N'MISSING' END
);

-------------------------------------------------------------------------------
-- T00.04: Data Type Precision Contract (D01, D20 - No FLOAT/REAL/MONEY/DATETIME)
-------------------------------------------------------------------------------
DECLARE @BadMoneyCols NVARCHAR(MAX);
DECLARE @BadQtyCols   NVARCHAR(MAX);
DECLARE @BadRateCols  NVARCHAR(MAX);
DECLARE @BadDateCols  NVARCHAR(MAX);
DECLARE @LegacyTypes  NVARCHAR(MAX);

;WITH ExpectedMoneyCols AS (
    SELECT TableName, ColName FROM (VALUES
        (N'Urunler', N'BirimFiyat'),
        (N'UrunTedarikci', N'AlisFiyati'),
        (N'Siparisler', N'AraToplam'),
        (N'Siparisler', N'ToplamIndirim'),
        (N'Siparisler', N'ToplamKDV'),
        (N'Siparisler', N'GenelToplam'),
        (N'SiparisDetaylari', N'BirimFiyat'),
        (N'SiparisDetaylari', N'SatirBrutTutar'),
        (N'SiparisDetaylari', N'IndirimTutari'),
        (N'SiparisDetaylari', N'SatirNetTutar'),
        (N'SiparisDetaylari', N'KDVTutari'),
        (N'SiparisDetaylari', N'SatirToplami'),
        (N'Odemeler', N'OdemeTutari'),
        (N'Kargolar', N'KargoUcreti'),
        (N'Iadeler', N'IadeTutari'),
        (N'FiyatGecmisi', N'EskiFiyat'),
        (N'FiyatGecmisi', N'YeniFiyat')
    ) v(TableName, ColName)
)
SELECT @BadMoneyCols = STRING_AGG(CAST(CONCAT(e.TableName, N'.', e.ColName, N'(', ISNULL(tp.name, N'MISSING'), N')') AS NVARCHAR(MAX)), N', ')
FROM ExpectedMoneyCols e
LEFT JOIN sys.tables t ON t.name = e.TableName AND t.schema_id = SCHEMA_ID(N'dbo')
LEFT JOIN sys.columns c ON c.object_id = t.object_id AND c.name = e.ColName
LEFT JOIN sys.types tp ON c.user_type_id = tp.user_type_id
WHERE tp.name <> N'decimal' OR c.precision <> 19 OR c.scale <> 4 OR tp.name IS NULL;

;WITH ExpectedQtyCols AS (
    SELECT TableName, ColName FROM (VALUES
        (N'UrunTedarikci', N'MinimumSiparisMiktari'),
        (N'Stoklar', N'Miktar'),
        (N'Stoklar', N'KritikStokSeviyesi'),
        (N'StokHareketleri', N'Miktar'),
        (N'SiparisDetaylari', N'Miktar'),
        (N'Iadeler', N'IadeMiktari')
    ) v(TableName, ColName)
)
SELECT @BadQtyCols = STRING_AGG(CAST(CONCAT(e.TableName, N'.', e.ColName, N'(', ISNULL(tp.name, N'MISSING'), N')') AS NVARCHAR(MAX)), N', ')
FROM ExpectedQtyCols e
LEFT JOIN sys.tables t ON t.name = e.TableName AND t.schema_id = SCHEMA_ID(N'dbo')
LEFT JOIN sys.columns c ON c.object_id = t.object_id AND c.name = e.ColName
LEFT JOIN sys.types tp ON c.user_type_id = tp.user_type_id
WHERE tp.name <> N'decimal' OR c.precision <> 18 OR c.scale <> 2 OR tp.name IS NULL;

;WITH ExpectedRateCols AS (
    SELECT TableName, ColName FROM (VALUES
        (N'Musteriler', N'IndirimOrani'),
        (N'Urunler', N'KDVOrani'),
        (N'SiparisDetaylari', N'IndirimOrani'),
        (N'SiparisDetaylari', N'KDVOrani')
    ) v(TableName, ColName)
)
SELECT @BadRateCols = STRING_AGG(CAST(CONCAT(e.TableName, N'.', e.ColName, N'(', ISNULL(tp.name, N'MISSING'), N')') AS NVARCHAR(MAX)), N', ')
FROM ExpectedRateCols e
LEFT JOIN sys.tables t ON t.name = e.TableName AND t.schema_id = SCHEMA_ID(N'dbo')
LEFT JOIN sys.columns c ON c.object_id = t.object_id AND c.name = e.ColName
LEFT JOIN sys.types tp ON c.user_type_id = tp.user_type_id
WHERE tp.name <> N'decimal' OR c.precision <> 5 OR c.scale <> 2 OR tp.name IS NULL;

SELECT @BadDateCols = STRING_AGG(CAST(CONCAT(t.name, N'.', c.name, N'(', tp.name, N':', c.scale, N')') AS NVARCHAR(MAX)), N', ')
FROM sys.tables t
INNER JOIN @RequiredTables r ON t.name = r.TableName
INNER JOIN sys.columns c ON c.object_id = t.object_id
INNER JOIN sys.types tp ON c.user_type_id = tp.user_type_id
WHERE t.schema_id = SCHEMA_ID(N'dbo')
  AND (tp.name IN (N'datetime', N'smalldatetime', N'date', N'datetimeoffset')
       OR (tp.name = N'datetime2' AND c.scale <> 7));

SELECT @LegacyTypes = STRING_AGG(CAST(CONCAT(t.name, N'.', c.name, N'(', tp.name, N')') AS NVARCHAR(MAX)), N', ')
FROM sys.tables t
INNER JOIN @RequiredTables r ON t.name = r.TableName
INNER JOIN sys.columns c ON c.object_id = t.object_id
INNER JOIN sys.types tp ON c.user_type_id = tp.user_type_id
WHERE t.schema_id = SCHEMA_ID(N'dbo')
  AND tp.name IN (N'float', N'real', N'money', N'smallmoney');

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T00.04',
    N'Data Types',
    N'DECIMAL(19,4) money, DECIMAL(18,2) qty, DECIMAL(5,2) rates, DATETIME2(7) timestamps; zero FLOAT/MONEY/DATETIME',
    CASE WHEN @BadMoneyCols IS NULL AND @BadQtyCols IS NULL AND @BadRateCols IS NULL
              AND @BadDateCols IS NULL AND @LegacyTypes IS NULL THEN 'PASS' ELSE 'FAIL' END,
    N'All precision and datetime2(7) rules satisfied',
    LEFT(CONCAT(
        N'BadMoney=', ISNULL(@BadMoneyCols, N'NONE'),
        N'; BadQty=', ISNULL(@BadQtyCols, N'NONE'),
        N'; BadRate=', ISNULL(@BadRateCols, N'NONE'),
        N'; BadDate=', ISNULL(@BadDateCols, N'NONE'),
        N'; Legacy=', ISNULL(@LegacyTypes, N'NONE')
    ), 500)
);

-------------------------------------------------------------------------------
-- T00.05: Computed Persisted Columns on SiparisDetaylari (D02)
-------------------------------------------------------------------------------
DECLARE @PersistedCount INT;
SELECT @PersistedCount = COUNT(*)
FROM sys.computed_columns cc
INNER JOIN sys.tables t ON cc.object_id = t.object_id
WHERE t.schema_id = SCHEMA_ID(N'dbo')
  AND t.name = N'SiparisDetaylari'
  AND cc.name IN (N'SatirBrutTutar', N'IndirimTutari', N'SatirNetTutar', N'KDVTutari', N'SatirToplami')
  AND cc.is_persisted = 1;

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T00.05',
    N'Computed Columns',
    N'All 5 line subtotal columns on SiparisDetaylari are PERSISTED computed columns',
    CASE WHEN @PersistedCount = 5 THEN 'PASS' ELSE 'FAIL' END,
    N'5 persisted computed columns',
    CONCAT(N'Found=', @PersistedCount)
);

-------------------------------------------------------------------------------
-- T00.06: Primary Keys on All 20 Tables + Composite PK Orders (R02)
-------------------------------------------------------------------------------
DECLARE @PKCount INT;
DECLARE @MissingPKs NVARCHAR(MAX);
DECLARE @StoklarPKCols NVARCHAR(200);
DECLARE @UrunTedPKCols NVARCHAR(200);

SELECT @PKCount = COUNT(*)
FROM sys.key_constraints kc
INNER JOIN sys.tables t ON kc.parent_object_id = t.object_id
INNER JOIN @RequiredTables r ON t.name = r.TableName
WHERE t.schema_id = SCHEMA_ID(N'dbo') AND kc.type = 'PK';

SELECT @MissingPKs = STRING_AGG(CAST(r.TableName AS NVARCHAR(MAX)), N', ')
FROM @RequiredTables r
LEFT JOIN sys.tables t ON t.name = r.TableName AND t.schema_id = SCHEMA_ID(N'dbo')
LEFT JOIN sys.key_constraints kc ON kc.parent_object_id = t.object_id AND kc.type = 'PK'
WHERE kc.object_id IS NULL;

SELECT @StoklarPKCols = STRING_AGG(CAST(c.name AS NVARCHAR(MAX)), N',') WITHIN GROUP (ORDER BY ic.key_ordinal)
FROM sys.key_constraints kc
INNER JOIN sys.index_columns ic ON kc.parent_object_id = ic.object_id AND kc.unique_index_id = ic.index_id
INNER JOIN sys.columns c ON ic.object_id = c.object_id AND ic.column_id = c.column_id
WHERE kc.parent_object_id = OBJECT_ID(N'dbo.Stoklar') AND kc.type = 'PK';

SELECT @UrunTedPKCols = STRING_AGG(CAST(c.name AS NVARCHAR(MAX)), N',') WITHIN GROUP (ORDER BY ic.key_ordinal)
FROM sys.key_constraints kc
INNER JOIN sys.index_columns ic ON kc.parent_object_id = ic.object_id AND kc.unique_index_id = ic.index_id
INNER JOIN sys.columns c ON ic.object_id = c.object_id AND ic.column_id = c.column_id
WHERE kc.parent_object_id = OBJECT_ID(N'dbo.UrunTedarikci') AND kc.type = 'PK';

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T00.06',
    N'Primary Keys',
    N'All 20 tables have PK; Stoklar PK=(DepoID,UrunID); UrunTedarikci PK=(UrunID,TedarikciID)',
    CASE WHEN @PKCount = 20 AND @MissingPKs IS NULL
              AND @StoklarPKCols = N'DepoID,UrunID'
              AND @UrunTedPKCols = N'UrunID,TedarikciID' THEN 'PASS' ELSE 'FAIL' END,
    N'20 PKs; Stoklar=(DepoID,UrunID); UrunTedarikci=(UrunID,TedarikciID)',
    LEFT(CONCAT(N'PKs=', @PKCount, N', Missing=', ISNULL(@MissingPKs, N'NONE'),
           N', StoklarPK=(', ISNULL(@StoklarPKCols, N'NULL'), N')',
           N', UrunTedPK=(', ISNULL(@UrunTedPKCols, N'NULL'), N')'), 500)
);

-------------------------------------------------------------------------------
-- T00.07: All 28 Foreign Keys Exist, Trusted, Enabled, and Use NO ACTION (R02)
-------------------------------------------------------------------------------
DECLARE @ExpectedFKs TABLE
(
    ChildTable  SYSNAME NOT NULL,
    ChildCols   NVARCHAR(200) NOT NULL,
    ParentTable SYSNAME NOT NULL,
    ParentCols  NVARCHAR(200) NOT NULL
);

INSERT INTO @ExpectedFKs (ChildTable, ChildCols, ParentTable, ParentCols)
VALUES
    (N'Sehirler',         N'UlkeID',                    N'Ulkeler',         N'UlkeID'),
    (N'MusteriAdresleri', N'MusteriID',                 N'Musteriler',      N'MusteriID'),
    (N'MusteriAdresleri', N'SehirID',                   N'Sehirler',        N'SehirID'),
    (N'Kategoriler',      N'UstKategoriID',             N'Kategoriler',     N'KategoriID'),
    (N'Markalar',         N'UlkeID',                    N'Ulkeler',         N'UlkeID'),
    (N'Urunler',          N'KategoriID',                N'Kategoriler',     N'KategoriID'),
    (N'Urunler',          N'MarkaID',                   N'Markalar',        N'MarkaID'),
    (N'Tedarikciler',     N'SehirID',                   N'Sehirler',        N'SehirID'),
    (N'UrunTedarikci',    N'UrunID',                    N'Urunler',         N'UrunID'),
    (N'UrunTedarikci',    N'TedarikciID',               N'Tedarikciler',    N'TedarikciID'),
    (N'Depolar',          N'SehirID',                   N'Sehirler',        N'SehirID'),
    (N'Stoklar',          N'DepoID',                    N'Depolar',         N'DepoID'),
    (N'Stoklar',          N'UrunID',                    N'Urunler',         N'UrunID'),
    (N'StokHareketleri',  N'DepoID,UrunID',             N'Stoklar',         N'DepoID,UrunID'),
    (N'Calisanlar',       N'DepartmanID',               N'Departmanlar',    N'DepartmanID'),
    (N'Calisanlar',       N'YoneticiID',                N'Calisanlar',      N'CalisanID'),
    (N'Siparisler',       N'MusteriID',                 N'Musteriler',      N'MusteriID'),
    (N'Siparisler',       N'MusteriID,AdresID',         N'MusteriAdresleri',N'MusteriID,AdresID'),
    (N'Siparisler',       N'DepoID',                    N'Depolar',         N'DepoID'),
    (N'Siparisler',       N'CalisanID',                 N'Calisanlar',      N'CalisanID'),
    (N'SiparisDetaylari', N'SiparisID',                 N'Siparisler',      N'SiparisID'),
    (N'SiparisDetaylari', N'UrunID',                    N'Urunler',         N'UrunID'),
    (N'Odemeler',         N'SiparisID',                 N'Siparisler',      N'SiparisID'),
    (N'Kargolar',         N'SiparisID',                 N'Siparisler',      N'SiparisID'),
    (N'Iadeler',          N'SiparisID',                 N'Siparisler',      N'SiparisID'),
    (N'Iadeler',          N'SiparisID,SiparisDetayID',  N'SiparisDetaylari',N'SiparisID,SiparisDetayID'),
    (N'Iadeler',          N'DepoID',                    N'Depolar',         N'DepoID'),
    (N'FiyatGecmisi',     N'UrunID',                    N'Urunler',         N'UrunID');

DECLARE @ActualFKs TABLE
(
    FKName       SYSNAME NOT NULL,
    ChildTable   SYSNAME NOT NULL,
    ChildCols    NVARCHAR(200) NOT NULL,
    ParentTable  SYSNAME NOT NULL,
    ParentCols   NVARCHAR(200) NOT NULL,
    DelAction    TINYINT NOT NULL,
    UpdAction    TINYINT NOT NULL,
    IsDisabled   BIT NOT NULL,
    IsNotTrusted BIT NOT NULL
);

INSERT INTO @ActualFKs
SELECT
    fk.name,
    OBJECT_NAME(fk.parent_object_id),
    (
        SELECT STRING_AGG(CAST(cc.name AS NVARCHAR(MAX)), N',') WITHIN GROUP (ORDER BY fkc.constraint_column_id)
        FROM sys.foreign_key_columns fkc
        INNER JOIN sys.columns cc ON fkc.parent_object_id = cc.object_id AND fkc.parent_column_id = cc.column_id
        WHERE fkc.constraint_object_id = fk.object_id
    ),
    OBJECT_NAME(fk.referenced_object_id),
    (
        SELECT STRING_AGG(CAST(pc.name AS NVARCHAR(MAX)), N',') WITHIN GROUP (ORDER BY fkc.constraint_column_id)
        FROM sys.foreign_key_columns fkc
        INNER JOIN sys.columns pc ON fkc.referenced_object_id = pc.object_id AND fkc.referenced_column_id = pc.column_id
        WHERE fkc.constraint_object_id = fk.object_id
    ),
    fk.delete_referential_action,
    fk.update_referential_action,
    fk.is_disabled,
    fk.is_not_trusted
FROM sys.foreign_keys fk
INNER JOIN sys.tables t ON fk.parent_object_id = t.object_id
WHERE t.schema_id = SCHEMA_ID(N'dbo');

DECLARE @MissingFKs NVARCHAR(MAX);
DECLARE @BadFKPolicy NVARCHAR(MAX);

SELECT @MissingFKs = STRING_AGG(CAST(CONCAT(e.ChildTable, N'(', e.ChildCols, N')->', e.ParentTable, N'(', e.ParentCols, N')') AS NVARCHAR(MAX)), N'; ')
FROM @ExpectedFKs e
LEFT JOIN @ActualFKs a
    ON a.ChildTable = e.ChildTable
   AND a.ChildCols = e.ChildCols
   AND a.ParentTable = e.ParentTable
   AND a.ParentCols = e.ParentCols
WHERE a.FKName IS NULL;

SELECT @BadFKPolicy = STRING_AGG(CAST(CONCAT(a.FKName, N'(del=', a.DelAction, N',upd=', a.UpdAction, N',dis=', a.IsDisabled, N',untr=', a.IsNotTrusted, N')') AS NVARCHAR(MAX)), N'; ')
FROM @ActualFKs a
WHERE a.DelAction <> 0 OR a.UpdAction <> 0 OR a.IsDisabled = 1 OR a.IsNotTrusted = 1;

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T00.07',
    N'Foreign Keys',
    N'All 28 FKs (incl. composite ownership/return FKs) present, trusted, enabled, ON DELETE/UPDATE NO ACTION',
    CASE WHEN @MissingFKs IS NULL AND @BadFKPolicy IS NULL THEN 'PASS' ELSE 'FAIL' END,
    N'MissingFK=NONE, BadPolicy=NONE',
    LEFT(CONCAT(N'MissingFK=', ISNULL(@MissingFKs, N'NONE'), N'; BadPolicy=', ISNULL(@BadFKPolicy, N'NONE')), 500)
);

-------------------------------------------------------------------------------
-- T00.08: UNIQUE Constraints & Filtered Unique Indexes Coverage (R02)
-------------------------------------------------------------------------------
DECLARE @ExpectedUnique TABLE
(
    TableName  SYSNAME NOT NULL,
    Cols       NVARCHAR(200) NOT NULL,
    IsFiltered BIT NOT NULL
);

INSERT INTO @ExpectedUnique (TableName, Cols, IsFiltered)
VALUES
    (N'Ulkeler',          N'UlkeKodu',               0),
    (N'Ulkeler',          N'UlkeAdi',                0),
    (N'Sehirler',         N'UlkeID,SehirAdi',        0),
    (N'Musteriler',       N'MusteriKodu',            0),
    (N'Musteriler',       N'Email',                  0),
    (N'Musteriler',       N'VergiNo',                1),
    (N'MusteriAdresleri', N'MusteriID,AdresID',      0),
    (N'MusteriAdresleri', N'MusteriID',              1),
    (N'Kategoriler',      N'KategoriKodu',           0),
    (N'Kategoriler',      N'UstKategoriID,KategoriAdi', 0),
    (N'Markalar',         N'MarkaKodu',              0),
    (N'Markalar',         N'MarkaAdi',               0),
    (N'Urunler',          N'StokKodu',               0),
    (N'Urunler',          N'Barkod',                 1),
    (N'Tedarikciler',     N'TedarikciKodu',          0),
    (N'Tedarikciler',     N'VergiNo',                0),
    (N'UrunTedarikci',    N'UrunID',                 1),
    (N'Depolar',          N'DepoKodu',               0),
    (N'Depolar',          N'DepoAdi',                0),
    (N'Departmanlar',     N'DepartmanKodu',          0),
    (N'Departmanlar',     N'DepartmanAdi',           0),
    (N'Calisanlar',       N'SicilNo',                0),
    (N'Calisanlar',       N'Email',                  0),
    (N'Siparisler',       N'SiparisNo',              0),
    (N'SiparisDetaylari', N'SiparisID,UrunID',       0),
    (N'SiparisDetaylari', N'SiparisID,SiparisDetayID', 0),
    (N'Odemeler',         N'IslemReferansNo',        1),
    (N'Kargolar',         N'KargoFirmasi,TakipNo',   1);

DECLARE @ActualUnique TABLE
(
    TableName  SYSNAME NOT NULL,
    Cols       NVARCHAR(200) NOT NULL,
    IsFiltered BIT NOT NULL
);

INSERT INTO @ActualUnique
SELECT
    t.name,
    (
        SELECT STRING_AGG(CAST(c.name AS NVARCHAR(MAX)), N',') WITHIN GROUP (ORDER BY ic.key_ordinal)
        FROM sys.index_columns ic
        INNER JOIN sys.columns c ON ic.object_id = c.object_id AND ic.column_id = c.column_id
        WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.is_included_column = 0
    ),
    i.has_filter
FROM sys.indexes i
INNER JOIN sys.tables t ON i.object_id = t.object_id
WHERE t.schema_id = SCHEMA_ID(N'dbo')
  AND i.is_unique = 1
  AND i.is_primary_key = 0;

DECLARE @MissingUnique NVARCHAR(MAX);
SELECT @MissingUnique = STRING_AGG(CAST(CONCAT(e.TableName, N'(', e.Cols, N',filt=', e.IsFiltered, N')') AS NVARCHAR(MAX)), N'; ')
FROM @ExpectedUnique e
LEFT JOIN @ActualUnique a
    ON a.TableName = e.TableName
   AND a.Cols = e.Cols
   AND a.IsFiltered = e.IsFiltered
WHERE a.TableName IS NULL;

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T00.08',
    N'Unique Constraints',
    N'All 28 UNIQUE constraints and filtered unique indexes exist',
    CASE WHEN @MissingUnique IS NULL THEN 'PASS' ELSE 'FAIL' END,
    N'MissingUnique=NONE',
    LEFT(CONCAT(N'MissingUnique=', ISNULL(@MissingUnique, N'NONE')), 500)
);

-------------------------------------------------------------------------------
-- T00.09: CHECK Constraints Trusted/Enabled & Key Rules Present (R02)
-------------------------------------------------------------------------------
DECLARE @UntrustedChecks NVARCHAR(MAX);
SELECT @UntrustedChecks = STRING_AGG(CAST(CONCAT(OBJECT_NAME(cc.parent_object_id), N'.', cc.name) AS NVARCHAR(MAX)), N', ')
FROM sys.check_constraints cc
INNER JOIN sys.tables t ON cc.parent_object_id = t.object_id
WHERE t.schema_id = SCHEMA_ID(N'dbo')
  AND (cc.is_disabled = 1 OR cc.is_not_trusted = 1);

DECLARE @MissingCheckTables NVARCHAR(MAX);
;WITH TablesRequiringChecks AS (
    SELECT TableName FROM (VALUES
        (N'Ulkeler'), (N'Sehirler'), (N'Musteriler'), (N'MusteriAdresleri'),
        (N'Kategoriler'), (N'Markalar'), (N'Urunler'), (N'Tedarikciler'),
        (N'UrunTedarikci'), (N'Depolar'), (N'Stoklar'), (N'StokHareketleri'),
        (N'Departmanlar'), (N'Calisanlar'), (N'Siparisler'), (N'SiparisDetaylari'),
        (N'Odemeler'), (N'Kargolar'), (N'Iadeler'), (N'FiyatGecmisi')
    ) v(TableName)
)
SELECT @MissingCheckTables = STRING_AGG(CAST(tr.TableName AS NVARCHAR(MAX)), N', ')
FROM TablesRequiringChecks tr
WHERE NOT EXISTS (
    SELECT 1
    FROM sys.check_constraints cc
    INNER JOIN sys.tables t ON cc.parent_object_id = t.object_id
    WHERE t.schema_id = SCHEMA_ID(N'dbo') AND t.name = tr.TableName
);

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T00.09',
    N'CHECK Constraints',
    N'All 20 tables have active, trusted CHECK constraints',
    CASE WHEN @UntrustedChecks IS NULL AND @MissingCheckTables IS NULL THEN 'PASS' ELSE 'FAIL' END,
    N'Untrusted=NONE, MissingTables=NONE',
    LEFT(CONCAT(N'Untrusted=', ISNULL(@UntrustedChecks, N'NONE'), N'; MissingTables=', ISNULL(@MissingCheckTables, N'NONE')), 500)
);

-------------------------------------------------------------------------------
-- T00.10: DEFAULT Constraints & UTC+3 Timezone Default Pattern (D20)
-------------------------------------------------------------------------------
DECLARE @MissingDefaults NVARCHAR(MAX);
;WITH ExpectedDefaults AS (
    SELECT TableName, ColName FROM (VALUES
        (N'Ulkeler', N'AktifMi'), (N'Ulkeler', N'OlusturmaTarihi'),
        (N'Sehirler', N'AktifMi'), (N'Sehirler', N'OlusturmaTarihi'),
        (N'Musteriler', N'MusteriTipi'), (N'Musteriler', N'IndirimOrani'), (N'Musteriler', N'AktifMi'), (N'Musteriler', N'KayitTarihi'),
        (N'MusteriAdresleri', N'AdresTipi'), (N'MusteriAdresleri', N'VarsayilanMi'), (N'MusteriAdresleri', N'AktifMi'), (N'MusteriAdresleri', N'OlusturmaTarihi'),
        (N'Kategoriler', N'AktifMi'), (N'Kategoriler', N'OlusturmaTarihi'),
        (N'Markalar', N'AktifMi'), (N'Markalar', N'OlusturmaTarihi'),
        (N'Urunler', N'Birim'), (N'Urunler', N'KDVOrani'), (N'Urunler', N'AktifMi'), (N'Urunler', N'OlusturmaTarihi'),
        (N'Tedarikciler', N'AktifMi'), (N'Tedarikciler', N'OlusturmaTarihi'),
        (N'UrunTedarikci', N'MinimumSiparisMiktari'), (N'UrunTedarikci', N'TeminSuresiGun'), (N'UrunTedarikci', N'BirincilTedarikciMi'), (N'UrunTedarikci', N'AktifMi'), (N'UrunTedarikci', N'OlusturmaTarihi'),
        (N'Depolar', N'AktifMi'), (N'Depolar', N'OlusturmaTarihi'),
        (N'Stoklar', N'Miktar'), (N'Stoklar', N'KritikStokSeviyesi'), (N'Stoklar', N'SonGuncellemeTarihi'),
        (N'StokHareketleri', N'HareketTarihi'), (N'StokHareketleri', N'KayitOlusturan'),
        (N'Departmanlar', N'AktifMi'), (N'Departmanlar', N'OlusturmaTarihi'),
        (N'Calisanlar', N'IseGirisTarihi'), (N'Calisanlar', N'AktifMi'), (N'Calisanlar', N'OlusturmaTarihi'),
        (N'Siparisler', N'SiparisNo'), (N'Siparisler', N'SiparisTarihi'), (N'Siparisler', N'SiparisDurumu'), (N'Siparisler', N'ParaBirimi'),
        (N'Siparisler', N'AraToplam'), (N'Siparisler', N'ToplamIndirim'), (N'Siparisler', N'ToplamKDV'), (N'Siparisler', N'GenelToplam'), (N'Siparisler', N'OlusturmaTarihi'),
        (N'SiparisDetaylari', N'IndirimOrani'), (N'SiparisDetaylari', N'KDVOrani'),
        (N'Odemeler', N'ParaBirimi'), (N'Odemeler', N'OdemeDurumu'), (N'Odemeler', N'OdemeTarihi'), (N'Odemeler', N'OlusturmaTarihi'),
        (N'Kargolar', N'KargoDurumu'), (N'Kargolar', N'KargoUcreti'), (N'Kargolar', N'OlusturmaTarihi'),
        (N'Iadeler', N'IadeDurumu'), (N'Iadeler', N'IadeTarihi'), (N'Iadeler', N'OlusturanKullanici'),
        (N'FiyatGecmisi', N'DegisimTarihi'), (N'FiyatGecmisi', N'DegistirenKullanici')
    ) v(TableName, ColName)
)
SELECT @MissingDefaults = STRING_AGG(CAST(CONCAT(e.TableName, N'.', e.ColName) AS NVARCHAR(MAX)), N', ')
FROM ExpectedDefaults e
LEFT JOIN sys.tables t ON t.name = e.TableName AND t.schema_id = SCHEMA_ID(N'dbo')
LEFT JOIN sys.columns c ON c.object_id = t.object_id AND c.name = e.ColName
LEFT JOIN sys.default_constraints dc ON dc.parent_object_id = t.object_id AND dc.parent_column_id = c.column_id
WHERE dc.object_id IS NULL;

DECLARE @NonUtc3Defaults NVARCHAR(MAX);
SELECT @NonUtc3Defaults = STRING_AGG(CAST(CONCAT(t.name, N'.', c.name, N'=', dc.definition) AS NVARCHAR(MAX)), N'; ')
FROM sys.default_constraints dc
INNER JOIN sys.tables t ON dc.parent_object_id = t.object_id
INNER JOIN @RequiredTables r ON t.name = r.TableName
INNER JOIN sys.columns c ON dc.parent_object_id = c.object_id AND dc.parent_column_id = c.column_id
INNER JOIN sys.types tp ON c.user_type_id = tp.user_type_id
WHERE t.schema_id = SCHEMA_ID(N'dbo')
  AND tp.name = N'datetime2'
  AND (UPPER(dc.definition) NOT LIKE N'%SYSUTCDATETIME%' OR UPPER(dc.definition) NOT LIKE N'%DATEADD%3%');

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T00.10',
    N'DEFAULT Constraints',
    N'All documented DEFAULT constraints exist and datetime2 defaults enforce UTC+3',
    CASE WHEN @MissingDefaults IS NULL AND @NonUtc3Defaults IS NULL THEN 'PASS' ELSE 'FAIL' END,
    N'MissingDefaults=NONE, NonUtc3=NONE',
    LEFT(CONCAT(N'MissingDefaults=', ISNULL(@MissingDefaults, N'NONE'), N'; NonUtc3=', ISNULL(@NonUtc3Defaults, N'NONE')), 500)
);

-------------------------------------------------------------------------------
-- T00.11: Useful Nonclustered Indexes Inventory Check (R03)
-------------------------------------------------------------------------------
DECLARE @MissingIndexes NVARCHAR(MAX) = NULL;
DECLARE @IdxCheck TABLE (TableName SYSNAME, LeadCol SYSNAME);
INSERT INTO @IdxCheck VALUES
    (N'Kategoriler',      N'UstKategoriID'),
    (N'Urunler',          N'KategoriID'),
    (N'Urunler',          N'MarkaID'),
    (N'StokHareketleri',  N'DepoID'),
    (N'Calisanlar',       N'DepartmanID'),
    (N'Siparisler',       N'SiparisTarihi'),
    (N'Siparisler',       N'MusteriID'),
    (N'Siparisler',       N'CalisanID'),
    (N'SiparisDetaylari', N'UrunID'),
    (N'Odemeler',         N'SiparisID'),
    (N'Kargolar',         N'SiparisID'),
    (N'Iadeler',          N'SiparisDetayID'),
    (N'FiyatGecmisi',     N'UrunID');

SELECT @MissingIndexes = STRING_AGG(CAST(CONCAT(ic.TableName, N'(', ic.LeadCol, N')') AS NVARCHAR(MAX)), N', ')
FROM @IdxCheck ic
WHERE NOT EXISTS (
    SELECT 1
    FROM sys.indexes i
    INNER JOIN sys.index_columns col ON i.object_id = col.object_id AND i.index_id = col.index_id
    INNER JOIN sys.columns c ON col.object_id = c.object_id AND col.column_id = c.column_id
    WHERE i.object_id = OBJECT_ID(N'dbo.' + ic.TableName)
      AND col.key_ordinal = 1
      AND col.is_included_column = 0
      AND c.name = ic.LeadCol
);

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T00.11',
    N'Indexes',
    N'All high-use FK/reporting access paths have a leading-column index',
    CASE WHEN @MissingIndexes IS NULL THEN 'PASS' ELSE 'FAIL' END,
    N'MissingLeadIndexes=NONE',
    LEFT(CONCAT(N'MissingLeadIndexes=', ISNULL(@MissingIndexes, N'NONE')), 500)
);

-------------------------------------------------------------------------------
-- T00.12: Hierarchy Cycle Detection via Recursive CTE (D15, R21)
-- Checks BOTH Kategoriler and Calisanlar for multi-step cycles (A->B->C->A)
-- Starts from ALL nodes (not just roots) so disconnected cycles cannot hide.
-------------------------------------------------------------------------------
DECLARE @CatCycles INT = 0;
DECLARE @CatUnreachableRoots INT = 0;
DECLARE @EmpCycles INT = 0;
DECLARE @EmpUnreachableRoots INT = 0;

;WITH CatWalk AS (
    SELECT
        k.KategoriID AS StartID,
        k.KategoriID AS CurrentID,
        k.UstKategoriID AS NextID,
        CAST(CONCAT('/', k.KategoriID, '/') AS VARCHAR(MAX)) AS Path,
        0 AS IsCycle,
        0 AS Depth
    FROM dbo.Kategoriler k
    UNION ALL
    SELECT
        w.StartID,
        p.KategoriID AS CurrentID,
        p.UstKategoriID AS NextID,
        CONCAT(w.Path, p.KategoriID, '/'),
        CASE WHEN CHARINDEX(CONCAT('/', p.KategoriID, '/'), w.Path) > 0 THEN 1 ELSE 0 END,
        w.Depth + 1
    FROM CatWalk w
    INNER JOIN dbo.Kategoriler p ON w.NextID = p.KategoriID
    WHERE w.IsCycle = 0 AND w.Depth < 100
)
SELECT
    @CatCycles = SUM(CASE WHEN IsCycle = 1 THEN 1 ELSE 0 END),
    @CatUnreachableRoots = (
        SELECT COUNT(DISTINCT StartID)
        FROM CatWalk w1
        WHERE NOT EXISTS (
            SELECT 1 FROM CatWalk w2
            WHERE w2.StartID = w1.StartID AND w2.NextID IS NULL AND w2.IsCycle = 0
        )
    )
FROM CatWalk
OPTION (MAXRECURSION 100);

;WITH EmpWalk AS (
    SELECT
        c.CalisanID AS StartID,
        c.CalisanID AS CurrentID,
        c.YoneticiID AS NextID,
        CAST(CONCAT('/', c.CalisanID, '/') AS VARCHAR(MAX)) AS Path,
        0 AS IsCycle,
        0 AS Depth
    FROM dbo.Calisanlar c
    UNION ALL
    SELECT
        w.StartID,
        m.CalisanID AS CurrentID,
        m.YoneticiID AS NextID,
        CONCAT(w.Path, m.CalisanID, '/'),
        CASE WHEN CHARINDEX(CONCAT('/', m.CalisanID, '/'), w.Path) > 0 THEN 1 ELSE 0 END,
        w.Depth + 1
    FROM EmpWalk w
    INNER JOIN dbo.Calisanlar m ON w.NextID = m.CalisanID
    WHERE w.IsCycle = 0 AND w.Depth < 100
)
SELECT
    @EmpCycles = SUM(CASE WHEN IsCycle = 1 THEN 1 ELSE 0 END),
    @EmpUnreachableRoots = (
        SELECT COUNT(DISTINCT StartID)
        FROM EmpWalk w1
        WHERE NOT EXISTS (
            SELECT 1 FROM EmpWalk w2
            WHERE w2.StartID = w1.StartID AND w2.NextID IS NULL AND w2.IsCycle = 0
        )
    )
FROM EmpWalk
OPTION (MAXRECURSION 100);

INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
VALUES (
    'T00.12',
    N'Hierarchy Cycles',
    N'Zero cycles and zero unreachable roots in Kategoriler and Calisanlar via recursive CTE',
    CASE WHEN ISNULL(@CatCycles, 0) = 0 AND ISNULL(@CatUnreachableRoots, 0) = 0
              AND ISNULL(@EmpCycles, 0) = 0 AND ISNULL(@EmpUnreachableRoots, 0) = 0
         THEN 'PASS' ELSE 'FAIL' END,
    N'CatCycles=0, CatUnreach=0, EmpCycles=0, EmpUnreach=0',
    CONCAT(N'CatCycles=', ISNULL(@CatCycles, 0),
           N', CatUnreach=', ISNULL(@CatUnreachableRoots, 0),
           N', EmpCycles=', ISNULL(@EmpCycles, 0),
           N', EmpUnreach=', ISNULL(@EmpUnreachableRoots, 0))
);

-------------------------------------------------------------------------------
-- T00.13: Behavioral Constraint Enforcement Probes (100% Rollback Isolated)
-- Verifies CHECK, FK, composite ownership FK, and DEFAULT behavior at runtime
-------------------------------------------------------------------------------
DECLARE
    @P_SelfCatBlocked       BIT = 0,
    @P_SelfEmpBlocked       BIT = 0,
    @P_OverDiscountBlocked  BIT = 0,
    @P_NegStockBlocked      BIT = 0,
    @P_BadCurrencyBlocked   BIT = 0,
    @P_BadMoveSignBlocked   BIT = 0,
    @P_NoOpPriceLogBlocked  BIT = 0,
    @P_CrossAddrFKBlocked   BIT = 0,
    @P_CrossReturnFKBlocked BIT = 0,
    @P_DefaultsPopulated    BIT = 0;

BEGIN TRANSACTION;

BEGIN TRY
    -- Minimal probe master entities (using unique codes that will be rolled back)
    DECLARE @UlkeID INT, @SehirID INT, @DeptID INT, @CalID INT, @KatID INT, @MarkaID INT;
    DECLARE @UrunID INT, @DepoID INT, @Cust1 INT, @Cust2 INT, @Addr2 INT, @Addr1 INT;
    DECLARE @Sip1 INT, @Sip2 INT, @Det1 INT;

    DECLARE @ProbeUlkeCode CHAR(2) = 'Q9';
    IF EXISTS (SELECT 1 FROM dbo.Ulkeler WHERE UlkeKodu = 'Q9') SET @ProbeUlkeCode = 'X9';

    INSERT INTO dbo.Ulkeler (UlkeKodu, UlkeAdi) VALUES (@ProbeUlkeCode, N'QA00_ProbeUlke');
    SET @UlkeID = SCOPE_IDENTITY();

    INSERT INTO dbo.Sehirler (UlkeID, SehirKodu, SehirAdi) VALUES (@UlkeID, N'99', N'QA00_ProbeSehir');
    SET @SehirID = SCOPE_IDENTITY();

    INSERT INTO dbo.Departmanlar (DepartmanKodu, DepartmanAdi) VALUES (N'QA00_DEP', N'QA00_ProbeDept');
    SET @DeptID = SCOPE_IDENTITY();

    INSERT INTO dbo.Calisanlar (SicilNo, Ad, Soyad, Email, DepartmanID, Pozisyon)
    VALUES (N'QA00_EMP1', N'Test', N'Calisan', N'qa00_emp1@example.com', @DeptID, N'Uzman');
    SET @CalID = SCOPE_IDENTITY();

    INSERT INTO dbo.Kategoriler (KategoriKodu, KategoriAdi) VALUES (N'QA00_KAT', N'QA00_ProbeKat');
    SET @KatID = SCOPE_IDENTITY();

    INSERT INTO dbo.Markalar (MarkaKodu, MarkaAdi, UlkeID) VALUES (N'QA00_MRK', N'QA00_ProbeMarka', @UlkeID);
    SET @MarkaID = SCOPE_IDENTITY();

    INSERT INTO dbo.Urunler (StokKodu, UrunAdi, KategoriID, MarkaID, BirimFiyat)
    VALUES (N'QA00_SKU1', N'QA00_ProbeUrun', @KatID, @MarkaID, 100.0000);
    SET @UrunID = SCOPE_IDENTITY();

    INSERT INTO dbo.Depolar (DepoKodu, DepoAdi, SehirID) VALUES (N'QA00_DEP1', N'QA00_ProbeDepo', @SehirID);
    SET @DepoID = SCOPE_IDENTITY();

    INSERT INTO dbo.Stoklar (DepoID, UrunID, Miktar) VALUES (@DepoID, @UrunID, 5.00);

    INSERT INTO dbo.Musteriler (MusteriKodu, MusteriTipi, Ad, Soyad, Email)
    VALUES (N'QA00_C1', 'BIREYSEL', N'Ali', N'Probe', N'qa00_c1@example.com');
    SET @Cust1 = SCOPE_IDENTITY();

    INSERT INTO dbo.Musteriler (MusteriKodu, MusteriTipi, Ad, Soyad, Email)
    VALUES (N'QA00_C2', 'BIREYSEL', N'Veli', N'Probe', N'qa00_c2@example.com');
    SET @Cust2 = SCOPE_IDENTITY();

    INSERT INTO dbo.MusteriAdresleri (MusteriID, SehirID, AdresBasligi, AcikAdres)
    VALUES (@Cust1, @SehirID, N'Ev', N'QA00 Adres 1');
    SET @Addr1 = SCOPE_IDENTITY();

    INSERT INTO dbo.MusteriAdresleri (MusteriID, SehirID, AdresBasligi, AcikAdres)
    VALUES (@Cust2, @SehirID, N'Ev', N'QA00 Adres 2');
    SET @Addr2 = SCOPE_IDENTITY();

    -- Verify defaults populated automatically (D01, D02, D03, D20)
    IF EXISTS (
        SELECT 1 FROM dbo.Urunler WHERE UrunID = @UrunID AND KDVOrani = 20.00 AND Birim = N'ADET' AND AktifMi = 1
    ) AND EXISTS (
        SELECT 1 FROM dbo.Musteriler WHERE MusteriID = @Cust1 AND IndirimOrani = 0.00 AND MusteriTipi = 'BIREYSEL'
    )
        SET @P_DefaultsPopulated = 1;

    -- Probe A: Self-parent category CHECK
    BEGIN TRY
        UPDATE dbo.Kategoriler SET UstKategoriID = KategoriID WHERE KategoriID = @KatID;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 547 SET @P_SelfCatBlocked = 1;
    END CATCH;

    -- Probe B: Self-manager employee CHECK
    BEGIN TRY
        UPDATE dbo.Calisanlar SET YoneticiID = CalisanID WHERE CalisanID = @CalID;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 547 SET @P_SelfEmpBlocked = 1;
    END CATCH;

    -- Probe C: Customer discount > 30.00% CHECK (D03)
    BEGIN TRY
        UPDATE dbo.Musteriler SET IndirimOrani = 30.01 WHERE MusteriID = @Cust1;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 547 SET @P_OverDiscountBlocked = 1;
    END CATCH;

    -- Probe D: Negative stock CHECK (D08)
    BEGIN TRY
        UPDATE dbo.Stoklar SET Miktar = -0.01 WHERE DepoID = @DepoID AND UrunID = @UrunID;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 547 SET @P_NegStockBlocked = 1;
    END CATCH;

    -- Probe E: Non-TRY currency CHECK (D01)
    BEGIN TRY
        INSERT INTO dbo.Siparisler (MusteriID, AdresID, DepoID, CalisanID, ParaBirimi)
        VALUES (@Cust1, @Addr1, @DepoID, @CalID, 'USD');
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 547 SET @P_BadCurrencyBlocked = 1;
    END CATCH;

    -- Probe F: Incompatible HareketTipi vs Yon CHECK (D07)
    BEGIN TRY
        INSERT INTO dbo.StokHareketleri (DepoID, UrunID, HareketTipi, Yon, Miktar, ReferansTipi)
        VALUES (@DepoID, @UrunID, 'CIKIS', 1, 1.00, 'SIPARIS');
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 547 SET @P_BadMoveSignBlocked = 1;
    END CATCH;

    -- Probe G: FiyatGecmisi no-op EskiFiyat = YeniFiyat CHECK (D06)
    BEGIN TRY
        INSERT INTO dbo.FiyatGecmisi (UrunID, EskiFiyat, YeniFiyat)
        VALUES (@UrunID, 100.0000, 100.0000);
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 547 SET @P_NoOpPriceLogBlocked = 1;
    END CATCH;

    -- Probe H: Composite ownership FK (Cust1 using Cust2's Addr2) (D05)
    BEGIN TRY
        INSERT INTO dbo.Siparisler (MusteriID, AdresID, DepoID, CalisanID)
        VALUES (@Cust1, @Addr2, @DepoID, @CalID);
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 547 SET @P_CrossAddrFKBlocked = 1;
    END CATCH;

    -- Probe I: Composite return FK (Iadeler SiparisID <> SiparisDetaylari.SiparisID)
    INSERT INTO dbo.Siparisler (MusteriID, AdresID, DepoID, CalisanID) VALUES (@Cust1, @Addr1, @DepoID, @CalID);
    SET @Sip1 = SCOPE_IDENTITY();
    INSERT INTO dbo.Siparisler (MusteriID, AdresID, DepoID, CalisanID) VALUES (@Cust2, @Addr2, @DepoID, @CalID);
    SET @Sip2 = SCOPE_IDENTITY();
    INSERT INTO dbo.SiparisDetaylari (SiparisID, UrunID, Miktar, BirimFiyat) VALUES (@Sip1, @UrunID, 1.00, 100.0000);
    SET @Det1 = SCOPE_IDENTITY();

    BEGIN TRY
        INSERT INTO dbo.Iadeler (SiparisID, SiparisDetayID, DepoID, IadeMiktari, IadeNedeni)
        VALUES (@Sip2, @Det1, @DepoID, 1.00, N'Cross-order FK probe');
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 547 SET @P_CrossReturnFKBlocked = 1;
    END CATCH;
END TRY
BEGIN CATCH
    -- Unexpected failure in setup/probe; caught before unconditional rollback
    DECLARE @ProbeSetupErr NVARCHAR(500) = ERROR_MESSAGE();
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
    VALUES ('T00.13', N'Constraint Probes', N'Runtime CHECK/FK/DEFAULT behavioral probes', 'FAIL',
            N'Probe setup succeeds and all 9 invalid writes blocked', CONCAT(N'Setup error: ', @ProbeSetupErr));
END CATCH;

IF @@TRANCOUNT > 0
    ROLLBACK TRANSACTION;

IF NOT EXISTS (SELECT 1 FROM #TestResults WHERE TestID = 'T00.13')
BEGIN
    INSERT INTO #TestResults (TestID, Area, Scenario, Status, Expected, Actual)
    VALUES (
        'T00.13',
        N'Constraint Probes',
        N'Runtime CHECK/FK/DEFAULT behavioral probes (all 9 invalid DMLs blocked; defaults verified; rolled back cleanly)',
        CASE WHEN @P_SelfCatBlocked = 1 AND @P_SelfEmpBlocked = 1 AND @P_OverDiscountBlocked = 1
                  AND @P_NegStockBlocked = 1 AND @P_BadCurrencyBlocked = 1 AND @P_BadMoveSignBlocked = 1
                  AND @P_NoOpPriceLogBlocked = 1 AND @P_CrossAddrFKBlocked = 1 AND @P_CrossReturnFKBlocked = 1
                  AND @P_DefaultsPopulated = 1
             THEN 'PASS' ELSE 'FAIL' END,
        N'All 10 probe flags = 1',
        CONCAT(
            N'SelfCat=', @P_SelfCatBlocked, N', SelfEmp=', @P_SelfEmpBlocked,
            N', Disc>30=', @P_OverDiscountBlocked, N', NegStock=', @P_NegStockBlocked,
            N', BadCurr=', @P_BadCurrencyBlocked, N', BadMoveSign=', @P_BadMoveSignBlocked,
            N', NoOpFiyat=', @P_NoOpPriceLogBlocked, N', CrossAddrFK=', @P_CrossAddrFKBlocked,
            N', CrossRetFK=', @P_CrossReturnFKBlocked, N', Defaults=', @P_DefaultsPopulated
        )
    );
END;

-------------------------------------------------------------------------------
-- Report Results & Fail Batch if Any Assertion Failed
-------------------------------------------------------------------------------
SELECT TestSeq, TestID, Area, Scenario, Status, Expected, Actual
FROM #TestResults
ORDER BY TestSeq;

DECLARE @FailedCount INT = (SELECT COUNT(*) FROM #TestResults WHERE Status = 'FAIL');
IF @FailedCount > 0
BEGIN
    DECLARE @FailMsg NVARCHAR(2000);
    SELECT @FailMsg = LEFT(CONCAT(N'00_schema_assertions.sql FAILED (', @FailedCount, N' test(s)): ',
                                  STRING_AGG(CAST(CONCAT(TestID, N' [', Actual, N']') AS NVARCHAR(MAX)), N' | ')), 1950)
    FROM #TestResults
    WHERE Status = 'FAIL';
    THROW 59000, @FailMsg, 1;
END;
PRINT N'00_schema_assertions.sql: ALL ASSERTIONS PASSED.';
