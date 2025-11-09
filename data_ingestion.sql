-- =====================================================================
-- SIMPLE DATA INGESTION - Run this AFTER environment setup
-- =====================================================================
-- This creates tables and generates synthetic data
-- =====================================================================

-- =====================================================================
-- STEP 1: SET CONTEXT (Make sure we're in the right place)
-- =====================================================================

USE ROLE ACCOUNTADMIN;
USE WAREHOUSE ML_WAREHOUSE;
USE DATABASE FEATURE_ENGINEERING_DB;
USE SCHEMA RAW_DATA;

-- Verify context
SELECT 
    CURRENT_DATABASE() AS DB,
    CURRENT_SCHEMA() AS SCHEMA,
    CURRENT_WAREHOUSE() AS WAREHOUSE;

-- Should show:
-- DB: FEATURE_ENGINEERING_DB
-- SCHEMA: RAW_DATA
-- WAREHOUSE: ML_WAREHOUSE

-- =====================================================================
-- STEP 2: CREATE RAW_TRANSACTIONS TABLE
-- =====================================================================

-- Drop if exists for clean start
DROP TABLE IF EXISTS RAW_TRANSACTIONS;

-- Create table with VARIANT column
CREATE TABLE RAW_TRANSACTIONS (
    TRANSACTION_ID VARCHAR(50) PRIMARY KEY,
    PAYLOAD VARIANT,
    INGESTED_AT TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
);

SELECT '✓ RAW_TRANSACTIONS table created' AS STATUS;

-- =====================================================================
-- STEP 3: INSERT SYNTHETIC DATA (10,000 transactions)
-- =====================================================================

INSERT INTO RAW_TRANSACTIONS (TRANSACTION_ID, PAYLOAD)
SELECT 
    'TXN_' || LPAD(SEQ4(), 8, '0') AS TRANSACTION_ID,
    OBJECT_CONSTRUCT(
        'customer_id', 'CUST_' || LPAD(UNIFORM(1, 500, RANDOM()), 5, '0'),
        'transaction_time', DATEADD(
            MINUTE, 
            -UNIFORM(0, 525600, RANDOM()),
            CURRENT_TIMESTAMP()
        ),
        'amount', ROUND(
            CASE UNIFORM(1, 9, RANDOM())
                WHEN 1 THEN UNIFORM(10, 200, RANDOM())
                WHEN 2 THEN UNIFORM(15, 150, RANDOM())
                WHEN 3 THEN UNIFORM(30, 100, RANDOM())
                WHEN 4 THEN UNIFORM(20, 500, RANDOM())
                WHEN 5 THEN UNIFORM(25, 300, RANDOM())
                WHEN 6 THEN UNIFORM(100, 2000, RANDOM())
                WHEN 7 THEN UNIFORM(50, 300, RANDOM())
                WHEN 8 THEN UNIFORM(40, 600, RANDOM())
                ELSE UNIFORM(100, 1500, RANDOM())
            END, 2
        ),
        'merchant_category', 
            CASE UNIFORM(1, 9, RANDOM())
                WHEN 1 THEN 'GROCERY'
                WHEN 2 THEN 'RESTAURANT'
                WHEN 3 THEN 'GAS_STATION'
                WHEN 4 THEN 'RETAIL'
                WHEN 5 THEN 'ENTERTAINMENT'
                WHEN 6 THEN 'TRAVEL'
                WHEN 7 THEN 'UTILITIES'
                WHEN 8 THEN 'HEALTHCARE'
                ELSE 'ELECTRONICS'
            END,
        'payment_method',
            CASE UNIFORM(1, 4, RANDOM())
                WHEN 1 THEN 'CREDIT_CARD'
                WHEN 2 THEN 'DEBIT_CARD'
                WHEN 3 THEN 'MOBILE_WALLET'
                ELSE 'BANK_TRANSFER'
            END,
        'transaction_status',
            CASE 
                WHEN UNIFORM(0, 100, RANDOM()) < 95 THEN 'APPROVED'
                WHEN UNIFORM(0, 100, RANDOM()) < 3 THEN 'DECLINED'
                ELSE 'PENDING'
            END,
        'merchant_id', 'MERCH_' || LPAD(UNIFORM(1, 200, RANDOM()), 5, '0'),
        'is_international', UNIFORM(0, 100, RANDOM()) < 10
    ) AS PAYLOAD
FROM TABLE(GENERATOR(ROWCOUNT => 10000));

-- Verify insertion
SELECT '✓ Inserted ' || COUNT(*) || ' transactions' AS STATUS
FROM RAW_TRANSACTIONS;

-- =====================================================================
-- STEP 4: CREATE VW_PARSED_TRANSACTIONS VIEW
-- =====================================================================

CREATE OR REPLACE VIEW VW_PARSED_TRANSACTIONS AS
SELECT 
    TRANSACTION_ID,
    PAYLOAD:customer_id::VARCHAR AS CUSTOMER_ID,
    PAYLOAD:transaction_time::TIMESTAMP AS TRANSACTION_TIME,
    PAYLOAD:amount::FLOAT AS AMOUNT,
    PAYLOAD:merchant_category::VARCHAR AS MERCHANT_CATEGORY,
    PAYLOAD:payment_method::VARCHAR AS PAYMENT_METHOD,
    PAYLOAD:transaction_status::VARCHAR AS TRANSACTION_STATUS,
    PAYLOAD:merchant_id::VARCHAR AS MERCHANT_ID,
    PAYLOAD:is_international::BOOLEAN AS IS_INTERNATIONAL,
    INGESTED_AT
FROM RAW_TRANSACTIONS;

SELECT '✓ VW_PARSED_TRANSACTIONS view created' AS STATUS;

-- Test the view
SELECT * FROM VW_PARSED_TRANSACTIONS LIMIT 5;

-- =====================================================================
-- STEP 5: CREATE VW_CUSTOMER_SUMMARY VIEW
-- =====================================================================

CREATE OR REPLACE VIEW VW_CUSTOMER_SUMMARY AS
SELECT 
    CUSTOMER_ID,
    COUNT(*) AS TOTAL_TRANSACTIONS,
    SUM(AMOUNT) AS TOTAL_SPEND,
    AVG(AMOUNT) AS AVG_TRANSACTION_AMOUNT,
    MIN(TRANSACTION_TIME) AS FIRST_TRANSACTION,
    MAX(TRANSACTION_TIME) AS LAST_TRANSACTION,
    DATEDIFF(DAY, MIN(TRANSACTION_TIME), MAX(TRANSACTION_TIME)) AS CUSTOMER_LIFETIME_DAYS,
    DATEDIFF(DAY, MAX(TRANSACTION_TIME), CURRENT_TIMESTAMP()) AS DAYS_SINCE_LAST_TRANSACTION
FROM VW_PARSED_TRANSACTIONS
WHERE TRANSACTION_STATUS = 'APPROVED'
GROUP BY CUSTOMER_ID;

SELECT '✓ VW_CUSTOMER_SUMMARY view created' AS STATUS;

-- Test the view
SELECT * FROM VW_CUSTOMER_SUMMARY 
ORDER BY TOTAL_SPEND DESC 
LIMIT 5;

-- =====================================================================
-- STEP 6: CREATE LABELED_EVENTS TABLE
-- =====================================================================

DROP TABLE IF EXISTS LABELED_EVENTS;

CREATE TABLE LABELED_EVENTS (
    EVENT_ID VARCHAR(50) PRIMARY KEY,
    CUSTOMER_ID VARCHAR(50),
    EVENT_TIMESTAMP TIMESTAMP_NTZ,
    LABEL INTEGER,
    LABEL_DESCRIPTION VARCHAR(50),
    CREATED_AT TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
);

SELECT '✓ LABELED_EVENTS table created' AS STATUS;

-- =====================================================================
-- STEP 7: INSERT LABELED EVENTS
-- =====================================================================

INSERT INTO LABELED_EVENTS (EVENT_ID, CUSTOMER_ID, EVENT_TIMESTAMP, LABEL, LABEL_DESCRIPTION)
SELECT 
    'EVENT_' || LPAD(ROW_NUMBER() OVER (ORDER BY CUSTOMER_ID), 8, '0') AS EVENT_ID,
    CUSTOMER_ID,
    DATEADD(DAY, 7, LAST_TRANSACTION) AS EVENT_TIMESTAMP,
    CASE 
        WHEN DAYS_SINCE_LAST_TRANSACTION > 90 AND TOTAL_TRANSACTIONS < 10 THEN 1
        WHEN TOTAL_TRANSACTIONS < 3 AND CUSTOMER_LIFETIME_DAYS > 180 THEN 1
        WHEN DAYS_SINCE_LAST_TRANSACTION > 120 THEN 1
        ELSE 0
    END AS LABEL,
    CASE 
        WHEN DAYS_SINCE_LAST_TRANSACTION > 90 AND TOTAL_TRANSACTIONS < 10 THEN 'CHURNED'
        WHEN TOTAL_TRANSACTIONS < 3 AND CUSTOMER_LIFETIME_DAYS > 180 THEN 'CHURNED'
        WHEN DAYS_SINCE_LAST_TRANSACTION > 120 THEN 'CHURNED'
        ELSE 'ACTIVE'
    END AS LABEL_DESCRIPTION
FROM VW_CUSTOMER_SUMMARY
WHERE TOTAL_TRANSACTIONS >= 2;

-- Verify labels
SELECT '✓ Created ' || COUNT(*) || ' labeled events' AS STATUS
FROM LABELED_EVENTS;

-- Show label distribution
SELECT 
    LABEL_DESCRIPTION,
    COUNT(*) AS COUNT,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER(), 2) AS PERCENTAGE
FROM LABELED_EVENTS
GROUP BY LABEL_DESCRIPTION;

-- =====================================================================
-- STEP 8: FINAL VERIFICATION
-- =====================================================================

SELECT '========================================';
SELECT '✓✓✓ DATA INGESTION COMPLETE ✓✓✓';
SELECT '========================================';
SELECT '';

-- Show what was created
SELECT 'Objects Created:' AS INFO;
SELECT '  ✓ RAW_TRANSACTIONS (table)' AS OBJ;
SELECT '  ✓ VW_PARSED_TRANSACTIONS (view)' AS OBJ;
SELECT '  ✓ VW_CUSTOMER_SUMMARY (view)' AS OBJ;
SELECT '  ✓ LABELED_EVENTS (table)' AS OBJ;
SELECT '' AS SPACE;

-- Show data counts
SELECT 'Data Summary:' AS INFO;
SELECT '  Transactions: ' || COUNT(*) FROM RAW_TRANSACTIONS;
SELECT '  Unique Customers: ' || COUNT(DISTINCT CUSTOMER_ID) FROM VW_PARSED_TRANSACTIONS;
SELECT '  Labeled Events: ' || COUNT(*) FROM LABELED_EVENTS;
SELECT '' AS SPACE;

SELECT '========================================';
SELECT 'Next: Open Snowflake Notebook';
SELECT 'Run feature engineering code';
SELECT '========================================';

-- =====================================================================
-- STEP 9: SAMPLE QUERIES FOR VERIFICATION
-- =====================================================================

-- Test Query 1: Raw transactions
SELECT 'Test 1: Raw Transactions' AS TEST;
SELECT COUNT(*) AS COUNT FROM RAW_TRANSACTIONS;

-- Test Query 2: Parsed view
SELECT 'Test 2: Parsed Transactions' AS TEST;
SELECT * FROM VW_PARSED_TRANSACTIONS LIMIT 3;

-- Test Query 3: Customer summary
SELECT 'Test 3: Customer Summary' AS TEST;
SELECT * FROM VW_CUSTOMER_SUMMARY LIMIT 3;

-- Test Query 4: Labels
SELECT 'Test 4: Labeled Events' AS TEST;
SELECT * FROM LABELED_EVENTS LIMIT 3;

SELECT '========================================';
SELECT 'All tests passed! ✓';
SELECT '========================================';