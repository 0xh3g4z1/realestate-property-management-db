/* ============================================================================
   Real Estate / Property Management System - CNC 314 Database Systems mini project
   Script 3: the 21 reports of requirement R#4 (DQL). Run after scripts 1 and 2.
   Each report's relational algebra and output are in the project report.
   ============================================================================ */

USE RealEstateDB;
GO

-- Q1. Open rental listings in a rent range
-- Which rental listings are open now with a monthly rent between 10,000 and 50,000 EGP, and where are they?
SELECT L.ListingID, L.Title, L.AskingPrice AS MonthlyRent, D.DistrictName, C.CityName
FROM marketing.LISTING AS L
JOIN marketing.LISTING_AGREEMENT AS A ON A.AgreementID = L.AgreementID
JOIN property.PROPERTY AS P ON P.PropertyID = A.PropertyID
JOIN property.BUILDING AS B ON B.BuildingID = P.BuildingID
JOIN property.DISTRICT AS D ON D.DistrictID = B.DistrictID
JOIN property.CITY AS C ON C.CityID = D.CityID
WHERE L.ListingKind = 'Rent' AND L.Status = 'Active'
  AND L.AskingPrice BETWEEN 10000 AND 50000
ORDER BY L.AskingPrice;
GO

-- Q2. Details of properties on the market
-- For every property currently on the market (status Listed), show its type, size, street, district and city.
SELECT P.PropertyID, P.UnitNo, T.TypeName, P.AreaSqm, B.Street, D.DistrictName, C.CityName
FROM property.PROPERTY AS P
JOIN property.PROPERTY_TYPE AS T ON T.TypeID = P.TypeID
JOIN property.BUILDING AS B ON B.BuildingID = P.BuildingID
JOIN property.DISTRICT AS D ON D.DistrictID = B.DistrictID
JOIN property.CITY AS C ON C.CityID = D.CityID
WHERE P.Status = 'Listed'
ORDER BY C.CityName, D.DistrictName;
GO

-- Q3. Maintenance requests per active lease, including none
-- How many maintenance requests has each active lease raised? Leases with no requests must appear with 0.
SELECT L.LeaseID, L.StartDate, L.EndDate, COUNT(R.RequestID) AS Requests
FROM leasing.LEASE AS L
LEFT JOIN maintenance.MAINTENANCE_REQUEST AS R ON R.LeaseID = L.LeaseID
WHERE L.Status = 'Active'
GROUP BY L.LeaseID, L.StartDate, L.EndDate
ORDER BY Requests, L.LeaseID;
GO

-- Q4. Agents selling above the company average
-- Which agents have an average sale price higher than the average of all sales?
SELECT G.AgentID, E.FirstName, E.LastName, COUNT(*) AS Sales,
       CAST(AVG(S.SalePrice) AS DECIMAL(12,2)) AS AvgSalePrice
FROM sales.SALE_CONTRACT AS S
JOIN sales.OFFER AS O ON O.OfferID = S.OfferID
JOIN marketing.LISTING AS L ON L.ListingID = O.ListingID
JOIN people.AGENT AS G ON G.AgentID = L.AgentID
JOIN people.EMPLOYEE AS E ON E.EmployeeID = G.EmployeeID
GROUP BY G.AgentID, E.FirstName, E.LastName
HAVING AVG(S.SalePrice) > (SELECT AVG(SalePrice) FROM sales.SALE_CONTRACT)
ORDER BY AvgSalePrice DESC;
GO

-- Q5. Employees and their supervisors
-- List every employee with the name of their supervisor.
SELECT E.EmployeeID, E.FirstName, E.LastName, E.JobTitle,
       S.FirstName AS SupFirstName, S.LastName AS SupLastName
FROM people.EMPLOYEE AS E
JOIN people.EMPLOYEE AS S ON S.EmployeeID = E.SupervisorID
ORDER BY E.EmployeeID;
GO

-- Q6. Employees older than their supervisor
-- Which employees were born before their own supervisor?
SELECT E.EmployeeID, E.FirstName, E.LastName, E.BirthDate,
       S.FirstName AS SupFirstName, S.BirthDate AS SupBirthDate
FROM people.EMPLOYEE AS E
JOIN people.EMPLOYEE AS S ON S.EmployeeID = E.SupervisorID
WHERE E.BirthDate < S.BirthDate
ORDER BY E.EmployeeID;
GO

-- Q7. Clients who both bought and rented
-- Which clients have bought a property and also rented one?
SELECT C.ClientID, C.FirstName, C.LastName
FROM people.CLIENT AS C
JOIN (SELECT O.ClientID
      FROM sales.OFFER AS O JOIN sales.SALE_CONTRACT AS S ON S.OfferID = O.OfferID
      INTERSECT
      SELECT R.ClientID
      FROM leasing.RENTAL_APPLICATION AS R JOIN leasing.LEASE AS L ON L.ApplicationID = R.ApplicationID
     ) AS BT ON BT.ClientID = C.ClientID
ORDER BY C.ClientID;
GO

-- Q8. Clients who viewed but never made an offer
-- Which clients attended at least one viewing but have never made an offer?
SELECT C.ClientID, C.FirstName, C.LastName
FROM people.CLIENT AS C
JOIN (SELECT ClientID FROM marketing.VIEWING WHERE Status = 'Done'
      EXCEPT
      SELECT ClientID FROM sales.OFFER) AS X ON X.ClientID = C.ClientID
ORDER BY C.ClientID;
GO

-- Q9. One e-mail list of owners and clients
-- Make one contact list of the owners and clients who have an e-mail address.
SELECT FirstName, LastName, Email FROM people.OWNER WHERE Email IS NOT NULL
UNION
SELECT FirstName, LastName, Email FROM people.CLIENT WHERE Email IS NOT NULL
ORDER BY LastName, FirstName;
GO

-- Q10. Properties that have never been listed
-- Which properties have never had a listing agreement?
SELECT P.PropertyID, P.UnitNo, T.TypeName, P.Status
FROM property.PROPERTY AS P
JOIN property.PROPERTY_TYPE AS T ON T.TypeID = P.TypeID
WHERE NOT EXISTS (SELECT * FROM marketing.LISTING_AGREEMENT AS A
                  WHERE A.PropertyID = P.PropertyID)
ORDER BY P.PropertyID;
GO

-- Q11. Agents with listings in every district of Cairo
-- Which agents have handled a listing in every district of the city of Cairo?
SELECT G.AgentID, E.FirstName, E.LastName
FROM people.AGENT AS G
JOIN people.EMPLOYEE AS E ON E.EmployeeID = G.EmployeeID
WHERE NOT EXISTS (
      SELECT * FROM property.DISTRICT AS D
      JOIN property.CITY AS C ON C.CityID = D.CityID
      WHERE C.CityName = 'Cairo'
        AND NOT EXISTS (
            SELECT * FROM marketing.LISTING AS L
            JOIN marketing.LISTING_AGREEMENT AS A ON A.AgreementID = L.AgreementID
            JOIN property.PROPERTY AS P ON P.PropertyID = A.PropertyID
            JOIN property.BUILDING AS B ON B.BuildingID = P.BuildingID
            WHERE L.AgentID = G.AgentID AND B.DistrictID = D.DistrictID))
ORDER BY G.AgentID;
GO

-- Q12. Second-highest sale price
-- Which sale had the second-highest price?
SELECT SaleID, SignedOn, SalePrice
FROM sales.SALE_CONTRACT
WHERE SalePrice = (SELECT MAX(SalePrice) FROM sales.SALE_CONTRACT
                   WHERE SalePrice < (SELECT MAX(SalePrice) FROM sales.SALE_CONTRACT));
GO

-- Q13. Unpaid rent per tenant
-- On 21 December 2026, how much rent is past due and not fully paid, per tenant?
SELECT C.ClientID, C.FirstName, C.LastName,
       COUNT(*) AS UnpaidMonths, SUM(R.Amount) AS UnpaidRent
FROM leasing.RENT_DUE AS R
JOIN finance.RENT_BILLED_ON AS B ON B.LeaseID = R.LeaseID AND B.DueNo = R.DueNo
JOIN finance.INVOICE AS I ON I.InvoiceID = B.InvoiceID
JOIN leasing.LEASE AS L ON L.LeaseID = R.LeaseID
JOIN leasing.RENTAL_APPLICATION AS A ON A.ApplicationID = L.ApplicationID
JOIN people.CLIENT AS C ON C.ClientID = A.ClientID
WHERE R.DueDate < '2026-12-21' AND I.Status <> 'Paid'
GROUP BY C.ClientID, C.FirstName, C.LastName
ORDER BY UnpaidRent DESC;
GO

-- Q14. Rent due beside expenses per property, second half of 2026
-- For every property, show the rent due from July to December 2026 beside its expenses in the same period, including properties that have only one of them.
SELECT COALESCE(I.PropertyID, X.PropertyID) AS PropertyID, I.RentDueH2, X.ExpensesH2
FROM (SELECT A.PropertyID, SUM(R.Amount) AS RentDueH2
      FROM leasing.RENT_DUE AS R
      JOIN leasing.LEASE AS L ON L.LeaseID = R.LeaseID
      JOIN leasing.RENTAL_APPLICATION AS AP ON AP.ApplicationID = L.ApplicationID
      JOIN marketing.LISTING AS LI ON LI.ListingID = AP.ListingID
      JOIN marketing.LISTING_AGREEMENT AS A ON A.AgreementID = LI.AgreementID
      WHERE R.DueDate BETWEEN '2026-07-01' AND '2026-12-31'
      GROUP BY A.PropertyID) AS I
FULL OUTER JOIN
     (SELECT PropertyID, SUM(Amount) AS ExpensesH2
      FROM finance.EXPENSE
      WHERE IncurredOn BETWEEN '2026-07-01' AND '2026-12-31'
      GROUP BY PropertyID) AS X ON X.PropertyID = I.PropertyID
ORDER BY PropertyID;
GO

-- Q15. Sale prices per district
-- For each district, how many sale listings were there, and what were the average, lowest and highest asking prices?
SELECT D.DistrictName, COUNT(*) AS Listings,
       CAST(AVG(L.AskingPrice) AS DECIMAL(12,2)) AS AvgPrice,
       MIN(L.AskingPrice) AS MinPrice, MAX(L.AskingPrice) AS MaxPrice
FROM marketing.LISTING AS L
JOIN marketing.LISTING_AGREEMENT AS A ON A.AgreementID = L.AgreementID
JOIN property.PROPERTY AS P ON P.PropertyID = A.PropertyID
JOIN property.BUILDING AS B ON B.BuildingID = P.BuildingID
JOIN property.DISTRICT AS D ON D.DistrictID = B.DistrictID
WHERE L.ListingKind = 'Sale'
GROUP BY D.DistrictName
ORDER BY AvgPrice DESC;
GO

-- Q16. Busiest agents by listings shown
-- Which agents have shown more than 15 different listings in viewings?
SELECT V.AgentID, E.FirstName, E.LastName, COUNT(DISTINCT V.ListingID) AS ListingsShown
FROM marketing.VIEWING AS V
JOIN people.AGENT AS G ON G.AgentID = V.AgentID
JOIN people.EMPLOYEE AS E ON E.EmployeeID = G.EmployeeID
GROUP BY V.AgentID, E.FirstName, E.LastName
HAVING COUNT(DISTINCT V.ListingID) > 15
ORDER BY ListingsShown DESC;
GO

-- Q17. Properties listed both for sale and for rent
-- Which properties have been listed for sale at one time and for rent at another?
SELECT P.PropertyID, P.UnitNo, P.Status
FROM property.PROPERTY AS P
WHERE P.PropertyID IN (SELECT A.PropertyID FROM marketing.LISTING_AGREEMENT AS A
                       JOIN marketing.LISTING AS L ON L.AgreementID = A.AgreementID
                       WHERE L.ListingKind = 'Sale')
  AND P.PropertyID IN (SELECT A.PropertyID FROM marketing.LISTING_AGREEMENT AS A
                       JOIN marketing.LISTING AS L ON L.AgreementID = A.AgreementID
                       WHERE L.ListingKind = 'Rent')
ORDER BY P.PropertyID;
GO

-- Q18. Coverage gaps of the Stanley branch
-- Pair every agent of the Stanley branch with every Alexandria district, then keep only the pairs where the agent has never had a listing.
SELECT G.AgentID, D.DistrictID, D.DistrictName
FROM people.AGENT AS G
JOIN people.EMPLOYEE AS E ON E.EmployeeID = G.EmployeeID
JOIN people.BRANCH AS BR ON BR.BranchID = E.BranchID
CROSS JOIN property.DISTRICT AS D
JOIN property.CITY AS C ON C.CityID = D.CityID
WHERE BR.BranchName = 'Stanley Branch' AND C.CityName = 'Alexandria'
EXCEPT
SELECT L.AgentID, D.DistrictID, D.DistrictName
FROM marketing.LISTING AS L
JOIN marketing.LISTING_AGREEMENT AS A ON A.AgreementID = L.AgreementID
JOIN property.PROPERTY AS P ON P.PropertyID = A.PropertyID
JOIN property.BUILDING AS B ON B.BuildingID = P.BuildingID
JOIN property.DISTRICT AS D ON D.DistrictID = B.DistrictID
ORDER BY AgentID, DistrictID;
GO

-- Q19. Sales closed per agent, including agents with none
-- How many sales has every agent closed? Agents with no sale must still appear with 0.
SELECT G.AgentID, E.FirstName, E.LastName, COUNT(S.SaleID) AS SalesClosed
FROM sales.SALE_CONTRACT AS S
JOIN sales.OFFER AS O ON O.OfferID = S.OfferID
JOIN marketing.LISTING AS L ON L.ListingID = O.ListingID
RIGHT JOIN people.AGENT AS G ON G.AgentID = L.AgentID
JOIN people.EMPLOYEE AS E ON E.EmployeeID = G.EmployeeID
GROUP BY G.AgentID, E.FirstName, E.LastName
ORDER BY SalesClosed, G.AgentID;
GO

-- Q20. Colleagues with the same supervisor
-- Which employees have the same supervisor as employee 5 (Mona Morsy)?
SELECT EmployeeID, FirstName, LastName, JobTitle
FROM people.EMPLOYEE
WHERE SupervisorID = (SELECT SupervisorID FROM people.EMPLOYEE WHERE EmployeeID = 5)
  AND EmployeeID <> 5
ORDER BY EmployeeID;
GO

-- Q21. Clients with an accepted offer
-- Which clients have at least one accepted offer?
SELECT C.ClientID, C.FirstName, C.LastName, C.Email
FROM people.CLIENT AS C
WHERE EXISTS (SELECT * FROM sales.OFFER AS O
              WHERE O.ClientID = C.ClientID AND O.Status = 'Accepted')
ORDER BY C.ClientID;
GO
