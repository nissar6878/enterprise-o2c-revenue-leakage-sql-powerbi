# Data Dictionary — Enterprise O2C Warehouse

All datasets cover **2025-01-01 to 2026-12-20** (deterministic seed `20261222`, generated via `data/generate_dataset.ps1`). Monetary amounts are in USD.

## Dimensions

### `dim_customer` (60 rows)
| Column | Type | Description |
| :--- | :--- | :--- |
| `customer_id` | VARCHAR(20) | Natural business key (`CUST-001`..`CUST-060`) |
| `customer_name` | NVARCHAR(200) | Enterprise account name |
| `industry` | NVARCHAR(100) | Vertical (Manufacturing, Healthcare, Financial Services, etc.) |
| `customer_tier` | NVARCHAR(50) | `Strategic`, `Enterprise`, or `Mid-Market` |
| `region` | NVARCHAR(50) | `North America`, `EMEA`, `APAC`, or `LATAM` |
| `country` | NVARCHAR(80) | Account HQ country |
| `payment_terms_days` | SMALLINT | Net payment terms (`30`, `45`, or `60`) |
| `credit_limit_usd` | DECIMAL(18,2) | Approved credit exposure ceiling |
| `risk_segment` | NVARCHAR(30) | Internal credit profile (`Low`, `Moderate`, `Elevated`) |
| `onboarding_date` | DATE | Initial contract start date |
| `scd_is_current` | BIT | SCD Type 2 current-record indicator (`1` = active) |

### `dim_product` (24 rows)
| Column | Type | Description |
| :--- | :--- | :--- |
| `product_id` | VARCHAR(20) | Natural SKU key (`PRD-001`..`PRD-024`) |
| `product_name` | NVARCHAR(200) | Commercial SKU name |
| `product_line` | NVARCHAR(60) | `Software`, `Hardware`, or `Services` |
| `category` | NVARCHAR(80) | Sub-category (Enterprise, Platform, Security, etc.) |
| `list_price_usd` | DECIMAL(18,2) | Official catalog unit price |
| `unit_cost_usd` | DECIMAL(18,2) | Standard unit cost (COGS) |
| `max_approved_disc_pct` | DECIMAL(7,4) | Policy ceiling before VP approval is required |

### `dim_sales_rep` (16 rows)
| Column | Type | Description |
| :--- | :--- | :--- |
| `sales_rep_id` | VARCHAR(20) | Natural rep key (`REP-001`..`REP-016`) |
| `sales_rep_name` | NVARCHAR(120) | Account executive name |
| `region` | NVARCHAR(50) | Assigned territory |
| `manager_name` | NVARCHAR(120) | Regional Director |
| `annual_quota_usd` | DECIMAL(18,2) | Annual net revenue quota |

### `dim_security_access` (7 rows)
| Column | Type | Description |
| :--- | :--- | :--- |
| `user_email` | NVARCHAR(256) | UPN matched against Power BI `USERPRINCIPALNAME()` |
| `role_name` | NVARCHAR(80) | `Executive_CFO`, `Executive_Finance`, `Regional_Director`, `BI_Auditor` |
| `region` | NVARCHAR(50) | Authorized region or `ALL` |
| `is_active` | BIT | Active access flag (`1` = enabled) |

## Facts

### `fact_orders` (1,200 rows)
- Grain: **One row per customer order (`order_id`)**.
- Key metrics: `gross_amount_usd`, `cost_amount_usd`, `discount_pct`, `max_approved_disc_pct`, `excess_discount_usd`, `net_order_amount_usd`, `is_unauthorized_disc`, `source_updated_at`.

### `fact_invoices` (1,176 rows)
- Grain: **One row per issued invoice (`invoice_id`)**.
- Includes intentionally injected corporate anomalies detected automatically by SQL ETL:
  - **Duplicate invoices** (`is_duplicate_flag = 1`, identified via `ROW_NUMBER()` over `order_id`).
  - **Billing undercharges** (`billing_undercharge_usd > 0` where billed < expected order net).
- Key AR fields: `invoice_amount_usd`, `paid_amount_usd`, `outstanding_usd`, `overdue_days`, `invoice_status`.

### `fact_payments` (847 rows)
- Grain: **One row per settled customer payment (`payment_id`)**.
- Key metrics: `payment_amount_usd`, `payment_method`, `settlement_days` (used for DSO).

### `fact_sla_events` (1,200 rows)
- Grain: **One row per order fulfillment SLA record (`sla_event_id`)**.
- Key metrics: `sla_target_days`, `delay_days`, `is_sla_breach`, `sla_penalty_usd`, `root_cause`.
