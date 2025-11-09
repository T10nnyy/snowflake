-- =====================================================================
-- Train Churn Prediction Model - SYNTAX FIXED VERSION
-- =====================================================================
-- This version has all syntax errors corrected
-- =====================================================================

USE ROLE ACCOUNTADMIN;
USE DATABASE FEATURE_ENGINEERING_DB;
USE SCHEMA MODELS;
USE WAREHOUSE ML_WAREHOUSE;

-- =====================================================================
-- STEP 1: Verify Training Dataset Exists
-- =====================================================================

SELECT COUNT(*) AS TRAINING_RECORDS 
FROM FEATURE_ENGINEERING_DB.FEATURE_STORE.TRAINING_DATASET_V1;

-- =====================================================================
-- STEP 2: Create Results Table (if not exists)
-- =====================================================================

CREATE TABLE IF NOT EXISTS FEATURE_ENGINEERING_DB.MODELS.MODEL_RESULTS (
    MODEL_ID VARCHAR(100),
    MODEL_TYPE VARCHAR(50),
    TEST_ACCURACY FLOAT,
    TEST_PRECISION FLOAT,
    TEST_RECALL FLOAT,
    TEST_F1 FLOAT,
    N_FEATURES INTEGER,
    N_TRAIN_SAMPLES INTEGER,
    N_TEST_SAMPLES INTEGER,
    TOP_FEATURE_1 VARCHAR(100),
    TOP_FEATURE_2 VARCHAR(100),
    TOP_FEATURE_3 VARCHAR(100),
    TRUE_NEGATIVES INTEGER,
    FALSE_POSITIVES INTEGER,
    FALSE_NEGATIVES INTEGER,
    TRUE_POSITIVES INTEGER,
    CREATED_AT TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
);

-- =====================================================================
-- STEP 3: Create the Stored Procedure (SYNTAX FIXED)
-- =====================================================================

CREATE OR REPLACE PROCEDURE TRAIN_CHURN_MODEL()
RETURNS STRING
LANGUAGE PYTHON
RUNTIME_VERSION = '3.11'
PACKAGES = ('snowflake-snowpark-python', 'scikit-learn', 'pandas', 'numpy')
HANDLER = 'train_model'
AS
$$
import snowflake.snowpark as snowpark
from snowflake.snowpark import Session
from snowflake.snowpark.types import (
    StructType, StructField, StringType, FloatType, 
    IntegerType, TimestampType
)
from sklearn.ensemble import RandomForestClassifier
from sklearn.model_selection import train_test_split
from sklearn.metrics import (
    accuracy_score, precision_score, recall_score, 
    f1_score, confusion_matrix
)
import pandas as pd
import numpy as np
from datetime import datetime

def train_model(session: Session) -> str:
    """Train a Random Forest churn prediction model"""
    
    try:
        # ============================================================
        # LOAD DATA
        # ============================================================
        print("=" * 60)
        print("LOADING TRAINING DATASET")
        print("=" * 60)
        
        training_df = session.table(
            "FEATURE_ENGINEERING_DB.FEATURE_STORE.TRAINING_DATASET_V1"
        )
        training_pd = training_df.to_pandas()
        
        print("Loaded {} records".format(len(training_pd)))
        print("Columns: {}".format(list(training_pd.columns)))
        
        # ============================================================
        # PREPARE FEATURES AND TARGET
        # ============================================================
        print("\n" + "=" * 60)
        print("PREPARING FEATURES")
        print("=" * 60)
        
        # Identify columns to exclude
        exclude_cols = ['CUSTOMER_ID', 'LABEL', 'LABEL_DESCRIPTION']
        feature_cols = [col for col in training_pd.columns 
                       if col not in exclude_cols]
        
        X = training_pd[feature_cols]
        y = training_pd['LABEL']
        
        print("Features: {}".format(len(feature_cols)))
        print("Target distribution:")
        print(y.value_counts())
        
        # Handle missing values
        X = X.fillna(0)
        
        # ============================================================
        # TRAIN-TEST SPLIT
        # ============================================================
        print("\n" + "=" * 60)
        print("SPLITTING DATA")
        print("=" * 60)
        
        X_train, X_test, y_train, y_test = train_test_split(
            X, y, 
            test_size=0.2, 
            random_state=42,
            stratify=y
        )
        
        print("Training samples: {:,}".format(len(X_train)))
        print("Test samples:     {:,}".format(len(X_test)))
        
        # ============================================================
        # TRAIN MODEL
        # ============================================================
        print("\n" + "=" * 60)
        print("TRAINING RANDOM FOREST MODEL")
        print("=" * 60)
        
        rf_model = RandomForestClassifier(
            n_estimators=100,
            max_depth=10,
            min_samples_split=10,
            random_state=42,
            n_jobs=-1,
            class_weight='balanced'
        )
        
        rf_model.fit(X_train, y_train)
        print("Model trained successfully")
        
        # ============================================================
        # EVALUATE MODEL
        # ============================================================
        print("\n" + "=" * 60)
        print("EVALUATING MODEL")
        print("=" * 60)
        
        # Predictions
        y_pred_train = rf_model.predict(X_train)
        y_pred_test = rf_model.predict(X_test)
        
        # Calculate metrics
        train_accuracy = accuracy_score(y_train, y_pred_train)
        test_accuracy = accuracy_score(y_test, y_pred_test)
        test_precision = precision_score(y_test, y_pred_test, zero_division=0)
        test_recall = recall_score(y_test, y_pred_test, zero_division=0)
        test_f1 = f1_score(y_test, y_pred_test, zero_division=0)
        
        # Confusion matrix
        cm = confusion_matrix(y_test, y_pred_test)
        
        print("Training Accuracy: {:.4f} ({:.2f}%)".format(train_accuracy, train_accuracy*100))
        print("Test Accuracy:     {:.4f} ({:.2f}%)".format(test_accuracy, test_accuracy*100))
        print("Precision:         {:.4f} ({:.2f}%)".format(test_precision, test_precision*100))
        print("Recall:            {:.4f} ({:.2f}%)".format(test_recall, test_recall*100))
        print("F1 Score:          {:.4f} ({:.2f}%)".format(test_f1, test_f1*100))
        
        print("\nConfusion Matrix:")
        print("  True Negatives:  {:4d}".format(cm[0][0]))
        print("  False Positives: {:4d}".format(cm[0][1]))
        print("  False Negatives: {:4d}".format(cm[1][0]))
        print("  True Positives:  {:4d}".format(cm[1][1]))
        
        # ============================================================
        # FEATURE IMPORTANCE
        # ============================================================
        print("\n" + "=" * 60)
        print("FEATURE IMPORTANCE (TOP 10)")
        print("=" * 60)
        
        feature_importance = pd.DataFrame({
            'feature': feature_cols,
            'importance': rf_model.feature_importances_
        }).sort_values('importance', ascending=False)
        
        for idx, row in feature_importance.head(10).iterrows():
            print("{}. {:40s}: {:.4f}".format(idx+1, row['feature'], row['importance']))
        
        # ============================================================
        # SAVE RESULTS USING DATAFRAME
        # ============================================================
        print("\n" + "=" * 60)
        print("SAVING RESULTS")
        print("=" * 60)
        
        model_id = "CHURN_RF_{}".format(datetime.now().strftime('%Y%m%d_%H%M%S'))
        current_timestamp = datetime.now()
        
        # Prepare results data
        results_data = [(
            model_id,
            'RandomForestClassifier',
            float(test_accuracy),
            float(test_precision),
            float(test_recall),
            float(test_f1),
            int(len(feature_cols)),
            int(len(X_train)),
            int(len(X_test)),
            str(feature_importance.iloc[0]['feature']),
            str(feature_importance.iloc[1]['feature']),
            str(feature_importance.iloc[2]['feature']),
            int(cm[0][0]),
            int(cm[0][1]),
            int(cm[1][0]),
            int(cm[1][1]),
            current_timestamp
        )]
        
        # Define schema
        schema = StructType([
            StructField("MODEL_ID", StringType()),
            StructField("MODEL_TYPE", StringType()),
            StructField("TEST_ACCURACY", FloatType()),
            StructField("TEST_PRECISION", FloatType()),
            StructField("TEST_RECALL", FloatType()),
            StructField("TEST_F1", FloatType()),
            StructField("N_FEATURES", IntegerType()),
            StructField("N_TRAIN_SAMPLES", IntegerType()),
            StructField("N_TEST_SAMPLES", IntegerType()),
            StructField("TOP_FEATURE_1", StringType()),
            StructField("TOP_FEATURE_2", StringType()),
            StructField("TOP_FEATURE_3", StringType()),
            StructField("TRUE_NEGATIVES", IntegerType()),
            StructField("FALSE_POSITIVES", IntegerType()),
            StructField("FALSE_NEGATIVES", IntegerType()),
            StructField("TRUE_POSITIVES", IntegerType()),
            StructField("CREATED_AT", TimestampType())
        ])
        
        # Create DataFrame and save
        results_df = session.create_dataframe(results_data, schema)
        results_df.write.mode("append").save_as_table(
            "FEATURE_ENGINEERING_DB.MODELS.MODEL_RESULTS"
        )
        
        print("Results saved to MODEL_RESULTS table")
        
        # ============================================================
        # LOG TO PIPELINE_RUNS
        # ============================================================
        
        pipeline_data = [(
            model_id,
            'CHURN_MODEL_TRAINING',
            current_timestamp,
            current_timestamp,
            'SUCCESS',
            int(len(training_pd)),
            None,
            str(session.get_current_user()),
            current_timestamp
        )]
        
        pipeline_schema = StructType([
            StructField("RUN_ID", StringType()),
            StructField("PIPELINE_NAME", StringType()),
            StructField("START_TIME", TimestampType()),
            StructField("END_TIME", TimestampType()),
            StructField("STATUS", StringType()),
            StructField("RECORDS_PROCESSED", IntegerType()),
            StructField("ERROR_MESSAGE", StringType()),
            StructField("CREATED_BY", StringType()),
            StructField("CREATED_AT", TimestampType())
        ])
        
        pipeline_df = session.create_dataframe(pipeline_data, pipeline_schema)
        pipeline_df.write.mode("append").save_as_table(
            "FEATURE_ENGINEERING_DB.METADATA.PIPELINE_RUNS"
        )
        
        print("Pipeline run logged")
        
        # ============================================================
        # BUILD SUMMARY STRING
        # ============================================================
        
        # Build summary parts
        header = "=" * 60 + "\n"
        header += "MODEL TRAINING COMPLETE\n"
        header += "=" * 60 + "\n\n"
        
        details = "Model Details:\n"
        details += "  Model ID:   {}\n".format(model_id)
        details += "  Algorithm:  Random Forest (100 trees, depth=10)\n"
        details += "  Status:     Training Successful\n\n"
        
        metrics = "Performance Metrics:\n"
        metrics += "  Training Accuracy: {:.2%}\n".format(train_accuracy)
        metrics += "  Test Accuracy:     {:.2%}\n".format(test_accuracy)
        metrics += "  Precision:         {:.2%}\n".format(test_precision)
        metrics += "  Recall:            {:.2%}\n".format(test_recall)
        metrics += "  F1 Score:          {:.2%}\n\n".format(test_f1)
        
        dataset = "Dataset:\n"
        dataset += "  Total samples:     {:,}\n".format(len(training_pd))
        dataset += "  Training samples:  {:,}\n".format(len(X_train))
        dataset += "  Test samples:      {:,}\n".format(len(X_test))
        dataset += "  Features:          {}\n\n".format(len(feature_cols))
        
        cm_info = "Confusion Matrix:\n"
        cm_info += "  Actual Active   - Predicted Active:   {:4d} (TN)\n".format(cm[0][0])
        cm_info += "  Actual Active   - Predicted Churned:  {:4d} (FP)\n".format(cm[0][1])
        cm_info += "  Actual Churned  - Predicted Active:   {:4d} (FN)\n".format(cm[1][0])
        cm_info += "  Actual Churned  - Predicted Churned:  {:4d} (TP)\n\n".format(cm[1][1])
        
        top_features = "Top 3 Most Important Features:\n"
        top_features += "  1. {:40s} ({:.4f})\n".format(
            feature_importance.iloc[0]['feature'], 
            feature_importance.iloc[0]['importance']
        )
        top_features += "  2. {:40s} ({:.4f})\n".format(
            feature_importance.iloc[1]['feature'], 
            feature_importance.iloc[1]['importance']
        )
        top_features += "  3. {:40s} ({:.4f})\n\n".format(
            feature_importance.iloc[2]['feature'], 
            feature_importance.iloc[2]['importance']
        )
        
        location = "Results Location:\n"
        location += "  Performance metrics: MODELS.MODEL_RESULTS\n"
        location += "  Pipeline logs:       METADATA.PIPELINE_RUNS\n\n"
        
        footer = "=" * 60 + "\n"
        footer += "Ready for Deployment!\n"
        footer += "=" * 60
        
        summary = header + details + metrics + dataset + cm_info + top_features + location + footer
        
        return summary
        
    except Exception as e:
        error_msg = "ERROR in model training: {}".format(str(e))
        print(error_msg)
        
        # Log error to pipeline runs
        try:
            error_id = "ERROR_{}".format(datetime.now().strftime('%Y%m%d_%H%M%S'))
            error_data = [(
                error_id,
                'CHURN_MODEL_TRAINING',
                datetime.now(),
                datetime.now(),
                'FAILED',
                0,
                str(e)[:1000],
                str(session.get_current_user()),
                datetime.now()
            )]
            
            error_schema = StructType([
                StructField("RUN_ID", StringType()),
                StructField("PIPELINE_NAME", StringType()),
                StructField("START_TIME", TimestampType()),
                StructField("END_TIME", TimestampType()),
                StructField("STATUS", StringType()),
                StructField("RECORDS_PROCESSED", IntegerType()),
                StructField("ERROR_MESSAGE", StringType()),
                StructField("CREATED_BY", StringType()),
                StructField("CREATED_AT", TimestampType())
            ])
            
            error_df = session.create_dataframe(error_data, error_schema)
            error_df.write.mode("append").save_as_table(
                "FEATURE_ENGINEERING_DB.METADATA.PIPELINE_RUNS"
            )
        except:
            pass
        
        return error_msg
$$;

-- =====================================================================
-- STEP 4: Execute the Stored Procedure
-- =====================================================================

SELECT '========================================' AS MESSAGE
UNION ALL SELECT 'Starting Model Training...'
UNION ALL SELECT '========================================';

-- Call the procedure
CALL TRAIN_CHURN_MODEL();

-- =====================================================================
-- STEP 5: View Results
-- =====================================================================

SELECT '' AS SPACER;
SELECT '========================================' AS MESSAGE
UNION ALL SELECT 'MODEL PERFORMANCE SUMMARY'
UNION ALL SELECT '========================================';

-- Latest model results
SELECT 
    MODEL_ID,
    MODEL_TYPE,
    CONCAT(ROUND(TEST_ACCURACY * 100, 2), '%') AS ACCURACY,
    CONCAT(ROUND(TEST_PRECISION * 100, 2), '%') AS PRECISION,
    CONCAT(ROUND(TEST_RECALL * 100, 2), '%') AS RECALL,
    CONCAT(ROUND(TEST_F1 * 100, 2), '%') AS F1_SCORE,
    N_FEATURES,
    N_TRAIN_SAMPLES,
    N_TEST_SAMPLES,
    TO_CHAR(CREATED_AT, 'YYYY-MM-DD HH24:MI:SS') AS TRAINED_AT
FROM FEATURE_ENGINEERING_DB.MODELS.MODEL_RESULTS
ORDER BY CREATED_AT DESC
LIMIT 1;

-- Top features
SELECT '' AS SPACER;
SELECT '--- Top 3 Most Important Features ---' AS INFO;
SELECT 
    TOP_FEATURE_1 AS RANK_1_FEATURE,
    TOP_FEATURE_2 AS RANK_2_FEATURE,
    TOP_FEATURE_3 AS RANK_3_FEATURE
FROM FEATURE_ENGINEERING_DB.MODELS.MODEL_RESULTS
ORDER BY CREATED_AT DESC
LIMIT 1;

-- Confusion matrix
SELECT '' AS SPACER;
SELECT '--- Confusion Matrix ---' AS INFO;
SELECT 
    TRUE_NEGATIVES AS TN_CORRECTLY_ACTIVE,
    FALSE_POSITIVES AS FP_WRONGLY_FLAGGED_CHURN,
    FALSE_NEGATIVES AS FN_MISSED_CHURN,
    TRUE_POSITIVES AS TP_CORRECTLY_CHURNED
FROM FEATURE_ENGINEERING_DB.MODELS.MODEL_RESULTS
ORDER BY CREATED_AT DESC
LIMIT 1;

-- Model comparison
SELECT '' AS SPACER;
SELECT '--- All Trained Models (Best to Worst) ---' AS INFO;
SELECT 
    MODEL_ID,
    CONCAT(ROUND(TEST_ACCURACY * 100, 2), '%') AS ACCURACY,
    CONCAT(ROUND(TEST_F1 * 100, 2), '%') AS F1_SCORE,
    N_TRAIN_SAMPLES AS TRAIN_SIZE,
    TO_CHAR(CREATED_AT, 'YYYY-MM-DD HH24:MI') AS TRAINED_AT
FROM FEATURE_ENGINEERING_DB.MODELS.MODEL_RESULTS
ORDER BY TEST_F1 DESC, CREATED_AT DESC;

-- Pipeline execution history
SELECT '' AS SPACER;
SELECT '--- Pipeline Execution History ---' AS INFO;
SELECT 
    RUN_ID,
    PIPELINE_NAME,
    STATUS,
    RECORDS_PROCESSED,
    DATEDIFF(SECOND, START_TIME, END_TIME) AS DURATION_SECONDS,
    TO_CHAR(START_TIME, 'YYYY-MM-DD HH24:MI:SS') AS STARTED_AT
FROM FEATURE_ENGINEERING_DB.METADATA.PIPELINE_RUNS
WHERE PIPELINE_NAME = 'CHURN_MODEL_TRAINING'
ORDER BY START_TIME DESC
LIMIT 5;

SELECT '' AS SPACER;
SELECT '========================================' AS MESSAGE
UNION ALL SELECT '✓✓✓ COMPLETE ✓✓✓'
UNION ALL SELECT '========================================';