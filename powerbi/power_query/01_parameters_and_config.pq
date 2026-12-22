// ============================================================================
// 01_parameters_and_config.pq
// Power Query (M) parameters supporting Dev/Prod switching & Incremental Refresh
// Create each parameter in Power Query Editor -> Manage Parameters
// ============================================================================

// Parameter: pSqlServer (Type: Text)
"sql-enterprise-o2c.database.windows.net" meta [IsParameterQuery=true, Type="Text", IsParameterQueryRequired=true]

// Parameter: pDatabase (Type: Text)
"EnterpriseO2C_DW" meta [IsParameterQuery=true, Type="Text", IsParameterQueryRequired=true]

// Parameter: pCsvFolderPath (Type: Text) — Fallback for local portfolio testing
"C:\Repos\enterprise-o2c-revenue-leakage-sql-powerbi\data" meta [IsParameterQuery=true, Type="Text", IsParameterQueryRequired=false]

// Parameter: RangeStart (Type: Date/Time — REQUIRED exact name for Incremental Refresh)
#datetime(2025, 1, 1, 0, 0, 0) meta [IsParameterQuery=true, Type="DateTime", IsParameterQueryRequired=true]

// Parameter: RangeEnd (Type: Date/Time — REQUIRED exact name for Incremental Refresh)
#datetime(2026, 12, 31, 23, 59, 59) meta [IsParameterQuery=true, Type="DateTime", IsParameterQueryRequired=true]
