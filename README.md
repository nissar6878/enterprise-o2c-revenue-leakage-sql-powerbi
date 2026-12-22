# Enterprise Order-to-Cash (O2C), Revenue Leakage & AR Aging — Real-Time SQL + Power BI Solution

![SQL Server](https://img.shields.io/badge/SQL%20Server-T--SQL%20%7C%20Star%20Schema-0F4C81?style=flat-square&logo=microsoftsqlserver&logoColor=white)
![Power BI](https://img.shields.io/badge/Power%20BI-DAX%20%7C%20Power%20Query%20%7C%20RLS-F2C811?style=flat-square&logo=powerbi&logoColor=black)
![Architecture](https://img.shields.io/badge/Architecture-Medallion%20%2B%20Hybrid%20DirectQuery-0EA5A4?style=flat-square)
![License: MIT](https://img.shields.io/badge/License-MIT-059669?style=flat-square)

> **Real-world corporate problem:** Mid-market and Fortune 500 enterprises silently lose **2–5% of gross revenue** every year to unbilled shipments, unauthorized sales discounts, billing undercharges, duplicate invoices, and late-delivery SLA penalties—and traditional month-end Excel dumps catch them **30–45 days too late**.

This end-to-end **SQL Server + Power BI** solution turns a fragmented Order-to-Cash (O2C) pipeline into a **near-real-time executive control tower** with automated Data Quality Gates, Dynamic Row-Level Security (RLS), and mathematically verified corporate KPIs across **24 months of B2B operations (`$35.09M` gross revenue)**.

---

## Executive Dashboard Preview

![Executive O2C Control Tower Preview](docs/images/executive_dashboard_preview.svg)

### AR Aging & Prioritized Recovery Queue

![AR Aging & Executive Action Queue](docs/images/leakage_and_ar_analysis.svg)

---

## Quantified Business Impact (Verified from Included Dataset)

Every number below is computed deterministically from the CSV files in [`data/`](data/) and verified automatically by [`scripts/validate_data.py`](scripts/validate_data.py) in GitHub Actions:

| Metric | Value | Corporate Insight |
| :--- | :---: | :--- |
| **Gross / Net Revenue** | `$35.09M` / `$32.61M` | `1,200` B2B orders across 60 accounts & 4 regions (`55.5%` gross margin) |
| **Direct Revenue Leakage** | **`$1,234,318` (`3.52%`)** | Immediate cash/margin protection opportunity |
| ↳ Unbilled Fulfilled Orders | `$679,169` (`28` orders) | Revenue shipped/delivered but never invoiced |
| ↳ Unauthorized Excess Discounts | `$381,724` (`135` orders) | Deals exceeding SKU max-approved discount policy |
| ↳ SLA Breach Penalties | `$97,418` (`174` breaches) | LATAM (`78.7%` OTIF) & APAC (`82.6%`) drive `62.8%` of penalties |
| ↳ Billing Undercharges | `$76,007` | Invoice billed below expected net order value |
| **Duplicate Invoice Exposure** | **`$367,952` (`17` invoices)** | Isolated via SQL `ROW_NUMBER()` so Open AR is never inflated |
| **Total Open AR** | `$9,492,262` | `$5.29M` (`55.7%`) aged **90+ days**; avg DSO `54.8 days` |

---

## End-to-End Architecture

```mermaid
flowchart LR
    ERP["ERP Orders / Billing /\nPayments / SLA Feeds"] --> STG["Bronze: stg.*\nRaw Staging"]
    STG --> ETL["Idempotent MERGE ETL\n+ Auto Anomaly Detection"]
    ETL --> DW["Gold: dw.*\nStar Schema + Indexes"]
    DW --> DQ["Pre-Refresh DQ Gate\ndq.usp_run_quality_gate"]
    DQ -- "PASS" --> IMP["Power BI Import\n(24M Incremental)"]
    DQ -- "CRITICAL FAIL" --> PA["Power Automate\nHalts Refresh + Alerts"]
    DW --> RPT["rpt.* Views +\nCDC Watermark Feed"]
    RPT --> DQRT["Power BI DirectQuery\n(Real-Time Hot Alerts)"]
    RLS["Dynamic RLS\nsec.dim_security_access"] --> IMP
    RLS --> DQRT
```

See full architecture notes in [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md).

---

## What's Inside This Repository

```text
enterprise-o2c-revenue-leakage-sql-powerbi/
├── sql/                                     # Production T-SQL / Azure SQL scripts
│   ├── 01_create_database_and_schemas.sql   # Schemas (stg, dw, rpt, dq, sec) + audit/watermark tables
│   ├── 02_bronze_staging_tables.sql         # Raw landing tables + BULK INSERT template
│   ├── 03_gold_star_schema_ddl.sql          # Star Schema, dim_date generator, FKs, covering indexes
│   ├── 04_etl_stored_procedures.sql         # Atomic MERGE ETL, TRY/CATCH, ROW_NUMBER() dedup
│   ├── 05_realtime_cdc_and_incremental.sql  # Change Tracking pattern + vw_realtime_alerts_feed
│   ├── 06_business_kpi_views.sql            # CTEs, LAG/RANK/SUM OVER, AR aging, risk scorecard
│   └── 07_validation_and_dq_checks.sql      # 6 pre-refresh Data Quality Gate assertions
├── powerbi/                                 # Import-ready Power BI assets
│   ├── theme/corporate_executive_theme.json # One-click corporate JSON theme
│   ├── dax/                                 # Organized DAX measure library + Dynamic RLS
│   ├── power_query/                         # Parameterized M scripts preserving Query Folding
│   └── DASHBOARD_BUILD_GUIDE.md             # Step-by-step Hybrid Mode & 4-page build guide
├── data/                                    # Reproducible corporate datasets (seed 20261222)
│   ├── generate_dataset.ps1                 # PowerShell data generator
│   ├── dataset_summary.json                 # Exact computed KPI ground truth
│   └── *.csv                                # 8 normalized dimension & fact CSV files
├── docs/                                    # Executive documentation & SVG visuals
│   ├── ARCHITECTURE.md
│   ├── data_dictionary.md
│   ├── INTERVIEW_QA.md                      # Senior SQL & Power BI interview talking points
│   └── images/*.svg                         # Native GitHub-rendered dashboard previews
├── scripts/validate_data.py                 # Automated referential/financial/SVG/JSON checks
└── .github/workflows/validate-repo.yml      # GitHub Actions CI pipeline
```

> **Honest note on `.pbix`:** A binary `.pbix` file is intentionally omitted because it requires the Power BI Desktop GUI to compile and refresh. Every reusable code artifact—Theme JSON, DAX Library, Power Query (M), RLS expressions, SQL Warehouse, and sample CSVs—is included so you can assemble the live report in ~20 minutes following [`powerbi/DASHBOARD_BUILD_GUIDE.md`](powerbi/DASHBOARD_BUILD_GUIDE.md).

---

## Quick Start

### 1. Deploy to SQL Server / Azure SQL
Run the scripts in order inside SSMS or Azure Data Studio:
1. `sql/01_create_database_and_schemas.sql`
2. `sql/02_bronze_staging_tables.sql` *(load `data/*.csv` into `stg.*` via BULK INSERT or Import Wizard)*
3. `sql/03_gold_star_schema_ddl.sql`
4. `sql/04_etl_stored_procedures.sql` → execute `EXEC dw.usp_load_dimensions; EXEC dw.usp_load_facts;`
5. `sql/05_realtime_cdc_and_incremental.sql`
6. `sql/06_business_kpi_views.sql`
7. `sql/07_validation_and_dq_checks.sql` → execute `EXEC dq.usp_run_quality_gate;`

### 2. Connect Power BI Desktop
Follow [`powerbi/DASHBOARD_BUILD_GUIDE.md`](powerbi/DASHBOARD_BUILD_GUIDE.md) to apply the JSON theme, load via SQL Server (Hybrid Mode) or the CSV fallback in `data/`, paste the DAX measures, and test Dynamic RLS with `dir.apac@northstar-enterprise.example`.

### 3. Run Automated Integrity Checks Locally
```bash
python scripts/validate_data.py
```

---

## Companion Portfolio Projects

- **[sql-corporate-analytics-playbook](https://github.com/nissar6878/sql-corporate-analytics-playbook)** — Focused T-SQL playbook (cohorts, RFM, AP fraud detection, SCD Type 2, query tuning)
- **[power-platform-data-quality-governance](https://github.com/nissar6878/power-platform-data-quality-governance)** — Automated data validation & governance pipeline

## Author

**Nissar F** — Senior BI Developer  
- GitHub: [@nissar6878](https://github.com/nissar6878)
- Resume: [nissar6878/Resume](https://github.com/nissar6878/Resume)

## License
Distributed under the [MIT License](LICENSE).