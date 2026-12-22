# Power BI Desktop Build & Real-Time Deployment Guide

> **Transparency Note:** Binary `.pbix` files are not checked into this repository because they are proprietary compressed binaries best created and refreshed inside **Power BI Desktop**. Every reusable code asset—Theme JSON, Power Query (M), DAX Measures, RLS Roles, SQL Star Schema, and reproducible CSVs—is included so you can assemble the live report in ~20 minutes.

## 1. Import Data & Apply Theme

1. Open **Power BI Desktop**.
2. Go to **View → Themes → Browse for themes** and select `powerbi/theme/corporate_executive_theme.json`.
3. Create the parameters listed in `powerbi/power_query/01_parameters_and_config.pq`:
   - `pSqlServer`, `pDatabase`, `pCsvFolderPath`, `RangeStart`, `RangeEnd`.
4. **Option A (Enterprise SQL Server — recommended):**
   - Load dimensions and facts using `02_dimensions_and_folding.pq` and `03_facts_incremental_refresh.pq`.
   - Set dimension tables (`dim_date`, `dim_customer`, `dim_product`, `dim_sales_rep`) to **Dual** storage mode.
5. **Option B (Fast local preview without SQL Server):**
   - Import the 8 CSV files in `data/` via **Get Data → Text/CSV**.

## 2. Configure the Star Schema Model

- Mark `dim_date` as the **Date Table** using `[full_date]`.
- Hide surrogate keys (`*_key`) and `dim_security_access` from Report View.
- Active relationships (`1 → *`, Single cross-filter direction):
  - `dim_date[full_date]` → `fact_orders[order_date]`
  - `dim_customer[customer_key]` → `fact_orders[customer_key]`
  - `dim_product[product_key]` → `fact_orders[product_key]`
  - `dim_sales_rep[sales_rep_key]` → `fact_orders[sales_rep_key]`
  - `fact_orders[order_id]` → `fact_invoices[order_id]`
  - `fact_invoices[invoice_id]` → `fact_payments[invoice_id]`
  - `fact_orders[order_id]` → `fact_sla_events[order_id]`
- Create a disconnected `_Measures` table (**Home → Enter Data**) and paste the DAX formulas from `powerbi/dax/01_*.dax` through `03_*.dax`.

## 3. Configure Real-Time / Hybrid Refresh & RLS

1. Right-click `fact_orders` → **Incremental refresh**:
   - Archive data starting **24 months** before refresh date.
   - Incrementally refresh data starting **7 days** before refresh date.
   - Enable **"Get the latest data in real time with DirectQuery (Hybrid tables)"** (Premium / Fabric F-SKU).
2. Add **Modeling → Manage Roles** using `powerbi/dax/04_rls_and_security.dax`.
3. Validate with **View as → Regional_Access** using `dir.apac@northstar-enterprise.example`.

## 4. Recommended 4-Page Report Blueprint

| Page | Audience | Core Visuals |
| :--- | :--- | :--- |
| **1. Executive O2C Control Tower** | CFO / VP Finance | Dynamic KPI Banner, 6 KPI Cards (Net Rev, Gross Margin %, Total Leakage, Open AR, DSO, OTIF %), Monthly Net Rev vs. Leakage Trend, Regional Scorecard Table |
| **2. Revenue Leakage Root Cause** | RevOps / Controller | Waterfall / Bar Breakdown (Unbilled, Excess Discount, SLA Penalty, Undercharge), Duplicate Invoice Watchlist, Sales Rep Policy Violations vs. Quota Scatter |
| **3. AR Aging & Cash Risk** | Credit & Collections | Stacked Aging Column (Current, 1–30, 31–60, 61–90, 90+), Top 10 Customers by Credit Utilization %, Avg DSO by Risk Segment, Invoice Drill-through |
| **4. Real-Time Alerts & What-If** | Operations / BI Lead | Live `vw_realtime_alerts_feed` Table with Conditional Severity Badges, Recovery Target % What-If Slider, Projected Revenue Uplift Card |
