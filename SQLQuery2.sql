CREATE DATABASE RealEstate_DWH;
GO
USE RealEstate_DWH;
GO

-- ============================================
-- LAYER 1: STAGING TABLES
-- بيانات خام من كل source قبل الـ cleaning
-- ============================================

CREATE TABLE STG_Branch1 (
    stg_id        INT IDENTITY(1,1) PRIMARY KEY,
    property_id   NVARCHAR(20),
    location      NVARCHAR(50),
    area_sqft     NVARCHAR(20),    -- NVARCHAR عشان فيه dirty data
    bedrooms      NVARCHAR(10),
    bathrooms     NVARCHAR(10),
    year_built    NVARCHAR(10),
    price         NVARCHAR(20),
    load_date     DATETIME DEFAULT GETDATE(),
    source_file   NVARCHAR(100) DEFAULT 'Branch1_CSV'
);

CREATE TABLE STG_Branch2 (
    stg_id        INT IDENTITY(1,1) PRIMARY KEY,
    property_id   NVARCHAR(20),
    location      NVARCHAR(50),
    area_sqft     NVARCHAR(20),
    bedrooms      NVARCHAR(10),
    bathrooms     NVARCHAR(10),
    year_built    NVARCHAR(20),    -- NVARCHAR عشان فيه "Year 2005"
    price         NVARCHAR(20),
    load_date     DATETIME DEFAULT GETDATE(),
    source_file   NVARCHAR(100) DEFAULT 'Branch2_XLSX'
);

CREATE TABLE STG_Branch3 (
    stg_id        INT IDENTITY(1,1) PRIMARY KEY,
    property_id   NVARCHAR(20),
    location      NVARCHAR(50),
    area_sqft     NVARCHAR(20),
    bedrooms      NVARCHAR(10),
    bathrooms     NVARCHAR(10),
    year_built    NVARCHAR(10),
    price         NVARCHAR(20),
    load_date     DATETIME DEFAULT GETDATE(),
    source_file   NVARCHAR(100) DEFAULT 'Branch3_TXT'
);

CREATE TABLE STG_Access (
    stg_id        INT IDENTITY(1,1) PRIMARY KEY,
    property_id   NVARCHAR(20),
    location      NVARCHAR(50),
    area_sqft     NVARCHAR(20),    -- فيه "2809sqft"
    bedrooms      NVARCHAR(10),
    bathrooms     NVARCHAR(10),
    year_built    NVARCHAR(10),
    price         NVARCHAR(20),    -- فيه "111022USD" وأسعار سالبة
    load_date     DATETIME DEFAULT GETDATE(),
    source_file   NVARCHAR(100) DEFAULT 'Access_CSV'
);

-- ============================================
-- LAYER 2: DIMENSION TABLES
-- ============================================

-- DimLocation
CREATE TABLE DimLocation (
    location_key  INT PRIMARY KEY IDENTITY(1,1),
    location_name NVARCHAR(50) NOT NULL,
    region_type   NVARCHAR(50),   -- Urban / Rural / Suburban
    created_date  DATETIME DEFAULT GETDATE()
);

-- DimDate
CREATE TABLE DimDate (
    date_key      INT PRIMARY KEY IDENTITY(1,1),
    year_built    INT NOT NULL,
    decade        NVARCHAR(10),   -- 1970s, 1980s ...
    era           NVARCHAR(20),   -- Pre-1970 / 1970s-80s / 1990s ...
    is_modern     BIT,            -- 1 لو بعد 2000
    created_date  DATETIME DEFAULT GETDATE()
);

-- DimPriceRange  ← جديد
CREATE TABLE DimPriceRange (
    price_range_key  INT PRIMARY KEY IDENTITY(1,1),
    range_name       NVARCHAR(20),  -- Budget / Mid / Luxury
    min_price        FLOAT,
    max_price        FLOAT,
    created_date     DATETIME DEFAULT GETDATE()
);

-- DimPropertySize  ← جديد
CREATE TABLE DimPropertySize (
    size_key      INT PRIMARY KEY IDENTITY(1,1),
    size_category NVARCHAR(20),   -- Small / Medium / Large
    min_sqft      FLOAT,
    max_sqft      FLOAT,
    created_date  DATETIME DEFAULT GETDATE()
);

-- DimProperty
CREATE TABLE DimProperty (
    property_key   INT PRIMARY KEY IDENTITY(1,1),
    property_id    NVARCHAR(20) NOT NULL,
    area_sqft      FLOAT,
    bedrooms       INT,
    bathrooms      INT,
    source_branch  NVARCHAR(20),
    created_date   DATETIME DEFAULT GETDATE(),
    modified_date  DATETIME DEFAULT GETDATE()
);

-- ============================================
-- LAYER 3: FACT TABLE
-- ============================================

-- FactSales بدون الـ calculated column المشكلة
CREATE TABLE FactSales (
    fact_key         INT PRIMARY KEY IDENTITY(1,1),
    property_key     INT NOT NULL FOREIGN KEY REFERENCES DimProperty(property_key),
    location_key     INT NOT NULL FOREIGN KEY REFERENCES DimLocation(location_key),
    date_key         INT NOT NULL FOREIGN KEY REFERENCES DimDate(date_key),
    price_range_key  INT FOREIGN KEY REFERENCES DimPriceRange(price_range_key),
    size_key         INT FOREIGN KEY REFERENCES DimPropertySize(size_key),
    price            FLOAT,
    area_sqft        FLOAT,     
    price_per_sqft   AS (price / NULLIF(area_sqft, 0)),  -- ← دلوقتي بسيطة وشغالة
    etl_load_date    DATETIME DEFAULT GETDATE(),
    source_branch    NVARCHAR(20)
);

-- ============================================
-- INDEXES للـ Performance
-- ============================================

CREATE INDEX IX_FactSales_Location ON FactSales(location_key);
CREATE INDEX IX_FactSales_Date     ON FactSales(date_key);
CREATE INDEX IX_FactSales_Price    ON FactSales(price);
CREATE INDEX IX_DimProperty_ID     ON DimProperty(property_id);

-- ============================================
-- LOOKUP DATA للـ Dimensions الجديدة
-- ============================================

INSERT INTO DimLocation (location_name, region_type) VALUES
('Downtown',    'Urban'),
('Suburban',    'Suburban'),
('Countryside', 'Rural');

INSERT INTO DimPriceRange (range_name, min_price, max_price) VALUES
('Budget',  0,      150000),
('Mid',     150001, 350000),
('Luxury',  350001, 9999999);

INSERT INTO DimPropertySize (size_category, min_sqft, max_sqft) VALUES
('Small',  0,    1000),
('Medium', 1001, 2500),
('Large',  2501, 9999);

INSERT INTO DimDate (year_built, decade, era, is_modern)
SELECT DISTINCT
    CAST(year_built AS INT),
    CAST((CAST(year_built AS INT) / 10 * 10) AS NVARCHAR) + 's',
    CASE
        WHEN CAST(year_built AS INT) < 1970 THEN 'Pre-1970'
        WHEN CAST(year_built AS INT) < 1990 THEN '1970s-80s'
        WHEN CAST(year_built AS INT) < 2000 THEN '1990s'
        WHEN CAST(year_built AS INT) < 2010 THEN '2000s'
        ELSE '2010s+'
    END,
    CASE WHEN CAST(year_built AS INT) >= 2000 THEN 1 ELSE 0 END
FROM (VALUES
    (1970),(1971),(1972),(1973),(1974),(1975),(1976),(1977),(1978),(1979),
    (1980),(1981),(1982),(1983),(1984),(1985),(1986),(1987),(1988),(1989),
    (1990),(1991),(1992),(1993),(1994),(1995),(1996),(1997),(1998),(1999),
    (2000),(2001),(2002),(2003),(2004),(2005),(2006),(2007),(2008),(2009),
    (2010),(2011),(2012),(2013),(2014),(2015),(2016),(2017),(2018),(2019),
    (2020),(2021),(2022)
) AS Years(year_built);

-- ============================================
-- LAYER 4: VIEWS جاهزة لـ Power BI
-- ============================================

CREATE VIEW vw_SalesByLocation AS
SELECT
    l.location_name,
    l.region_type,
    COUNT(*)            AS total_properties,
    AVG(f.price)        AS avg_price,
    MIN(f.price)        AS min_price,
    MAX(f.price)        AS max_price,
    SUM(f.price)        AS total_value
FROM FactSales f
JOIN DimLocation l ON f.location_key = l.location_key
GROUP BY l.location_name, l.region_type;
GO

CREATE VIEW vw_SalesByYear AS
SELECT
    d.year_built,
    d.decade,
    d.era,
    d.is_modern,
    COUNT(*)      AS total_properties,
    AVG(f.price)  AS avg_price
FROM FactSales f
JOIN DimDate d ON f.date_key = d.date_key
GROUP BY d.year_built, d.decade, d.era, d.is_modern;
GO

CREATE VIEW vw_PriceAnalysis AS
SELECT
    pr.range_name       AS price_range,
    l.location_name,
    ps.size_category,
    COUNT(*)            AS total_properties,
    AVG(f.price)        AS avg_price,
    AVG(p.area_sqft)    AS avg_area
FROM FactSales f
JOIN DimPriceRange   pr ON f.price_range_key = pr.price_range_key
JOIN DimLocation      l ON f.location_key    = l.location_key
JOIN DimPropertySize ps ON f.size_key        = ps.size_key
JOIN DimProperty      p ON f.property_key    = p.property_key
GROUP BY pr.range_name, l.location_name, ps.size_category;
GO

CREATE VIEW vw_FullPropertyDetails AS
SELECT
    p.property_id,
    l.location_name,
    l.region_type,
    p.area_sqft,
    ps.size_category,
    p.bedrooms,
    p.bathrooms,
    d.year_built,
    d.era,
    f.price,
    pr.range_name  AS price_range,
    p.source_branch,
    f.etl_load_date
FROM FactSales f
JOIN DimProperty     p  ON f.property_key    = p.property_key
JOIN DimLocation     l  ON f.location_key    = l.location_key
JOIN DimDate         d  ON f.date_key        = d.date_key
JOIN DimPriceRange   pr ON f.price_range_key = pr.price_range_key
JOIN DimPropertySize ps ON f.size_key        = ps.size_key;
GO