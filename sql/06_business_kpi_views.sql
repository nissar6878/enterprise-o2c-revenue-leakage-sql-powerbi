/* ============================================================================
   06_business_kpi_views.sql
   Purpose : Analytical reporting views exposing executive-ready KPIs using
             CTEs, window functions, aging logic, and customer risk scoring.
   ============================================================================ */

USE EnterpriseO2C_DW;
GO

/* 1. Monthly Revenue Leakage Executive Summary (with MoM % via LAG) */
CREATE OR ALTER VIEW rpt.vw_monthly_revenue_leakage
AS
WITH OrderAgg AS (
    SELECT
        d.year_month,
        d.year_month_sort,
        o.region,
        COUNT(DISTINCT o.order_id)                                     AS total_orders,
        SUM(o.gross_amount_usd)                                        AS gross_revenue_usd,
        SUM(o.net_order_amount_usd)                                    AS net_revenue_usd,
        SUM(o.cost_amount_usd)                                         AS total_cost_usd,
        SUM(o.excess_discount_usd)                                     AS excess_discount_leakage_usd,
        SUM(CASE WHEN o.is_unauthorized_disc = 1 THEN 1 ELSE 0 END)    AS unauth_discount_count
    FROM dw.fact_orders o
    INNER JOIN dw.dim_date d ON d.date_key = o.order_date_key
    GROUP BY d.year_month, d.year_month_sort, o.region
),
InvoiceAgg AS (
    SELECT
        d.year_month,
        i.region,
        SUM(CASE WHEN i.is_duplicate_flag = 0 THEN i.billing_undercharge_usd ELSE 0 END) AS billing_undercharge_usd,
        SUM(CASE WHEN i.is_duplicate_flag = 1 THEN i.invoice_amount_usd ELSE 0 END)      AS duplicate_invoice_exposure_usd
    FROM dw.fact_invoices i
    INNER JOIN dw.dim_date d ON d.date_key = i.invoice_date_key
    GROUP BY d.year_month, i.region
),
SlaAgg AS (
    SELECT
        FORMAT(o.order_date, 'yyyy-MM') AS year_month,
        s.region,
        SUM(s.sla_penalty_usd)                                         AS sla_penalty_usd,
        SUM(CASE WHEN s.is_sla_breach = 1 THEN 1 ELSE 0 END)           AS sla_breach_count
    FROM dw.fact_sla_events s
    INNER JOIN dw.fact_orders o ON o.order_id = s.order_id
    GROUP BY FORMAT(o.order_date, 'yyyy-MM'), s.region
)
SELECT
    oa.year_month,
    oa.year_month_sort,
    oa.region,
    oa.total_orders,
    oa.gross_revenue_usd,
    oa.net_revenue_usd,
    ROUND((oa.net_revenue_usd - oa.total_cost_usd) * 100.0 / NULLIF(oa.net_revenue_usd, 0), 2) AS gross_margin_pct,
    oa.excess_discount_leakage_usd,
    COALESCE(ia.billing_undercharge_usd, 0)                                                     AS billing_undercharge_usd,
    COALESCE(ia.duplicate_invoice_exposure_usd, 0)                                              AS duplicate_invoice_exposure_usd,
    COALESCE(sa.sla_penalty_usd, 0)                                                             AS sla_penalty_usd,
    oa.excess_discount_leakage_usd
      + COALESCE(ia.billing_undercharge_usd, 0)
      + COALESCE(sa.sla_penalty_usd, 0)                                                         AS direct_leakage_usd,
    LAG(oa.net_revenue_usd) OVER (PARTITION BY oa.region ORDER BY oa.year_month_sort)           AS prev_month_net_rev_usd,
    ROUND(
        (oa.net_revenue_usd - LAG(oa.net_revenue_usd) OVER (PARTITION BY oa.region ORDER BY oa.year_month_sort))
        * 100.0 / NULLIF(LAG(oa.net_revenue_usd) OVER (PARTITION BY oa.region ORDER BY oa.year_month_sort), 0),
        2
    ) AS mom_revenue_growth_pct
FROM OrderAgg oa
LEFT JOIN InvoiceAgg ia ON ia.year_month = oa.year_month AND ia.region = oa.region
LEFT JOIN SlaAgg     sa ON sa.year_month = oa.year_month AND sa.region = oa.region;
GO

/* 2. Unbilled Fulfilled Orders Detector (Revenue Sitting Unrecognized) */
CREATE OR ALTER VIEW rpt.vw_unbilled_fulfilled_orders
AS
SELECT
    o.order_id,
    o.order_date,
    o.fulfilled_date,
    DATEDIFF(DAY, o.fulfilled_date, '2026-12-20') AS days_unbilled,
    c.customer_name,
    c.customer_tier,
    o.region,
    p.product_name,
    r.sales_rep_name,
    o.net_order_amount_usd AS unbilled_revenue_usd
FROM dw.fact_orders o
INNER JOIN dw.dim_customer  c ON c.customer_key  = o.customer_key
INNER JOIN dw.dim_product   p ON p.product_key   = o.product_key
INNER JOIN dw.dim_sales_rep r ON r.sales_rep_key = o.sales_rep_key
LEFT JOIN dw.fact_invoices  i ON i.order_id = o.order_id AND i.is_duplicate_flag = 0
WHERE o.order_status = 'Fulfilled'
  AND i.invoice_id IS NULL;
GO

/* 3. Accounts Receivable (AR) Aging & Credit Limit Utilization */
CREATE OR ALTER VIEW rpt.vw_ar_aging_summary
AS
SELECT
    i.invoice_id,
    i.order_id,
    c.customer_id,
    c.customer_name,
    c.customer_tier,
    c.risk_segment,
    c.credit_limit_usd,
    i.region,
    i.invoice_date,
    i.due_date,
    i.invoice_amount_usd,
    i.paid_amount_usd,
    i.outstanding_usd,
    i.overdue_days,
    i.invoice_status,
    CASE
        WHEN i.overdue_days = 0               THEN 'Current (Not Due)'
        WHEN i.overdue_days BETWEEN 1 AND 30  THEN '1-30 Days'
        WHEN i.overdue_days BETWEEN 31 AND 60 THEN '31-60 Days'
        WHEN i.overdue_days BETWEEN 61 AND 90 THEN '61-90 Days'
        ELSE '90+ Days (Critical)'
    END AS aging_bucket,
    CASE
        WHEN i.overdue_days = 0               THEN 1
        WHEN i.overdue_days BETWEEN 1 AND 30  THEN 2
        WHEN i.overdue_days BETWEEN 31 AND 60 THEN 3
        WHEN i.overdue_days BETWEEN 61 AND 90 THEN 4
        ELSE 5
    END AS aging_bucket_sort,
    SUM(i.outstanding_usd) OVER (PARTITION BY c.customer_key) AS customer_total_open_ar_usd,
    ROUND(
        SUM(i.outstanding_usd) OVER (PARTITION BY c.customer_key) * 100.0
        / NULLIF(c.credit_limit_usd, 0), 2
    ) AS credit_utilization_pct
FROM dw.fact_invoices i
INNER JOIN dw.dim_customer c ON c.customer_key = i.customer_key
WHERE i.is_duplicate_flag = 0
  AND i.outstanding_usd > 0;
GO

/* 4. Customer Revenue Risk & Churn Signal Scorecard */
CREATE OR ALTER VIEW rpt.vw_customer_risk_scorecard
AS
WITH CustMetrics AS (
    SELECT
        c.customer_key,
        c.customer_id,
        c.customer_name,
        c.industry,
        c.customer_tier,
        c.region,
        c.credit_limit_usd,
        COUNT(DISTINCT o.order_id)                             AS lifetime_orders,
        SUM(o.net_order_amount_usd)                            AS lifetime_net_revenue_usd,
        SUM(o.excess_discount_usd)                             AS total_excess_discount_usd,
        MAX(o.order_date)                                      AS last_order_date,
        DATEDIFF(DAY, MAX(o.order_date), '2026-12-20')         AS days_since_last_order
    FROM dw.dim_customer c
    LEFT JOIN dw.fact_orders o ON o.customer_key = c.customer_key
    WHERE c.scd_is_current = 1
    GROUP BY c.customer_key, c.customer_id, c.customer_name, c.industry,
             c.customer_tier, c.region, c.credit_limit_usd
),
CustAR AS (
    SELECT
        customer_key,
        SUM(outstanding_usd)                                   AS open_ar_usd,
        SUM(CASE WHEN overdue_days > 60 THEN outstanding_usd ELSE 0 END) AS ar_60plus_usd
    FROM dw.fact_invoices
    WHERE is_duplicate_flag = 0
    GROUP BY customer_key
),
CustSLA AS (
    SELECT
        customer_key,
        COUNT(*)                                               AS total_sla_events,
        SUM(CASE WHEN is_sla_breach = 1 THEN 1 ELSE 0 END)     AS breach_count,
        SUM(sla_penalty_usd)                                   AS penalty_usd
    FROM dw.fact_sla_events
    WHERE actual_date IS NOT NULL
    GROUP BY customer_key
)
SELECT
    cm.*,
    COALESCE(ca.open_ar_usd, 0)                                AS open_ar_usd,
    COALESCE(ca.ar_60plus_usd, 0)                              AS ar_60plus_usd,
    ROUND(COALESCE(ca.open_ar_usd, 0) * 100.0 / NULLIF(cm.credit_limit_usd, 0), 1) AS credit_util_pct,
    COALESCE(cs.breach_count, 0)                               AS sla_breach_count,
    COALESCE(cs.penalty_usd, 0)                                AS sla_penalty_usd,
    -- Composite 0-100 Risk Score (higher = worse)
    (
        CASE WHEN COALESCE(ca.ar_60plus_usd, 0) > 0 THEN 35 ELSE 0 END +
        CASE WHEN cm.days_since_last_order > 90 THEN 25 WHEN cm.days_since_last_order > 60 THEN 12 ELSE 0 END +
        CASE WHEN COALESCE(cs.breach_count, 0) >= 3 THEN 20 WHEN COALESCE(cs.breach_count, 0) >= 1 THEN 10 ELSE 0 END +
        CASE WHEN cm.total_excess_discount_usd >= 5000 THEN 20 WHEN cm.total_excess_discount_usd > 0 THEN 8 ELSE 0 END
    ) AS composite_risk_score,
    CASE
        WHEN (CASE WHEN COALESCE(ca.ar_60plus_usd, 0) > 0 THEN 35 ELSE 0 END +
              CASE WHEN cm.days_since_last_order > 90 THEN 25 WHEN cm.days_since_last_order > 60 THEN 12 ELSE 0 END +
              CASE WHEN COALESCE(cs.breach_count, 0) >= 3 THEN 20 WHEN COALESCE(cs.breach_count, 0) >= 1 THEN 10 ELSE 0 END +
              CASE WHEN cm.total_excess_discount_usd >= 5000 THEN 20 WHEN cm.total_excess_discount_usd > 0 THEN 8 ELSE 0 END) >= 60
        THEN 'Critical Risk'
        WHEN (CASE WHEN COALESCE(ca.ar_60plus_usd, 0) > 0 THEN 35 ELSE 0 END +
              CASE WHEN cm.days_since_last_order > 90 THEN 25 WHEN cm.days_since_last_order > 60 THEN 12 ELSE 0 END +
              CASE WHEN COALESCE(cs.breach_count, 0) >= 3 THEN 20 WHEN COALESCE(cs.breach_count, 0) >= 1 THEN 10 ELSE 0 END +
              CASE WHEN cm.total_excess_discount_usd >= 5000 THEN 20 WHEN cm.total_excess_discount_usd > 0 THEN 8 ELSE 0 END) >= 35
        THEN 'Watchlist'
        ELSE 'Healthy'
    END AS risk_tier
FROM CustMetrics cm
LEFT JOIN CustAR  ca ON ca.customer_key = cm.customer_key
LEFT JOIN CustSLA cs ON cs.customer_key = cm.customer_key;
GO

/* 5. Sales Rep Quota Attainment vs. Excess Discount Leakage */
CREATE OR ALTER VIEW rpt.vw_sales_rep_governance
AS
SELECT
    r.sales_rep_id,
    r.sales_rep_name,
    r.region,
    r.manager_name,
    r.annual_quota_usd,
    COUNT(DISTINCT o.order_id)                                   AS total_orders,
    SUM(CASE WHEN d.calendar_year = 2026 THEN o.net_order_amount_usd ELSE 0 END) AS rev_2026_usd,
    ROUND(
        SUM(CASE WHEN d.calendar_year = 2026 THEN o.net_order_amount_usd ELSE 0 END) * 100.0
        / NULLIF(r.annual_quota_usd, 0), 1
    ) AS quota_attainment_2026_pct,
    SUM(o.excess_discount_usd)                                   AS excess_discount_usd,
    SUM(CASE WHEN o.is_unauthorized_disc = 1 THEN 1 ELSE 0 END)  AS policy_violation_orders,
    RANK() OVER (PARTITION BY r.region ORDER BY SUM(o.excess_discount_usd) DESC) AS region_leakage_rank
FROM dw.dim_sales_rep r
LEFT JOIN dw.fact_orders o ON o.sales_rep_key = r.sales_rep_key
LEFT JOIN dw.dim_date d ON d.date_key = o.order_date_key
GROUP BY r.sales_rep_id, r.sales_rep_name, r.region, r.manager_name, r.annual_quota_usd;
GO
