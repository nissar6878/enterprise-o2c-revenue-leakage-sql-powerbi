// ============================================================================
// 02_dimensions_and_folding.pq
// Power Query (M) connector scripts preserving Query Folding back to SQL Server
// ============================================================================

// Query: dim_customer (Storage Mode: Dual — optimal for Hybrid Star Schema)
let
    Source = Sql.Database(pSqlServer, pDatabase, [QueryTimeout=#duration(0, 0, 2, 0)]),
    dw_dim_customer = Source{[Schema="dw", Item="dim_customer"]}[Data],
    CurrentOnly = Table.SelectRows(dw_dim_customer, each [scd_is_current] = true),
    RemovedMeta = Table.RemoveColumns(CurrentOnly, {"valid_from_utc", "valid_to_utc"})
in
    RemovedMeta

// Query: dim_product (Storage Mode: Dual)
let
    Source = Sql.Database(pSqlServer, pDatabase),
    dw_dim_product = Source{[Schema="dw", Item="dim_product"]}[Data],
    ActiveProducts = Table.SelectRows(dw_dim_product, each [is_active] = true)
in
    ActiveProducts

// Query: dim_date (Storage Mode: Dual — Mark as Date Table on [full_date])
let
    Source = Sql.Database(pSqlServer, pDatabase),
    dw_dim_date = Source{[Schema="dw", Item="dim_date"]}[Data],
    SortedDate = Table.Sort(dw_dim_date, {{"full_date", Order.Ascending}})
in
    SortedDate

// Query: dim_security_access (Hidden from Report View — used solely by RLS)
let
    Source = Sql.Database(pSqlServer, pDatabase),
    sec_dim_security_access = Source{[Schema="sec", Item="dim_security_access"]}[Data],
    ActiveOnly = Table.SelectRows(sec_dim_security_access, each [is_active] = true)
in
    ActiveOnly
