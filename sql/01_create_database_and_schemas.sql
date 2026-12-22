/* ============================================================================
   01_create_database_and_schemas.sql
   Purpose : Initialize the Enterprise Order-to-Cash (O2C) Analytics Warehouse
             using a Medallion schema layout (stg -> dw -> rpt) plus dq & sec.
   Engine  : Microsoft SQL Server 2019+ / Azure SQL Database
   Author  : nissar6878
   ============================================================================ */

IF DB_ID(N'EnterpriseO2C_DW') IS NULL
BEGIN
    CREATE DATABASE EnterpriseO2C_DW;
END;
GO

USE EnterpriseO2C_DW;
GO

-- Enable Read Committed Snapshot Isolation (RCSI) for non-blocking Power BI reads
-- ALTER DATABASE EnterpriseO2C_DW SET READ_COMMITTED_SNAPSHOT ON WITH ROLLBACK IMMEDIATE;
-- GO

IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = N'stg')
    EXEC(N'CREATE SCHEMA stg AUTHORIZATION dbo;');
IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = N'dw')
    EXEC(N'CREATE SCHEMA dw AUTHORIZATION dbo;');
IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = N'rpt')
    EXEC(N'CREATE SCHEMA rpt AUTHORIZATION dbo;');
IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = N'dq')
    EXEC(N'CREATE SCHEMA dq AUTHORIZATION dbo;');
IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = N'sec')
    EXEC(N'CREATE SCHEMA sec AUTHORIZATION dbo;');
GO

-- Pipeline Execution Audit Log
IF OBJECT_ID(N'dq.etl_execution_log', N'U') IS NULL
BEGIN
    CREATE TABLE dq.etl_execution_log (
        run_id              BIGINT IDENTITY(1,1) PRIMARY KEY,
        pipeline_name       NVARCHAR(120)   NOT NULL,
        step_name           NVARCHAR(120)   NOT NULL,
        started_at_utc      DATETIME2(3)    NOT NULL DEFAULT SYSUTCDATETIME(),
        completed_at_utc    DATETIME2(3)    NULL,
        rows_processed      INT             NULL,
        rows_rejected       INT             NULL,
        status              VARCHAR(20)     NOT NULL DEFAULT 'RUNNING',
        error_message       NVARCHAR(2000)  NULL,
        CONSTRAINT ck_etl_status CHECK (status IN ('RUNNING','SUCCESS','WARNING','FAILED'))
    );
END;
GO

-- Incremental Watermark Control Table (used by CDC / Power BI Incremental Refresh)
IF OBJECT_ID(N'dq.etl_watermark', N'U') IS NULL
BEGIN
    CREATE TABLE dq.etl_watermark (
        table_name          NVARCHAR(128)   PRIMARY KEY,
        last_watermark_utc  DATETIME2(3)    NOT NULL DEFAULT '2025-01-01T00:00:00.000',
        last_sync_run_id    BIGINT          NULL,
        updated_at_utc      DATETIME2(3)    NOT NULL DEFAULT SYSUTCDATETIME()
    );
END;
GO

-- Data Quality Assertion Results Log
IF OBJECT_ID(N'dq.data_quality_results', N'U') IS NULL
BEGIN
    CREATE TABLE dq.data_quality_results (
        dq_result_id        BIGINT IDENTITY(1,1) PRIMARY KEY,
        check_timestamp_utc DATETIME2(3)    NOT NULL DEFAULT SYSUTCDATETIME(),
        rule_code           VARCHAR(30)     NOT NULL,
        rule_name           NVARCHAR(200)   NOT NULL,
        target_table        NVARCHAR(128)   NOT NULL,
        severity            VARCHAR(15)     NOT NULL, -- CRITICAL | HIGH | MEDIUM
        failed_row_count    INT             NOT NULL,
        threshold_allowed   INT             NOT NULL DEFAULT 0,
        check_status        VARCHAR(15)     NOT NULL, -- PASS | FAIL
        remediation_hint    NVARCHAR(500)   NULL,
        CONSTRAINT ck_dq_severity CHECK (severity IN ('CRITICAL','HIGH','MEDIUM')),
        CONSTRAINT ck_dq_status CHECK (check_status IN ('PASS','FAIL'))
    );
END;
GO

PRINT 'EnterpriseO2C_DW schemas and control tables initialized successfully.';
