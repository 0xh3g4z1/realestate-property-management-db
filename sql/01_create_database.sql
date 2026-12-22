/* ============================================================================
   Real Estate / Property Management System - CNC 314 Database Systems mini project
   Script 1 of 2: creates the database, its schemas and all 98 tables (432 columns).

   Run it in SSMS (F5) on SQL Server 2019 or later, Express is fine.
   WARNING: it DROPS the database RealEstateDB first if it exists, so it can be run again
   from scratch. Any data in that database is lost.

   Generated from the design (model.py); matches the relational schema sheets and the
   data dictionary. [LineNo] is in brackets because LINENO is a T-SQL reserved word.
   Constraint names: PK_ primary key, FK_ foreign key, UQ_ unique,
   CK_ check, DF_ default, UX_ filtered unique index, IX_ index.
   ============================================================================ */

USE master;
GO
IF DB_ID(N'RealEstateDB') IS NOT NULL
BEGIN
    ALTER DATABASE RealEstateDB SET SINGLE_USER WITH ROLLBACK IMMEDIATE;   -- close other connections
    DROP DATABASE RealEstateDB;
END
GO
CREATE DATABASE RealEstateDB;
GO
USE RealEstateDB;
GO

/* ---- One SQL schema per module (CREATE SCHEMA ... AUTHORIZATION, Lecture 8) ---- */
CREATE SCHEMA people AUTHORIZATION dbo;   -- 1. People and access
GO
CREATE SCHEMA property AUTHORIZATION dbo;   -- 2. Property and location
GO
CREATE SCHEMA marketing AUTHORIZATION dbo;   -- 3. Listing and marketing
GO
CREATE SCHEMA sales AUTHORIZATION dbo;   -- 4. Sales
GO
CREATE SCHEMA leasing AUTHORIZATION dbo;   -- 5. Leasing
GO
CREATE SCHEMA finance AUTHORIZATION dbo;   -- 6. Finance
GO
CREATE SCHEMA maintenance AUTHORIZATION dbo;   -- 7. Maintenance
GO

/* ---- Tables ----
   A table is created after every table it references, so the order mixes modules
   (for example BRANCH needs property.DISTRICT). BRANCH.ManagerID and EMPLOYEE.BranchID
   reference each other: BRANCH is created without the ManagerID foreign key, which
   is added with ALTER TABLE after EMPLOYEE exists (end of this script).

   ON DELETE (Lecture 8): the default is NO ACTION (RESTRICT in the slides).
     CASCADE      weak entities and multivalued-attribute tables go with their owner
     SET NULL     BRANCH.ManagerID: when the manager's row is deleted, the branch waits for a new one
     SET DEFAULT  USER_ACCOUNT.RoleID: when a role is deleted, its accounts fall back to role 1 (Basic)
*/

-- ================================ 1. People and access (schema people)

-- OWNER: Person who owns property
CREATE TABLE people.OWNER (
    OwnerID          INT            IDENTITY(1,1) NOT NULL,
    NationalID       CHAR(14)       NOT NULL,
    FirstName        NVARCHAR(50)   NOT NULL,
    LastName         NVARCHAR(50)   NOT NULL,
    Email            VARCHAR(100)   NULL,
    IBAN             CHAR(29)       NOT NULL,
    JoinedOn         DATE           NOT NULL CONSTRAINT DF_OWNER_JoinedOn DEFAULT CAST(GETDATE() AS DATE),
    CONSTRAINT PK_OWNER PRIMARY KEY (OwnerID),
    CONSTRAINT UQ_OWNER_NationalID UNIQUE (NationalID)
);
GO

-- OWNER_PHONE: multivalued attribute of OWNER
CREATE TABLE people.OWNER_PHONE (
    OwnerID          INT            NOT NULL,
    Phone            VARCHAR(15)    NOT NULL,
    CONSTRAINT PK_OWNER_PHONE PRIMARY KEY (OwnerID, Phone),
    CONSTRAINT FK_OWNER_PHONE_OWNER FOREIGN KEY (OwnerID) REFERENCES people.OWNER (OwnerID) ON DELETE CASCADE
);
GO

-- CLIENT: Buyer or tenant
CREATE TABLE people.CLIENT (
    ClientID         INT            IDENTITY(1,1) NOT NULL,
    NationalID       CHAR(14)       NOT NULL,
    FirstName        NVARCHAR(50)   NOT NULL,
    LastName         NVARCHAR(50)   NOT NULL,
    BirthDate        DATE           NULL,
    Email            VARCHAR(100)   NULL,
    RegisteredOn     DATE           NOT NULL CONSTRAINT DF_CLIENT_RegisteredOn DEFAULT CAST(GETDATE() AS DATE),
    CONSTRAINT PK_CLIENT PRIMARY KEY (ClientID),
    CONSTRAINT UQ_CLIENT_NationalID UNIQUE (NationalID)
);
GO

-- CLIENT_PHONE: multivalued attribute of CLIENT
CREATE TABLE people.CLIENT_PHONE (
    ClientID         INT            NOT NULL,
    Phone            VARCHAR(15)    NOT NULL,
    CONSTRAINT PK_CLIENT_PHONE PRIMARY KEY (ClientID, Phone),
    CONSTRAINT FK_CLIENT_PHONE_CLIENT FOREIGN KEY (ClientID) REFERENCES people.CLIENT (ClientID) ON DELETE CASCADE
);
GO

-- CLIENT_ADDRESS: multivalued attribute of CLIENT
CREATE TABLE people.CLIENT_ADDRESS (
    ClientID         INT            NOT NULL,
    Street           NVARCHAR(100)  NOT NULL,
    BuildingNo       VARCHAR(10)    NOT NULL,
    City             NVARCHAR(50)   NOT NULL,
    CONSTRAINT PK_CLIENT_ADDRESS PRIMARY KEY (ClientID, Street, BuildingNo, City),
    CONSTRAINT FK_CLIENT_ADDRESS_CLIENT FOREIGN KEY (ClientID) REFERENCES people.CLIENT (ClientID) ON DELETE CASCADE
);
GO

-- CLIENT_PREFERENCE: What a client is looking for
CREATE TABLE people.CLIENT_PREFERENCE (
    ClientID         INT            NOT NULL,
    PrefNo           SMALLINT       NOT NULL,
    Purpose          VARCHAR(20)    NOT NULL,
    MinBudget        DECIMAL(12,2)  NULL,
    MaxBudget        DECIMAL(12,2)  NULL,
    MinBedrooms      SMALLINT       NULL,
    MinArea          DECIMAL(8,2)   NULL,
    CONSTRAINT PK_CLIENT_PREFERENCE PRIMARY KEY (ClientID, PrefNo),
    CONSTRAINT FK_CLIENT_PREFERENCE_CLIENT FOREIGN KEY (ClientID) REFERENCES people.CLIENT (ClientID) ON DELETE CASCADE,
    CONSTRAINT CK_CLIENT_PREFERENCE_Purpose CHECK (Purpose IN ('Buy', 'Rent')),
    CONSTRAINT CK_CLIENT_PREFERENCE_MinBudget CHECK (MinBudget > 0),
    CONSTRAINT CK_CLIENT_PREFERENCE_MaxBudget CHECK (MaxBudget > 0),
    CONSTRAINT CK_CLIENT_PREFERENCE_MinArea CHECK (MinArea > 0),
    CONSTRAINT CK_CLIENT_PREFERENCE_MaxBudget_MinBudget CHECK (MaxBudget >= MinBudget)   -- the budget range is valid
);
GO

-- ROLE: Access level of an account
CREATE TABLE people.ROLE (
    RoleID           INT            IDENTITY(1,1) NOT NULL,
    RoleName         NVARCHAR(100)  NOT NULL,
    Description      NVARCHAR(500)  NULL,
    CONSTRAINT PK_ROLE PRIMARY KEY (RoleID),
    CONSTRAINT UQ_ROLE_RoleName UNIQUE (RoleName)
);
GO

-- USER_ACCOUNT: Login to the system
CREATE TABLE people.USER_ACCOUNT (
    AccountID        INT            IDENTITY(1,1) NOT NULL,
    Username         VARCHAR(50)    NOT NULL,
    PasswordHash     VARBINARY(64)  NOT NULL,
    CreatedOn        DATETIME2(0)   NOT NULL CONSTRAINT DF_USER_ACCOUNT_CreatedOn DEFAULT SYSDATETIME(),
    LastLogin        DATETIME2(0)   NULL,
    IsActive         BIT            NOT NULL CONSTRAINT DF_USER_ACCOUNT_IsActive DEFAULT 1,
    RoleID           INT            NOT NULL CONSTRAINT DF_USER_ACCOUNT_RoleID DEFAULT 1,
    CONSTRAINT PK_USER_ACCOUNT PRIMARY KEY (AccountID),
    CONSTRAINT UQ_USER_ACCOUNT_Username UNIQUE (Username),
    CONSTRAINT FK_USER_ACCOUNT_ROLE FOREIGN KEY (RoleID) REFERENCES people.ROLE (RoleID) ON DELETE SET DEFAULT
);
GO

-- CLIENT_LOGIN: Step 3: table CLIENT_LOGIN, PK ClientID, AccountID UNIQUE
CREATE TABLE people.CLIENT_LOGIN (
    ClientID         INT            NOT NULL,
    AccountID        INT            NOT NULL,
    CONSTRAINT PK_CLIENT_LOGIN PRIMARY KEY (ClientID),
    CONSTRAINT UQ_CLIENT_LOGIN_AccountID UNIQUE (AccountID),
    CONSTRAINT FK_CLIENT_LOGIN_CLIENT FOREIGN KEY (ClientID) REFERENCES people.CLIENT (ClientID),
    CONSTRAINT FK_CLIENT_LOGIN_USER_ACCOUNT FOREIGN KEY (AccountID) REFERENCES people.USER_ACCOUNT (AccountID)
);
GO

-- OWNER_LOGIN: Step 3: table OWNER_LOGIN, PK OwnerID, AccountID UNIQUE
CREATE TABLE people.OWNER_LOGIN (
    OwnerID          INT            NOT NULL,
    AccountID        INT            NOT NULL,
    CONSTRAINT PK_OWNER_LOGIN PRIMARY KEY (OwnerID),
    CONSTRAINT UQ_OWNER_LOGIN_AccountID UNIQUE (AccountID),
    CONSTRAINT FK_OWNER_LOGIN_OWNER FOREIGN KEY (OwnerID) REFERENCES people.OWNER (OwnerID),
    CONSTRAINT FK_OWNER_LOGIN_USER_ACCOUNT FOREIGN KEY (AccountID) REFERENCES people.USER_ACCOUNT (AccountID)
);
GO

-- ================================ 2. Property and location (schema property)

-- GOVERNORATE: Top-level region
CREATE TABLE property.GOVERNORATE (
    GovernorateID    INT            IDENTITY(1,1) NOT NULL,
    GovernorateName  NVARCHAR(100)  NOT NULL,
    CONSTRAINT PK_GOVERNORATE PRIMARY KEY (GovernorateID),
    CONSTRAINT UQ_GOVERNORATE_GovernorateName UNIQUE (GovernorateName)
);
GO

-- CITY: City in a governorate
CREATE TABLE property.CITY (
    CityID           INT            IDENTITY(1,1) NOT NULL,
    CityName         NVARCHAR(100)  NOT NULL,
    GovernorateID    INT            NOT NULL,
    CONSTRAINT PK_CITY PRIMARY KEY (CityID),
    CONSTRAINT FK_CITY_GOVERNORATE FOREIGN KEY (GovernorateID) REFERENCES property.GOVERNORATE (GovernorateID)
);
GO

-- DISTRICT: Area used for search and market trends
CREATE TABLE property.DISTRICT (
    DistrictID       INT            IDENTITY(1,1) NOT NULL,
    DistrictName     NVARCHAR(100)  NOT NULL,
    PostalCode       CHAR(5)        NULL,
    CityID           INT            NOT NULL,
    CONSTRAINT PK_DISTRICT PRIMARY KEY (DistrictID),
    CONSTRAINT FK_DISTRICT_CITY FOREIGN KEY (CityID) REFERENCES property.CITY (CityID)
);
GO

-- ================================ 1. People and access (schema people)

-- BRANCH: Company office
CREATE TABLE people.BRANCH (
    BranchID         INT            IDENTITY(1,1) NOT NULL,
    BranchName       NVARCHAR(100)  NOT NULL,
    Street           NVARCHAR(100)  NOT NULL,
    BuildingNo       VARCHAR(10)    NOT NULL,
    OpenedOn         DATE           NOT NULL,
    DistrictID       INT            NOT NULL,
    ManagerID        INT            NULL,
    ManagerSince     DATE           NULL,
    CONSTRAINT PK_BRANCH PRIMARY KEY (BranchID),
    CONSTRAINT FK_BRANCH_DISTRICT FOREIGN KEY (DistrictID) REFERENCES property.DISTRICT (DistrictID)
);
GO

-- BRANCH_PHONE: multivalued attribute of BRANCH
CREATE TABLE people.BRANCH_PHONE (
    BranchID         INT            NOT NULL,
    Phone            VARCHAR(15)    NOT NULL,
    CONSTRAINT PK_BRANCH_PHONE PRIMARY KEY (BranchID, Phone),
    CONSTRAINT FK_BRANCH_PHONE_BRANCH FOREIGN KEY (BranchID) REFERENCES people.BRANCH (BranchID) ON DELETE CASCADE
);
GO

-- EMPLOYEE: Anyone on the payroll
CREATE TABLE people.EMPLOYEE (
    EmployeeID       INT            IDENTITY(1,1) NOT NULL,
    NationalID       CHAR(14)       NOT NULL,
    FirstName        NVARCHAR(50)   NOT NULL,
    LastName         NVARCHAR(50)   NOT NULL,
    BirthDate        DATE           NOT NULL,
    Email            VARCHAR(100)   NOT NULL,
    HireDate         DATE           NOT NULL,
    Salary           DECIMAL(12,2)  NOT NULL,
    JobTitle         NVARCHAR(50)   NOT NULL,
    BranchID         INT            NOT NULL,
    SupervisorID     INT            NULL,
    CONSTRAINT PK_EMPLOYEE PRIMARY KEY (EmployeeID),
    CONSTRAINT UQ_EMPLOYEE_NationalID UNIQUE (NationalID),
    CONSTRAINT UQ_EMPLOYEE_Email UNIQUE (Email),
    CONSTRAINT FK_EMPLOYEE_BRANCH FOREIGN KEY (BranchID) REFERENCES people.BRANCH (BranchID),
    CONSTRAINT FK_EMPLOYEE_SupervisorID FOREIGN KEY (SupervisorID) REFERENCES people.EMPLOYEE (EmployeeID),
    CONSTRAINT CK_EMPLOYEE_Salary CHECK (Salary > 0),
    CONSTRAINT CK_EMPLOYEE_SupervisorID_EmployeeID CHECK (SupervisorID <> EmployeeID)   -- BR4: nobody supervises themselves
);
GO

-- EMPLOYEE_PHONE: multivalued attribute of EMPLOYEE
CREATE TABLE people.EMPLOYEE_PHONE (
    EmployeeID       INT            NOT NULL,
    Phone            VARCHAR(15)    NOT NULL,
    CONSTRAINT PK_EMPLOYEE_PHONE PRIMARY KEY (EmployeeID, Phone),
    CONSTRAINT FK_EMPLOYEE_PHONE_EMPLOYEE FOREIGN KEY (EmployeeID) REFERENCES people.EMPLOYEE (EmployeeID) ON DELETE CASCADE
);
GO

-- AGENT: Employee who sells and rents property
CREATE TABLE people.AGENT (
    AgentID          INT            IDENTITY(1,1) NOT NULL,
    Specialty        NVARCHAR(50)   NULL,
    CommissionRate   DECIMAL(5,2)   NOT NULL,
    EmployeeID       INT            NOT NULL,
    CONSTRAINT PK_AGENT PRIMARY KEY (AgentID),
    CONSTRAINT UQ_AGENT_EmployeeID UNIQUE (EmployeeID),
    CONSTRAINT FK_AGENT_EMPLOYEE FOREIGN KEY (EmployeeID) REFERENCES people.EMPLOYEE (EmployeeID),
    CONSTRAINT CK_AGENT_CommissionRate CHECK (CommissionRate BETWEEN 0 AND 100)
);
GO

-- AGENT_LANGUAGE: multivalued attribute of AGENT
CREATE TABLE people.AGENT_LANGUAGE (
    AgentID          INT            NOT NULL,
    Language         NVARCHAR(50)   NOT NULL,
    CONSTRAINT PK_AGENT_LANGUAGE PRIMARY KEY (AgentID, Language),
    CONSTRAINT FK_AGENT_LANGUAGE_AGENT FOREIGN KEY (AgentID) REFERENCES people.AGENT (AgentID) ON DELETE CASCADE
);
GO

-- AGENT_LICENSE: Brokerage licence held by an agent
CREATE TABLE people.AGENT_LICENSE (
    LicenseNo        VARCHAR(30)    NOT NULL,
    IssuedOn         DATE           NOT NULL,
    ExpiresOn        DATE           NULL,
    IssuingBody      NVARCHAR(100)  NOT NULL,
    AgentID          INT            NOT NULL,
    CONSTRAINT PK_AGENT_LICENSE PRIMARY KEY (LicenseNo),
    CONSTRAINT FK_AGENT_LICENSE_AGENT FOREIGN KEY (AgentID) REFERENCES people.AGENT (AgentID),
    CONSTRAINT CK_AGENT_LICENSE_ExpiresOn_IssuedOn CHECK (ExpiresOn > IssuedOn)   -- a licence expires after it is issued
);
GO

-- EMPLOYEE_LOGIN: Step 3: table EMPLOYEE_LOGIN, PK EmployeeID, AccountID UNIQUE
CREATE TABLE people.EMPLOYEE_LOGIN (
    EmployeeID       INT            NOT NULL,
    AccountID        INT            NOT NULL,
    CONSTRAINT PK_EMPLOYEE_LOGIN PRIMARY KEY (EmployeeID),
    CONSTRAINT UQ_EMPLOYEE_LOGIN_AccountID UNIQUE (AccountID),
    CONSTRAINT FK_EMPLOYEE_LOGIN_EMPLOYEE FOREIGN KEY (EmployeeID) REFERENCES people.EMPLOYEE (EmployeeID),
    CONSTRAINT FK_EMPLOYEE_LOGIN_USER_ACCOUNT FOREIGN KEY (AccountID) REFERENCES people.USER_ACCOUNT (AccountID)
);
GO

-- ================================ 2. Property and location (schema property)

-- DEVELOPER: Company that builds projects
CREATE TABLE property.DEVELOPER (
    DeveloperID      INT            IDENTITY(1,1) NOT NULL,
    CompanyName      NVARCHAR(100)  NOT NULL,
    Website          VARCHAR(200)   NULL,
    CONSTRAINT PK_DEVELOPER PRIMARY KEY (DeveloperID)
);
GO

-- DEVELOPER_PHONE: multivalued attribute of DEVELOPER
CREATE TABLE property.DEVELOPER_PHONE (
    DeveloperID      INT            NOT NULL,
    Phone            VARCHAR(15)    NOT NULL,
    CONSTRAINT PK_DEVELOPER_PHONE PRIMARY KEY (DeveloperID, Phone),
    CONSTRAINT FK_DEVELOPER_PHONE_DEVELOPER FOREIGN KEY (DeveloperID) REFERENCES property.DEVELOPER (DeveloperID) ON DELETE CASCADE
);
GO

-- PROJECT: Compound or development
CREATE TABLE property.PROJECT (
    ProjectID        INT            IDENTITY(1,1) NOT NULL,
    ProjectName      NVARCHAR(100)  NOT NULL,
    LaunchDate       DATE           NOT NULL,
    DeliveryDate     DATE           NULL,
    DeveloperID      INT            NOT NULL,
    CONSTRAINT PK_PROJECT PRIMARY KEY (ProjectID),
    CONSTRAINT FK_PROJECT_DEVELOPER FOREIGN KEY (DeveloperID) REFERENCES property.DEVELOPER (DeveloperID)
);
GO

-- BUILDING: Physical building; a villa is a building with one property
CREATE TABLE property.BUILDING (
    BuildingID       INT            IDENTITY(1,1) NOT NULL,
    BuildingName     NVARCHAR(100)  NULL,
    Street           NVARCHAR(100)  NOT NULL,
    BuildingNo       VARCHAR(10)    NOT NULL,
    Floors           SMALLINT       NOT NULL,
    YearBuilt        SMALLINT       NOT NULL,
    HasElevator      BIT            NOT NULL,
    DistrictID       INT            NOT NULL,
    CONSTRAINT PK_BUILDING PRIMARY KEY (BuildingID),
    CONSTRAINT FK_BUILDING_DISTRICT FOREIGN KEY (DistrictID) REFERENCES property.DISTRICT (DistrictID),
    CONSTRAINT CK_BUILDING_Floors CHECK (Floors > 0),
    CONSTRAINT CK_BUILDING_YearBuilt CHECK (YearBuilt BETWEEN 1900 AND 2100)
);
GO

-- PROPERTY_TYPE: Apartment, villa, office, shop
CREATE TABLE property.PROPERTY_TYPE (
    TypeID           INT            IDENTITY(1,1) NOT NULL,
    TypeName         NVARCHAR(100)  NOT NULL,
    IsResidential    BIT            NOT NULL,
    CONSTRAINT PK_PROPERTY_TYPE PRIMARY KEY (TypeID),
    CONSTRAINT UQ_PROPERTY_TYPE_TypeName UNIQUE (TypeName)
);
GO

-- PROPERTY: Unit that can be sold or rented
CREATE TABLE property.PROPERTY (
    PropertyID       INT            IDENTITY(1,1) NOT NULL,
    UnitNo           VARCHAR(10)    NOT NULL,
    FloorNo          SMALLINT       NOT NULL,
    AreaSqm          DECIMAL(8,2)   NOT NULL,
    Furnishing       VARCHAR(20)    NOT NULL,
    Status           VARCHAR(20)    NOT NULL CONSTRAINT DF_PROPERTY_Status DEFAULT 'Available',
    BuildingID       INT            NOT NULL,
    TypeID           INT            NOT NULL,
    CONSTRAINT PK_PROPERTY PRIMARY KEY (PropertyID),
    CONSTRAINT FK_PROPERTY_BUILDING FOREIGN KEY (BuildingID) REFERENCES property.BUILDING (BuildingID),
    CONSTRAINT FK_PROPERTY_PROPERTY_TYPE FOREIGN KEY (TypeID) REFERENCES property.PROPERTY_TYPE (TypeID),
    CONSTRAINT CK_PROPERTY_AreaSqm CHECK (AreaSqm > 0),
    CONSTRAINT CK_PROPERTY_Furnishing CHECK (Furnishing IN ('Unfurnished', 'Semi', 'Furnished')),
    CONSTRAINT CK_PROPERTY_Status CHECK (Status IN ('Available', 'Listed', 'Sold', 'Rented', 'Unavailable'))
);
GO

-- ROOM: Room in a property
CREATE TABLE property.ROOM (
    PropertyID       INT            NOT NULL,
    RoomNo           SMALLINT       NOT NULL,
    RoomKind         NVARCHAR(50)   NOT NULL,
    AreaSqm          DECIMAL(8,2)   NOT NULL,
    HasBalcony       BIT            NOT NULL,
    CONSTRAINT PK_ROOM PRIMARY KEY (PropertyID, RoomNo),
    CONSTRAINT FK_ROOM_PROPERTY FOREIGN KEY (PropertyID) REFERENCES property.PROPERTY (PropertyID) ON DELETE CASCADE,
    CONSTRAINT CK_ROOM_AreaSqm CHECK (AreaSqm > 0)
);
GO

-- AMENITY: Pool, gym, security and so on
CREATE TABLE property.AMENITY (
    AmenityID        INT            IDENTITY(1,1) NOT NULL,
    AmenityName      NVARCHAR(100)  NOT NULL,
    AmenityGroup     NVARCHAR(50)   NOT NULL,
    CONSTRAINT PK_AMENITY PRIMARY KEY (AmenityID),
    CONSTRAINT UQ_AMENITY_AmenityName UNIQUE (AmenityName)
);
GO

-- PROPERTY_PHOTO: Photo of a property
CREATE TABLE property.PROPERTY_PHOTO (
    PropertyID       INT            NOT NULL,
    PhotoNo          SMALLINT       NOT NULL,
    FilePath         VARCHAR(260)   NOT NULL,
    Caption          NVARCHAR(200)  NULL,
    TakenOn          DATE           NULL,
    CONSTRAINT PK_PROPERTY_PHOTO PRIMARY KEY (PropertyID, PhotoNo),
    CONSTRAINT FK_PROPERTY_PHOTO_PROPERTY FOREIGN KEY (PropertyID) REFERENCES property.PROPERTY (PropertyID) ON DELETE CASCADE
);
GO

-- PROPERTY_DOCUMENT: Deed, floor plan or permit
CREATE TABLE property.PROPERTY_DOCUMENT (
    DocumentID       INT            IDENTITY(1,1) NOT NULL,
    DocKind          VARCHAR(20)    NOT NULL,
    FilePath         VARCHAR(260)   NOT NULL,
    IssuedOn         DATE           NOT NULL,
    ExpiresOn        DATE           NULL,
    PropertyID       INT            NOT NULL,
    CONSTRAINT PK_PROPERTY_DOCUMENT PRIMARY KEY (DocumentID),
    CONSTRAINT FK_PROPERTY_DOCUMENT_PROPERTY FOREIGN KEY (PropertyID) REFERENCES property.PROPERTY (PropertyID),
    CONSTRAINT CK_PROPERTY_DOCUMENT_DocKind CHECK (DocKind IN ('Deed', 'Contract', 'Permit', 'Plan', 'Other')),
    CONSTRAINT CK_PROPERTY_DOCUMENT_ExpiresOn_IssuedOn CHECK (ExpiresOn > IssuedOn)   -- a document expires after it is issued
);
GO

-- PARKING_SPACE: Parking space in a building
CREATE TABLE property.PARKING_SPACE (
    BuildingID       INT            NOT NULL,
    SpaceNo          VARCHAR(10)    NOT NULL,
    LevelNo          SMALLINT       NOT NULL,
    IsCovered        BIT            NOT NULL,
    MonthlyFee       DECIMAL(12,2)  NOT NULL,
    CONSTRAINT PK_PARKING_SPACE PRIMARY KEY (BuildingID, SpaceNo),
    CONSTRAINT FK_PARKING_SPACE_BUILDING FOREIGN KEY (BuildingID) REFERENCES property.BUILDING (BuildingID) ON DELETE CASCADE,
    CONSTRAINT CK_PARKING_SPACE_MonthlyFee CHECK (MonthlyFee > 0)
);
GO

-- UTILITY_METER: Electricity, water or gas meter
CREATE TABLE property.UTILITY_METER (
    MeterID          INT            IDENTITY(1,1) NOT NULL,
    SerialNo         VARCHAR(30)    NOT NULL,
    UtilityKind      VARCHAR(20)    NOT NULL,
    InstalledOn      DATE           NOT NULL,
    PropertyID       INT            NOT NULL,
    CONSTRAINT PK_UTILITY_METER PRIMARY KEY (MeterID),
    CONSTRAINT UQ_UTILITY_METER_SerialNo UNIQUE (SerialNo),
    CONSTRAINT FK_UTILITY_METER_PROPERTY FOREIGN KEY (PropertyID) REFERENCES property.PROPERTY (PropertyID),
    CONSTRAINT CK_UTILITY_METER_UtilityKind CHECK (UtilityKind IN ('Electricity', 'Water', 'Gas'))
);
GO

-- METER_READING: Reading taken from a meter
CREATE TABLE property.METER_READING (
    MeterID          INT            NOT NULL,
    ReadingDate      DATE           NOT NULL,
    ReadingValue     DECIMAL(12,3)  NOT NULL,
    CONSTRAINT PK_METER_READING PRIMARY KEY (MeterID, ReadingDate),
    CONSTRAINT FK_METER_READING_UTILITY_METER FOREIGN KEY (MeterID) REFERENCES property.UTILITY_METER (MeterID) ON DELETE CASCADE,
    CONSTRAINT CK_METER_READING_ReadingValue CHECK (ReadingValue > 0)
);
GO

-- PROPERTY_VALUATION: Estimated market value over time
CREATE TABLE property.PROPERTY_VALUATION (
    PropertyID       INT            NOT NULL,
    ValuationDate    DATE           NOT NULL,
    EstimatedValue   DECIMAL(12,2)  NOT NULL,
    Method           VARCHAR(20)    NOT NULL,
    CONSTRAINT PK_PROPERTY_VALUATION PRIMARY KEY (PropertyID, ValuationDate),
    CONSTRAINT FK_PROPERTY_VALUATION_PROPERTY FOREIGN KEY (PropertyID) REFERENCES property.PROPERTY (PropertyID) ON DELETE CASCADE,
    CONSTRAINT CK_PROPERTY_VALUATION_EstimatedValue CHECK (EstimatedValue > 0),
    CONSTRAINT CK_PROPERTY_VALUATION_Method CHECK (Method IN ('Comparable', 'Income', 'Cost'))
);
GO

-- WANTS_IN: Step 5: table WANTS_IN, PK ClientID + PrefNo + DistrictID
CREATE TABLE property.WANTS_IN (
    ClientID         INT            NOT NULL,
    PrefNo           SMALLINT       NOT NULL,
    DistrictID       INT            NOT NULL,
    CONSTRAINT PK_WANTS_IN PRIMARY KEY (ClientID, PrefNo, DistrictID),
    CONSTRAINT FK_WANTS_IN_CLIENT_PREFERENCE FOREIGN KEY (ClientID, PrefNo) REFERENCES people.CLIENT_PREFERENCE (ClientID, PrefNo),
    CONSTRAINT FK_WANTS_IN_DISTRICT FOREIGN KEY (DistrictID) REFERENCES property.DISTRICT (DistrictID)
);
GO

-- PART_OF_PROJECT: Step 4: table PART_OF_PROJECT, PK BuildingID
CREATE TABLE property.PART_OF_PROJECT (
    ProjectID        INT            NOT NULL,
    BuildingID       INT            NOT NULL,
    CONSTRAINT PK_PART_OF_PROJECT PRIMARY KEY (BuildingID),
    CONSTRAINT FK_PART_OF_PROJECT_PROJECT FOREIGN KEY (ProjectID) REFERENCES property.PROJECT (ProjectID),
    CONSTRAINT FK_PART_OF_PROJECT_BUILDING FOREIGN KEY (BuildingID) REFERENCES property.BUILDING (BuildingID)
);
GO

-- OWNS: Step 5: table OWNS, PK OwnerID + PropertyID
CREATE TABLE property.OWNS (
    OwnerID          INT            NOT NULL,
    PropertyID       INT            NOT NULL,
    SharePct         DECIMAL(5,2)   NOT NULL,
    OwnedSince       DATE           NOT NULL,
    CONSTRAINT PK_OWNS PRIMARY KEY (OwnerID, PropertyID),
    CONSTRAINT FK_OWNS_OWNER FOREIGN KEY (OwnerID) REFERENCES people.OWNER (OwnerID),
    CONSTRAINT FK_OWNS_PROPERTY FOREIGN KEY (PropertyID) REFERENCES property.PROPERTY (PropertyID),
    CONSTRAINT CK_OWNS_SharePct CHECK (SharePct > 0 AND SharePct <= 100)
);
GO

-- OFFERS_AMENITY: Step 5: table OFFERS_AMENITY, PK PropertyID + AmenityID
CREATE TABLE property.OFFERS_AMENITY (
    PropertyID       INT            NOT NULL,
    AmenityID        INT            NOT NULL,
    CONSTRAINT PK_OFFERS_AMENITY PRIMARY KEY (PropertyID, AmenityID),
    CONSTRAINT FK_OFFERS_AMENITY_PROPERTY FOREIGN KEY (PropertyID) REFERENCES property.PROPERTY (PropertyID),
    CONSTRAINT FK_OFFERS_AMENITY_AMENITY FOREIGN KEY (AmenityID) REFERENCES property.AMENITY (AmenityID)
);
GO

-- ================================ 3. Listing and marketing (schema marketing)

-- LISTING_AGREEMENT: Owner authorises the company to market a property
CREATE TABLE marketing.LISTING_AGREEMENT (
    AgreementID      INT            IDENTITY(1,1) NOT NULL,
    SignedOn         DATE           NOT NULL,
    ExpiresOn        DATE           NULL,
    CommissionPct    DECIMAL(5,2)   NOT NULL,
    IsExclusive      BIT            NOT NULL,
    OwnerID          INT            NOT NULL,
    PropertyID       INT            NOT NULL,
    CONSTRAINT PK_LISTING_AGREEMENT PRIMARY KEY (AgreementID),
    CONSTRAINT FK_LISTING_AGREEMENT_OWNER FOREIGN KEY (OwnerID) REFERENCES people.OWNER (OwnerID),
    CONSTRAINT FK_LISTING_AGREEMENT_PROPERTY FOREIGN KEY (PropertyID) REFERENCES property.PROPERTY (PropertyID),
    CONSTRAINT CK_LISTING_AGREEMENT_CommissionPct CHECK (CommissionPct BETWEEN 0 AND 100),
    CONSTRAINT CK_LISTING_AGREEMENT_ExpiresOn_SignedOn CHECK (ExpiresOn > SignedOn)   -- an agreement expires after it is signed
);
GO

-- LISTING: Advert for sale or rent
CREATE TABLE marketing.LISTING (
    ListingID        INT            IDENTITY(1,1) NOT NULL,
    ListingKind      VARCHAR(20)    NOT NULL,
    Title            NVARCHAR(200)  NOT NULL,
    AskingPrice      DECIMAL(12,2)  NOT NULL,
    PublishedOn      DATE           NOT NULL,
    Status           VARCHAR(20)    NOT NULL CONSTRAINT DF_LISTING_Status DEFAULT 'Draft',
    AgreementID      INT            NOT NULL,
    AgentID          INT            NOT NULL,
    AssignedOn       DATE           NOT NULL,
    CONSTRAINT PK_LISTING PRIMARY KEY (ListingID),
    CONSTRAINT FK_LISTING_LISTING_AGREEMENT FOREIGN KEY (AgreementID) REFERENCES marketing.LISTING_AGREEMENT (AgreementID),
    CONSTRAINT FK_LISTING_AGENT FOREIGN KEY (AgentID) REFERENCES people.AGENT (AgentID),
    CONSTRAINT CK_LISTING_ListingKind CHECK (ListingKind IN ('Sale', 'Rent')),
    CONSTRAINT CK_LISTING_AskingPrice CHECK (AskingPrice > 0),
    CONSTRAINT CK_LISTING_Status CHECK (Status IN ('Draft', 'Active', 'UnderOffer', 'Closed', 'Withdrawn'))
);
GO

-- SALE_LISTING: Listing that offers a property for sale
CREATE TABLE marketing.SALE_LISTING (
    ListingID        INT            NOT NULL,
    IsNegotiable     BIT            NOT NULL,
    AcceptsMortgage  BIT            NOT NULL,
    CONSTRAINT PK_SALE_LISTING PRIMARY KEY (ListingID),
    CONSTRAINT FK_SALE_LISTING_LISTING FOREIGN KEY (ListingID) REFERENCES marketing.LISTING (ListingID)
);
GO

-- RENTAL_LISTING: Listing that offers a property for rent
CREATE TABLE marketing.RENTAL_LISTING (
    ListingID        INT            NOT NULL,
    MinLeaseMonths   SMALLINT       NOT NULL,
    PetsAllowed      BIT            NOT NULL,
    CONSTRAINT PK_RENTAL_LISTING PRIMARY KEY (ListingID),
    CONSTRAINT FK_RENTAL_LISTING_LISTING FOREIGN KEY (ListingID) REFERENCES marketing.LISTING (ListingID),
    CONSTRAINT CK_RENTAL_LISTING_MinLeaseMonths CHECK (MinLeaseMonths > 0)
);
GO

-- LISTING_PRICE_CHANGE: Price history of a listing
CREATE TABLE marketing.LISTING_PRICE_CHANGE (
    ListingID        INT            NOT NULL,
    ChangeNo         SMALLINT       NOT NULL,
    OldPrice         DECIMAL(12,2)  NOT NULL,
    NewPrice         DECIMAL(12,2)  NOT NULL,
    ChangedOn        DATE           NOT NULL,
    Reason           NVARCHAR(500)  NULL,
    CONSTRAINT PK_LISTING_PRICE_CHANGE PRIMARY KEY (ListingID, ChangeNo),
    CONSTRAINT FK_LISTING_PRICE_CHANGE_LISTING FOREIGN KEY (ListingID) REFERENCES marketing.LISTING (ListingID) ON DELETE CASCADE,
    CONSTRAINT CK_LISTING_PRICE_CHANGE_OldPrice CHECK (OldPrice > 0),
    CONSTRAINT CK_LISTING_PRICE_CHANGE_NewPrice CHECK (NewPrice > 0)
);
GO

-- MARKETING_CAMPAIGN: Promotion of one or more listings
CREATE TABLE marketing.MARKETING_CAMPAIGN (
    CampaignID       INT            IDENTITY(1,1) NOT NULL,
    CampaignName     NVARCHAR(100)  NOT NULL,
    StartDate        DATE           NOT NULL,
    EndDate          DATE           NULL,
    Budget           DECIMAL(12,2)  NOT NULL,
    CONSTRAINT PK_MARKETING_CAMPAIGN PRIMARY KEY (CampaignID),
    CONSTRAINT CK_MARKETING_CAMPAIGN_Budget CHECK (Budget > 0),
    CONSTRAINT CK_MARKETING_CAMPAIGN_EndDate_StartDate CHECK (EndDate >= StartDate)   -- a campaign ends after it starts
);
GO

-- ADVERTISING_CHANNEL: Website, social media, billboard
CREATE TABLE marketing.ADVERTISING_CHANNEL (
    ChannelID        INT            IDENTITY(1,1) NOT NULL,
    ChannelName      NVARCHAR(100)  NOT NULL,
    ChannelKind      VARCHAR(20)    NOT NULL,
    CONSTRAINT PK_ADVERTISING_CHANNEL PRIMARY KEY (ChannelID),
    CONSTRAINT UQ_ADVERTISING_CHANNEL_ChannelName UNIQUE (ChannelName),
    CONSTRAINT CK_ADVERTISING_CHANNEL_ChannelKind CHECK (ChannelKind IN ('Online', 'Print', 'TV', 'Radio', 'Outdoor'))
);
GO

-- INQUIRY: Question from a client about a listing
CREATE TABLE marketing.INQUIRY (
    InquiryID        INT            IDENTITY(1,1) NOT NULL,
    AskedAt          DATETIME2(0)   NOT NULL CONSTRAINT DF_INQUIRY_AskedAt DEFAULT SYSDATETIME(),
    Message          NVARCHAR(500)  NOT NULL,
    Status           VARCHAR(20)    NOT NULL CONSTRAINT DF_INQUIRY_Status DEFAULT 'Open',
    ClientID         INT            NOT NULL,
    ListingID        INT            NOT NULL,
    CONSTRAINT PK_INQUIRY PRIMARY KEY (InquiryID),
    CONSTRAINT FK_INQUIRY_CLIENT FOREIGN KEY (ClientID) REFERENCES people.CLIENT (ClientID),
    CONSTRAINT FK_INQUIRY_LISTING FOREIGN KEY (ListingID) REFERENCES marketing.LISTING (ListingID),
    CONSTRAINT CK_INQUIRY_Status CHECK (Status IN ('Open', 'Answered', 'Closed'))
);
GO

-- VIEWING: Scheduled visit to a property
CREATE TABLE marketing.VIEWING (
    ViewingID        INT            IDENTITY(1,1) NOT NULL,
    ScheduledAt      DATETIME2(0)   NOT NULL,
    DurationMin      SMALLINT       NOT NULL,
    Status           VARCHAR(20)    NOT NULL CONSTRAINT DF_VIEWING_Status DEFAULT 'Scheduled',
    ClientID         INT            NOT NULL,
    ListingID        INT            NOT NULL,
    AgentID          INT            NOT NULL,
    CONSTRAINT PK_VIEWING PRIMARY KEY (ViewingID),
    CONSTRAINT FK_VIEWING_CLIENT FOREIGN KEY (ClientID) REFERENCES people.CLIENT (ClientID),
    CONSTRAINT FK_VIEWING_LISTING FOREIGN KEY (ListingID) REFERENCES marketing.LISTING (ListingID),
    CONSTRAINT FK_VIEWING_AGENT FOREIGN KEY (AgentID) REFERENCES people.AGENT (AgentID),
    CONSTRAINT CK_VIEWING_DurationMin CHECK (DurationMin > 0),
    CONSTRAINT CK_VIEWING_Status CHECK (Status IN ('Scheduled', 'Done', 'Cancelled', 'NoShow'))
);
GO

-- VIEWING_FEEDBACK: Client's opinion after a viewing
CREATE TABLE marketing.VIEWING_FEEDBACK (
    FeedbackID       INT            IDENTITY(1,1) NOT NULL,
    Rating           TINYINT        NOT NULL,
    Comment          NVARCHAR(500)  NULL,
    SubmittedOn      DATE           NOT NULL,
    ViewingID        INT            NOT NULL,
    CONSTRAINT PK_VIEWING_FEEDBACK PRIMARY KEY (FeedbackID),
    CONSTRAINT UQ_VIEWING_FEEDBACK_ViewingID UNIQUE (ViewingID),
    CONSTRAINT FK_VIEWING_FEEDBACK_VIEWING FOREIGN KEY (ViewingID) REFERENCES marketing.VIEWING (ViewingID),
    CONSTRAINT CK_VIEWING_FEEDBACK_Rating CHECK (Rating BETWEEN 1 AND 5)
);
GO

-- OPEN_HOUSE: Public visiting event for a listing
CREATE TABLE marketing.OPEN_HOUSE (
    OpenHouseID      INT            IDENTITY(1,1) NOT NULL,
    StartsAt         DATETIME2(0)   NOT NULL,
    EndsAt           DATETIME2(0)   NOT NULL,
    Capacity         SMALLINT       NOT NULL,
    ListingID        INT            NOT NULL,
    CONSTRAINT PK_OPEN_HOUSE PRIMARY KEY (OpenHouseID),
    CONSTRAINT FK_OPEN_HOUSE_LISTING FOREIGN KEY (ListingID) REFERENCES marketing.LISTING (ListingID),
    CONSTRAINT CK_OPEN_HOUSE_Capacity CHECK (Capacity > 0),
    CONSTRAINT CK_OPEN_HOUSE_EndsAt_StartsAt CHECK (EndsAt > StartsAt)   -- an open house ends after it starts
);
GO

-- PROMOTES: Step 5: table PROMOTES, PK CampaignID + ListingID
CREATE TABLE marketing.PROMOTES (
    CampaignID       INT            NOT NULL,
    ListingID        INT            NOT NULL,
    CONSTRAINT PK_PROMOTES PRIMARY KEY (CampaignID, ListingID),
    CONSTRAINT FK_PROMOTES_MARKETING_CAMPAIGN FOREIGN KEY (CampaignID) REFERENCES marketing.MARKETING_CAMPAIGN (CampaignID),
    CONSTRAINT FK_PROMOTES_LISTING FOREIGN KEY (ListingID) REFERENCES marketing.LISTING (ListingID)
);
GO

-- RUNS_ON: Step 5: table RUNS_ON, PK CampaignID + ChannelID
CREATE TABLE marketing.RUNS_ON (
    CampaignID       INT            NOT NULL,
    ChannelID        INT            NOT NULL,
    Spend            DECIMAL(12,2)  NULL,
    Clicks           INT            NULL,
    CONSTRAINT PK_RUNS_ON PRIMARY KEY (CampaignID, ChannelID),
    CONSTRAINT FK_RUNS_ON_MARKETING_CAMPAIGN FOREIGN KEY (CampaignID) REFERENCES marketing.MARKETING_CAMPAIGN (CampaignID),
    CONSTRAINT FK_RUNS_ON_ADVERTISING_CHANNEL FOREIGN KEY (ChannelID) REFERENCES marketing.ADVERTISING_CHANNEL (ChannelID),
    CONSTRAINT CK_RUNS_ON_Spend CHECK (Spend >= 0),
    CONSTRAINT CK_RUNS_ON_Clicks CHECK (Clicks >= 0)
);
GO

-- ATTENDS: Step 5: table ATTENDS, PK ClientID + OpenHouseID
CREATE TABLE marketing.ATTENDS (
    ClientID         INT            NOT NULL,
    OpenHouseID      INT            NOT NULL,
    CheckInTime      DATETIME2(0)   NULL,
    CONSTRAINT PK_ATTENDS PRIMARY KEY (ClientID, OpenHouseID),
    CONSTRAINT FK_ATTENDS_CLIENT FOREIGN KEY (ClientID) REFERENCES people.CLIENT (ClientID),
    CONSTRAINT FK_ATTENDS_OPEN_HOUSE FOREIGN KEY (OpenHouseID) REFERENCES marketing.OPEN_HOUSE (OpenHouseID)
);
GO

-- ================================ 4. Sales (schema sales)

-- OFFER: Client's offer on a sale listing
CREATE TABLE sales.OFFER (
    OfferID          INT            IDENTITY(1,1) NOT NULL,
    OfferAmount      DECIMAL(12,2)  NOT NULL,
    OfferedOn        DATE           NOT NULL,
    ValidUntil       DATE           NULL,
    Status           VARCHAR(20)    NOT NULL CONSTRAINT DF_OFFER_Status DEFAULT 'Pending',
    ClientID         INT            NOT NULL,
    ListingID        INT            NOT NULL,
    CONSTRAINT PK_OFFER PRIMARY KEY (OfferID),
    CONSTRAINT FK_OFFER_CLIENT FOREIGN KEY (ClientID) REFERENCES people.CLIENT (ClientID),
    CONSTRAINT FK_OFFER_SALE_LISTING FOREIGN KEY (ListingID) REFERENCES marketing.SALE_LISTING (ListingID),
    CONSTRAINT CK_OFFER_OfferAmount CHECK (OfferAmount > 0),
    CONSTRAINT CK_OFFER_Status CHECK (Status IN ('Pending', 'Accepted', 'Rejected', 'Countered', 'Withdrawn', 'Expired'))
);
GO

-- COUNTER_OFFER: One round of negotiation
CREATE TABLE sales.COUNTER_OFFER (
    OfferID          INT            NOT NULL,
    RoundNo          SMALLINT       NOT NULL,
    MadeBy           VARCHAR(20)    NOT NULL,
    Amount           DECIMAL(12,2)  NOT NULL,
    MadeOn           DATE           NOT NULL,
    CONSTRAINT PK_COUNTER_OFFER PRIMARY KEY (OfferID, RoundNo),
    CONSTRAINT FK_COUNTER_OFFER_OFFER FOREIGN KEY (OfferID) REFERENCES sales.OFFER (OfferID) ON DELETE CASCADE,
    CONSTRAINT CK_COUNTER_OFFER_MadeBy CHECK (MadeBy IN ('Buyer', 'Owner')),
    CONSTRAINT CK_COUNTER_OFFER_Amount CHECK (Amount > 0)
);
GO

-- SALE_CONTRACT: Signed sale from an accepted offer
CREATE TABLE sales.SALE_CONTRACT (
    SaleID           INT            IDENTITY(1,1) NOT NULL,
    SignedOn         DATE           NOT NULL,
    SalePrice        DECIMAL(12,2)  NOT NULL,
    DownPayment      DECIMAL(12,2)  NOT NULL,
    Status           VARCHAR(20)    NOT NULL CONSTRAINT DF_SALE_CONTRACT_Status DEFAULT 'Signed',
    OfferID          INT            NOT NULL,
    CONSTRAINT PK_SALE_CONTRACT PRIMARY KEY (SaleID),
    CONSTRAINT UQ_SALE_CONTRACT_OfferID UNIQUE (OfferID),
    CONSTRAINT FK_SALE_CONTRACT_OFFER FOREIGN KEY (OfferID) REFERENCES sales.OFFER (OfferID),
    CONSTRAINT CK_SALE_CONTRACT_SalePrice CHECK (SalePrice > 0),
    CONSTRAINT CK_SALE_CONTRACT_DownPayment CHECK (DownPayment > 0),
    CONSTRAINT CK_SALE_CONTRACT_Status CHECK (Status IN ('Signed', 'Completed', 'Cancelled')),
    CONSTRAINT CK_SALE_CONTRACT_DownPayment_SalePrice CHECK (DownPayment <= SalePrice)   -- the down payment is part of the price
);
GO

-- SALE_INSTALLMENT: Scheduled payment of a sale
CREATE TABLE sales.SALE_INSTALLMENT (
    SaleID           INT            NOT NULL,
    InstallmentNo    SMALLINT       NOT NULL,
    DueDate          DATE           NOT NULL,
    Amount           DECIMAL(12,2)  NOT NULL,
    CONSTRAINT PK_SALE_INSTALLMENT PRIMARY KEY (SaleID, InstallmentNo),
    CONSTRAINT FK_SALE_INSTALLMENT_SALE_CONTRACT FOREIGN KEY (SaleID) REFERENCES sales.SALE_CONTRACT (SaleID) ON DELETE CASCADE,
    CONSTRAINT CK_SALE_INSTALLMENT_Amount CHECK (Amount > 0)
);
GO

-- TITLE_TRANSFER: Legal registration of the new owner
CREATE TABLE sales.TITLE_TRANSFER (
    TransferID       INT            IDENTITY(1,1) NOT NULL,
    RegistryNo       VARCHAR(30)    NOT NULL,
    SubmittedOn      DATE           NULL,
    CompletedOn      DATE           NULL,
    SaleID           INT            NOT NULL,
    CONSTRAINT PK_TITLE_TRANSFER PRIMARY KEY (TransferID),
    CONSTRAINT UQ_TITLE_TRANSFER_RegistryNo UNIQUE (RegistryNo),
    CONSTRAINT UQ_TITLE_TRANSFER_SaleID UNIQUE (SaleID),
    CONSTRAINT FK_TITLE_TRANSFER_SALE_CONTRACT FOREIGN KEY (SaleID) REFERENCES sales.SALE_CONTRACT (SaleID),
    CONSTRAINT CK_TITLE_TRANSFER_CompletedOn_SubmittedOn CHECK (CompletedOn >= SubmittedOn)   -- completed after it was submitted
);
GO

-- BANK: Bank that finances buyers
CREATE TABLE sales.BANK (
    BankID           INT            IDENTITY(1,1) NOT NULL,
    BankName         NVARCHAR(100)  NOT NULL,
    SwiftCode        VARCHAR(11)    NOT NULL,
    CONSTRAINT PK_BANK PRIMARY KEY (BankID),
    CONSTRAINT UQ_BANK_SwiftCode UNIQUE (SwiftCode)
);
GO

-- MORTGAGE: Loan that finances a sale
CREATE TABLE sales.MORTGAGE (
    MortgageID       INT            IDENTITY(1,1) NOT NULL,
    LoanAmount       DECIMAL(12,2)  NOT NULL,
    InterestRate     DECIMAL(5,2)   NOT NULL,
    TermMonths       SMALLINT       NOT NULL,
    ApprovedOn       DATE           NULL,
    SaleID           INT            NOT NULL,
    BankID           INT            NOT NULL,
    CONSTRAINT PK_MORTGAGE PRIMARY KEY (MortgageID),
    CONSTRAINT UQ_MORTGAGE_SaleID UNIQUE (SaleID),
    CONSTRAINT FK_MORTGAGE_SALE_CONTRACT FOREIGN KEY (SaleID) REFERENCES sales.SALE_CONTRACT (SaleID),
    CONSTRAINT FK_MORTGAGE_BANK FOREIGN KEY (BankID) REFERENCES sales.BANK (BankID),
    CONSTRAINT CK_MORTGAGE_LoanAmount CHECK (LoanAmount > 0),
    CONSTRAINT CK_MORTGAGE_InterestRate CHECK (InterestRate BETWEEN 0 AND 100),
    CONSTRAINT CK_MORTGAGE_TermMonths CHECK (TermMonths > 0)
);
GO

-- COMMISSION: Agent's earnings from a deal
CREATE TABLE sales.COMMISSION (
    CommissionID     INT            IDENTITY(1,1) NOT NULL,
    Amount           DECIMAL(12,2)  NOT NULL,
    EarnedOn         DATE           NOT NULL,
    PaidOn           DATE           NULL,
    AgentID          INT            NOT NULL,
    CONSTRAINT PK_COMMISSION PRIMARY KEY (CommissionID),
    CONSTRAINT FK_COMMISSION_AGENT FOREIGN KEY (AgentID) REFERENCES people.AGENT (AgentID),
    CONSTRAINT CK_COMMISSION_Amount CHECK (Amount > 0)
);
GO

-- SALE_COMMISSION: Step 4: table SALE_COMMISSION, PK CommissionID
CREATE TABLE sales.SALE_COMMISSION (
    SaleID           INT            NOT NULL,
    CommissionID     INT            NOT NULL,
    CONSTRAINT PK_SALE_COMMISSION PRIMARY KEY (CommissionID),
    CONSTRAINT FK_SALE_COMMISSION_SALE_CONTRACT FOREIGN KEY (SaleID) REFERENCES sales.SALE_CONTRACT (SaleID),
    CONSTRAINT FK_SALE_COMMISSION_COMMISSION FOREIGN KEY (CommissionID) REFERENCES sales.COMMISSION (CommissionID)
);
GO

-- ================================ 5. Leasing (schema leasing)

-- RENTAL_APPLICATION: Client's request to rent a listing
CREATE TABLE leasing.RENTAL_APPLICATION (
    ApplicationID    INT            IDENTITY(1,1) NOT NULL,
    AppliedOn        DATE           NOT NULL,
    MonthlyIncome    DECIMAL(12,2)  NOT NULL,
    RequestedStart   DATE           NOT NULL,
    Status           VARCHAR(20)    NOT NULL CONSTRAINT DF_RENTAL_APPLICATION_Status DEFAULT 'Pending',
    ClientID         INT            NOT NULL,
    ListingID        INT            NOT NULL,
    CONSTRAINT PK_RENTAL_APPLICATION PRIMARY KEY (ApplicationID),
    CONSTRAINT FK_RENTAL_APPLICATION_CLIENT FOREIGN KEY (ClientID) REFERENCES people.CLIENT (ClientID),
    CONSTRAINT FK_RENTAL_APPLICATION_RENTAL_LISTING FOREIGN KEY (ListingID) REFERENCES marketing.RENTAL_LISTING (ListingID),
    CONSTRAINT CK_RENTAL_APPLICATION_MonthlyIncome CHECK (MonthlyIncome > 0),
    CONSTRAINT CK_RENTAL_APPLICATION_Status CHECK (Status IN ('Pending', 'Approved', 'Rejected', 'Withdrawn'))
);
GO

-- LEASE: Signed rental contract
CREATE TABLE leasing.LEASE (
    LeaseID          INT            IDENTITY(1,1) NOT NULL,
    StartDate        DATE           NOT NULL,
    EndDate          DATE           NOT NULL,
    MonthlyRent      DECIMAL(12,2)  NOT NULL,
    PaymentDay       TINYINT        NOT NULL,
    Status           VARCHAR(20)    NOT NULL CONSTRAINT DF_LEASE_Status DEFAULT 'Active',
    ApplicationID    INT            NOT NULL,
    DepositID        INT            NOT NULL,
    DepositAmount    DECIMAL(12,2)  NOT NULL,
    ReceivedOn       DATE           NOT NULL,
    RefundedOn       DATE           NULL,
    RefundAmount     DECIMAL(12,2)  NULL,
    CONSTRAINT PK_LEASE PRIMARY KEY (LeaseID),
    CONSTRAINT UQ_LEASE_ApplicationID UNIQUE (ApplicationID),
    CONSTRAINT UQ_LEASE_DepositID UNIQUE (DepositID),
    CONSTRAINT FK_LEASE_RENTAL_APPLICATION FOREIGN KEY (ApplicationID) REFERENCES leasing.RENTAL_APPLICATION (ApplicationID),
    CONSTRAINT CK_LEASE_MonthlyRent CHECK (MonthlyRent > 0),
    CONSTRAINT CK_LEASE_PaymentDay CHECK (PaymentDay BETWEEN 1 AND 28),
    CONSTRAINT CK_LEASE_Status CHECK (Status IN ('Active', 'Ended', 'Terminated')),
    CONSTRAINT CK_LEASE_DepositAmount CHECK (DepositAmount > 0),
    CONSTRAINT CK_LEASE_RefundAmount CHECK (RefundAmount >= 0),
    CONSTRAINT CK_LEASE_EndDate_StartDate CHECK (EndDate > StartDate),   -- BR15: a lease ends after it starts
    CONSTRAINT CK_LEASE_RefundAmount_DepositAmount CHECK (RefundAmount <= DepositAmount)   -- a refund never exceeds the deposit
);
GO

-- ================================ 2. Property and location (schema property)

-- RESERVES: Step 5: table RESERVES, PK LeaseID + BuildingID + SpaceNo
CREATE TABLE property.RESERVES (
    LeaseID          INT            NOT NULL,
    BuildingID       INT            NOT NULL,
    SpaceNo          VARCHAR(10)    NOT NULL,
    FromDate         DATE           NOT NULL,
    ToDate           DATE           NOT NULL,
    CONSTRAINT PK_RESERVES PRIMARY KEY (LeaseID, BuildingID, SpaceNo),
    CONSTRAINT FK_RESERVES_LEASE FOREIGN KEY (LeaseID) REFERENCES leasing.LEASE (LeaseID),
    CONSTRAINT FK_RESERVES_PARKING_SPACE FOREIGN KEY (BuildingID, SpaceNo) REFERENCES property.PARKING_SPACE (BuildingID, SpaceNo),
    CONSTRAINT CK_RESERVES_ToDate_FromDate CHECK (ToDate >= FromDate)   -- a parking reservation ends after it starts
);
GO

-- ================================ 4. Sales (schema sales)

-- LEASE_COMMISSION: Step 4: table LEASE_COMMISSION, PK CommissionID
CREATE TABLE sales.LEASE_COMMISSION (
    LeaseID          INT            NOT NULL,
    CommissionID     INT            NOT NULL,
    CONSTRAINT PK_LEASE_COMMISSION PRIMARY KEY (CommissionID),
    CONSTRAINT FK_LEASE_COMMISSION_LEASE FOREIGN KEY (LeaseID) REFERENCES leasing.LEASE (LeaseID),
    CONSTRAINT FK_LEASE_COMMISSION_COMMISSION FOREIGN KEY (CommissionID) REFERENCES sales.COMMISSION (CommissionID)
);
GO

-- ================================ 5. Leasing (schema leasing)

-- CLAUSE: Reusable contract clause
CREATE TABLE leasing.CLAUSE (
    ClauseID         INT            IDENTITY(1,1) NOT NULL,
    ClauseTitle      NVARCHAR(200)  NOT NULL,
    ClauseText       NVARCHAR(MAX)  NOT NULL,
    CONSTRAINT PK_CLAUSE PRIMARY KEY (ClauseID)
);
GO

-- LEASE_RENEWAL: Extension of a lease
CREATE TABLE leasing.LEASE_RENEWAL (
    LeaseID          INT            NOT NULL,
    RenewalNo        SMALLINT       NOT NULL,
    NewEndDate       DATE           NOT NULL,
    NewRent          DECIMAL(12,2)  NOT NULL,
    AgreedOn         DATE           NOT NULL,
    CONSTRAINT PK_LEASE_RENEWAL PRIMARY KEY (LeaseID, RenewalNo),
    CONSTRAINT FK_LEASE_RENEWAL_LEASE FOREIGN KEY (LeaseID) REFERENCES leasing.LEASE (LeaseID) ON DELETE CASCADE,
    CONSTRAINT CK_LEASE_RENEWAL_NewRent CHECK (NewRent > 0)
);
GO

-- RENT_DUE: One month's rent on a lease
CREATE TABLE leasing.RENT_DUE (
    LeaseID          INT            NOT NULL,
    DueNo            SMALLINT       NOT NULL,
    DueDate          DATE           NOT NULL,
    Amount           DECIMAL(12,2)  NOT NULL,
    CONSTRAINT PK_RENT_DUE PRIMARY KEY (LeaseID, DueNo),
    CONSTRAINT FK_RENT_DUE_LEASE FOREIGN KEY (LeaseID) REFERENCES leasing.LEASE (LeaseID) ON DELETE CASCADE,
    CONSTRAINT CK_RENT_DUE_Amount CHECK (Amount > 0)
);
GO

-- GUARANTOR: Person who guarantees a tenant
CREATE TABLE leasing.GUARANTOR (
    GuarantorID      INT            IDENTITY(1,1) NOT NULL,
    NationalID       CHAR(14)       NOT NULL,
    FirstName        NVARCHAR(50)   NOT NULL,
    LastName         NVARCHAR(50)   NOT NULL,
    Employer         NVARCHAR(100)  NULL,
    CONSTRAINT PK_GUARANTOR PRIMARY KEY (GuarantorID),
    CONSTRAINT UQ_GUARANTOR_NationalID UNIQUE (NationalID)
);
GO

-- GUARANTOR_PHONE: multivalued attribute of GUARANTOR
CREATE TABLE leasing.GUARANTOR_PHONE (
    GuarantorID      INT            NOT NULL,
    Phone            VARCHAR(15)    NOT NULL,
    CONSTRAINT PK_GUARANTOR_PHONE PRIMARY KEY (GuarantorID, Phone),
    CONSTRAINT FK_GUARANTOR_PHONE_GUARANTOR FOREIGN KEY (GuarantorID) REFERENCES leasing.GUARANTOR (GuarantorID) ON DELETE CASCADE
);
GO

-- OCCUPANT: Person living with the tenant
CREATE TABLE leasing.OCCUPANT (
    LeaseID          INT            NOT NULL,
    OccupantName     NVARCHAR(100)  NOT NULL,
    BirthDate        DATE           NULL,
    Relationship     NVARCHAR(50)   NULL,
    CONSTRAINT PK_OCCUPANT PRIMARY KEY (LeaseID, OccupantName),
    CONSTRAINT FK_OCCUPANT_LEASE FOREIGN KEY (LeaseID) REFERENCES leasing.LEASE (LeaseID) ON DELETE CASCADE
);
GO

-- INSPECTION: Move-in, periodic or move-out check
CREATE TABLE leasing.INSPECTION (
    InspectionID     INT            IDENTITY(1,1) NOT NULL,
    InspectionKind   VARCHAR(20)    NOT NULL,
    InspectedOn      DATE           NOT NULL,
    OverallResult    VARCHAR(20)    NOT NULL,
    LeaseID          INT            NOT NULL,
    EmployeeID       INT            NOT NULL,
    CONSTRAINT PK_INSPECTION PRIMARY KEY (InspectionID),
    CONSTRAINT FK_INSPECTION_LEASE FOREIGN KEY (LeaseID) REFERENCES leasing.LEASE (LeaseID),
    CONSTRAINT FK_INSPECTION_EMPLOYEE FOREIGN KEY (EmployeeID) REFERENCES people.EMPLOYEE (EmployeeID),
    CONSTRAINT CK_INSPECTION_InspectionKind CHECK (InspectionKind IN ('MoveIn', 'MoveOut', 'Routine')),
    CONSTRAINT CK_INSPECTION_OverallResult CHECK (OverallResult IN ('Pass', 'NeedsRepair', 'Fail'))
);
GO

-- INSPECTION_ITEM: One checked item
CREATE TABLE leasing.INSPECTION_ITEM (
    InspectionID     INT            NOT NULL,
    ItemNo           SMALLINT       NOT NULL,
    ItemName         NVARCHAR(100)  NOT NULL,
    Condition        VARCHAR(20)    NOT NULL,
    Notes            NVARCHAR(500)  NULL,
    CONSTRAINT PK_INSPECTION_ITEM PRIMARY KEY (InspectionID, ItemNo),
    CONSTRAINT FK_INSPECTION_ITEM_INSPECTION FOREIGN KEY (InspectionID) REFERENCES leasing.INSPECTION (InspectionID) ON DELETE CASCADE,
    CONSTRAINT CK_INSPECTION_ITEM_Condition CHECK (Condition IN ('Good', 'Fair', 'Damaged'))
);
GO

-- LEASE_TERMINATION: Early end of a lease
CREATE TABLE leasing.LEASE_TERMINATION (
    TerminationID    INT            IDENTITY(1,1) NOT NULL,
    NoticeDate       DATE           NOT NULL,
    EffectiveDate    DATE           NOT NULL,
    Reason           NVARCHAR(500)  NOT NULL,
    PenaltyAmount    DECIMAL(12,2)  NULL,
    LeaseID          INT            NOT NULL,
    CONSTRAINT PK_LEASE_TERMINATION PRIMARY KEY (TerminationID),
    CONSTRAINT UQ_LEASE_TERMINATION_LeaseID UNIQUE (LeaseID),
    CONSTRAINT FK_LEASE_TERMINATION_LEASE FOREIGN KEY (LeaseID) REFERENCES leasing.LEASE (LeaseID),
    CONSTRAINT CK_LEASE_TERMINATION_PenaltyAmount CHECK (PenaltyAmount >= 0),
    CONSTRAINT CK_LEASE_TERMINATION_EffectiveDate_NoticeDate CHECK (EffectiveDate >= NoticeDate)   -- notice comes before the end
);
GO

-- INCLUDES_CLAUSE: Step 5: table INCLUDES_CLAUSE, PK LeaseID + ClauseID
CREATE TABLE leasing.INCLUDES_CLAUSE (
    LeaseID          INT            NOT NULL,
    ClauseID         INT            NOT NULL,
    ClauseOrder      SMALLINT       NOT NULL,
    CONSTRAINT PK_INCLUDES_CLAUSE PRIMARY KEY (LeaseID, ClauseID),
    CONSTRAINT FK_INCLUDES_CLAUSE_LEASE FOREIGN KEY (LeaseID) REFERENCES leasing.LEASE (LeaseID),
    CONSTRAINT FK_INCLUDES_CLAUSE_CLAUSE FOREIGN KEY (ClauseID) REFERENCES leasing.CLAUSE (ClauseID)
);
GO

-- GUARANTEES: Step 5: table GUARANTEES, PK GuarantorID + LeaseID
CREATE TABLE leasing.GUARANTEES (
    GuarantorID      INT            NOT NULL,
    LeaseID          INT            NOT NULL,
    MaxLiability     DECIMAL(12,2)  NOT NULL,
    CONSTRAINT PK_GUARANTEES PRIMARY KEY (GuarantorID, LeaseID),
    CONSTRAINT FK_GUARANTEES_GUARANTOR FOREIGN KEY (GuarantorID) REFERENCES leasing.GUARANTOR (GuarantorID),
    CONSTRAINT FK_GUARANTEES_LEASE FOREIGN KEY (LeaseID) REFERENCES leasing.LEASE (LeaseID),
    CONSTRAINT CK_GUARANTEES_MaxLiability CHECK (MaxLiability > 0)
);
GO

-- ================================ 6. Finance (schema finance)

-- INVOICE: Bill sent to a client
CREATE TABLE finance.INVOICE (
    InvoiceID        INT            IDENTITY(1,1) NOT NULL,
    IssuedOn         DATE           NOT NULL,
    DueDate          DATE           NOT NULL,
    Status           VARCHAR(20)    NOT NULL CONSTRAINT DF_INVOICE_Status DEFAULT 'Unpaid',
    ClientID         INT            NOT NULL,
    CONSTRAINT PK_INVOICE PRIMARY KEY (InvoiceID),
    CONSTRAINT FK_INVOICE_CLIENT FOREIGN KEY (ClientID) REFERENCES people.CLIENT (ClientID),
    CONSTRAINT CK_INVOICE_Status CHECK (Status IN ('Unpaid', 'PartlyPaid', 'Paid', 'Cancelled'))
);
GO

-- INVOICE_LINE: One charge on an invoice
CREATE TABLE finance.INVOICE_LINE (
    InvoiceID        INT            NOT NULL,
    [LineNo]         SMALLINT       NOT NULL,
    Description      NVARCHAR(500)  NULL,
    Amount           DECIMAL(12,2)  NOT NULL,
    CONSTRAINT PK_INVOICE_LINE PRIMARY KEY (InvoiceID, [LineNo]),
    CONSTRAINT FK_INVOICE_LINE_INVOICE FOREIGN KEY (InvoiceID) REFERENCES finance.INVOICE (InvoiceID) ON DELETE CASCADE,
    CONSTRAINT CK_INVOICE_LINE_Amount CHECK (Amount > 0)
);
GO

-- PAYMENT_METHOD: Cash, transfer, card, cheque
CREATE TABLE finance.PAYMENT_METHOD (
    MethodID         INT            IDENTITY(1,1) NOT NULL,
    MethodName       NVARCHAR(100)  NOT NULL,
    CONSTRAINT PK_PAYMENT_METHOD PRIMARY KEY (MethodID),
    CONSTRAINT UQ_PAYMENT_METHOD_MethodName UNIQUE (MethodName)
);
GO

-- PAYMENT: Money received for an invoice
CREATE TABLE finance.PAYMENT (
    PaymentID        INT            IDENTITY(1,1) NOT NULL,
    PaidOn           DATE           NULL,
    Amount           DECIMAL(12,2)  NOT NULL,
    ReferenceNo      VARCHAR(30)    NOT NULL,
    InvoiceID        INT            NOT NULL,
    MethodID         INT            NOT NULL,
    CONSTRAINT PK_PAYMENT PRIMARY KEY (PaymentID),
    CONSTRAINT FK_PAYMENT_INVOICE FOREIGN KEY (InvoiceID) REFERENCES finance.INVOICE (InvoiceID),
    CONSTRAINT FK_PAYMENT_PAYMENT_METHOD FOREIGN KEY (MethodID) REFERENCES finance.PAYMENT_METHOD (MethodID),
    CONSTRAINT CK_PAYMENT_Amount CHECK (Amount > 0)
);
GO

-- OWNER_PAYOUT: Rent passed on to an owner
CREATE TABLE finance.OWNER_PAYOUT (
    PayoutID         INT            IDENTITY(1,1) NOT NULL,
    PeriodStart      DATE           NOT NULL,
    PeriodEnd        DATE           NOT NULL,
    GrossRent        DECIMAL(12,2)  NOT NULL,
    ManagementFee    DECIMAL(12,2)  NOT NULL,
    PaidOn           DATE           NULL,
    OwnerID          INT            NOT NULL,
    LeaseID          INT            NOT NULL,
    CONSTRAINT PK_OWNER_PAYOUT PRIMARY KEY (PayoutID),
    CONSTRAINT FK_OWNER_PAYOUT_OWNER FOREIGN KEY (OwnerID) REFERENCES people.OWNER (OwnerID),
    CONSTRAINT FK_OWNER_PAYOUT_LEASE FOREIGN KEY (LeaseID) REFERENCES leasing.LEASE (LeaseID),
    CONSTRAINT CK_OWNER_PAYOUT_GrossRent CHECK (GrossRent > 0),
    CONSTRAINT CK_OWNER_PAYOUT_ManagementFee CHECK (ManagementFee > 0),
    CONSTRAINT CK_OWNER_PAYOUT_PeriodEnd_PeriodStart CHECK (PeriodEnd > PeriodStart),   -- the payout period is valid
    CONSTRAINT CK_OWNER_PAYOUT_ManagementFee_GrossRent CHECK (ManagementFee <= GrossRent)   -- the fee is part of the rent
);
GO

-- EXPENSE: Cost charged to a property
CREATE TABLE finance.EXPENSE (
    ExpenseID        INT            IDENTITY(1,1) NOT NULL,
    ExpenseKind      VARCHAR(20)    NOT NULL,
    Amount           DECIMAL(12,2)  NOT NULL,
    IncurredOn       DATE           NOT NULL,
    PropertyID       INT            NOT NULL,
    CONSTRAINT PK_EXPENSE PRIMARY KEY (ExpenseID),
    CONSTRAINT FK_EXPENSE_PROPERTY FOREIGN KEY (PropertyID) REFERENCES property.PROPERTY (PropertyID),
    CONSTRAINT CK_EXPENSE_ExpenseKind CHECK (ExpenseKind IN ('Repair', 'Tax', 'Insurance', 'Utility', 'Service', 'Other')),
    CONSTRAINT CK_EXPENSE_Amount CHECK (Amount > 0)
);
GO

-- RENT_BILLED_ON: Step 3: table RENT_BILLED_ON, PK LeaseID + DueNo, InvoiceID + LineNo UNIQUE
CREATE TABLE finance.RENT_BILLED_ON (
    LeaseID          INT            NOT NULL,
    DueNo            SMALLINT       NOT NULL,
    InvoiceID        INT            NOT NULL,
    [LineNo]         SMALLINT       NOT NULL,
    CONSTRAINT PK_RENT_BILLED_ON PRIMARY KEY (LeaseID, DueNo),
    CONSTRAINT UQ_RENT_BILLED_ON_InvoiceID_LineNo UNIQUE (InvoiceID, [LineNo]),
    CONSTRAINT FK_RENT_BILLED_ON_RENT_DUE FOREIGN KEY (LeaseID, DueNo) REFERENCES leasing.RENT_DUE (LeaseID, DueNo),
    CONSTRAINT FK_RENT_BILLED_ON_INVOICE_LINE FOREIGN KEY (InvoiceID, [LineNo]) REFERENCES finance.INVOICE_LINE (InvoiceID, [LineNo])
);
GO

-- INSTALLMENT_BILLED_ON: Step 3: table INSTALLMENT_BILLED_ON, PK SaleID + InstallmentNo, InvoiceID + LineNo UNIQUE
CREATE TABLE finance.INSTALLMENT_BILLED_ON (
    SaleID           INT            NOT NULL,
    InstallmentNo    SMALLINT       NOT NULL,
    InvoiceID        INT            NOT NULL,
    [LineNo]         SMALLINT       NOT NULL,
    CONSTRAINT PK_INSTALLMENT_BILLED_ON PRIMARY KEY (SaleID, InstallmentNo),
    CONSTRAINT UQ_INSTALLMENT_BILLED_ON_InvoiceID_LineNo UNIQUE (InvoiceID, [LineNo]),
    CONSTRAINT FK_INSTALLMENT_BILLED_ON_SALE_INSTALLMENT FOREIGN KEY (SaleID, InstallmentNo) REFERENCES sales.SALE_INSTALLMENT (SaleID, InstallmentNo),
    CONSTRAINT FK_INSTALLMENT_BILLED_ON_INVOICE_LINE FOREIGN KEY (InvoiceID, [LineNo]) REFERENCES finance.INVOICE_LINE (InvoiceID, [LineNo])
);
GO

-- ================================ 7. Maintenance (schema maintenance)

-- MAINTENANCE_CATEGORY: Plumbing, electrical, AC and so on
CREATE TABLE maintenance.MAINTENANCE_CATEGORY (
    CategoryID       INT            IDENTITY(1,1) NOT NULL,
    CategoryName     NVARCHAR(100)  NOT NULL,
    TargetHours      SMALLINT       NOT NULL,
    CONSTRAINT PK_MAINTENANCE_CATEGORY PRIMARY KEY (CategoryID),
    CONSTRAINT UQ_MAINTENANCE_CATEGORY_CategoryName UNIQUE (CategoryName),
    CONSTRAINT CK_MAINTENANCE_CATEGORY_TargetHours CHECK (TargetHours > 0)
);
GO

-- MAINTENANCE_REQUEST: Problem reported by a tenant
CREATE TABLE maintenance.MAINTENANCE_REQUEST (
    RequestID        INT            IDENTITY(1,1) NOT NULL,
    ReportedAt       DATETIME2(0)   NOT NULL CONSTRAINT DF_MAINTENANCE_REQUEST_ReportedAt DEFAULT SYSDATETIME(),
    Description      NVARCHAR(500)  NULL,
    Priority         VARCHAR(20)    NOT NULL,
    Status           VARCHAR(20)    NOT NULL CONSTRAINT DF_MAINTENANCE_REQUEST_Status DEFAULT 'Open',
    LeaseID          INT            NOT NULL,
    CategoryID       INT            NOT NULL,
    CONSTRAINT PK_MAINTENANCE_REQUEST PRIMARY KEY (RequestID),
    CONSTRAINT FK_MAINTENANCE_REQUEST_LEASE FOREIGN KEY (LeaseID) REFERENCES leasing.LEASE (LeaseID),
    CONSTRAINT FK_MAINTENANCE_REQUEST_MAINTENANCE_CATEGORY FOREIGN KEY (CategoryID) REFERENCES maintenance.MAINTENANCE_CATEGORY (CategoryID),
    CONSTRAINT CK_MAINTENANCE_REQUEST_Priority CHECK (Priority IN ('Low', 'Medium', 'High', 'Urgent')),
    CONSTRAINT CK_MAINTENANCE_REQUEST_Status CHECK (Status IN ('Open', 'Assigned', 'Resolved', 'Closed'))
);
GO

-- VENDOR: Maintenance company
CREATE TABLE maintenance.VENDOR (
    VendorID         INT            IDENTITY(1,1) NOT NULL,
    VendorName       NVARCHAR(100)  NOT NULL,
    TaxNo            VARCHAR(30)    NOT NULL,
    Rating           TINYINT        NOT NULL,
    CONSTRAINT PK_VENDOR PRIMARY KEY (VendorID),
    CONSTRAINT UQ_VENDOR_TaxNo UNIQUE (TaxNo),
    CONSTRAINT CK_VENDOR_Rating CHECK (Rating BETWEEN 1 AND 5)
);
GO

-- VENDOR_PHONE: multivalued attribute of VENDOR
CREATE TABLE maintenance.VENDOR_PHONE (
    VendorID         INT            NOT NULL,
    Phone            VARCHAR(15)    NOT NULL,
    CONSTRAINT PK_VENDOR_PHONE PRIMARY KEY (VendorID, Phone),
    CONSTRAINT FK_VENDOR_PHONE_VENDOR FOREIGN KEY (VendorID) REFERENCES maintenance.VENDOR (VendorID) ON DELETE CASCADE
);
GO

-- TECHNICIAN: Worker employed by a vendor
CREATE TABLE maintenance.TECHNICIAN (
    TechnicianID     INT            IDENTITY(1,1) NOT NULL,
    FirstName        NVARCHAR(50)   NOT NULL,
    LastName         NVARCHAR(50)   NOT NULL,
    HourlyRate       DECIMAL(12,2)  NOT NULL,
    VendorID         INT            NOT NULL,
    CONSTRAINT PK_TECHNICIAN PRIMARY KEY (TechnicianID),
    CONSTRAINT FK_TECHNICIAN_VENDOR FOREIGN KEY (VendorID) REFERENCES maintenance.VENDOR (VendorID),
    CONSTRAINT CK_TECHNICIAN_HourlyRate CHECK (HourlyRate > 0)
);
GO

-- TECHNICIAN_PHONE: multivalued attribute of TECHNICIAN
CREATE TABLE maintenance.TECHNICIAN_PHONE (
    TechnicianID     INT            NOT NULL,
    Phone            VARCHAR(15)    NOT NULL,
    CONSTRAINT PK_TECHNICIAN_PHONE PRIMARY KEY (TechnicianID, Phone),
    CONSTRAINT FK_TECHNICIAN_PHONE_TECHNICIAN FOREIGN KEY (TechnicianID) REFERENCES maintenance.TECHNICIAN (TechnicianID) ON DELETE CASCADE
);
GO

-- WORK_ORDER: Job created to fix a request
CREATE TABLE maintenance.WORK_ORDER (
    WorkOrderID      INT            IDENTITY(1,1) NOT NULL,
    IssuedOn         DATE           NOT NULL,
    CompletedOn      DATE           NULL,
    Status           VARCHAR(20)    NOT NULL CONSTRAINT DF_WORK_ORDER_Status DEFAULT 'Issued',
    RequestID        INT            NOT NULL,
    VendorID         INT            NOT NULL,
    CONSTRAINT PK_WORK_ORDER PRIMARY KEY (WorkOrderID),
    CONSTRAINT FK_WORK_ORDER_MAINTENANCE_REQUEST FOREIGN KEY (RequestID) REFERENCES maintenance.MAINTENANCE_REQUEST (RequestID),
    CONSTRAINT FK_WORK_ORDER_VENDOR FOREIGN KEY (VendorID) REFERENCES maintenance.VENDOR (VendorID),
    CONSTRAINT CK_WORK_ORDER_Status CHECK (Status IN ('Issued', 'InProgress', 'Completed', 'Cancelled')),
    CONSTRAINT CK_WORK_ORDER_CompletedOn_IssuedOn CHECK (CompletedOn >= IssuedOn)   -- BR23: not completed before it was issued
);
GO

-- ================================ 6. Finance (schema finance)

-- COSTED_AS: Step 3: table COSTED_AS, PK WorkOrderID, ExpenseID UNIQUE
CREATE TABLE finance.COSTED_AS (
    WorkOrderID      INT            NOT NULL,
    ExpenseID        INT            NOT NULL,
    CONSTRAINT PK_COSTED_AS PRIMARY KEY (WorkOrderID),
    CONSTRAINT UQ_COSTED_AS_ExpenseID UNIQUE (ExpenseID),
    CONSTRAINT FK_COSTED_AS_WORK_ORDER FOREIGN KEY (WorkOrderID) REFERENCES maintenance.WORK_ORDER (WorkOrderID),
    CONSTRAINT FK_COSTED_AS_EXPENSE FOREIGN KEY (ExpenseID) REFERENCES finance.EXPENSE (ExpenseID)
);
GO

-- ================================ 7. Maintenance (schema maintenance)

-- PART: Spare part or repair kit
CREATE TABLE maintenance.PART (
    PartID           INT            IDENTITY(1,1) NOT NULL,
    PartName         NVARCHAR(100)  NOT NULL,
    UnitPrice        DECIMAL(12,2)  NOT NULL,
    CONSTRAINT PK_PART PRIMARY KEY (PartID),
    CONSTRAINT CK_PART_UnitPrice CHECK (UnitPrice > 0)
);
GO

-- SERVES: Step 5: table SERVES, PK VendorID + CategoryID
CREATE TABLE maintenance.SERVES (
    VendorID         INT            NOT NULL,
    CategoryID       INT            NOT NULL,
    CONSTRAINT PK_SERVES PRIMARY KEY (VendorID, CategoryID),
    CONSTRAINT FK_SERVES_VENDOR FOREIGN KEY (VendorID) REFERENCES maintenance.VENDOR (VendorID),
    CONSTRAINT FK_SERVES_MAINTENANCE_CATEGORY FOREIGN KEY (CategoryID) REFERENCES maintenance.MAINTENANCE_CATEGORY (CategoryID)
);
GO

-- ASSIGNED_TO: Step 5: table ASSIGNED_TO, PK TechnicianID + WorkOrderID
CREATE TABLE maintenance.ASSIGNED_TO (
    TechnicianID     INT            NOT NULL,
    WorkOrderID      INT            NOT NULL,
    HoursWorked      DECIMAL(5,2)   NOT NULL,
    CONSTRAINT PK_ASSIGNED_TO PRIMARY KEY (TechnicianID, WorkOrderID),
    CONSTRAINT FK_ASSIGNED_TO_TECHNICIAN FOREIGN KEY (TechnicianID) REFERENCES maintenance.TECHNICIAN (TechnicianID),
    CONSTRAINT FK_ASSIGNED_TO_WORK_ORDER FOREIGN KEY (WorkOrderID) REFERENCES maintenance.WORK_ORDER (WorkOrderID),
    CONSTRAINT CK_ASSIGNED_TO_HoursWorked CHECK (HoursWorked BETWEEN 0 AND 100)
);
GO

-- MADE_OF: Step 7: table MADE_OF, PK AssemblyID + ComponentID
CREATE TABLE maintenance.MADE_OF (
    AssemblyID       INT            NOT NULL,
    ComponentID      INT            NOT NULL,
    ComponentQty     SMALLINT       NOT NULL,
    CONSTRAINT PK_MADE_OF PRIMARY KEY (AssemblyID, ComponentID),
    CONSTRAINT FK_MADE_OF_AssemblyID FOREIGN KEY (AssemblyID) REFERENCES maintenance.PART (PartID),
    CONSTRAINT FK_MADE_OF_ComponentID FOREIGN KEY (ComponentID) REFERENCES maintenance.PART (PartID),
    CONSTRAINT CK_MADE_OF_ComponentQty CHECK (ComponentQty > 0),
    CONSTRAINT CK_MADE_OF_AssemblyID_ComponentID CHECK (AssemblyID <> ComponentID)   -- BR22: a part is not a component of itself
);
GO

-- USES_PART: Step 6: table USES_PART, PK WorkOrderID + TechnicianID + PartID
CREATE TABLE maintenance.USES_PART (
    WorkOrderID      INT            NOT NULL,
    TechnicianID     INT            NOT NULL,
    PartID           INT            NOT NULL,
    QtyUsed          SMALLINT       NOT NULL,
    CONSTRAINT PK_USES_PART PRIMARY KEY (WorkOrderID, TechnicianID, PartID),
    CONSTRAINT FK_USES_PART_WORK_ORDER FOREIGN KEY (WorkOrderID) REFERENCES maintenance.WORK_ORDER (WorkOrderID),
    CONSTRAINT FK_USES_PART_TECHNICIAN FOREIGN KEY (TechnicianID) REFERENCES maintenance.TECHNICIAN (TechnicianID),
    CONSTRAINT FK_USES_PART_PART FOREIGN KEY (PartID) REFERENCES maintenance.PART (PartID),
    CONSTRAINT CK_USES_PART_QtyUsed CHECK (QtyUsed > 0)
);
GO

/* ---- Closing the BRANCH <-> EMPLOYEE loop (ALTER TABLE ... ADD CONSTRAINT) ---- */
ALTER TABLE people.BRANCH ADD CONSTRAINT FK_BRANCH_EMPLOYEE
    FOREIGN KEY (ManagerID) REFERENCES people.EMPLOYEE (EmployeeID) ON DELETE SET NULL;
GO

/* ---- Filtered unique indexes ----
   UX_BRANCH_ManagerID (BR3): an employee manages at most one branch. A UNIQUE constraint would
     allow only one NULL, so the rule applies to non-NULL values only.
   UX_OFFER_Accepted (BR13): a listing has at most one accepted offer.
   ---- Indexes on the foreign keys the reports use most (internal level) ---- */
CREATE UNIQUE INDEX UX_BRANCH_ManagerID ON people.BRANCH (ManagerID) WHERE ManagerID IS NOT NULL;
CREATE UNIQUE INDEX UX_OFFER_Accepted ON sales.OFFER (ListingID) WHERE Status = 'Accepted';
CREATE INDEX IX_PROPERTY_BuildingID ON property.PROPERTY (BuildingID);
CREATE INDEX IX_LISTING_AgentID ON marketing.LISTING (AgentID);
CREATE INDEX IX_LISTING_Status ON marketing.LISTING (Status);
CREATE INDEX IX_VIEWING_ListingID ON marketing.VIEWING (ListingID);
CREATE INDEX IX_VIEWING_AgentID_ScheduledAt ON marketing.VIEWING (AgentID, ScheduledAt);
CREATE INDEX IX_OFFER_ListingID ON sales.OFFER (ListingID);
CREATE INDEX IX_RENTAL_APPLICATION_ListingID ON leasing.RENTAL_APPLICATION (ListingID);
CREATE INDEX IX_PAYMENT_InvoiceID ON finance.PAYMENT (InvoiceID);
CREATE INDEX IX_MAINTENANCE_REQUEST_LeaseID ON maintenance.MAINTENANCE_REQUEST (LeaseID);
GO

PRINT 'Database RealEstateDB created: 98 tables.';
GO
