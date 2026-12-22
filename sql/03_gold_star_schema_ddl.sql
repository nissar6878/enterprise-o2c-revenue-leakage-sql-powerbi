/* ============================================================================
   03_gold_star_schema_ddl.sql
   Purpose : Production Gold-layer Star Schema optimized for Power BI
             DirectQuery / Hybrid Mode and analytical query performance.
   ============================================================================ */

USE EnterpriseO2C_DW;
GO

/* ---------------------------- DIMENSIONS ---------------------------------- */

IF OBJECT_ID(N'dw.dim_date', N'U') IS NULL
BEGIN
    CREATE TABLE dw.dim_date (
        date_key        INT             PRIMARY KEY, -- YYYYMMDD
        full_date       DATE            NOT NULL UNIQUE,
        calendar_year   SMALLINT        NOT NULL,
        quarter_num     TINYINT         NOT NULL,
        quarter_label   CHAR(2)         NOT NULL,    -- Q1..Q4
        year_quarter    CHAR(7)         NOT NULL,    -- 2026-Q1
        month_num       TINYINT         NOT NULL,
        month_name      VARCHAR(15)     NOT NULL,
        month_short     CHAR(3)         NOT NULL,
        year_month      CHAR(7)         NOT NULL,    -- 2026-01
        year_month_sort INT             NOT NULL,    -- 202601
        week_of_year    TINYINT         NOT NULL,
        day_of_week     TINYINT         NOT NULL,
        day_name        VARCHAR(15)     NOT NULL,
        is_weekend      BIT             NOT NULL,
        fiscal_year     SMALLINT        NOT NULL,    -- April-start FY example
        fiscal_quarter  CHAR(2)         NOT NULL
    );
END;
GO

-- Populate dim_date (2024-01-01 to 2027-12-31) if empty
IF NOT EXISTS (SELECT 1 FROM dw.dim_date)
BEGIN
    ;WITH DateSeq AS (
        SELECT CAST('2024-01-01' AS DATE) AS dt
        UNION ALL
        SELECT DATEADD(DAY, 1, dt) FROM DateSeq WHERE dt < '2027-12-31'
    )
    INSERT INTO dw.dim_date (
        date_key, full_date, calendar_year, quarter_num, quarter_label,
        year_quarter, month_num, month_name, month_short, year_month,
        year_month_sort, week_of_year, day_of_week, day_name, is_weekend,
        fiscal_year, fiscal_quarter
    )
    SELECT
        YEAR(dt) * 10000 + MONTH(dt) * 100 + DAY(dt),
        dt,
        YEAR(dt),
        DATEPART(QUARTER, dt),
        CONCAT('Q', DATEPART(QUARTER, dt)),
        CONCAT(YEAR(dt), '-Q', DATEPART(QUARTER, dt)),
        MONTH(dt),
        DATENAME(MONTH, dt),
        LEFT(DATENAME(MONTH, dt), 3),
        FORMAT(dt, 'yyyy-MM'),
        YEAR(dt) * 100 + MONTH(dt),
        DATEPART(ISO_WEEK, dt),
        DATEPART(WEEKDAY, dt),
        DATENAME(WEEKDAY, dt),
        CASE WHEN DATENAME(WEEKDAY, dt) IN ('Saturday','Sunday') THEN 1 ELSE 0 END,
        CASE WHEN MONTH(dt) >= 4 THEN YEAR(dt) + 1 ELSE YEAR(dt) END,
        CONCAT('Q', ((MONTH(dt) + 8) % 12) / 3 + 1)
    FROM DateSeq
    OPTION (MAXRECURSION 2000);
END;
GO

IF OBJECT_ID(N'dw.dim_customer', N'U') IS NULL
BEGIN
    CREATE TABLE dw.dim_customer (
        customer_key        INT IDENTITY(1,1) PRIMARY KEY,
        customer_id         VARCHAR(20)     NOT NULL,
        customer_name       NVARCHAR(200)   NOT NULL,
        industry            NVARCHAR(100)   NOT NULL,
        customer_tier       NVARCHAR(50)    NOT NULL,
        region              NVARCHAR(50)    NOT NULL,
        country             NVARCHAR(80)    NOT NULL,
        payment_terms_days  SMALLINT        NOT NULL,
        credit_limit_usd    DECIMAL(18,2)   NOT NULL,
        risk_segment        NVARCHAR(30)    NOT NULL,
        onboarding_date     DATE            NOT NULL,
        -- SCD Type 2 ready metadata columns
        valid_from_utc      DATETIME2(3)    NOT NULL DEFAULT SYSUTCDATETIME(),
        valid_to_utc        DATETIME2(3)    NULL,
        scd_is_current      BIT             NOT NULL DEFAULT 1,
        CONSTRAINT uq_dim_customer_current UNIQUE (customer_id, scd_is_current)
    );
END;
GO

IF OBJECT_ID(N'dw.dim_product', N'U') IS NULL
BEGIN
    CREATE TABLE dw.dim_product (
        product_key           INT IDENTITY(1,1) PRIMARY KEY,
        product_id            VARCHAR(20)   NOT NULL UNIQUE,
        product_name          NVARCHAR(200) NOT NULL,
        product_line          NVARCHAR(60)  NOT NULL,
        category              NVARCHAR(80)  NOT NULL,
        list_price_usd        DECIMAL(18,2) NOT NULL,
        unit_cost_usd         DECIMAL(18,2) NOT NULL,
        max_approved_disc_pct DECIMAL(7,4)  NOT NULL,
        is_active             BIT           NOT NULL DEFAULT 1,
        loaded_at_utc         DATETIME2(3)  NOT NULL DEFAULT SYSUTCDATETIME()
    );
END;
GO

IF OBJECT_ID(N'dw.dim_sales_rep', N'U') IS NULL
BEGIN
    CREATE TABLE dw.dim_sales_rep (
        sales_rep_key     INT IDENTITY(1,1) PRIMARY KEY,
        sales_rep_id      VARCHAR(20)       NOT NULL UNIQUE,
        sales_rep_name    NVARCHAR(120)     NOT NULL,
        region            NVARCHAR(50)      NOT NULL,
        manager_name      NVARCHAR(120)     NOT NULL,
        annual_quota_usd  DECIMAL(18,2)     NOT NULL,
        hire_date         DATE              NOT NULL,
        is_active         BIT               NOT NULL DEFAULT 1,
        loaded_at_utc     DATETIME2(3)      NOT NULL DEFAULT SYSUTCDATETIME()
    );
END;
GO

IF OBJECT_ID(N'sec.dim_security_access', N'U') IS NULL
BEGIN
    CREATE TABLE sec.dim_security_access (
        security_key      INT IDENTITY(1,1) PRIMARY KEY,
        user_email        NVARCHAR(256)     NOT NULL,
        full_name         NVARCHAR(120)     NOT NULL,
        role_name         NVARCHAR(80)      NOT NULL,
        region            NVARCHAR(50)      NOT NULL, -- Specific region or 'ALL'
        is_active         BIT               NOT NULL DEFAULT 1,
        CONSTRAINT uq_sec_user_region UNIQUE (user_email, region)
    );
END;
GO

/* ------------------------------ FACTS ------------------------------------- */

IF OBJECT_ID(N'dw.fact_orders', N'U') IS NULL
BEGIN
    CREATE TABLE dw.fact_orders (
        order_id              VARCHAR(20)   PRIMARY KEY,
        order_date_key        INT           NOT NULL FOREIGN KEY REFERENCES dw.dim_date(date_key),
        order_date            DATE          NOT NULL,
        customer_key          INT           NOT NULL FOREIGN KEY REFERENCES dw.dim_customer(customer_key),
        product_key           INT           NOT NULL FOREIGN KEY REFERENCES dw.dim_product(product_key),
        sales_rep_key         INT           NOT NULL FOREIGN KEY REFERENCES dw.dim_sales_rep(sales_rep_key),
        region                NVARCHAR(50)  NOT NULL,
        quantity              INT           NOT NULL CHECK (quantity > 0),
        list_price_usd        DECIMAL(18,2) NOT NULL,
        gross_amount_usd      DECIMAL(18,2) NOT NULL,
        cost_amount_usd       DECIMAL(18,2) NOT NULL,
        discount_pct          DECIMAL(7,4)  NOT NULL,
        max_approved_disc_pct DECIMAL(7,4)  NOT NULL,
        discount_amount_usd   DECIMAL(18,2) NOT NULL,
        excess_discount_usd   DECIMAL(18,2) NOT NULL,
        net_order_amount_usd  DECIMAL(18,2) NOT NULL,
        promised_date         DATE          NOT NULL,
        fulfilled_date        DATE          NULL,
        order_status          NVARCHAR(40)  NOT NULL,
        is_unauthorized_disc  BIT           NOT NULL DEFAULT 0,
        source_updated_at     DATETIME2(3)  NOT NULL,
        dw_loaded_at_utc      DATETIME2(3)  NOT NULL DEFAULT SYSUTCDATETIME()
    );
    CREATE INDEX ix_fact_orders_date_region ON dw.fact_orders(order_date, region)
        INCLUDE (net_order_amount_usd, excess_discount_usd, order_status);
    CREATE INDEX ix_fact_orders_updated ON dw.fact_orders(source_updated_at);
END;
GO

IF OBJECT_ID(N'dw.fact_invoices', N'U') IS NULL
BEGIN
    CREATE TABLE dw.fact_invoices (
        invoice_id              VARCHAR(20)   PRIMARY KEY,
        order_id                VARCHAR(20)   NOT NULL FOREIGN KEY REFERENCES dw.fact_orders(order_id),
        customer_key            INT           NOT NULL FOREIGN KEY REFERENCES dw.dim_customer(customer_key),
        invoice_date_key        INT           NOT NULL FOREIGN KEY REFERENCES dw.dim_date(date_key),
        region                  NVARCHAR(50)  NOT NULL,
        invoice_date            DATE          NOT NULL,
        due_date                DATE          NOT NULL,
        invoice_amount_usd      DECIMAL(18,2) NOT NULL,
        expected_amount_usd     DECIMAL(18,2) NOT NULL,
        billing_undercharge_usd DECIMAL(18,2) NOT NULL,
        paid_amount_usd         DECIMAL(18,2) NOT NULL,
        outstanding_usd         DECIMAL(18,2) NOT NULL,
        overdue_days            INT           NOT NULL,
        invoice_status          NVARCHAR(30)  NOT NULL,
        is_duplicate_flag       BIT           NOT NULL DEFAULT 0,
        source_updated_at       DATETIME2(3)  NOT NULL,
        dw_loaded_at_utc        DATETIME2(3)  NOT NULL DEFAULT SYSUTCDATETIME()
    );
    CREATE INDEX ix_fact_invoices_order ON dw.fact_invoices(order_id) INCLUDE (is_duplicate_flag, outstanding_usd);
    CREATE INDEX ix_fact_invoices_aging ON dw.fact_invoices(invoice_status, overdue_days, region)
        INCLUDE (outstanding_usd, invoice_amount_usd);
END;
GO

IF OBJECT_ID(N'dw.fact_payments', N'U') IS NULL
BEGIN
    CREATE TABLE dw.fact_payments (
        payment_id          VARCHAR(20)     PRIMARY KEY,
        invoice_id          VARCHAR(20)     NOT NULL FOREIGN KEY REFERENCES dw.fact_invoices(invoice_id),
        order_id            VARCHAR(20)     NOT NULL FOREIGN KEY REFERENCES dw.fact_orders(order_id),
        customer_key        INT             NOT NULL FOREIGN KEY REFERENCES dw.dim_customer(customer_key),
        payment_date_key    INT             NOT NULL FOREIGN KEY REFERENCES dw.dim_date(date_key),
        payment_date        DATE            NOT NULL,
        payment_amount_usd  DECIMAL(18,2)   NOT NULL,
        payment_method      NVARCHAR(50)    NOT NULL,
        settlement_days     INT             NOT NULL,
        dw_loaded_at_utc    DATETIME2(3)    NOT NULL DEFAULT SYSUTCDATETIME()
    );
    CREATE INDEX ix_fact_payments_date ON dw.fact_payments(payment_date) INCLUDE (payment_amount_usd, settlement_days);
END;
GO

IF OBJECT_ID(N'dw.fact_sla_events', N'U') IS NULL
BEGIN
    CREATE TABLE dw.fact_sla_events (
        sla_event_id        VARCHAR(20)     PRIMARY KEY,
        order_id            VARCHAR(20)     NOT NULL FOREIGN KEY REFERENCES dw.fact_orders(order_id),
        customer_key        INT             NOT NULL FOREIGN KEY REFERENCES dw.dim_customer(customer_key),
        region              NVARCHAR(50)    NOT NULL,
        product_line        NVARCHAR(60)    NOT NULL,
        promised_date       DATE            NOT NULL,
        actual_date         DATE            NULL,
        sla_target_days     SMALLINT        NOT NULL,
        delay_days          SMALLINT        NOT NULL,
        is_sla_breach       BIT             NOT NULL DEFAULT 0,
        sla_penalty_usd     DECIMAL(18,2)   NOT NULL,
        root_cause          NVARCHAR(100)   NOT NULL,
        dw_loaded_at_utc    DATETIME2(3)    NOT NULL DEFAULT SYSUTCDATETIME()
    );
    CREATE INDEX ix_fact_sla_region_breach ON dw.fact_sla_events(region, is_sla_breach)
        INCLUDE (sla_penalty_usd, root_cause, delay_days);
END;
GO

PRINT 'Gold star schema DDL created successfully.';
