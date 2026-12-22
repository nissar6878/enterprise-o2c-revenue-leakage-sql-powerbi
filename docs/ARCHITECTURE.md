# Architecture & Real-Time Data Flow

## System Overview

The **Enterprise Order-to-Cash (O2C) & Revenue Leakage Analytics Platform** combines a Medallion SQL Server warehouse with Power BI Hybrid Mode to eliminate the 30–45 day month-end blind spot in corporate finance reporting.

```mermaid
flowchart LR
    subgraph Sources["Operational ERP & Systems"]
        ERP["ERP Orders & Pricing"]
        BILL["Billing & Invoicing"]
        BANK["Payments / Treasury"]
        LOG["Fulfillment & SLA Events"]
    end

    subgraph SQL["SQL Server / Azure SQL — EnterpriseO2C_DW"]
        STG["Bronze: stg.* Raw Staging"]
        ETL["MERGE ETL + Auto Anomaly Flags\n(dw.usp_load_dimensions / facts)"]
        DQ["Pre-Refresh DQ Gate\n(dq.usp_run_quality_gate)"]
        DW["Gold: dw.* Star Schema\n(Columnstore / Covering Indexes)"]
        RPT["rpt.* KPI Views & Hot Feed\n(CDC / Watermark Delta)"]
    end

    subgraph PBI["Microsoft Power BI & Power Platform"]
        IMP["Import Partitions\n(24M History)"]
        DQRT["DirectQuery Hot Partition\n(Live Alerts Feed)"]
        RLS["Dynamic RLS\n(sec.dim_security_access)"]
        PA["Power Automate Alerts\n(Teams / Email Escalation)"]
    end

    ERP --> STG
    BILL --> STG
    BANK --> STG
    LOG --> STG
    STG --> ETL --> DW --> DQ
    DQ -- "PASS" --> IMP
    DQ -- "CRITICAL FAIL" --> PA
    DW --> RPT --> DQRT
    RLS --> IMP
    RLS --> DQRT
    DQRT --> PA
```

## Why Hybrid Storage Mode?

| Layer | Storage Mode | Refresh Frequency | Benefit |
| :--- | :--- | :--- | :--- |
| `dim_date`, `dim_customer`, `dim_product`, `dim_sales_rep` | **Dual** | With historical refresh | Single-engine joins for both Import and DirectQuery queries |
| `fact_orders`, `fact_invoices` (Historical > 7 days) | **Import (Incremental)** | Scheduled daily / hourly | Sub-second VertiPaq compression & low SQL Server CPU load |
| `fact_orders`, `fact_invoices` (Latest window) & `vw_realtime_alerts_feed` | **DirectQuery** | Real-time on visual load | Immediate visibility into duplicate invoices & unauthorized discounts |

## Medallion Layers & Governance

1. **Bronze (`stg.*`)**: Loosely typed ingestion tables with `ingested_at_utc` metadata so malformed source strings never crash batch loads.
2. **Gold (`dw.*`)**: Typed Star Schema with surrogate keys (`*_key`), PK/FK integrity, SCD Type 2 metadata on `dim_customer`, and covering indexes optimized for BI aggregation queries.
3. **Semantic Views (`rpt.*`)**: Business logic centralized in SQL CTEs and window functions (`ROW_NUMBER`, `LAG`, `RANK`, `SUM() OVER`) so Power BI, Excel, and auditors share one version of the truth.
4. **Data Quality Gate (`dq.*`)**: Automated pre-refresh assertions (`DQ-001` through `DQ-006`) halt executive report refresh on `CRITICAL` failures while logging `HIGH`/`MEDIUM` business exceptions for triage.
5. **Security (`sec.*`)**: Email-driven Dynamic RLS (`USERPRINCIPALNAME()`) isolates Regional Directors to their territory while granting CFO/Finance leadership global visibility.
