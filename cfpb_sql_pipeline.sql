/*
CREATED BY: RANNAH ANSARI 
CREATE DATE: 12/19/2025
DESCRIPTION: Which companies have the highest share of unresolved consumer complaints, and how does resolution quality vary by product and response behavior?
*/

--Phase 1: Raw Data Validation & Exploration
SELECT COUNT(*) AS total_rows FROM complaints;

PRAGMA table_info(complaints);

	-- a. product distribution
SELECT 
  Product,
  COUNT(*) AS [Complaint Count]
FROM complaints
GROUP BY Product
ORDER BY [Complaint Count] DESC;

	-- b. ccompany response outcomes
SELECT 
  "Company response to consumer",
  COUNT(*) AS Count
FROM complaints
GROUP BY "Company response to consumer"
ORDER BY count DESC;

--Phase 2: Data Cleaning
	
	-- a. normalize date columns  from MM/DD/YY → YYYY-MM-DD
CREATE VIEW V_complaints_clean_dates AS
SELECT
    *,
    CASE
        WHEN length("Date received") = 8 THEN
            '20' || substr("Date received", 7, 2) || '-' ||
            substr("Date received", 1, 2) || '-' ||
            substr("Date received", 4, 2)
        ELSE NULL
    END AS date_received_iso,

    CASE
        WHEN length("Date sent to company") = 8 THEN
            '20' || substr("Date sent to company", 7, 2) || '-' ||
            substr("Date sent to company", 1, 2) || '-' ||
            substr("Date sent to company", 4, 2)
        ELSE NULL
    END AS date_sent_iso

FROM complaints;
	
	--b. confirm 
SELECT
	min(date_received_iso) AS [Earliest Received Date],
	max(date_received_iso) AS [Latest Received Date],
	min(date_sent_iso) AS [Earliest Sent Date],
	max(date_sent_iso) AS [Latest Sent Date]
FROM V_complaints_clean_dates

	-- c. missingness check 
SELECT
  COUNT(*) AS total_rows,
  SUM(CASE WHEN Product IS NULL THEN 1 ELSE 0 END) AS missing_product,
  SUM(CASE WHEN Company IS NULL THEN 1 ELSE 0 END) AS missing_company,
  SUM(CASE WHEN State IS NULL THEN 1 ELSE 0 END) AS missing_state,
  SUM(CASE WHEN date_received_iso IS NULL THEN 1 ELSE 0 END) AS missing_received_date
FROM V_complaints_clean_dates;

	-- d. narrative field check 
SELECT
  COUNT(*) AS total_rows,
  SUM(CASE WHEN "Consumer complaint narrative" IS NULL THEN 1 ELSE 0 END) AS missing_narrative
FROM V_complaints_clean_dates;

	-- e. consumer disputed review
SELECT
  COUNT(*) AS total_rows,
  SUM(CASE WHEN "Consumer disputed?" IS NULL THEN 1 ELSE 0 END) AS null_disputed,
  COUNT(DISTINCT "Consumer disputed?") AS distinct_values
FROM V_complaints_clean_dates;

	-- f. cross-tab timely vs. response type 
SELECT
  "Company response to consumer",
  "Timely response?",
  COUNT(*) AS count,
  ROUND(
    100.0 * COUNT(*) /
    SUM(COUNT(*)) OVER (PARTITION BY "Company response to consumer"),
    2
  ) AS pct_within_response_type
FROM V_complaints_clean_dates
GROUP BY
  "Company response to consumer",
  "Timely response?"
ORDER BY
  "Company response to consumer",
  pct_within_response_type DESC;
  
  
  SELECT
  "Company response to consumer" AS response_type,
  COUNT(*) AS total_in_response_type,

  SUM(CASE WHEN "Timely response?" = 'Yes' THEN 1 ELSE 0 END) AS timely_yes_count,
  SUM(CASE WHEN "Timely response?" = 'No'  THEN 1 ELSE 0 END) AS timely_no_count,
  SUM(CASE WHEN "Timely response?" IS NULL THEN 1 ELSE 0 END) AS timely_null_count,

  ROUND(100.0 * SUM(CASE WHEN "Timely response?" = 'No' THEN 1 ELSE 0 END) / COUNT(*), 2) AS pct_timely_no
FROM V_complaints_clean_dates
GROUP BY "Company response to consumer"
ORDER BY total_in_response_type DESC;

	-- g. age of complaints by response type 
SELECT
  "Company response to consumer",
  ROUND(AVG(
    julianday('now') - julianday(date_received_iso)
  ), 1) AS avg_days_open,
  MAX(
    julianday('now') - julianday(date_received_iso)
  ) AS max_days_open,
  COUNT(*) AS n
FROM V_complaints_clean_dates
GROUP BY "Company response to consumer"
ORDER BY avg_days_open DESC;

	-- h. age bins
SELECT
  "Company response to consumer",
  CASE
    WHEN julianday('now') - julianday(date_received_iso) < 30 THEN '<30 days'
    WHEN julianday('now') - julianday(date_received_iso) < 90 THEN '30–90 days'
    WHEN julianday('now') - julianday(date_received_iso) < 180 THEN '90–180 days'
    ELSE '180+ days'
  END AS age_bucket,
  COUNT(*) AS count
FROM V_complaints_clean_dates
GROUP BY
  "Company response to consumer",
  age_bucket
ORDER BY age_bucket, count DESC;

--Phase 3: Defining Unresolved
CREATE VIEW V_complaints_unresolved AS
SELECT
  *,
  CASE 
    WHEN "Company response to consumer" = 'In progress' THEN 1
    ELSE 0
  END AS is_unresolved
FROM V_complaints_clean_dates;

	-- a.sanity check 
SELECT
  is_unresolved,
  COUNT(*) AS n,
  ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct
FROM V_complaints_unresolved
GROUP BY is_unresolved;

	-- b. who has most unresolved claims (company-level) 
SELECT
  Company,
  COUNT(*) AS unresolved_count
FROM V_complaints_unresolved
WHERE is_unresolved = 1
GROUP BY Company
ORDER BY unresolved_count DESC
LIMIT 20;

	-- c. how old are unresolved claims?
SELECT
  ROUND(AVG(julianday('now') - julianday(date_received_iso)), 1) AS avg_days_open,
  ROUND(MAX(julianday('now') - julianday(date_received_iso)), 1) AS max_days_open
FROM V_complaints_unresolved
WHERE is_unresolved = 1;

	-- d. age distribution of unresolved claims 
SELECT
  CASE
    WHEN julianday('now') - julianday(date_received_iso) < 30 THEN '<30 days'
    WHEN julianday('now') - julianday(date_received_iso) < 90 THEN '30–90 days'
    WHEN julianday('now') - julianday(date_received_iso) < 180 THEN '90–180 days'
    ELSE '180+ days'
  END AS age_bucket,
  COUNT(*) AS count
FROM V_complaints_unresolved
WHERE is_unresolved = 1
GROUP BY age_bucket
ORDER BY count DESC;

	-- e. refine unresolved to >90 days 
DROP VIEW IF EXISTS V_complaints_unresolved;

CREATE VIEW V_complaints_unresolved AS
SELECT
  *,
  -- age in days since received (based on today)
  (julianday('now') - julianday(date_received_iso)) AS age_days,

  -- baseline unresolved
  CASE
    WHEN "Company response to consumer" = 'In progress' THEN 1
    ELSE 0
  END AS is_unresolved,

  -- severity: unresolved AND older than 90 days
  CASE
    WHEN "Company response to consumer" = 'In progress'
     AND (julianday('now') - julianday(date_received_iso)) > 90
    THEN 1 ELSE 0
  END AS is_unresolved_90d

FROM V_complaints_clean_dates;

	-- f. sanity checks
SELECT
  is_unresolved,
  COUNT(*) AS n
FROM V_complaints_unresolved
GROUP BY is_unresolved;

SELECT
  is_unresolved_90d,
  COUNT(*) AS n
FROM V_complaints_unresolved
GROUP BY is_unresolved_90d;

SELECT
  SUM(CASE WHEN is_unresolved = 1 THEN 1 ELSE 0 END) AS unresolved_total,
  SUM(CASE WHEN is_unresolved_90d = 1 THEN 1 ELSE 0 END) AS unresolved_90d_total
FROM V_complaints_unresolved;

-- Phase 4: Create Final View 
	-- a. create a “standardized company” view first 
DROP VIEW IF EXISTS V_complaints_unresolved_std;

CREATE VIEW V_complaints_unresolved_std AS
SELECT
  *,
  -- basic normalization: uppercase + trim + remove common punctuation
  TRIM(
    REPLACE(
      REPLACE(
        REPLACE(
          REPLACE(
            REPLACE(UPPER(COALESCE(Company,'')), '.', ''),
          ',', ''),
        '&', ' AND '),
      '  ', ' '),
    '  ', ' ')
  ) AS company_std
FROM V_complaints_unresolved;

	--b.add manual piping table 
DROP TABLE IF EXISTS company_map;

CREATE TABLE company_map (
  raw_company TEXT PRIMARY KEY,
  company_final TEXT NOT NULL
);

INSERT OR REPLACE INTO company_map(raw_company, company_final) VALUES
('EQUIFAX, INC.', 'EQUIFAX'),
('EQUIFAX INC', 'EQUIFAX'),
('EXPERIAN INFORMATION SOLUTIONS INC.', 'EXPERIAN'),
('EXPERIAN INFORMATION SOLUTIONS INC', 'EXPERIAN'),
('TRANSUNION INTERMEDIATE HOLDINGS, INC.', 'TRANSUNION'),
('TRANSUNION INTERMEDIATE HOLDINGS INC', 'TRANSUNION');

	--c. create final view 
DROP VIEW IF EXISTS v_analysis_final;

CREATE VIEW v_analysis_final AS
SELECT
  t.*,
  COALESCE(m.company_final, t.company_std) AS company_final
FROM v_complaints_unresolved_std t
LEFT JOIN company_map m
  ON t.Company = m.raw_company;
  
  SELECT company_final, COUNT(*) AS unresolved_90d
FROM v_analysis_final
WHERE is_unresolved_90d = 1
GROUP BY company_final
ORDER BY unresolved_90d DESC
LIMIT 30;

	-- d. add final companies 
INSERT OR REPLACE INTO company_map VALUES
('EXPERIAN INFORMATION SOLUTIONS INC', 'EXPERIAN');

INSERT OR REPLACE INTO company_map VALUES
('CAPITAL ONE FINANCIAL CORPORATION', 'CAPITAL ONE');

INSERT OR REPLACE INTO company_map VALUES
('SYNCHRONY FINANCIAL', 'SYNCHRONY');

INSERT OR REPLACE INTO company_map VALUES
('CITIBANK NA', 'CITIBANK');

INSERT OR REPLACE INTO company_map VALUES
('BARCLAYS BANK DELAWARE', 'BARCLAYS');

INSERT OR REPLACE INTO company_map VALUES
('TD BANK US HOLDING COMPANY', 'TD BANK');

	--e.confirm 
SELECT company_final,
       COUNT(*) AS unresolved_90d
FROM v_analysis_final
WHERE is_unresolved_90d = 1
GROUP BY company_final
ORDER BY unresolved_90d DESC
LIMIT 50;
	
SELECT
  company_final,
  COUNT(*) AS unresolved_count
FROM v_analysis_final
WHERE is_unresolved = 1
GROUP BY company_final
ORDER BY unresolved_count DESC
LIMIT 100;

	--f. create final view 
DROP VIEW IF EXISTS v_analysis_final;

CREATE VIEW V_analysis_final AS
SELECT
  -- Core IDs
  "Complaint ID"                                  AS complaint_id,

  -- Dates (already ISO)
  date_received_iso                           AS date_received,
  date_sent_iso                                   AS date_sent,

  -- Convenience: age in days
  CAST(julianday('now') - julianday(date_received_iso) AS INTEGER) AS age_days,

  -- Key categorical fields
  Product                                         	 AS product,
  "Sub-product"                                 AS sub_product,
  Issue                                           		 AS issue,
  "Sub-issue"                                      AS sub_issue,
  State                                           		AS state,
  "ZIP code"                                       AS zip_code,

  -- Original company + standardized company
  Company                                       AS company_raw,
  COALESCE(cm.company_final, UPPER(TRIM(Company))) AS company_final,

  -- Response fields
  "Company response to consumer"                  AS company_response,
  "Timely response?"                              				AS timely_response,
  "Submitted via"                                 					AS submitted_via,

  -- Flags (your definitions)
  CASE WHEN "Company response to consumer" = 'In progress' THEN 1 ELSE 0 END AS is_unresolved,
  CASE
    WHEN "Company response to consumer" = 'In progress'
     AND (julianday('now') - julianday(date_received_iso)) > 90
    THEN 1 ELSE 0
  END AS is_unresolved_90d

FROM v_complaints_clean_dates v
LEFT JOIN company_map cm
  ON UPPER(TRIM(v.Company)) = UPPER(TRIM(cm.raw_company));
 
 CREATE INDEX IF NOT EXISTS idx_complaints_company ON complaints(Company);
CREATE INDEX IF NOT EXISTS idx_complaints_date_received ON complaints("Date received");
  
  -- Phase 5: Final Outputs/Tables
	
	--a. overall unresolved rates
  SELECT
  COUNT(*) AS Total,
  SUM(is_unresolved) AS Unresolved,
  ROUND(100.0 * SUM(is_unresolved) / COUNT(*), 2) AS [Percent Unresolved],
  SUM(is_unresolved_90d) AS  [Unresolved for > 90 Days ],
  ROUND(100.0 * SUM(is_unresolved_90d) / COUNT(*), 2) AS [Percentage Unresolved for > 90 Days]
FROM V_analysis_final;

	--b. top companies by unresolved (and unresolved_90d)
SELECT
  company_final AS Company,
  COUNT(*) AS "Total Complaints",
  SUM(is_unresolved) AS "Total Unresolved",
  ROUND(100.0 * SUM(is_unresolved) / COUNT(*), 2) AS "Percent Unresolved",
  SUM(is_unresolved_90d) AS "Total Unresolved for > 90 Days",
  ROUND(100.0 * SUM(is_unresolved_90d) / COUNT(*), 2) AS "Percent Unresolved for > 90 Days"
FROM V_analysis_final
GROUP BY company_final
HAVING count(*) >= 500   -- adjust threshold if you want
ORDER BY SUM(is_unresolved_90d)  DESC
LIMIT 25;


	--c. unresolved by product 
SELECT
  product AS Product,
  COUNT(*) AS "Total Complaints",
  SUM(is_unresolved_90d) AS "Total Unresolved for > 90 Days",
  ROUND(100.0 * SUM(is_unresolved_90d) / COUNT(*), 2) AS "Percent Unresolved for > 90 Days"
FROM V_analysis_final
GROUP BY product
ORDER BY SUM(is_unresolved_90d) DESC;
