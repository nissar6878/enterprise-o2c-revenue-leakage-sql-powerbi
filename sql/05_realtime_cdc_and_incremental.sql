/* ============================================================================
   05_realtime_cdc_and_incremental.sql
   Purpose : Near-real-time delta extraction pattern using SQL Server Change
             Tracking + Watermark-based Incremental Refresh views for Power BI
             Hybrid Mode (Import history + DirectQuery hot partition).
   ============================================================================ */

USE EnterpriseO2C_DW;
GO

/* 1. SQL Server Change Tracking enablement (run with ALTER DATABASE perms)
ALTER DATABASE EnterpriseO2C_DW
SET CHANGE_TRACKING = ON
(CHANGE_RETENTION = 7 DAYS, AUTO_CLEANUP = ON);

ALTER TABLE dw.fact_orders
ENABLE CHANGE_TRACKING WITH (TRACK_COLUMNS_UPDATED = ON);

ALTER TABLE dw.fact_invoices
ENABLE CHANGE_TRACKING WITH (TRACK_COLUMNS_UPDATED = ON);
*/

/* 2. Hot-Partition Real-Time View (last 30 days) for DirectQuery / Push Alerts */
CREATE OR ALTER VIEW rpt.vw_realtime_alerts_feed
AS
WITH RecentLeakage AS (
    SELECT
        o.source_updated_at                                     AS event_timestamp,
        'UNAUTHORIZED_DISCOUNT'                                 AS alert_type,
        o.order_id                                              AS reference_id,
        c.customer_name,
        o.region,
        o.excess_discount_usd                                   AS financial_impact_usd,
        CONCAT('Discount ', FORMAT(o.discount_pct * 100, '0.0'),
               '% exceeded policy cap ', FORMAT(o.max_approved_disc_pct * 100, '0.0'), '%') AS detail_message,
        CASE WHEN o.excess_discount_usd >= 5000 THEN 'CRITICAL' ELSE 'HIGH' END AS severity
    FROM dw.fact_orders o
    INNER JOIN dw.dim_customer c ON c.customer_key = o.customer_key
    WHERE o.is_unauthorized_disc = 1

    UNION ALL

    SELECT
        i.source_updated_at,
        'DUPLICATE_INVOICE',
        i.invoice_id,
        c.customer_name,
        i.region,
        i.invoice_amount_usd,
        CONCAT('Duplicate invoice detected for order ', i.order_id),
        'CRITICAL'
    FROM dw.fact_invoices i
    INNER JOIN dw.dim_customer c ON c.customer_key = i.customer_key
    WHERE i.is_duplicate_flag = 1

    UNION ALL

    SELECT
        CAST(s.actual_date AS DATETIME2(3)),
        'SLA_BREACH_PENALTY',
        s.order_id,
        c.customer_name,
        s.region,
        s.sla_penalty_usd,
        CONCAT('Late by ', s.delay_days, 'd — Root cause: ', s.root_cause),
        CASE WHEN s.sla_penalty_usd >= 1500 THEN 'CRITICAL' ELSE 'MEDIUM' END
    FROM dw.fact_sla_events s
    INNER JOIN dw.dim_customer c ON c.customer_key = s.customer_key
    WHERE s.is_sla_breach = 1
      AND s.actual_date IS NOT NULL
)
SELECT
    event_timestamp,
    alert_type,
    reference_id,
    customer_name,
    region,
    financial_impact_usd,
    detail_message,
    severity
FROM RecentLeakage;
GO

/* 3. Parameterized Incremental Delta Stored Procedure (called by Power Automate / ADF) */
CREATE OR ALTER PROCEDURE rpt.usp_get_incremental_orders_delta
    @RangeStart DATETIME2(3),
    @RangeEnd   DATETIME2(3)
AS
BEGIN
    SET NOCOUNT ON;

    SELECT
        o.order_id,
        o.order_date,
        o.customer_key,
        o.product_key,
        o.sales_rep_key,
        o.region,
        o.quantity,
        o.gross_amount_usd,
        o.cost_amount_usd,
        o.discount_pct,
        o.max_approved_disc_pct,
        o.discount_amount_usd,
        o.excess_discount_usd,
        o.net_order_amount_usd,
        o.order_status,
        o.is_unauthorized_disc,
        o.source_updated_at
    FROM dw.fact_orders o
    WHERE o.source_updated_at >= @RangeStart
      AND o.source_updated_at <  @RangeEnd
    ORDER BY o.source_updated_at ASC;
END;
GO
