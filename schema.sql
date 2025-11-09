
USE ROLE ACCOUNTADMIN;

SELECT 'Using role: ' || CURRENT_ROLE() AS STATUS;

-- =====================================================================
-- STEP 2: CREATE OR USE WAREHOUSE
-- =====================================================================

-- Check if ML_WAREHOUSE exists, if not create it
CREATE WAREHOUSE IF NOT EXISTS ML_WAREHOUSE
WITH 
    WAREHOUSE_SIZE = 'MEDIUM'
    AUTO_SUSPEND = 300
    AUTO_RESUME = TRUE
    INITIALLY_SUSPENDED = FALSE;

-- Use the warehouse
USE WAREHOUSE ML_WAREHOUSE;

SELECT 'Using warehouse: ' || CURRENT_WAREHOUSE() AS STATUS;

-- =====================================================================
-- STEP 3: CREATE DATABASE
-- =====================================================================

-- Drop existing database if you want a clean start (CAREFUL!)
-- DROP DATABASE IF EXISTS FEATURE_ENGINEERING_DB CASCADE;

-- Create database
CREATE DATABASE IF NOT EXISTS FEATURE_ENGINEERING_DB;

-- Use the database
USE DATABASE FEATURE_ENGINEERING_DB;

SELECT 'Using database: ' || CURRENT_DATABASE() AS STATUS;

-- =====================================================================
-- STEP 4: CREATE SCHEMAS
-- =====================================================================

-- Create RAW_DATA schema
CREATE SCHEMA IF NOT EXISTS RAW_DATA;

-- Create FEATURE_STORE schema
CREATE SCHEMA IF NOT EXISTS FEATURE_STORE;

-- Create MODELS schema
CREATE SCHEMA IF NOT EXISTS MODELS;

-- Create METADATA schema
CREATE SCHEMA IF NOT EXISTS METADATA;

-- Use RAW_DATA schema as default
USE SCHEMA RAW_DATA;

SELECT 'Using schema: ' || CURRENT_SCHEMA() AS STATUS;

-- =====================================================================
-- STEP 5: VERIFY EVERYTHING WAS CREATED
-- =====================================================================

SELECT '========================================';
SELECT 'ENVIRONMENT VERIFICATION';
SELECT '========================================';

-- Show databases
SELECT 'Databases:' AS INFO;
SHOW DATABASES LIKE 'FEATURE_ENGINEERING_DB';

-- Show schemas
SELECT 'Schemas:' AS INFO;
SHOW SCHEMAS IN DATABASE FEATURE_ENGINEERING_DB;

-- Show warehouses
SELECT 'Warehouses:' AS INFO;
SHOW WAREHOUSES LIKE 'ML_WAREHOUSE';

-- Show current context
SELECT 'Current Context:' AS INFO;
SELECT 
    CURRENT_ROLE() AS ROLE,
    CURRENT_WAREHOUSE() AS WAREHOUSE,
    CURRENT_DATABASE() AS DATABASE,
    CURRENT_SCHEMA() AS SCHEMA;

-- =====================================================================
-- STEP 6: CREATE FILE FORMATS
-- =====================================================================

USE SCHEMA RAW_DATA;

-- JSON format
CREATE OR REPLACE FILE FORMAT JSON_FORMAT
    TYPE = 'JSON'
    COMPRESSION = 'AUTO'
    STRIP_OUTER_ARRAY = TRUE;

-- CSV format
CREATE OR REPLACE FILE FORMAT CSV_FORMAT
    TYPE = 'CSV'
    FIELD_DELIMITER = ','
    SKIP_HEADER = 1
    NULL_IF = ('NULL', 'null', '');

SELECT 'File formats created' AS STATUS;

-- =====================================================================
-- STEP 7: CREATE STAGES
-- =====================================================================

-- Model stage
USE SCHEMA MODELS;
CREATE OR REPLACE STAGE MODEL_STAGE
    DIRECTORY = (ENABLE = TRUE);

-- Stored procedure stage
USE SCHEMA RAW_DATA;
CREATE OR REPLACE STAGE SPROC_STAGE
    DIRECTORY = (ENABLE = TRUE);

SELECT 'Stages created' AS STATUS;

-- =====================================================================
-- STEP 8: CREATE METADATA TABLES
-- =====================================================================

USE SCHEMA METADATA;

-- Pipeline runs tracking
CREATE OR REPLACE TABLE PIPELINE_RUNS (
    RUN_ID VARCHAR(50) PRIMARY KEY,
    PIPELINE_NAME VARCHAR(100),
    START_TIME TIMESTAMP_NTZ,
    END_TIME TIMESTAMP_NTZ,
    STATUS VARCHAR(20),
    RECORDS_PROCESSED NUMBER,
    ERROR_MESSAGE VARCHAR(1000),
    CREATED_BY VARCHAR(100) DEFAULT CURRENT_USER(),
    CREATED_AT TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
);

-- Feature metrics tracking
CREATE OR REPLACE TABLE FEATURE_METRICS (
    METRIC_ID VARCHAR(50) PRIMARY KEY,
    FEATURE_NAME VARCHAR(100),
    METRIC_TYPE VARCHAR(50),
    METRIC_VALUE FLOAT,
    RECORDED_AT TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
);

-- Data quality checks
CREATE OR REPLACE TABLE DATA_QUALITY_CHECKS (
    CHECK_ID VARCHAR(50) PRIMARY KEY,
    TABLE_NAME VARCHAR(200),
    CHECK_TYPE VARCHAR(50),
    CHECK_PASSED BOOLEAN,
    DETAILS VARIANT,
    CHECKED_AT TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
);

SELECT 'Metadata tables created' AS STATUS;

-- =====================================================================
-- STEP 9: SET DEFAULT CONTEXT FOR FUTURE USE
-- =====================================================================

USE ROLE ACCOUNTADMIN;
USE WAREHOUSE ML_WAREHOUSE;
USE DATABASE FEATURE_ENGINEERING_DB;
USE SCHEMA RAW_DATA;

-- =====================================================================
-- STEP 10: FINAL VERIFICATION AND SUCCESS MESSAGE
-- =====================================================================

SELECT '========================================';
SELECT '✓✓✓ ENVIRONMENT SETUP COMPLETE ✓✓✓';
SELECT '========================================';
SELECT '';
SELECT 'Created Objects:';
SELECT '  ✓ Database: FEATURE_ENGINEERING_DB';
SELECT '  ✓ Warehouse: ML_WAREHOUSE';
SELECT '  ✓ Schemas: RAW_DATA, FEATURE_STORE, MODELS, METADATA';
SELECT '  ✓ File Formats: JSON_FORMAT, CSV_FORMAT';
SELECT '  ✓ Stages: MODEL_STAGE, SPROC_STAGE';
SELECT '  ✓ Metadata Tables: 3 tables';
SELECT '';
SELECT 'Current Context:';
SELECT '  Role: ' || CURRENT_ROLE();
SELECT '  Warehouse: ' || CURRENT_WAREHOUSE();
SELECT '  Database: ' || CURRENT_DATABASE();
SELECT '  Schema: ' || CURRENT_SCHEMA();
SELECT '';
SELECT '========================================';
SELECT 'Next Step: Run data ingestion script';
SELECT '========================================';

-- Test that we can query
SELECT 'Environment test: SUCCESS' AS FINAL_TEST;