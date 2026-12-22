# Senior SQL & Power BI Interview Talking Points

Use these concise Q&As when presenting this project in technical interviews.

### 1. What corporate problem does this project solve?
Companies lose **2–5% of gross revenue** to unapproved sales discounts, unbilled fulfilled orders, billing undercharges, duplicate invoices, and late-delivery SLA penalties. Month-end Excel reporting catches these 30–45 days late. On this dataset (`$35.09M` gross), the solution surfaces **`$1.23M` (`3.52%`) in direct revenue leakage** plus **`$368K` in duplicate-invoice exposure** in near real time.

### 2. Why did you exclude duplicate invoices from Open AR and Direct Leakage?
Duplicate invoices represent **over-billing risk** (customer disputes, audit findings, reputation loss), not lost cash revenue. Counting them inside Total Open AR or Total Collected would inflate working-capital KPIs. Instead, `ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY invoice_date, invoice_id)` flags duplicates (`is_duplicate_flag = 1`) and isolates them into a dedicated **Duplicate Invoice Exposure** governance metric.

### 3. Why use a Star Schema instead of one flat reporting table?
A Star Schema eliminates redundant dimension text in fact rows (better VertiPaq compression), prevents fan-out/double-counting across orders → invoices → payments, enables `Dual` storage mode in Power BI Hybrid tables, and allows clean `1 → *` single-direction filtering with dynamic RLS.

### 4. How does your solution achieve "real-time" without melting SQL Server?
Using **Hybrid Tables** (Incremental Refresh + DirectQuery hot partition) paired with SQL Server Change Tracking / `source_updated_at` high-watermarks:
- Historical data (> 7 days) is served from compressed **Import** memory partitions.
- Recent operational events and `rpt.vw_realtime_alerts_feed` query SQL Server via **DirectQuery** using covering indexes.

### 5. How do you preserve Query Folding in Power Query (M)?
Keep native SQL transformations (`Table.SelectRows` filtering on `source_updated_at >= RangeStart and < RangeEnd` and `Table.RemoveColumns`) right after `Sql.Database(...)` before any non-foldable M steps. Right-clicking the step confirms **View Native Query** is enabled—mandatory for Power BI Incremental Refresh to push `WHERE` predicates to SQL Server.

### 6. Why wrap `dw.usp_load_facts` in `TRY...CATCH` + `XACT_ABORT ON`?
It guarantees atomicity across orders, invoices, payments, SLA events, and the watermark table. If any step throws an error, the entire batch rolls back cleanly, writes the exact `ERROR_MESSAGE()` into `dq.etl_execution_log`, and never advances `dq.etl_watermark`.

### 7. What is the difference between `Avg DSO` and `Weighted DSO` in DAX?
Simple `AVERAGE(settlement_days)` treats a `$5,000` invoice the same as a `$250,000` invoice. **Weighted DSO** uses `SUMX` weighted by `payment_amount_usd`, reflecting true working-capital cash velocity as CFOs measure it.

### 8. How does Dynamic Row-Level Security (RLS) scale as new directors join?
Zero PBIX edits or republishes are required. You add a row to `sec.dim_security_access` mapping the user's UPN (`user_email`) to their region (or `'ALL'` for executives). Power BI evaluates `USERPRINCIPALNAME()` dynamically at query time.

### 9. Why include a pre-refresh Data Quality Gate (`dq.usp_run_quality_gate`)?
Executive trust collapses if one bad ERP load pushes negative orders or broken joins into a CFO dashboard. The gate runs 6 automated assertions (`DQ-001`..`DQ-006`) and raises `THROW 51000` on `CRITICAL` failures so Power Automate / Fabric halts the Power BI refresh and alerts Data Engineering first.
