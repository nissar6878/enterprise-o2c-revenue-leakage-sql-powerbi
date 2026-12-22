/* ============================================================================
   04_etl_stored_procedures.sql
   Purpose : Idempotent MERGE-based ETL procedures promoting Bronze -> Gold
             with safe TRY_CAST parsing, surrogate key lookup, anomaly flagging,
             and execution audit logging.
   ============================================================================ */

USE EnterpriseO2C_DW;
GO

CREATE OR ALTER PROCEDURE dw.usp_load_dimensions
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @run_id BIGINT, @rows INT = 0;
    INSERT INTO dq.etl_execution_log (pipeline_name, step_name)
    VALUES ('O2C_Daily_Refresh', 'usp_load_dimensions');
    SET @run_id = SCOPE_IDENTITY();

    BEGIN TRY
        BEGIN TRAN;

        -- 1. Customers (SCD Type 1 current-state upsert; extend valid_from/to for full SCD2)
        MERGE dw.dim_customer AS tgt
        USING (
            SELECT DISTINCT
                TRIM(customer_id)                               AS customer_id,
                TRIM(customer_name)                             AS customer_name,
                COALESCE(NULLIF(TRIM(industry), ''), 'Unknown') AS industry,
                TRIM(customer_tier)                             AS customer_tier,
                TRIM(region)                                    AS region,
                TRIM(country)                                   AS country,
                TRY_CAST(payment_terms_days AS SMALLINT)        AS payment_terms_days,
                TRY_CAST(credit_limit_usd AS DECIMAL(18,2))     AS credit_limit_usd,
                TRIM(risk_segment)                              AS risk_segment,
                TRY_CAST(onboarding_date AS DATE)               AS onboarding_date
            FROM stg.dim_customer_raw
            WHERE NULLIF(TRIM(customer_id), '') IS NOT NULL
        ) AS src
        ON tgt.customer_id = src.customer_id AND tgt.scd_is_current = 1
        WHEN MATCHED THEN
            UPDATE SET
                tgt.customer_name      = src.customer_name,
                tgt.industry           = src.industry,
                tgt.customer_tier      = src.customer_tier,
                tgt.region             = src.region,
                tgt.country            = src.country,
                tgt.payment_terms_days = src.payment_terms_days,
                tgt.credit_limit_usd   = src.credit_limit_usd,
                tgt.risk_segment       = src.risk_segment
        WHEN NOT MATCHED BY TARGET THEN
            INSERT (customer_id, customer_name, industry, customer_tier, region, country,
                    payment_terms_days, credit_limit_usd, risk_segment, onboarding_date, scd_is_current)
            VALUES (src.customer_id, src.customer_name, src.industry, src.customer_tier, src.region, src.country,
                    src.payment_terms_days, src.credit_limit_usd, src.risk_segment, src.onboarding_date, 1);
        SET @rows += @@ROWCOUNT;

        -- 2. Products
        MERGE dw.dim_product AS tgt
        USING (
            SELECT DISTINCT
                TRIM(product_id)                                 AS product_id,
                TRIM(product_name)                               AS product_name,
                TRIM(product_line)                               AS product_line,
                TRIM(category)                                   AS category,
                TRY_CAST(list_price_usd AS DECIMAL(18,2))        AS list_price_usd,
                TRY_CAST(unit_cost_usd AS DECIMAL(18,2))         AS unit_cost_usd,
                TRY_CAST(max_approved_disc_pct AS DECIMAL(7,4))  AS max_approved_disc_pct,
                COALESCE(TRY_CAST(is_active AS BIT), 1)          AS is_active
            FROM stg.dim_product_raw
            WHERE NULLIF(TRIM(product_id), '') IS NOT NULL
        ) AS src
        ON tgt.product_id = src.product_id
        WHEN MATCHED THEN
            UPDATE SET
                tgt.product_name          = src.product_name,
                tgt.product_line          = src.product_line,
                tgt.category              = src.category,
                tgt.list_price_usd        = src.list_price_usd,
                tgt.unit_cost_usd         = src.unit_cost_usd,
                tgt.max_approved_disc_pct = src.max_approved_disc_pct,
                tgt.is_active             = src.is_active
        WHEN NOT MATCHED BY TARGET THEN
            INSERT (product_id, product_name, product_line, category,
                    list_price_usd, unit_cost_usd, max_approved_disc_pct, is_active)
            VALUES (src.product_id, src.product_name, src.product_line, src.category,
                    src.list_price_usd, src.unit_cost_usd, src.max_approved_disc_pct, src.is_active);
        SET @rows += @@ROWCOUNT;

        -- 3. Sales Reps
        MERGE dw.dim_sales_rep AS tgt
        USING (
            SELECT DISTINCT
                TRIM(sales_rep_id)                          AS sales_rep_id,
                TRIM(sales_rep_name)                        AS sales_rep_name,
                TRIM(region)                                AS region,
                TRIM(manager_name)                          AS manager_name,
                TRY_CAST(annual_quota_usd AS DECIMAL(18,2)) AS annual_quota_usd,
                TRY_CAST(hire_date AS DATE)                 AS hire_date,
                COALESCE(TRY_CAST(is_active AS BIT), 1)     AS is_active
            FROM stg.dim_sales_rep_raw
            WHERE NULLIF(TRIM(sales_rep_id), '') IS NOT NULL
        ) AS src
        ON tgt.sales_rep_id = src.sales_rep_id
        WHEN MATCHED THEN
            UPDATE SET
                tgt.sales_rep_name   = src.sales_rep_name,
                tgt.region           = src.region,
                tgt.manager_name     = src.manager_name,
                tgt.annual_quota_usd = src.annual_quota_usd,
                tgt.is_active        = src.is_active
        WHEN NOT MATCHED BY TARGET THEN
            INSERT (sales_rep_id, sales_rep_name, region, manager_name,
                    annual_quota_usd, hire_date, is_active)
            VALUES (src.sales_rep_id, src.sales_rep_name, src.region, src.manager_name,
                    src.annual_quota_usd, src.hire_date, src.is_active);
        SET @rows += @@ROWCOUNT;

        -- 4. RLS Security Mapping
        MERGE sec.dim_security_access AS tgt
        USING (
            SELECT DISTINCT
                LOWER(TRIM(user_email))                 AS user_email,
                TRIM(full_name)                         AS full_name,
                TRIM(role_name)                         AS role_name,
                TRIM(region)                            AS region,
                COALESCE(TRY_CAST(is_active AS BIT), 1) AS is_active
            FROM stg.dim_security_access_raw
            WHERE NULLIF(TRIM(user_email), '') IS NOT NULL
        ) AS src
        ON tgt.user_email = src.user_email AND tgt.region = src.region
        WHEN MATCHED THEN
            UPDATE SET
                tgt.full_name = src.full_name,
                tgt.role_name = src.role_name,
                tgt.is_active = src.is_active
        WHEN NOT MATCHED BY TARGET THEN
            INSERT (user_email, full_name, role_name, region, is_active)
            VALUES (src.user_email, src.full_name, src.role_name, src.region, src.is_active);

        COMMIT TRAN;

        UPDATE dq.etl_execution_log
        SET completed_at_utc = SYSUTCDATETIME(),
            rows_processed   = @rows,
            rows_rejected    = 0,
            status           = 'SUCCESS'
        WHERE run_id = @run_id;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRAN;
        UPDATE dq.etl_execution_log
        SET completed_at_utc = SYSUTCDATETIME(),
            status           = 'FAILED',
            error_message    = ERROR_MESSAGE()
        WHERE run_id = @run_id;
        THROW;
    END CATCH;
END;
GO

CREATE OR ALTER PROCEDURE dw.usp_load_facts
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @run_id BIGINT, @rows INT = 0, @max_watermark DATETIME2(3);
    INSERT INTO dq.etl_execution_log (pipeline_name, step_name)
    VALUES ('O2C_Daily_Refresh', 'usp_load_facts');
    SET @run_id = SCOPE_IDENTITY();

    BEGIN TRY
        BEGIN TRAN;

        -- 1. fact_orders (recalculates excess discount dynamically against product policy)
        MERGE dw.fact_orders AS tgt
        USING (
            SELECT
                TRIM(s.order_id)                                   AS order_id,
                YEAR(TRY_CAST(s.order_date AS DATE)) * 10000
                  + MONTH(TRY_CAST(s.order_date AS DATE)) * 100
                  + DAY(TRY_CAST(s.order_date AS DATE))            AS order_date_key,
                TRY_CAST(s.order_date AS DATE)                     AS order_date,
                c.customer_key,
                p.product_key,
                r.sales_rep_key,
                TRIM(s.region)                                     AS region,
                TRY_CAST(s.quantity AS INT)                        AS quantity,
                TRY_CAST(s.list_price_usd AS DECIMAL(18,2))        AS list_price_usd,
                TRY_CAST(s.gross_amount_usd AS DECIMAL(18,2))      AS gross_amount_usd,
                TRY_CAST(s.cost_amount_usd AS DECIMAL(18,2))       AS cost_amount_usd,
                TRY_CAST(s.discount_pct AS DECIMAL(7,4))           AS discount_pct,
                p.max_approved_disc_pct                            AS max_approved_disc_pct,
                TRY_CAST(s.discount_amount_usd AS DECIMAL(18,2))   AS discount_amount_usd,
                CASE
                    WHEN TRY_CAST(s.discount_pct AS DECIMAL(7,4)) > p.max_approved_disc_pct
                    THEN ROUND(
                        TRY_CAST(s.gross_amount_usd AS DECIMAL(18,2))
                        * (TRY_CAST(s.discount_pct AS DECIMAL(7,4)) - p.max_approved_disc_pct), 2)
                    ELSE 0.00
                END                                                AS excess_discount_usd,
                TRY_CAST(s.net_order_amount_usd AS DECIMAL(18,2))  AS net_order_amount_usd,
                TRY_CAST(s.promised_date AS DATE)                  AS promised_date,
                TRY_CAST(NULLIF(TRIM(s.fulfilled_date), '') AS DATE) AS fulfilled_date,
                TRIM(s.order_status)                               AS order_status,
                CASE
                    WHEN TRY_CAST(s.discount_pct AS DECIMAL(7,4)) > p.max_approved_disc_pct THEN 1
                    ELSE 0
                END                                                AS is_unauthorized_disc,
                COALESCE(TRY_CAST(s.source_updated_at AS DATETIME2(3)), SYSUTCDATETIME()) AS source_updated_at
            FROM stg.fact_orders_raw s
            INNER JOIN dw.dim_customer c ON c.customer_id = TRIM(s.customer_id) AND c.scd_is_current = 1
            INNER JOIN dw.dim_product  p ON p.product_id  = TRIM(s.product_id)
            INNER JOIN dw.dim_sales_rep r ON r.sales_rep_id = TRIM(s.sales_rep_id)
        ) AS src
        ON tgt.order_id = src.order_id
        WHEN MATCHED AND src.source_updated_at >= tgt.source_updated_at THEN
            UPDATE SET
                tgt.order_status         = src.order_status,
                tgt.fulfilled_date       = src.fulfilled_date,
                tgt.excess_discount_usd  = src.excess_discount_usd,
                tgt.is_unauthorized_disc = src.is_unauthorized_disc,
                tgt.source_updated_at    = src.source_updated_at,
                tgt.dw_loaded_at_utc     = SYSUTCDATETIME()
        WHEN NOT MATCHED BY TARGET THEN
            INSERT (order_id, order_date_key, order_date, customer_key, product_key, sales_rep_key,
                    region, quantity, list_price_usd, gross_amount_usd, cost_amount_usd,
                    discount_pct, max_approved_disc_pct, discount_amount_usd, excess_discount_usd,
                    net_order_amount_usd, promised_date, fulfilled_date, order_status,
                    is_unauthorized_disc, source_updated_at)
            VALUES (src.order_id, src.order_date_key, src.order_date, src.customer_key, src.product_key,
                    src.sales_rep_key, src.region, src.quantity, src.list_price_usd, src.gross_amount_usd,
                    src.cost_amount_usd, src.discount_pct, src.max_approved_disc_pct, src.discount_amount_usd,
                    src.excess_discount_usd, src.net_order_amount_usd, src.promised_date, src.fulfilled_date,
                    src.order_status, src.is_unauthorized_disc, src.source_updated_at);
        SET @rows += @@ROWCOUNT;

        -- 2. fact_invoices (auto-detects duplicate invoices per order_id using ROW_NUMBER)
        ;WITH RankedInvoices AS (
            SELECT
                TRIM(s.invoice_id) AS invoice_id,
                TRIM(s.order_id)   AS order_id,
                c.customer_key,
                YEAR(TRY_CAST(s.invoice_date AS DATE)) * 10000
                  + MONTH(TRY_CAST(s.invoice_date AS DATE)) * 100
                  + DAY(TRY_CAST(s.invoice_date AS DATE)) AS invoice_date_key,
                TRIM(s.region) AS region,
                TRY_CAST(s.invoice_date AS DATE) AS invoice_date,
                TRY_CAST(s.due_date AS DATE)     AS due_date,
                TRY_CAST(s.invoice_amount_usd AS DECIMAL(18,2))      AS invoice_amount_usd,
                TRY_CAST(s.expected_amount_usd AS DECIMAL(18,2))     AS expected_amount_usd,
                TRY_CAST(s.billing_undercharge_usd AS DECIMAL(18,2)) AS billing_undercharge_usd,
                TRY_CAST(s.paid_amount_usd AS DECIMAL(18,2))         AS paid_amount_usd,
                TRY_CAST(s.outstanding_usd AS DECIMAL(18,2))         AS outstanding_usd,
                TRY_CAST(s.overdue_days AS INT)                      AS overdue_days,
                TRIM(s.invoice_status)                               AS invoice_status,
                CASE
                    WHEN ROW_NUMBER() OVER (
                        PARTITION BY TRIM(s.order_id)
                        ORDER BY TRY_CAST(s.invoice_date AS DATE) ASC, TRIM(s.invoice_id) ASC
                    ) > 1 THEN 1 ELSE 0
                END AS detected_duplicate_flag,
                COALESCE(TRY_CAST(s.source_updated_at AS DATETIME2(3)), SYSUTCDATETIME()) AS source_updated_at
            FROM stg.fact_invoices_raw s
            INNER JOIN dw.dim_customer c ON c.customer_id = TRIM(s.customer_id) AND c.scd_is_current = 1
        )
        MERGE dw.fact_invoices AS tgt
        USING RankedInvoices AS src
        ON tgt.invoice_id = src.invoice_id
        WHEN MATCHED THEN
            UPDATE SET
                tgt.paid_amount_usd   = src.paid_amount_usd,
                tgt.outstanding_usd   = src.outstanding_usd,
                tgt.overdue_days      = src.overdue_days,
                tgt.invoice_status    = src.invoice_status,
                tgt.is_duplicate_flag = src.detected_duplicate_flag,
                tgt.source_updated_at = src.source_updated_at,
                tgt.dw_loaded_at_utc  = SYSUTCDATETIME()
        WHEN NOT MATCHED BY TARGET THEN
            INSERT (invoice_id, order_id, customer_key, invoice_date_key, region, invoice_date, due_date,
                    invoice_amount_usd, expected_amount_usd, billing_undercharge_usd, paid_amount_usd,
                    outstanding_usd, overdue_days, invoice_status, is_duplicate_flag, source_updated_at)
            VALUES (src.invoice_id, src.order_id, src.customer_key, src.invoice_date_key, src.region,
                    src.invoice_date, src.due_date, src.invoice_amount_usd, src.expected_amount_usd,
                    src.billing_undercharge_usd, src.paid_amount_usd, src.outstanding_usd,
                    src.overdue_days, src.invoice_status, src.detected_duplicate_flag, src.source_updated_at);
        SET @rows += @@ROWCOUNT;

        -- 3. fact_payments
        MERGE dw.fact_payments AS tgt
        USING (
            SELECT
                TRIM(s.payment_id) AS payment_id,
                TRIM(s.invoice_id) AS invoice_id,
                TRIM(s.order_id)   AS order_id,
                c.customer_key,
                YEAR(TRY_CAST(s.payment_date AS DATE)) * 10000
                  + MONTH(TRY_CAST(s.payment_date AS DATE)) * 100
                  + DAY(TRY_CAST(s.payment_date AS DATE)) AS payment_date_key,
                TRY_CAST(s.payment_date AS DATE)                 AS payment_date,
                TRY_CAST(s.payment_amount_usd AS DECIMAL(18,2))  AS payment_amount_usd,
                TRIM(s.payment_method)                           AS payment_method,
                TRY_CAST(s.settlement_days AS INT)               AS settlement_days
            FROM stg.fact_payments_raw s
            INNER JOIN dw.dim_customer c ON c.customer_id = TRIM(s.customer_id) AND c.scd_is_current = 1
        ) AS src
        ON tgt.payment_id = src.payment_id
        WHEN NOT MATCHED BY TARGET THEN
            INSERT (payment_id, invoice_id, order_id, customer_key, payment_date_key,
                    payment_date, payment_amount_usd, payment_method, settlement_days)
            VALUES (src.payment_id, src.invoice_id, src.order_id, src.customer_key, src.payment_date_key,
                    src.payment_date, src.payment_amount_usd, src.payment_method, src.settlement_days);
        SET @rows += @@ROWCOUNT;

        -- 4. fact_sla_events
        MERGE dw.fact_sla_events AS tgt
        USING (
            SELECT
                TRIM(s.sla_event_id) AS sla_event_id,
                TRIM(s.order_id)     AS order_id,
                c.customer_key,
                TRIM(s.region)       AS region,
                TRIM(s.product_line) AS product_line,
                TRY_CAST(s.promised_date AS DATE)                   AS promised_date,
                TRY_CAST(NULLIF(TRIM(s.actual_date), '') AS DATE)   AS actual_date,
                TRY_CAST(s.sla_target_days AS SMALLINT)             AS sla_target_days,
                TRY_CAST(s.delay_days AS SMALLINT)                  AS delay_days,
                COALESCE(TRY_CAST(s.is_sla_breach AS BIT), 0)       AS is_sla_breach,
                TRY_CAST(s.sla_penalty_usd AS DECIMAL(18,2))        AS sla_penalty_usd,
                TRIM(s.root_cause)                                  AS root_cause
            FROM stg.fact_sla_events_raw s
            INNER JOIN dw.dim_customer c ON c.customer_id = TRIM(s.customer_id) AND c.scd_is_current = 1
        ) AS src
        ON tgt.sla_event_id = src.sla_event_id
        WHEN MATCHED THEN
            UPDATE SET
                tgt.actual_date     = src.actual_date,
                tgt.delay_days      = src.delay_days,
                tgt.is_sla_breach   = src.is_sla_breach,
                tgt.sla_penalty_usd = src.sla_penalty_usd,
                tgt.root_cause      = src.root_cause
        WHEN NOT MATCHED BY TARGET THEN
            INSERT (sla_event_id, order_id, customer_key, region, product_line, promised_date,
                    actual_date, sla_target_days, delay_days, is_sla_breach, sla_penalty_usd, root_cause)
            VALUES (src.sla_event_id, src.order_id, src.customer_key, src.region, src.product_line,
                    src.promised_date, src.actual_date, src.sla_target_days, src.delay_days,
                    src.is_sla_breach, src.sla_penalty_usd, src.root_cause);
        SET @rows += @@ROWCOUNT;

        -- Update high-watermark for incremental CDC polling
        SELECT @max_watermark = MAX(source_updated_at) FROM dw.fact_orders;
        MERGE dq.etl_watermark AS tgt
        USING (SELECT 'dw.fact_orders' AS table_name, @max_watermark AS wm) AS src
        ON tgt.table_name = src.table_name
        WHEN MATCHED THEN
            UPDATE SET tgt.last_watermark_utc = COALESCE(src.wm, tgt.last_watermark_utc),
                       tgt.last_sync_run_id   = @run_id,
                       tgt.updated_at_utc     = SYSUTCDATETIME()
        WHEN NOT MATCHED THEN
            INSERT (table_name, last_watermark_utc, last_sync_run_id)
            VALUES (src.table_name, COALESCE(src.wm, '2025-01-01'), @run_id);

        COMMIT TRAN;

        UPDATE dq.etl_execution_log
        SET completed_at_utc = SYSUTCDATETIME(),
            rows_processed   = @rows,
            status           = 'SUCCESS'
        WHERE run_id = @run_id;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRAN;
        UPDATE dq.etl_execution_log
        SET completed_at_utc = SYSUTCDATETIME(),
            status           = 'FAILED',
            error_message    = ERROR_MESSAGE()
        WHERE run_id = @run_id;
        THROW;
    END CATCH;
END;
GO
