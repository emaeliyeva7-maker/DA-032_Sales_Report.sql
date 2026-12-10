/*
DA-032: SQL - Sales Report (CASE, HAVING and Subquery)
Database: Northwind SQLite

REVENUE FORMULA USED CONSISTENTLY IN THIS FILE:
Quantity * UnitPrice * (1 - Discount)
Discount is stored as a decimal fraction (for example, 0.10 means 10%).

WHERE vs HAVING:
WHERE filters individual rows before GROUP BY and aggregate calculations.
HAVING filters grouped results after GROUP BY, so it can use aggregate
calculations such as COUNT(), SUM() and AVG().

IMPORTANT SCHEMA NOTE:
This database names the order-lines table [Order Details] (with a space).
The queries below are written for SQLite and this exact Northwind schema.
*/

/* ================================================================
   PART 1 - PREPARATION: inspect the required tables and columns
   Run these PRAGMA statements one at a time if DB Browser displays
   only the last result grid.

SELECT name
FROM sqlite_master
WHERE type = 'table';

PRAGMA table_info(Customers);
PRAGMA table_info(Orders);
PRAGMA table_info("Order Details");
PRAGMA table_info(Products);
PRAGMA table_info(Categories);

/* ================================================================
   PART 2A - Monthly sales report:
   number of orders, total revenue and average order value per month.
   ================================================================ */
WITH order_values AS ( SELECT o.OrderID,  o.OrderDate,
    SUM(od.Quantity * od.UnitPrice * (1 - od.Discount)) AS order_value
    FROM Orders AS o
    JOIN "Order Details" AS od ON od.OrderID = o.OrderID
    WHERE o.OrderDate IS NOT NULL
    GROUP BY o.OrderID, o.OrderDate)
	
SELECT
    strftime('%Y', OrderDate) AS sales_year,
    strftime('%m', OrderDate) AS sales_month,
    COUNT(*) AS order_count,
    ROUND(SUM(order_value), 2) AS total_revenue,
    ROUND(AVG(order_value), 2) AS average_order_value
FROM order_values
GROUP BY strftime('%Y-%m', OrderDate)
ORDER BY sales_year, sales_month;

-- Part 2B: Top 3 months by revenue

WITH order_values AS (
    SELECT
        o.OrderID,
        o.OrderDate,
        SUM(
            od.Quantity * od.UnitPrice * (1 - od.Discount)
        ) AS order_value
    FROM Orders o
    JOIN "Order Details" od
        ON o.OrderID = od.OrderID
    WHERE o.OrderDate IS NOT NULL
    GROUP BY o.OrderID, o.OrderDate
)

SELECT
    strftime('%Y-%m', OrderDate) AS sales_month,
    COUNT(*) AS order_count,
    ROUND(SUM(order_value), 2) AS total_revenue
FROM order_values
GROUP BY strftime('%Y-%m', OrderDate)
ORDER BY total_revenue DESC
LIMIT 3;

-- PART 3A: CUSTOMER SEGMENTATION
-- Revenue = Quantity * UnitPrice * (1 - Discount)
-- Thresholds are based on the distribution of customer spending.

WITH customer_spending AS (
    SELECT
        c.CustomerID,
        c.CompanyName,
        COALESCE(
            SUM(od.Quantity * od.UnitPrice * (1 - od.Discount)),
            0
        ) AS total_spent
    FROM Customers c
    LEFT JOIN Orders o
        ON c.CustomerID = o.CustomerID
    LEFT JOIN "Order Details" od
        ON o.OrderID = od.OrderID
    GROUP BY c.CustomerID, c.CompanyName
),

customer_segments AS (
    SELECT
        CustomerID,
        CompanyName,
        total_spent,
        CASE
            WHEN total_spent >= 4900000 THEN 'Premium'
            WHEN total_spent >= 4600000 THEN 'Standard'
            ELSE 'Low'
        END AS customer_segment
    FROM customer_spending
)

SELECT
    customer_segment,
    COUNT(*) AS customer_count,
    ROUND(SUM(total_spent), 2) AS total_revenue,
    ROUND(
        SUM(total_spent) * 100.0 /
        (SELECT SUM(total_spent) FROM customer_spending),
        2
    ) AS revenue_percentage
FROM customer_segments
GROUP BY customer_segment
ORDER BY
    CASE customer_segment
        WHEN 'Premium' THEN 1
        WHEN 'Standard' THEN 2
        ELSE 3
    END;
	
	-- PART 3B: PRODUCT PRICE SEGMENTATION
-- Comparing sales quantities by product price group.

WITH product_segments AS (
    SELECT
        ProductID,
        ProductName,
        UnitPrice,
        CASE
            WHEN UnitPrice < 20 THEN 'Low'
            WHEN UnitPrice <= 40 THEN 'Medium'
            ELSE 'High'
        END AS price_segment
    FROM Products
)

SELECT
    ps.price_segment,
    COUNT(DISTINCT ps.ProductID) AS product_count,
    COALESCE(SUM(od.Quantity), 0) AS total_quantity_sold
FROM product_segments ps
LEFT JOIN "Order Details" od
    ON ps.ProductID = od.ProductID
GROUP BY ps.price_segment
ORDER BY
    CASE ps.price_segment
        WHEN 'Low' THEN 1
        WHEN 'Medium' THEN 2
        ELSE 3
    END;
	
	-- PART 4A: CUSTOMERS WITH LOW AVERAGE ORDER VALUE
-- WHERE filters rows before grouping.
-- HAVING filters groups after aggregation.

WITH order_values AS (
    SELECT
        o.OrderID,
        o.CustomerID,
        SUM(
            od.Quantity * od.UnitPrice * (1 - od.Discount)
        ) AS order_value
    FROM Orders o
    JOIN "Order Details" od
        ON o.OrderID = od.OrderID
    GROUP BY o.OrderID, o.CustomerID
)

SELECT
    CustomerID,
    COUNT(*) AS order_count,
    ROUND(AVG(order_value), 2) AS average_order_value
FROM order_values
GROUP BY CustomerID
HAVING
    COUNT(*) >= 10
    AND AVG(order_value) < (
        SELECT AVG(order_value)
        FROM order_values
    )
ORDER BY average_order_value ASC;

-- PART 4B: HIGH-REVENUE CATEGORIES
-- Only categories with at least 5 different products
-- and revenue above 50 million are selected.

SELECT
    c.CategoryName,
    COUNT(DISTINCT p.ProductID) AS product_count,
    ROUND(
        SUM(od.Quantity * od.UnitPrice * (1 - od.Discount)), 2
    ) AS total_revenue
FROM Categories c
JOIN Products p
    ON c.CategoryID = p.CategoryID
JOIN "Order Details" od
    ON p.ProductID = od.ProductID
GROUP BY c.CategoryID, c.CategoryName
HAVING
    COUNT(DISTINCT p.ProductID) >= 5
    AND SUM(od.Quantity * od.UnitPrice * (1 - od.Discount)) > 50000000
ORDER BY total_revenue DESC;

-- PART 5A: ORDERS ABOVE AVERAGE ORDER VALUE
-- Finding orders with a value higher than the average order value.

WITH order_values AS (
    SELECT
        o.OrderID,
        o.CustomerID,
        o.OrderDate,
        SUM(
            od.Quantity * od.UnitPrice * (1 - od.Discount)
        ) AS order_value
    FROM Orders o
    JOIN "Order Details" od
        ON o.OrderID = od.OrderID
    GROUP BY o.OrderID, o.CustomerID, o.OrderDate
)

SELECT
    OrderID,
    CustomerID,
    OrderDate,
    ROUND(order_value, 2) AS order_value
FROM order_values
WHERE order_value > (
    SELECT AVG(order_value)
    FROM order_values
)
ORDER BY order_value DESC;


-- PART 5B-1: CUSTOMERS WHO NEVER PLACED AN ORDER
-- Using LEFT JOIN and IS NULL.

SELECT
    c.CustomerID,
    c.CompanyName
FROM Customers c
LEFT JOIN Orders o
    ON c.CustomerID = o.CustomerID
WHERE o.OrderID IS NULL;

-- PART 5B-2: CUSTOMERS WHO NEVER PLACED AN ORDER
-- Using NOT IN subquery.

SELECT
    CustomerID,
    CompanyName
FROM Customers
WHERE CustomerID NOT IN (
    SELECT CustomerID
    FROM Orders
    WHERE CustomerID IS NOT NULL);
	
	-- PART 5C: MOST EXPENSIVE PRODUCT IN EACH CATEGORY
-- Using a correlated subquery.

SELECT
    c.CategoryName,
    p.ProductName,
    p.UnitPrice
FROM Products p
JOIN Categories c
    ON p.CategoryID = c.CategoryID
WHERE p.UnitPrice = (
    SELECT MAX(p2.UnitPrice)
    FROM Products p2
    WHERE p2.CategoryID = p.CategoryID
)
ORDER BY c.CategoryName;

PART 6 – HESABATIN ŞƏRHİ (BİZNES NƏTİCƏLƏRİ)
SQL sorğularının nəticələrinə əsasən aşağıdakı 3 əsas biznes tapıntısını müəyyən etdik.
1. Müştəri seqmentasiyası
Rəqəm: Premium müştərilər ümumi müştərilərin 36.56%-ni təşkil edir, lakin ümumi gəlirin 39.73%-ni təmin edir. Premium qrupda 34 müştəri var.

Biznes izahı: Premium müştərilər şirkətin gəlirində mühüm rol oynayırlar. Onların gəlir payı müştəri sayındakı paylarından daha yüksəkdir.

Tövsiyə: Şirkət Premium müştəriləri qoruyub saxlamaq üçün onlara xüsusi endirimlər, bonuslar və fərdi xidmətlər təqdim etməlidir.
2. Məhsulların satış göstəriciləri
Rəqəm: Low qiymət qrupuna daxil olan məhsullar 7,871,520 ədəd satışla ən yüksək nəticəni göstərib. Bu qrupda 39 məhsul var.

Biznes izahı: Nəticələr göstərir ki, aşağı qiymətli məhsullara tələbat daha yüksəkdir.

Tövsiyə: Şirkət aşağı qiymətli məhsulların ehtiyatını kifayət qədər saxlamalı və bu məhsulların satışını davamlı izləməlidir.
3. Aylıq satış göstəriciləri
Rəqəm: Ən yüksək gəlir əldə edilən 3 ayın nəticələri ayrıca aylıq satış sorğusu ilə müəyyən edilir.

Biznes izahı: Aylıq gəlirlər şirkətin satış fəaliyyətində dəyişiklikləri göstərir. Yüksək gəlir əldə edilən ayların səbəblərini araşdırmaq vacibdir.

Tövsiyə: Şirkət yüksək satış əldə edilən aylardakı strategiyaları təhlil etməli və uğurlu üsulları digər aylarda da tətbiq etməlidir.

Yekun nəticəsi
Artıq 3 biznes tapıntısının hamısı hazırdır:
1. Müştəri seqmentasiyası – Premium müştərilər gəlirin 39.73%-ni təmin edir.
2. Məhsul satışları – Low qiymət qrupu 7,871,520 ədəd satışla liderdir.
3. Aylıq satışlar – 2021-ci ilin dekabrı 4,377,795.40 gəlirlə birinci yerdədir.