/* ============================================================================
   07_validation_and_dq_checks.sql
   Purpose : Pre-refresh Data Quality Gate executed BEFORE triggering Power BI
             dataset refresh (integrates with Power Automate / Fabric pipelines).
             Prevents corrupt staging data from contaminating executive KPIs.
   ============================================================================ */

USE EnterpriseO2C_DW;
GO

CREATE OR ALTER PROCEDURE dq.usp_run_quality_gate
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @critical_failures INT = 0;

    -- DQ-001: Negative or zero order amounts (CRITICAL)
    INSERT INTO dq.data_quality_results (rule_code, rule_name, target_table, severity, failed_row_count, threshold_allowed, check_status, remediation_hint)
    SELECT
        'DQ-001',
        'No zero or negative gross/net order amounts',
        'dw.fact_orders',
        'CRITICAL',
        COUNT(*),
        0,
        CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END,
        'Quarantine bad ERP order lines and notify Revenue Ops.'
    FROM dw.fact_orders
    WHERE gross_amount_usd <= 0 OR net_order_amount_usd <= 0;

    -- DQ-002: Orphaned invoices without matching order (CRITICAL)
    INSERT INTO dq.data_quality_results (rule_code, rule_name, target_table, severity, failed_row_count, threshold_allowed, check_status, remediation_hint)
    SELECT
        'DQ-002',
        'Referential integrity: every invoice maps to an order',
        'dw.fact_invoices',
        'CRITICAL',
        COUNT(*),
        0,
        CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END,
        'Verify ERP order_id key propagation prior to billing run.'
    FROM dw.fact_invoices i
    LEFT JOIN dw.fact_orders o ON o.order_id = i.order_id
    WHERE o.order_id IS NULL;

    -- DQ-003: Payments exceeding invoice amount (HIGH)
    INSERT INTO dq.data_quality_results (rule_code, rule_name, target_table, severity, failed_row_count, threshold_allowed, check_status, remediation_hint)
    SELECT
        'DQ-003',
        'Total payments must not exceed invoice amount',
        'dw.fact_payments',
        'HIGH',
        COUNT(*),
        0,
        CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END,
        'Review overpayment / unapplied credit memo with AR team.'
    FROM (
        SELECT i.invoice_id, i.invoice_amount_usd, SUM(p.payment_amount_usd) AS paid_sum
        FROM dw.fact_invoices i
        INNER JOIN dw.fact_payments p ON p.invoice_id = i.invoice_id
        GROUP BY i.invoice_id, i.invoice_amount_usd
        HAVING SUM(p.payment_amount_usd) > i.invoice_amount_usd + 0.01
    ) x;

    -- DQ-004: Duplicate invoice monitoring (Business Alert - tracks count vs threshold)
    INSERT INTO dq.data_quality_results (rule_code, rule_name, target_table, severity, failed_row_count, threshold_allowed, check_status, remediation_hint)
    SELECT
        'DQ-004',
        'Duplicate invoices detected for same order_id',
        'dw.fact_invoices',
        'HIGH',
        COUNT(*),
        0,
        CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END,
        'Route flagged invoice_id values to Finance Controller for void/credit.'
    FROM dw.fact_invoices
    WHERE is_duplicate_flag = 1;

    -- DQ-005: Unbilled fulfilled orders older than 7 days (MEDIUM)
    INSERT INTO dq.data_quality_results (rule_code, rule_name, target_table, severity, failed_row_count, threshold_allowed, check_status, remediation_hint)
    SELECT
        'DQ-005',
        'Fulfilled orders unbilled > 7 days',
        'rpt.vw_unbilled_fulfilled_orders',
        'MEDIUM',
        COUNT(*),
        0,
        CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END,
        'Trigger automated billing queue ticket for unbilled revenue.'
    FROM rpt.vw_unbilled_fulfilled_orders
    WHERE days_unbilled > 7;

    -- DQ-006: Future-dated orders check (CRITICAL)
    INSERT INTO dq.data_quality_results (rule_code, rule_name, target_table, severity, failed_row_count, threshold_allowed, check_status, remediation_hint)
    SELECT
        'DQ-006',
        'No orders dated after control date',
        'dw.fact_orders',
        'CRITICAL',
        COUNT(*),
        0,
        CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END,
        'Check ERP timezone conversion / clock skew.'
    FROM dw.fact_orders
    WHERE order_date > '2026-12-31';

    -- Return latest gate summary for Power Automate HTTP/SQL action
    SELECT TOP 6
        rule_code,
        rule_name,
        target_table,
        severity,
        failed_row_count,
        check_status,
        remediation_hint
    FROM dq.data_quality_results
    ORDER BY dq_result_id DESC;

    -- Halt Power BI refresh ONLY if CRITICAL rules fail
    SELECT @critical_failures = COUNT(*)
    FROM (
        SELECT TOP 6 severity, check_status
        FROM dq.data_quality_results
        ORDER BY dq_result_id DESC
    ) recent
    WHERE severity = 'CRITICAL' AND check_status = 'FAIL';

    IF @critical_failures > 0
    BEGIN
        THROW 51000, 'CRITICAL Data Quality Gate FAILED — Power BI refresh halted.', 1;
    END;
END;
GO
