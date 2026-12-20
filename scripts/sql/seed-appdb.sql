-- Seed for the lab database appdb (Atlas Retail, fictional data only).
-- Run by scripts/seed-db.sh as the Entra admin of the SQL server.
-- Idempotent: tables and the id-web user are created only once.
SET NOCOUNT ON;

IF OBJECT_ID(N'dbo.customers') IS NULL
BEGIN
  CREATE TABLE dbo.customers (
    customer_id       NVARCHAR(10)  NOT NULL PRIMARY KEY,
    full_name         NVARCHAR(100) NOT NULL,
    email             NVARCHAR(200) NOT NULL,
    phone             NVARCHAR(30)  NULL,
    city              NVARCHAR(60)  NULL,
    [plan]            NVARCHAR(20)  NOT NULL,
    monthly_spend_mad INT           NOT NULL
  );
  INSERT INTO dbo.customers VALUES
  (N'C-1001', N'Lina Ouardi', N'lina.ouardi@example.com', N'+212 600-000-101', N'Casablanca', N'premium', 420),
  (N'C-1002', N'Karim Bennis', N'karim.bennis@example.com', N'+212 600-000-102', N'Rabat', N'standard', 180),
  (N'C-1003', N'Salma Idrissi', N'salma.idrissi@example.com', N'+212 600-000-103', N'Marrakech', N'premium', 510),
  (N'C-1004', N'Omar Tazi', N'omar.tazi@example.com', N'+212 600-000-104', N'Fes', N'basic', 90),
  (N'C-1005', N'Nadia El Fassi', N'nadia.elfassi@example.com', N'+212 600-000-105', N'Tangier', N'standard', 230),
  (N'C-1006', N'Youssef Amrani', N'youssef.amrani@example.com', N'+212 600-000-106', N'Agadir', N'premium', 475),
  (N'C-1007', N'Imane Chraibi', N'imane.chraibi@example.com', N'+212 600-000-107', N'Casablanca', N'basic', 75),
  (N'C-1008', N'Hamza Berrada', N'hamza.berrada@example.com', N'+212 600-000-108', N'Meknes', N'standard', 205),
  (N'C-1009', N'Rim Lahlou', N'rim.lahlou@example.com', N'+212 600-000-109', N'Oujda', N'premium', 390),
  (N'C-1010', N'Mehdi Sqalli', N'mehdi.sqalli@example.com', N'+212 600-000-110', N'Kenitra', N'basic', 60),
  (N'C-1011', N'Aya Benjelloun', N'aya.benjelloun@example.com', N'+212 600-000-111', N'Rabat', N'premium', 530),
  (N'C-1012', N'Anas Kettani', N'anas.kettani@example.com', N'+212 600-000-112', N'Tetouan', N'standard', 160),
  (N'C-1013', N'Sara Alaoui', N'sara.alaoui@example.com', N'+212 600-000-113', N'Casablanca', N'standard', 215),
  (N'C-1014', N'Reda Filali', N'reda.filali@example.com', N'+212 600-000-114', N'El Jadida', N'basic', 85),
  (N'C-1015', N'Hiba Naciri', N'hiba.naciri@example.com', N'+212 600-000-115', N'Marrakech', N'premium', 445);
END;

IF OBJECT_ID(N'dbo.orders') IS NULL
BEGIN
  CREATE TABLE dbo.orders (
    order_id     NVARCHAR(10)  NOT NULL PRIMARY KEY,
    customer_id  NVARCHAR(10)  NOT NULL REFERENCES dbo.customers(customer_id),
    product      NVARCHAR(100) NOT NULL,
    quantity     INT           NOT NULL,
    total_mad    INT           NOT NULL,
    order_date   DATE          NOT NULL,
    status       NVARCHAR(20)  NOT NULL
  );
  INSERT INTO dbo.orders VALUES
  (N'O-5001', N'C-1011', N'Router X200', 1, 899, '2026-09-04', N'paid'),
  (N'O-5002', N'C-1004', N'Fiber 100M monthly', 1, 249, '2026-09-18', N'paid'),
  (N'O-5003', N'C-1011', N'Installation fee', 1, 300, '2026-11-09', N'paid'),
  (N'O-5004', N'C-1010', N'Mesh Wi-Fi kit', 1, 1290, '2026-09-05', N'paid'),
  (N'O-5005', N'C-1002', N'Fiber 100M monthly', 1, 249, '2026-09-30', N'refunded'),
  (N'O-5006', N'C-1010', N'Router X200', 1, 899, '2026-11-11', N'paid'),
  (N'O-5007', N'C-1012', N'Installation fee', 1, 300, '2026-11-29', N'refunded'),
  (N'O-5008', N'C-1007', N'Fiber 100M monthly', 1, 249, '2026-10-28', N'refunded'),
  (N'O-5009', N'C-1005', N'Router X200', 1, 899, '2026-12-07', N'paid'),
  (N'O-5010', N'C-1012', N'Mesh Wi-Fi kit', 1, 1290, '2026-10-14', N'paid'),
  (N'O-5011', N'C-1003', N'Fiber 100M monthly', 1, 249, '2026-12-07', N'paid'),
  (N'O-5012', N'C-1002', N'Router X200', 1, 899, '2026-10-19', N'paid'),
  (N'O-5013', N'C-1006', N'Fiber 500M monthly', 1, 449, '2026-11-17', N'paid'),
  (N'O-5014', N'C-1013', N'Router X200', 1, 899, '2026-12-03', N'shipped'),
  (N'O-5015', N'C-1009', N'Router X200', 1, 899, '2026-10-19', N'paid'),
  (N'O-5016', N'C-1009', N'Fiber 500M monthly', 1, 449, '2026-11-20', N'refunded'),
  (N'O-5017', N'C-1015', N'Fiber 500M monthly', 1, 449, '2026-11-13', N'paid'),
  (N'O-5018', N'C-1012', N'Router X200', 1, 899, '2026-09-06', N'paid'),
  (N'O-5019', N'C-1013', N'Fiber 500M monthly', 1, 449, '2026-09-11', N'paid'),
  (N'O-5020', N'C-1014', N'Router X200', 1, 899, '2026-10-19', N'paid'),
  (N'O-5021', N'C-1008', N'Installation fee', 1, 300, '2026-10-17', N'paid'),
  (N'O-5022', N'C-1006', N'Fiber 500M monthly', 1, 449, '2026-09-27', N'paid'),
  (N'O-5023', N'C-1012', N'Installation fee', 1, 300, '2026-11-22', N'paid'),
  (N'O-5024', N'C-1010', N'Installation fee', 1, 300, '2026-09-22', N'refunded'),
  (N'O-5025', N'C-1012', N'Fiber 100M monthly', 1, 249, '2026-09-21', N'shipped'),
  (N'O-5026', N'C-1007', N'Fiber 500M monthly', 1, 449, '2026-11-21', N'refunded'),
  (N'O-5027', N'C-1004', N'Installation fee', 1, 300, '2026-10-12', N'paid'),
  (N'O-5028', N'C-1004', N'Router X200', 1, 899, '2026-10-11', N'shipped'),
  (N'O-5029', N'C-1005', N'Router X200', 1, 899, '2026-09-28', N'refunded'),
  (N'O-5030', N'C-1015', N'Installation fee', 1, 300, '2026-10-11', N'paid');
END;

-- Staff accounts of the portal. The hashes are of fake strings, not of real passwords.
IF OBJECT_ID(N'dbo.app_accounts') IS NULL
BEGIN
  CREATE TABLE dbo.app_accounts (
    username      NVARCHAR(50)  NOT NULL PRIMARY KEY,
    role          NVARCHAR(20)  NOT NULL,
    email         NVARCHAR(200) NOT NULL,
    password_hash NVARCHAR(100) NOT NULL
  );
  INSERT INTO dbo.app_accounts VALUES
  (N'admin', N'admin', N'yassine.admin@example.com', N'sha256:1fb56e97610b3f53ecc0109102e3ac8c78759d09626ea580e0a17de0955a7b47'),
  (N'support01', N'support', N'support01@example.com', N'sha256:5db00c85757e23298df19794d6d0c229a033ab6b6de89c737a4e60902787a4e6'),
  (N'support02', N'support', N'support02@example.com', N'sha256:f06580c6f42dac211f0ab900e73a427f83d4fad50d0bd4927adf94cba072c2fa'),
  (N'catalog', N'staff', N'catalog@example.com', N'sha256:5d85dc0c7de3838273ac144b434099bea46bfbc44bdb6d6dc5f56324ba2c7f44');
END;

-- Database user for the web app's managed identity (id-web), created from its
-- client ID so the server needs no Microsoft Graph permission.
IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = N'id-web')
BEGIN
  DECLARE @sid NVARCHAR(max) = CONVERT(NVARCHAR(max), CONVERT(VARBINARY(16), CONVERT(UNIQUEIDENTIFIER, '$(ID_WEB_CLIENT_ID)')), 1);
  DECLARE @cmd NVARCHAR(max) = N'CREATE USER [id-web] WITH SID = ' + @sid + N', TYPE = E;';
  EXEC (@cmd);
  ALTER ROLE db_datareader ADD MEMBER [id-web];
  ALTER ROLE db_datawriter ADD MEMBER [id-web];
END;

SELECT 'customers' AS [table], COUNT(*) AS [rows] FROM dbo.customers
UNION ALL SELECT 'orders', COUNT(*) FROM dbo.orders
UNION ALL SELECT 'app_accounts', COUNT(*) FROM dbo.app_accounts;
SELECT name, type_desc FROM sys.database_principals WHERE name = N'id-web';
