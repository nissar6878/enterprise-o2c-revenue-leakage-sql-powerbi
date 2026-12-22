// ============================================================================
// 03_facts_incremental_refresh.pq
// Preserves Query Folding on RangeStart / RangeEnd for Power BI Incremental
// Refresh + Optional Real-Time DirectQuery Hot Partition (Hybrid Tables).
// ============================================================================

// Query: fact_orders (Configure Incremental Refresh: Archive 24M, Refresh 7D, DirectQuery latest)
let
    Source = Sql.Database(pSqlServer, pDatabase, [CommandTimeout=#duration(0, 0, 5, 0)]),
    dw_fact_orders = Source{[Schema="dw", Item="fact_orders"]}[Data],
    // IMPORTANT: Keep [source_updated_at] >= RangeStart and < RangeEnd for folding!
    FilteredRange = Table.SelectRows(
        dw_fact_orders,
        each [source_updated_at] >= RangeStart and [source_updated_at] < RangeEnd
    ),
    RemovedDwCols = Table.RemoveColumns(FilteredRange, {"dw_loaded_at_utc"})
in
    RemovedDwCols

// Query: fact_invoices (Incremental Refresh enabled)
let
    Source = Sql.Database(pSqlServer, pDatabase),
    dw_fact_invoices = Source{[Schema="dw", Item="fact_invoices"]}[Data],
    FilteredRange = Table.SelectRows(
        dw_fact_invoices,
        each [source_updated_at] >= RangeStart and [source_updated_at] < RangeEnd
    ),
    RemovedDwCols = Table.RemoveColumns(FilteredRange, {"dw_loaded_at_utc"})
in
    RemovedDwCols

// Query: vw_realtime_alerts_feed (Storage Mode: DirectQuery for live alert card)
let
    Source = Sql.Database(pSqlServer, pDatabase),
    rpt_alerts = Source{[Schema="rpt", Item="vw_realtime_alerts_feed"]}[Data]
in
    rpt_alerts

// Local CSV Fallback Example (for quick testing without SQL Server)
/*
let
    Source = Csv.Document(
        File.Contents(pCsvFolderPath & "\fact_orders.csv"),
        [Delimiter=",", Encoding=65001, QuoteStyle=QuoteStyle.Csv]
    ),
    PromotedHeaders = Table.PromoteHeaders(Source, [PromoteAllScalars=true]),
    Typed = Table.TransformColumnTypes(PromotedHeaders, {
        {"order_date", type date},
        {"quantity", Int64.Type},
        {"gross_amount_usd", type number},
        {"cost_amount_usd", type number},
        {"discount_pct", type number},
        {"discount_amount_usd", type number},
        {"excess_discount_usd", type number},
        {"net_order_amount_usd", type number},
        {"is_unauthorized_disc", Int64.Type},
        {"source_updated_at", type datetime}
    })
in
    Typed
*/
