/* =====================================================================
   Telco customer churn analysis (SQL Server / T-SQL)
   Source: IBM Telco Customer Churn sample, 7,043 rows, 21 columns.
   Expected checks are in comments so you can confirm your load worked.
   Using MySQL or PostgreSQL? The logic is the same. Swap TRY_CAST and
   CROSS APPLY (VALUES ...) for CAST and UNION ALL (see notes in section 1 and 5).
   ===================================================================== */


/* ---------------------------------------------------------------------
   1. Load the raw data
   Easiest in SSMS: right-click the database > Tasks > Import Flat File,
   point it at Telco-Customer-Churn.csv, and name the table telco_raw.
   Or create the table and use BULK INSERT.
   TotalCharges is kept as text because 11 rows contain a blank string.
   --------------------------------------------------------------------- */
CREATE TABLE telco_raw (
    customerID        VARCHAR(20)  NOT NULL PRIMARY KEY,
    gender            VARCHAR(10),
    SeniorCitizen     INT,
    Partner           VARCHAR(3),
    Dependents        VARCHAR(3),
    tenure            INT,
    PhoneService      VARCHAR(3),
    MultipleLines     VARCHAR(20),
    InternetService   VARCHAR(20),
    OnlineSecurity    VARCHAR(25),
    OnlineBackup      VARCHAR(25),
    DeviceProtection  VARCHAR(25),
    TechSupport       VARCHAR(25),
    StreamingTV       VARCHAR(25),
    StreamingMovies   VARCHAR(25),
    Contract          VARCHAR(20),
    PaperlessBilling  VARCHAR(3),
    PaymentMethod     VARCHAR(30),
    MonthlyCharges    DECIMAL(8,2),
    TotalCharges      VARCHAR(20),
    Churn             VARCHAR(3)
);

-- BULK INSERT telco_raw
-- FROM 'C:\data\Telco-Customer-Churn.csv'
-- WITH (FIRSTROW = 2, FIELDTERMINATOR = ',', ROWTERMINATOR = '0x0a', CODEPAGE = '65001');

SELECT COUNT(*) AS row_count FROM telco_raw;            -- expect 7043


/* ---------------------------------------------------------------------
   2. Data quality checks
   --------------------------------------------------------------------- */
-- Duplicate customers (expect 0 rows)
SELECT customerID, COUNT(*) AS n
FROM telco_raw
GROUP BY customerID
HAVING COUNT(*) > 1;

-- Blank TotalCharges (expect 11 rows, all with tenure = 0 and Churn = 'No')
SELECT customerID, tenure, MonthlyCharges, TotalCharges, Churn
FROM telco_raw
WHERE LTRIM(RTRIM(TotalCharges)) = '';

-- Distinct values of the categorical columns (spot typos or odd labels)
SELECT 'Contract' AS col, Contract AS val, COUNT(*) AS n FROM telco_raw GROUP BY Contract
UNION ALL
SELECT 'InternetService', InternetService, COUNT(*) FROM telco_raw GROUP BY InternetService
UNION ALL
SELECT 'PaymentMethod', PaymentMethod, COUNT(*) FROM telco_raw GROUP BY PaymentMethod;


/* ---------------------------------------------------------------------
   3. Clean view used by every query below (and by Power BI)
   - TotalCharges: blank -> 0 (these are brand new customers with no bill yet)
   - churn_flag: 1 if the customer left, so averages give the churn rate
   - tenure_bucket plus a sort key so charts and tables order correctly
   --------------------------------------------------------------------- */
GO
CREATE OR ALTER VIEW telco_clean AS
SELECT
    customerID,
    gender,
    SeniorCitizen,
    Partner,
    Dependents,
    tenure,
    PhoneService,
    MultipleLines,
    InternetService,
    OnlineSecurity,
    OnlineBackup,
    DeviceProtection,
    TechSupport,
    StreamingTV,
    StreamingMovies,
    Contract,
    PaperlessBilling,
    PaymentMethod,
    MonthlyCharges,
    COALESCE(TRY_CAST(NULLIF(LTRIM(RTRIM(TotalCharges)), '') AS DECIMAL(10,2)), 0) AS TotalCharges,
    Churn,
    CASE WHEN Churn = 'Yes' THEN 1 ELSE 0 END AS churn_flag,
    CASE WHEN tenure <= 6  THEN '0-6'
         WHEN tenure <= 12 THEN '7-12'
         WHEN tenure <= 24 THEN '13-24'
         WHEN tenure <= 48 THEN '25-48'
         ELSE '49-72' END AS tenure_bucket,
    CASE WHEN tenure <= 6  THEN 1
         WHEN tenure <= 12 THEN 2
         WHEN tenure <= 24 THEN 3
         WHEN tenure <= 48 THEN 4
         ELSE 5 END AS tenure_bucket_sort
FROM telco_raw;
GO


/* ---------------------------------------------------------------------
   4. Headline KPIs
   Expect: 7043 customers, 1869 churned, 26.54%, MRR 456116.60, lost 139130.85
   --------------------------------------------------------------------- */
SELECT
    COUNT(*)                                                    AS customers,
    SUM(churn_flag)                                             AS churned,
    ROUND(100.0 * SUM(churn_flag) / COUNT(*), 2)                AS churn_rate_pct,
    SUM(MonthlyCharges)                                         AS monthly_revenue,
    SUM(CASE WHEN churn_flag = 1 THEN MonthlyCharges END)       AS monthly_revenue_lost,
    ROUND(100.0 * SUM(CASE WHEN churn_flag = 1 THEN MonthlyCharges END)
                / SUM(MonthlyCharges), 1)                       AS revenue_lost_pct,
    AVG(CASE WHEN churn_flag = 1 THEN 1.0 * tenure END)         AS avg_tenure_churned,   -- 18.0
    AVG(CASE WHEN churn_flag = 0 THEN 1.0 * tenure END)         AS avg_tenure_retained   -- 37.6
FROM telco_clean;


/* ---------------------------------------------------------------------
   5. Churn by segment
   The same pattern works for any column. Window function SUM(SUM()) OVER ()
   gives each segment's share of all churn.
   --------------------------------------------------------------------- */
-- 5a. By contract (expect month-to-month 42.7, one year 11.3, two year 2.8)
SELECT
    Contract,
    COUNT(*)                                                         AS customers,
    SUM(churn_flag)                                                  AS churned,
    ROUND(100.0 * SUM(churn_flag) / COUNT(*), 1)                     AS churn_rate_pct,
    ROUND(100.0 * SUM(churn_flag) / SUM(SUM(churn_flag)) OVER (), 1) AS share_of_all_churn_pct,
    SUM(CASE WHEN churn_flag = 1 THEN MonthlyCharges END)            AS monthly_revenue_lost
FROM telco_clean
GROUP BY Contract
ORDER BY churn_rate_pct DESC;

-- 5b. By internet service (expect fiber 41.9, DSL 19.0, none 7.4)
SELECT InternetService,
       COUNT(*) AS customers,
       ROUND(100.0 * AVG(1.0 * churn_flag), 1) AS churn_rate_pct
FROM telco_clean
GROUP BY InternetService
ORDER BY churn_rate_pct DESC;

-- 5c. By payment method (expect electronic check 45.3)
SELECT PaymentMethod,
       COUNT(*) AS customers,
       ROUND(100.0 * AVG(1.0 * churn_flag), 1) AS churn_rate_pct
FROM telco_clean
GROUP BY PaymentMethod
ORDER BY churn_rate_pct DESC;

-- 5d. By tenure bucket, with the running share of all churners
--     (expect 0-6 months 52.9%, 49-72 months 9.5%)
WITH b AS (
    SELECT tenure_bucket, tenure_bucket_sort,
           COUNT(*) AS customers, SUM(churn_flag) AS churned
    FROM telco_clean
    GROUP BY tenure_bucket, tenure_bucket_sort
)
SELECT tenure_bucket, customers, churned,
       ROUND(100.0 * churned / customers, 1) AS churn_rate_pct,
       ROUND(100.0 * SUM(churned) OVER (ORDER BY tenure_bucket_sort)
                   / SUM(churned) OVER (), 1) AS cumulative_share_of_churners_pct
FROM b
ORDER BY tenure_bucket_sort;

-- 5e. Add-on services: churn with vs without each service (internet customers only)
--     Expect online security 14.6 with vs 41.8 without; tech support 15.2 vs 41.6.
--     CROSS APPLY (VALUES ...) unpivots six columns into rows.
--     On MySQL/Postgres use six SELECT ... UNION ALL blocks instead.
SELECT v.service,
       v.has_service,
       COUNT(*) AS customers,
       ROUND(100.0 * AVG(1.0 * t.churn_flag), 1) AS churn_rate_pct
FROM telco_clean AS t
CROSS APPLY (VALUES
    ('Online security',   t.OnlineSecurity),
    ('Online backup',     t.OnlineBackup),
    ('Device protection', t.DeviceProtection),
    ('Tech support',      t.TechSupport),
    ('Streaming TV',      t.StreamingTV),
    ('Streaming movies',  t.StreamingMovies)
) AS v(service, has_service)
WHERE t.InternetService <> 'No'
GROUP BY v.service, v.has_service
ORDER BY v.service, v.has_service;

-- 5f. Contract x internet matrix (the heatmap in the dashboard)
--     Expect month-to-month + fiber = 54.6% on 2,128 customers
SELECT Contract, InternetService,
       COUNT(*) AS customers,
       ROUND(100.0 * AVG(1.0 * churn_flag), 1) AS churn_rate_pct
FROM telco_clean
GROUP BY Contract, InternetService
ORDER BY Contract, InternetService;


/* ---------------------------------------------------------------------
   6. The at-risk segment
   Month-to-month + fiber + electronic check.
   Expect 1307 customers, 60.4% churn, 18.6% of base, 42.2% of all churn,
   68281.50 monthly revenue lost.
   --------------------------------------------------------------------- */
SELECT
    COUNT(*)                                                                AS customers,
    ROUND(100.0 * AVG(1.0 * churn_flag), 1)                                 AS churn_rate_pct,
    ROUND(100.0 * COUNT(*) / (SELECT COUNT(*) FROM telco_clean), 1)         AS pct_of_base,
    ROUND(100.0 * SUM(churn_flag) / (SELECT SUM(churn_flag) FROM telco_clean), 1) AS pct_of_all_churn,
    SUM(CASE WHEN churn_flag = 1 THEN MonthlyCharges ELSE 0 END)            AS monthly_revenue_lost
FROM telco_clean
WHERE Contract = 'Month-to-month'
  AND InternetService = 'Fiber optic'
  AND PaymentMethod = 'Electronic check';


/* ---------------------------------------------------------------------
   7. Find the worst segments automatically
   Every contract x internet x payment combination with at least 100
   customers, ranked by monthly revenue lost.
   --------------------------------------------------------------------- */
WITH seg AS (
    SELECT Contract, InternetService, PaymentMethod,
           COUNT(*) AS customers,
           SUM(churn_flag) AS churned,
           SUM(CASE WHEN churn_flag = 1 THEN MonthlyCharges ELSE 0 END) AS revenue_lost
    FROM telco_clean
    GROUP BY Contract, InternetService, PaymentMethod
    HAVING COUNT(*) >= 100
)
SELECT TOP 10
    RANK() OVER (ORDER BY revenue_lost DESC)    AS rnk,
    Contract, InternetService, PaymentMethod,
    customers, churned,
    ROUND(100.0 * churned / customers, 1)       AS churn_rate_pct,
    revenue_lost
FROM seg
ORDER BY rnk;
