/* ============================================================================
   02_bronze_staging_tables.sql
   Purpose : Raw landing (Bronze) staging tables matching source ERP/CSV feeds.
             All numeric/date fields are loosely typed or raw-preserving where
             appropriate so bad records are quarantined instead of crashing ETL.
   ============================================================================ */

USE EnterpriseO2C_DW;
GO

IF OBJECT_ID(N'stg.dim_customer_raw', N'U') IS NOT NULL DROP TABLE stg.dim_customer_raw;
CREATE TABLE stg.dim_customer_raw (
    customer_id         VARCHAR(20)     NULL,
    customer_name       NVARCHAR(200)   NULL,
    industry            NVARCHAR(100)   NULL,
    customer_tier       NVARCHAR(50)    NULL,
    region              NVARCHAR(50)    NULL,
    country             NVARCHAR(80)    NULL,
    payment_terms_days  VARCHAR(20)     NULL,
    credit_limit_usd    VARCHAR(30)     NULL,
    risk_segment        NVARCHAR(30)    NULL,
    onboarding_date     VARCHAR(20)     NULL,
    scd_is_current      VARCHAR(5)      NULL,
    ingested_at_utc     DATETIME2(3)    NOT NULL DEFAULT SYSUTCDATETIME()
);

IF OBJECT_ID(N'stg.dim_product_raw', N'U') IS NOT NULL DROP TABLE stg.dim_product_raw;
CREATE TABLE stg.dim_product_raw (
    product_id            VARCHAR(20)   NULL,
    product_name          NVARCHAR(200) NULL,
    product_line          NVARCHAR(60)  NULL,
    category              NVARCHAR(80)  NULL,
    list_price_usd        VARCHAR(30)   NULL,
    unit_cost_usd         VARCHAR(30)   NULL,
    max_approved_disc_pct VARCHAR(20)   NULL,
    is_active             VARCHAR(5)    NULL,
    ingested_at_utc       DATETIME2(3)  NOT NULL DEFAULT SYSUTCDATETIME()
);

IF OBJECT_ID(N'stg.dim_sales_rep_raw', N'U') IS NOT NULL DROP TABLE stg.dim_sales_rep_raw;
CREATE TABLE stg.dim_sales_rep_raw (
    sales_rep_id        VARCHAR(20)     NULL,
    sales_rep_name      NVARCHAR(120)   NULL,
    region              NVARCHAR(50)    NULL,
    manager_name        NVARCHAR(120)   NULL,
    annual_quota_usd    VARCHAR(30)     NULL,
    hire_date           VARCHAR(20)     NULL,
    is_active           VARCHAR(5)      NULL,
    ingested_at_utc     DATETIME2(3)    NOT NULL DEFAULT SYSUTCDATETIME()
);

IF OBJECT_ID(N'stg.dim_security_access_raw', N'U') IS NOT NULL DROP TABLE stg.dim_security_access_raw;
CREATE TABLE stg.dim_security_access_raw (
    user_email          NVARCHAR(256)   NULL,
    full_name           NVARCHAR(120)   NULL,
    role_name           NVARCHAR(80)    NULL,
    region              NVARCHAR(50)    NULL,
    is_active           VARCHAR(5)      NULL,
    ingested_at_utc     DATETIME2(3)    NOT NULL DEFAULT SYSUTCDATETIME()
);

IF OBJECT_ID(N'stg.fact_orders_raw', N'U') IS NOT NULL DROP TABLE stg.fact_orders_raw;
CREATE TABLE stg.fact_orders_raw (
    order_id              VARCHAR(20)   NULL,
    order_date            VARCHAR(20)   NULL,
    customer_id           VARCHAR(20)   NULL,
    product_id            VARCHAR(20)   NULL,
    sales_rep_id          VARCHAR(20)   NULL,
    region                NVARCHAR(50)  NULL,
    quantity              VARCHAR(20)   NULL,
    list_price_usd        VARCHAR(30)   NULL,
    gross_amount_usd      VARCHAR(30)   NULL,
    cost_amount_usd       VARCHAR(30)   NULL,
    discount_pct          VARCHAR(20)   NULL,
    max_approved_disc_pct VARCHAR(20)   NULL,
    discount_amount_usd   VARCHAR(30)   NULL,
    excess_discount_usd   VARCHAR(30)   NULL,
    net_order_amount_usd  VARCHAR(30)   NULL,
    promised_date         VARCHAR(20)   NULL,
    fulfilled_date        VARCHAR(20)   NULL,
    order_status          NVARCHAR(40)  NULL,
    is_unauthorized_disc  VARCHAR(5)    NULL,
    source_updated_at     VARCHAR(30)   NULL,
    ingested_at_utc       DATETIME2(3)  NOT NULL DEFAULT SYSUTCDATETIME()
);

IF OBJECT_ID(N'stg.fact_invoices_raw', N'U') IS NOT NULL DROP TABLE stg.fact_invoices_raw;
CREATE TABLE stg.fact_invoices_raw (
    invoice_id              VARCHAR(20)   NULL,
    order_id                VARCHAR(20)   NULL,
    customer_id             VARCHAR(20)   NULL,
    region                  NVARCHAR(50)  NULL,
    invoice_date            VARCHAR(20)   NULL,
    due_date                VARCHAR(20)   NULL,
    invoice_amount_usd      VARCHAR(30)   NULL,
    expected_amount_usd     VARCHAR(30)   NULL,
    billing_undercharge_usd VARCHAR(30)   NULL,
    paid_amount_usd         VARCHAR(30)   NULL,
    outstanding_usd         VARCHAR(30)   NULL,
    overdue_days            VARCHAR(20)   NULL,
    invoice_status          NVARCHAR(30)  NULL,
    is_duplicate_flag       VARCHAR(5)    NULL,
    source_updated_at       VARCHAR(30)   NULL,
    ingested_at_utc         DATETIME2(3)  NOT NULL DEFAULT SYSUTCDATETIME()
);

IF OBJECT_ID(N'stg.fact_payments_raw', N'U') IS NOT NULL DROP TABLE stg.fact_payments_raw;
CREATE TABLE stg.fact_payments_raw (
    payment_id          VARCHAR(20)     NULL,
    invoice_id          VARCHAR(20)     NULL,
    order_id            VARCHAR(20)     NULL,
    customer_id         VARCHAR(20)     NULL,
    payment_date        VARCHAR(20)     NULL,
    payment_amount_usd  VARCHAR(30)     NULL,
    payment_method      NVARCHAR(50)    NULL,
    settlement_days     VARCHAR(20)     NULL,
    ingested_at_utc     DATETIME2(3)    NOT NULL DEFAULT SYSUTCDATETIME()
);

IF OBJECT_ID(N'stg.fact_sla_events_raw', N'U') IS NOT NULL DROP TABLE stg.fact_sla_events_raw;
CREATE TABLE stg.fact_sla_events_raw (
    sla_event_id        VARCHAR(20)     NULL,
    order_id            VARCHAR(20)     NULL,
    customer_id         VARCHAR(20)     NULL,
    region              NVARCHAR(50)    NULL,
    product_line        NVARCHAR(60)    NULL,
    promised_date       VARCHAR(20)     NULL,
    actual_date         VARCHAR(20)     NULL,
    sla_target_days     VARCHAR(20)     NULL,
    delay_days          VARCHAR(20)     NULL,
    is_sla_breach       VARCHAR(5)      NULL,
    sla_penalty_usd     VARCHAR(30)     NULL,
    root_cause          NVARCHAR(100)   NULL,
    ingested_at_utc     DATETIME2(3)    NOT NULL DEFAULT SYSUTCDATETIME()
);
GO

/* ----------------------------------------------------------------------------
   Optional BULK INSERT templates (replace <REPO_PATH> with local folder path)
   ----------------------------------------------------------------------------
BULK INSERT stg.dim_customer_raw
FROM '<REPO_PATH>\data\dim_customer.csv'
WITH (FIRSTROW = 2, FIELDTERMINATOR = ',', ROWTERMINATOR = '\n', TABLOCK);
*/
PRINT 'Bronze staging tables created successfully.';
