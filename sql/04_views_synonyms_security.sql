/* ============================================================================
   Real Estate / Property Management System - CNC 314 Database Systems mini project
   Script 4 (bonus): views, synonyms and user control. Run after scripts 1 and 2.
   The script can be run again: it drops and recreates everything it makes.

   Part A  Views      7 views; one is updatable WITH CHECK OPTION
   Part B  Synonyms   short names in dbo for the most used tables and views
   Part C  Users      one database role per stakeholder, GRANT / DENY / REVOKE,
                      and one demo user per role
   Part D  Checks     each user tries allowed and forbidden statements; every
                      change is rolled back, so the data is not altered

   Security note: the demo users are created WITHOUT LOGIN, so this script holds
   no passwords. A real login is made the same way, with the password typed when
   the script is run (see the end of Part C).
   ============================================================================ */

USE RealEstateDB;
GO
SET NOCOUNT ON;
GO

/* ---------------------------------------------------------------- Part A: views */

-- A1. Listings open on the market, with where the property is and who handles it.
CREATE OR ALTER VIEW marketing.vw_OpenListings AS
SELECT L.ListingID, L.ListingKind, L.Title, L.AskingPrice, L.PublishedOn, L.Status,
       P.PropertyID, T.TypeName, P.AreaSqm, D.DistrictName, C.CityName,
       E.FirstName + ' ' + E.LastName AS AgentName
FROM marketing.LISTING AS L
JOIN marketing.LISTING_AGREEMENT AS A ON A.AgreementID = L.AgreementID
JOIN property.PROPERTY AS P ON P.PropertyID = A.PropertyID
JOIN property.PROPERTY_TYPE AS T ON T.TypeID = P.TypeID
JOIN property.BUILDING AS B ON B.BuildingID = P.BuildingID
JOIN property.DISTRICT AS D ON D.DistrictID = B.DistrictID
JOIN property.CITY AS C ON C.CityID = D.CityID
JOIN people.AGENT AS G ON G.AgentID = L.AgentID
JOIN people.EMPLOYEE AS E ON E.EmployeeID = G.EmployeeID
WHERE L.Status IN ('Active', 'UnderOffer');
GO

-- A2. Leases that are running now, with the tenant and the unit.
CREATE OR ALTER VIEW leasing.vw_ActiveLeases AS
SELECT LE.LeaseID, LE.StartDate, LE.EndDate, LE.MonthlyRent, LE.PaymentDay,
       CL.ClientID, CL.FirstName + ' ' + CL.LastName AS TenantName,
       P.PropertyID, P.UnitNo, D.DistrictName
FROM leasing.LEASE AS LE
JOIN leasing.RENTAL_APPLICATION AS RA ON RA.ApplicationID = LE.ApplicationID
JOIN people.CLIENT AS CL ON CL.ClientID = RA.ClientID
JOIN marketing.LISTING AS L ON L.ListingID = RA.ListingID
JOIN marketing.LISTING_AGREEMENT AS A ON A.AgreementID = L.AgreementID
JOIN property.PROPERTY AS P ON P.PropertyID = A.PropertyID
JOIN property.BUILDING AS B ON B.BuildingID = P.BuildingID
JOIN property.DISTRICT AS D ON D.DistrictID = B.DistrictID
WHERE LE.Status = 'Active';
GO

-- A3. Every invoice with its total, the amount paid and the balance (derived values, not stored).
CREATE OR ALTER VIEW finance.vw_InvoiceBalance AS
SELECT I.InvoiceID, I.IssuedOn, I.DueDate, I.Status,
       C.ClientID, C.FirstName + ' ' + C.LastName AS ClientName,
       ISNULL(T.Total, 0) AS Total, ISNULL(PD.Paid, 0) AS Paid,
       ISNULL(T.Total, 0) - ISNULL(PD.Paid, 0) AS Balance
FROM finance.INVOICE AS I
JOIN people.CLIENT AS C ON C.ClientID = I.ClientID
LEFT JOIN (SELECT InvoiceID, SUM(Amount) AS Total FROM finance.INVOICE_LINE GROUP BY InvoiceID) AS T ON T.InvoiceID = I.InvoiceID
LEFT JOIN (SELECT InvoiceID, SUM(Amount) AS Paid FROM finance.PAYMENT GROUP BY InvoiceID) AS PD ON PD.InvoiceID = I.InvoiceID;
GO

-- A4. Sales per agent, including agents with none.
CREATE OR ALTER VIEW sales.vw_AgentSales AS
SELECT G.AgentID, E.FirstName + ' ' + E.LastName AS AgentName, BR.BranchName,
       COUNT(S.SaleID) AS SalesClosed, ISNULL(SUM(S.SalePrice), 0) AS TotalSalesValue
FROM people.AGENT AS G
JOIN people.EMPLOYEE AS E ON E.EmployeeID = G.EmployeeID
JOIN people.BRANCH AS BR ON BR.BranchID = E.BranchID
LEFT JOIN marketing.LISTING AS L ON L.AgentID = G.AgentID
LEFT JOIN sales.OFFER AS O ON O.ListingID = L.ListingID
LEFT JOIN sales.SALE_CONTRACT AS S ON S.OfferID = O.OfferID
GROUP BY G.AgentID, E.FirstName, E.LastName, BR.BranchName;
GO

-- A5. Maintenance requests not yet resolved.
CREATE OR ALTER VIEW maintenance.vw_OpenRequests AS
SELECT R.RequestID, R.ReportedAt, R.Priority, R.Status, MC.CategoryName, MC.TargetHours,
       R.LeaseID, R.Description
FROM maintenance.MAINTENANCE_REQUEST AS R
JOIN maintenance.MAINTENANCE_CATEGORY AS MC ON MC.CategoryID = R.CategoryID
WHERE R.Status IN ('Open', 'Assigned');
GO

-- A6. Staff directory. It leaves out NationalID, BirthDate and Salary: a user allowed to read
--     this view but not the EMPLOYEE table cannot see those columns (security by view).
CREATE OR ALTER VIEW people.vw_EmployeeDirectory AS
SELECT E.EmployeeID, E.FirstName, E.LastName, E.JobTitle, E.Email, BR.BranchName,
       S.FirstName + ' ' + S.LastName AS SupervisorName
FROM people.EMPLOYEE AS E
JOIN people.BRANCH AS BR ON BR.BranchID = E.BranchID
LEFT JOIN people.EMPLOYEE AS S ON S.EmployeeID = E.SupervisorID;
GO

-- A7. Updatable view over one table. WITH CHECK OPTION refuses any INSERT or UPDATE through
--     the view that would make the row fall outside it (Status must stay 'Available').
CREATE OR ALTER VIEW property.vw_AvailableProperties AS
SELECT PropertyID, UnitNo, FloorNo, AreaSqm, Furnishing, Status, BuildingID, TypeID
FROM property.PROPERTY
WHERE Status = 'Available'
WITH CHECK OPTION;
GO

/* ---------------------------------------------------------------- Part B: synonyms */

DROP SYNONYM IF EXISTS dbo.Clients;      CREATE SYNONYM dbo.Clients      FOR people.CLIENT;
DROP SYNONYM IF EXISTS dbo.Owners;       CREATE SYNONYM dbo.Owners       FOR people.OWNER;
DROP SYNONYM IF EXISTS dbo.Employees;    CREATE SYNONYM dbo.Employees    FOR people.EMPLOYEE;
DROP SYNONYM IF EXISTS dbo.Agents;       CREATE SYNONYM dbo.Agents       FOR people.AGENT;
DROP SYNONYM IF EXISTS dbo.Properties;   CREATE SYNONYM dbo.Properties   FOR property.PROPERTY;
DROP SYNONYM IF EXISTS dbo.Listings;     CREATE SYNONYM dbo.Listings     FOR marketing.LISTING;
DROP SYNONYM IF EXISTS dbo.Offers;       CREATE SYNONYM dbo.Offers       FOR sales.OFFER;
DROP SYNONYM IF EXISTS dbo.Sales;        CREATE SYNONYM dbo.Sales        FOR sales.SALE_CONTRACT;
DROP SYNONYM IF EXISTS dbo.Leases;       CREATE SYNONYM dbo.Leases       FOR leasing.LEASE;
DROP SYNONYM IF EXISTS dbo.Invoices;     CREATE SYNONYM dbo.Invoices     FOR finance.INVOICE;
DROP SYNONYM IF EXISTS dbo.Payments;     CREATE SYNONYM dbo.Payments     FOR finance.PAYMENT;
DROP SYNONYM IF EXISTS dbo.Requests;     CREATE SYNONYM dbo.Requests     FOR maintenance.MAINTENANCE_REQUEST;
DROP SYNONYM IF EXISTS dbo.OpenListings; CREATE SYNONYM dbo.OpenListings FOR marketing.vw_OpenListings;
GO
-- Example:  SELECT TOP 5 * FROM Listings;   is the same as   SELECT TOP 5 * FROM marketing.LISTING;
-- SQL Server checks permission on the synonym itself, so each role is granted the synonyms it may
-- use (Part C), just like tables. Synonym and table are both owned by dbo, so the check on the
-- synonym is enough (ownership chaining).

/* ---------------------------------------------------------------- Part C: user control */

-- Remove the demo users and roles if the script ran before.
DROP USER IF EXISTS u_manager;
DROP USER IF EXISTS u_agent;
DROP USER IF EXISTS u_accountant;
DROP USER IF EXISTS u_maintenance;
DROP USER IF EXISTS u_viewer;
DROP ROLE IF EXISTS re_manager;
DROP ROLE IF EXISTS re_agent;
DROP ROLE IF EXISTS re_accountant;
DROP ROLE IF EXISTS re_maintenance;
DROP ROLE IF EXISTS re_viewer;
GO

-- One role per stakeholder group of the SRS.
CREATE ROLE re_manager;       -- branch and general managers
CREATE ROLE re_agent;         -- real estate agents
CREATE ROLE re_accountant;    -- accountants
CREATE ROLE re_maintenance;   -- maintenance coordinators
CREATE ROLE re_viewer;        -- read-only reporting (for example an owner portal)
GO

-- Manager: full DML on every module ...
GRANT SELECT, INSERT, UPDATE, DELETE ON SCHEMA::people      TO re_manager;
GRANT SELECT, INSERT, UPDATE, DELETE ON SCHEMA::property    TO re_manager;
GRANT SELECT, INSERT, UPDATE, DELETE ON SCHEMA::marketing   TO re_manager;
GRANT SELECT, INSERT, UPDATE, DELETE ON SCHEMA::sales       TO re_manager;
GRANT SELECT, INSERT, UPDATE, DELETE ON SCHEMA::leasing     TO re_manager;
GRANT SELECT, INSERT, UPDATE, DELETE ON SCHEMA::finance     TO re_manager;
GRANT SELECT, INSERT, UPDATE, DELETE ON SCHEMA::maintenance TO re_manager;
-- ... but never the password hashes: a column-level DENY wins over the schema GRANT.
DENY SELECT, UPDATE ON people.USER_ACCOUNT (PasswordHash) TO re_manager;
-- The manager may pass read access to the open-listings view on to others.
GRANT SELECT ON marketing.vw_OpenListings TO re_manager WITH GRANT OPTION;
GO

-- Agent: works on listings and sales, reads properties and clients, adds and edits clients.
GRANT SELECT, INSERT, UPDATE ON SCHEMA::marketing TO re_agent;
GRANT SELECT, INSERT, UPDATE ON SCHEMA::sales     TO re_agent;
GRANT SELECT ON SCHEMA::property                  TO re_agent;
GRANT SELECT, INSERT, UPDATE ON people.CLIENT     TO re_agent;
GRANT SELECT ON people.OWNER                      TO re_agent;
GRANT SELECT ON people.vw_EmployeeDirectory       TO re_agent;
DENY  DELETE ON SCHEMA::sales                     TO re_agent;   -- signed deals are never deleted by an agent
GO

-- Accountant: works on finance, reads leases and sales, never deletes money records.
GRANT SELECT, INSERT, UPDATE ON SCHEMA::finance TO re_accountant;
GRANT SELECT ON SCHEMA::leasing                 TO re_accountant;
GRANT SELECT ON SCHEMA::sales                   TO re_accountant;
GRANT SELECT ON people.CLIENT                   TO re_accountant;
GRANT SELECT ON people.OWNER                    TO re_accountant;
DENY  DELETE ON SCHEMA::finance                 TO re_accountant;
GO

-- Maintenance coordinator: works on maintenance, reads properties and active leases.
GRANT SELECT, INSERT, UPDATE ON SCHEMA::maintenance TO re_maintenance;
GRANT SELECT ON SCHEMA::property                    TO re_maintenance;
GRANT SELECT ON leasing.vw_ActiveLeases             TO re_maintenance;
GO

-- Viewer: the views only, no base table.
GRANT SELECT ON marketing.vw_OpenListings      TO re_viewer;
GRANT SELECT ON leasing.vw_ActiveLeases        TO re_viewer;
GRANT SELECT ON finance.vw_InvoiceBalance      TO re_viewer;
GRANT SELECT ON sales.vw_AgentSales            TO re_viewer;
GRANT SELECT ON maintenance.vw_OpenRequests    TO re_viewer;
GRANT SELECT ON people.vw_EmployeeDirectory    TO re_viewer;
GRANT SELECT ON property.vw_AvailableProperties TO re_viewer;
GO

-- Synonyms: the same rights as the objects they stand for.
GRANT SELECT, INSERT, UPDATE, DELETE ON SCHEMA::dbo TO re_manager;
GRANT SELECT, INSERT, UPDATE ON dbo.Listings   TO re_agent;
GRANT SELECT, INSERT, UPDATE ON dbo.Offers     TO re_agent;
GRANT SELECT, INSERT, UPDATE ON dbo.Sales      TO re_agent;
GRANT SELECT, INSERT, UPDATE ON dbo.Clients    TO re_agent;
GRANT SELECT ON dbo.Properties                 TO re_agent;
GRANT SELECT ON dbo.Owners                     TO re_agent;
GRANT SELECT ON dbo.OpenListings               TO re_agent;
GRANT SELECT, INSERT, UPDATE ON dbo.Invoices   TO re_accountant;
GRANT SELECT, INSERT, UPDATE ON dbo.Payments   TO re_accountant;
GRANT SELECT ON dbo.Leases                     TO re_accountant;
GRANT SELECT ON dbo.Sales                      TO re_accountant;
GRANT SELECT ON dbo.Clients                    TO re_accountant;
GRANT SELECT, INSERT, UPDATE ON dbo.Requests   TO re_maintenance;
GRANT SELECT ON dbo.Properties                 TO re_maintenance;
GRANT SELECT ON dbo.OpenListings               TO re_viewer;
GO

-- REVOKE takes back a permission that was granted. Example: give, then take back.
GRANT  INSERT ON people.OWNER TO re_agent;
REVOKE INSERT ON people.OWNER FROM re_agent;
GO

-- One demo user per role. WITHOUT LOGIN: they exist only inside this database and are used
-- with EXECUTE AS (Part D and the GUI's "Acting as" menu), so no password is needed.
CREATE USER u_manager     WITHOUT LOGIN;  ALTER ROLE re_manager     ADD MEMBER u_manager;
CREATE USER u_agent       WITHOUT LOGIN;  ALTER ROLE re_agent       ADD MEMBER u_agent;
CREATE USER u_accountant  WITHOUT LOGIN;  ALTER ROLE re_accountant  ADD MEMBER u_accountant;
CREATE USER u_maintenance WITHOUT LOGIN;  ALTER ROLE re_maintenance ADD MEMBER u_maintenance;
CREATE USER u_viewer      WITHOUT LOGIN;  ALTER ROLE re_viewer      ADD MEMBER u_viewer;
GO
/* A real person gets a login on the server and a user in the database. Run in sqlcmd mode and
   type the password on the command line, so it is never saved in a file:
       sqlcmd ... -v Pwd="..." -i this_file.sql
   CREATE LOGIN sara_agent WITH PASSWORD = '$(Pwd)', CHECK_POLICY = ON;
   CREATE USER sara_agent FOR LOGIN sara_agent;
   ALTER ROLE re_agent ADD MEMBER sara_agent;
*/

/* ---------------------------------------------------------------- Part D: checks */

DECLARE @tests TABLE (No INT IDENTITY, UserName SYSNAME, Expect VARCHAR(7), Stmt NVARCHAR(400), Result VARCHAR(60));
INSERT INTO @tests (UserName, Expect, Stmt) VALUES
 ('u_viewer',      'allowed', N'SELECT @n = COUNT(*) FROM marketing.vw_OpenListings'),
 ('u_viewer',      'allowed', N'SELECT @n = COUNT(*) FROM people.vw_EmployeeDirectory'),
 ('u_viewer',      'denied',  N'SELECT @n = COUNT(*) FROM people.EMPLOYEE'),
 ('u_viewer',      'allowed', N'SELECT @n = COUNT(*) FROM OpenListings'),
 ('u_viewer',      'denied',  N'UPDATE property.vw_AvailableProperties SET Furnishing = Furnishing WHERE 1 = 0'),
 ('u_agent',       'allowed', N'SELECT @n = COUNT(*) FROM marketing.LISTING'),
 ('u_agent',       'allowed', N'SELECT @n = COUNT(*) FROM Listings'),
 ('u_agent',       'allowed', N'UPDATE marketing.LISTING SET Title = Title WHERE ListingID = 1'),
 ('u_agent',       'allowed', N'UPDATE people.CLIENT SET Email = Email WHERE ClientID = 1'),
 ('u_agent',       'denied',  N'DELETE FROM sales.OFFER WHERE 1 = 0'),
 ('u_agent',       'denied',  N'SELECT @n = COUNT(*) FROM Invoices'),
 ('u_agent',       'denied',  N'SELECT @n = COUNT(*) FROM finance.INVOICE'),
 ('u_agent',       'denied',  N'INSERT INTO people.OWNER (NationalID, FirstName, LastName, JoinedOn) VALUES (''0'', ''x'', ''x'', ''2026-01-01'')'),
 ('u_accountant',  'allowed', N'UPDATE finance.INVOICE SET Status = Status WHERE InvoiceID = 1'),
 ('u_accountant',  'allowed', N'SELECT @n = COUNT(*) FROM leasing.LEASE'),
 ('u_accountant',  'denied',  N'UPDATE leasing.LEASE SET MonthlyRent = MonthlyRent WHERE LeaseID = 1'),
 ('u_accountant',  'denied',  N'DELETE FROM finance.PAYMENT WHERE 1 = 0'),
 ('u_maintenance', 'allowed', N'UPDATE maintenance.WORK_ORDER SET Status = Status WHERE WorkOrderID = 1'),
 ('u_maintenance', 'allowed', N'SELECT @n = COUNT(*) FROM leasing.vw_ActiveLeases'),
 ('u_maintenance', 'denied',  N'SELECT @n = COUNT(*) FROM leasing.LEASE'),
 ('u_manager',     'allowed', N'DELETE FROM sales.OFFER WHERE 1 = 0'),
 ('u_manager',     'allowed', N'SELECT @n = COUNT(Username) FROM people.USER_ACCOUNT'),
 ('u_manager',     'denied',  N'SELECT @n = COUNT(PasswordHash) FROM people.USER_ACCOUNT');

DECLARE @i INT = 1, @u SYSNAME, @s NVARCHAR(400), @sql NVARCHAR(MAX), @r VARCHAR(60);
WHILE @i <= (SELECT COUNT(*) FROM @tests)
BEGIN
    SELECT @u = UserName, @s = Stmt FROM @tests WHERE No = @i;
    SET @sql = N'DECLARE @n INT;
        EXECUTE AS USER = ' + QUOTENAME(@u, '''') + N';
        BEGIN TRY
            BEGIN TRANSACTION; ' + @s + N'; ROLLBACK TRANSACTION;
            SET @r = ''allowed'';
        END TRY
        BEGIN CATCH
            IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
            SET @r = CASE WHEN ERROR_NUMBER() IN (229, 230) THEN ''denied'' ELSE ''error '' + CAST(ERROR_NUMBER() AS VARCHAR(10)) END;
        END CATCH;
        REVERT;';
    EXEC sp_executesql @sql, N'@r VARCHAR(60) OUTPUT', @r = @r OUTPUT;
    UPDATE @tests SET Result = @r WHERE No = @i;
    SET @i += 1;
END;

SELECT No, UserName, Stmt AS Statement, Expect, Result,
       CASE WHEN Expect = Result THEN 'PASS' ELSE 'FAIL' END AS Check_
FROM @tests ORDER BY No;
GO

-- WITH CHECK OPTION: an update that keeps the row inside the view works, one that moves it out fails.
DECLARE @p INT = (SELECT MIN(PropertyID) FROM property.vw_AvailableProperties);
BEGIN TRANSACTION;
BEGIN TRY
    UPDATE property.vw_AvailableProperties SET Furnishing = Furnishing WHERE PropertyID = @p;
    PRINT 'View update that keeps Status = ''Available'': allowed';
    UPDATE property.vw_AvailableProperties SET Status = 'Rented' WHERE PropertyID = @p;
    PRINT 'View update that sets Status = ''Rented'': allowed (WRONG)';
END TRY
BEGIN CATCH
    PRINT 'View update that sets Status = ''Rented'': refused by WITH CHECK OPTION (error ' + CAST(ERROR_NUMBER() AS VARCHAR(10)) + ')';
END CATCH;
ROLLBACK TRANSACTION;
GO

PRINT 'Views, synonyms, roles and users created.';
SELECT (SELECT COUNT(*) FROM sys.views) AS Views, (SELECT COUNT(*) FROM sys.synonyms) AS Synonyms,
       (SELECT COUNT(*) FROM sys.database_principals WHERE type = 'R' AND name LIKE 're[_]%') AS Roles,
       (SELECT COUNT(*) FROM sys.database_principals WHERE type = 'S' AND name LIKE 'u[_]%') AS DemoUsers;
GO
