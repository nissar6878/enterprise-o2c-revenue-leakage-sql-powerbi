<#
.SYNOPSIS
    Deterministic Enterprise Order-to-Cash (O2C) Dataset Generator.
    Generates 24 months (2025-01-01 to 2026-12-20) of realistic B2B data with
    embedded corporate anomalies (revenue leakage, unauthorized discounts,
    duplicate invoices, unbilled orders, overdue AR, and SLA breach penalties).
#>
param(
    [string]$OutputDir = $PSScriptRoot,
    [int]$Seed = 20261222
)

$ErrorActionPreference = 'Stop'
if (-not (Test-Path $OutputDir)) {
    New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null
}

$rng = New-Object System.Random($Seed)
function RandInt([int]$min, [int]$maxExclusive) { return $rng.Next($min, $maxExclusive) }
function RandDouble() { return $rng.NextDouble() }
function Pick($arr) { return $arr[$rng.Next(0, $arr.Length)] }
function EscCsv([string]$val) {
    if ($null -eq $val) { return '' }
    if ($val.Contains(',') -or $val.Contains('"') -or $val.Contains("`n")) {
        return '"' + $val.Replace('"', '""') + '"'
    }
    return $val
}

$asOfDate = [datetime]::ParseExact('2026-12-20', 'yyyy-MM-dd', $null)

# 1. dim_security_access (Row-Level Security mapping)
$securityRows = @(
    @{ user_email='cfo@northstar-enterprise.example'; full_name='Aarav Mehta'; role_name='Executive_CFO'; region='ALL'; is_active='1' },
    @{ user_email='vp.finance@northstar-enterprise.example'; full_name='Elena Rostova'; role_name='Executive_Finance'; region='ALL'; is_active='1' },
    @{ user_email='dir.na@northstar-enterprise.example'; full_name='Marcus Chen'; role_name='Regional_Director'; region='North America'; is_active='1' },
    @{ user_email='dir.emea@northstar-enterprise.example'; full_name='Sofia Lindqvist'; role_name='Regional_Director'; region='EMEA'; is_active='1' },
    @{ user_email='dir.apac@northstar-enterprise.example'; full_name='Priya Nair'; role_name='Regional_Director'; region='APAC'; is_active='1' },
    @{ user_email='dir.latam@northstar-enterprise.example'; full_name='Carlos Mendez'; role_name='Regional_Director'; region='LATAM'; is_active='1' },
    @{ user_email='analyst@northstar-enterprise.example'; full_name='Nissar Analyst'; role_name='BI_Auditor'; region='ALL'; is_active='1' }
)

# 2. dim_sales_rep
$regions = @('North America', 'EMEA', 'APAC', 'LATAM')
$repNames = @(
    'Jordan Vance','Maya Patel','Liam OConnor','Hannah Brooks',
    'Jonas Weber','Claire Dubois','Tariq Al-Mansoor','Amara Okafor',
    'Rohan Kapoor','Mei-Ling Zhou','Kenji Takahashi','Ananya Rao',
    'Mateo Silva','Lucia Fernandez','Diego Morales','Camila Rocha'
)
$regionManagers = @{
    'North America' = 'Marcus Chen'
    'EMEA'          = 'Sofia Lindqvist'
    'APAC'          = 'Priya Nair'
    'LATAM'         = 'Carlos Mendez'
}
$salesReps = @()
for ($i = 0; $i -lt 16; $i++) {
    $reg = $regions[[math]::Floor($i / 4)]
    $quota = switch ($reg) {
        'North America' { 1850000 }
        'EMEA'          { 1450000 }
        'APAC'          { 1200000 }
        'LATAM'         { 900000 }
    }
    $salesReps += [pscustomobject]@{
        sales_rep_id    = 'REP-{0:D3}' -f ($i + 1)
        sales_rep_name  = $repNames[$i]
        region          = $reg
        manager_name    = $regionManagers[$reg]
        annual_quota_usd = $quota
        hire_date       = ([datetime]'2021-01-15').AddDays((RandInt 0 1100)).ToString('yyyy-MM-dd')
        is_active       = 1
    }
}

# 3. dim_product
$productDefs = @(
    @('PRD-001','Cloud ERP Core Suite','Software','Enterprise',18500,4200,0.12),
    @('PRD-002','Cloud ERP Analytics Add-on','Software','Enterprise',7800,1400,0.15),
    @('PRD-003','API Gateway Enterprise','Software','Platform',12400,2600,0.12),
    @('PRD-004','Data Governance Shield','Software','Security',14200,3100,0.10),
    @('PRD-005','AI Forecasting Engine','Software','Analytics',16000,3900,0.10),
    @('PRD-006','Identity SSO Connector','Software','Security',6200,1200,0.15),
    @('PRD-007','Realtime Stream Broker','Software','Platform',11500,2500,0.12),
    @('PRD-008','Automated Audit Reporter','Software','Analytics',8900,1700,0.14),
    @('PRD-009','Edge Telemetry Appliance','Hardware','Infrastructure',9600,5800,0.08),
    @('PRD-010','Rack Storage Node 64TB','Hardware','Infrastructure',13800,8900,0.07),
    @('PRD-011','High-Availability Firewall','Hardware','Security',10500,6200,0.08),
    @('PRD-012','Redundant Switch Module','Hardware','Infrastructure',5400,3300,0.09),
    @('PRD-013','Branch Gateway Kit','Hardware','Infrastructure',4100,2450,0.10),
    @('PRD-014','Biometric Access Terminal','Hardware','Security',3200,1900,0.10),
    @('PRD-015','Implementation Package L','Services','Professional Services',22000,12500,0.12),
    @('PRD-016','Implementation Package M','Services','Professional Services',14500,8200,0.12),
    @('PRD-017','Migration Accelerator','Services','Professional Services',16800,9600,0.10),
    @('PRD-018','Executive BI Workshop','Services','Training',6800,2900,0.15),
    @('PRD-019','24x7 Premier SLA Support','Services','Support',9200,3100,0.08),
    @('PRD-020','Standard SLA Support','Services','Support',4600,1400,0.10),
    @('PRD-021','Security Pen-Test Bundle','Services','Security',11200,6100,0.09),
    @('PRD-022','Custom Connector Build','Services','Professional Services',8400,4700,0.12),
    @('PRD-023','Disaster Recovery Setup','Services','Infrastructure',13400,7200,0.09),
    @('PRD-024','Annual Compliance Review','Services','Training',7500,3200,0.12)
)
$products = @()
foreach ($pd in $productDefs) {
    $products += [pscustomobject]@{
        product_id          = $pd[0]
        product_name        = $pd[1]
        product_line        = $pd[2]
        category            = $pd[3]
        list_price_usd      = [decimal]$pd[4]
        unit_cost_usd       = [decimal]$pd[5]
        max_approved_disc_pct = [decimal]$pd[6]
        is_active           = 1
    }
}

# 4. dim_customer (60 B2B enterprise accounts)
$prefixes = @('Apex','Vertex','Summit','Horizon','Meridian','Cobalt','Stratos','Vanguard','Kestrel','Atlas','Solstice','Nexus','Orion','Vector','Helios','Aurora','Redwood','Quantum','Pinnacle','Sterling')
$suffixes = @('Logistics','Health','Manufacturing','Financial','Retail','Energy','Systems','Dynamics','Global','Industries','Holdings','Corp')
$industries = @('Manufacturing','Healthcare','Financial Services','Logistics & Supply','Retail & CPG','Technology')
$tiers = @('Enterprise','Mid-Market','Strategic')
$termsOptions = @(30, 45, 60)

$countriesByRegion = @{
    'North America' = @('United States','Canada')
    'EMEA'          = @('United Kingdom','Germany','France','Netherlands','Sweden')
    'APAC'          = @('India','Singapore','Japan','Australia')
    'LATAM'         = @('Brazil','Mexico','Colombia','Chile')
}

$customers = @()
for ($i = 1; $i -le 60; $i++) {
    $reg = $regions[($i - 1) % 4]
    $country = Pick $countriesByRegion[$reg]
    $tier = if ($i -le 18) { 'Strategic' } elseif ($i -le 40) { 'Enterprise' } else { 'Mid-Market' }
    $creditLimit = switch ($tier) {
        'Strategic'  { 450000 }
        'Enterprise' { 250000 }
        'Mid-Market' { 120000 }
    }
    $terms = switch ($tier) {
        'Strategic'  { 60 }
        'Enterprise' { 45 }
        'Mid-Market' { 30 }
    }
    $cname = "$($prefixes[($i - 1) % $prefixes.Length]) $($suffixes[($i * 3) % $suffixes.Length])"
    if ($i -gt 20) { $cname = "$cname $([char][int](64 + [math]::Floor(($i - 1)/20) + 1))" }
    $customers += [pscustomobject]@{
        customer_id        = 'CUST-{0:D3}' -f $i
        customer_name      = $cname
        industry           = Pick $industries
        customer_tier      = $tier
        region             = $reg
        country            = $country
        payment_terms_days = $terms
        credit_limit_usd   = $creditLimit
        risk_segment       = if ((RandDouble) -lt 0.22) { 'Elevated' } elseif ((RandDouble) -lt 0.65) { 'Moderate' } else { 'Low' }
        onboarding_date    = ([datetime]'2021-03-01').AddDays((RandInt 0 1300)).ToString('yyyy-MM-dd')
        scd_is_current     = 1
    }
}

# 5. Generate fact_orders, fact_invoices, fact_payments, fact_sla_events
$startDate = [datetime]::ParseExact('2025-01-01', 'yyyy-MM-dd', $null)
$totalDays = ($asOfDate - $startDate).Days

$orders = New-Object System.Collections.Generic.List[object]
$invoices = New-Object System.Collections.Generic.List[object]
$payments = New-Object System.Collections.Generic.List[object]
$slaEvents = New-Object System.Collections.Generic.List[object]

$regionWeights = @{ 'North America' = 1.15; 'EMEA' = 1.00; 'APAC' = 0.95; 'LATAM' = 0.78 }

$invSeq = 1
$paySeq = 1
$slaSeq = 1
$dupCount = 0
$unbilledCount = 0
$unauthDiscCount = 0
$slaBreachCount = 0

for ($o = 1; $o -le 1200; $o++) {
    $cust = $customers[(RandInt 0 $customers.Count)]
    $regionReps = @($salesReps | Where-Object { $_.region -eq $cust.region })
    $rep = $regionReps[(RandInt 0 $regionReps.Count)]
    $prod = $products[(RandInt 0 $products.Count)]

    # Slight upward growth trend + Q4 seasonality
    $dayOffset = RandInt 0 ($totalDays + 1)
    $orderDate = $startDate.AddDays($dayOffset)
    $month = $orderDate.Month
    if (($month -eq 1 -or $month -eq 2) -and (RandDouble) -lt 0.15) {
        $orderDate = $orderDate.AddMonths(9)
        if ($orderDate -gt $asOfDate) { $orderDate = $asOfDate.AddDays(-(RandInt 1 30)) }
    }

    $qty = switch ($prod.product_line) {
        'Software' { RandInt 1 6 }
        'Hardware' { RandInt 1 8 }
        'Services' { RandInt 1 4 }
    }

    $grossAmount = [math]::Round([double]$prod.list_price_usd * $qty, 2)
    $totalCost = [math]::Round([double]$prod.unit_cost_usd * $qty, 2)

    # Intentional Unauthorized Discount anomaly (~11% of orders)
    $approvedMax = [double]$prod.max_approved_disc_pct
    $isUnauthDisc = $false
    if ((RandDouble) -lt 0.11) {
        $discPct = [math]::Round($approvedMax + 0.04 + ((RandDouble) * 0.10), 4)
        $isUnauthDisc = $true
        $unauthDiscCount++
    } else {
        $discPct = [math]::Round((RandDouble) * $approvedMax, 4)
    }

    $discountAmount = [math]::Round($grossAmount * $discPct, 2)
    $approvedDiscountAmt = [math]::Round($grossAmount * [math]::Min($discPct, $approvedMax), 2)
    $excessDiscountLeakage = [math]::Round([math]::Max([double]0, [double]($discountAmount - $approvedDiscountAmt)), 2)
    $netOrderAmount = [math]::Round($grossAmount - $discountAmount, 2)

    # Fulfillment SLA target days by product line
    $slaTargetDays = switch ($prod.product_line) {
        'Software' { 3 }
        'Hardware' { 10 }
        'Services' { 14 }
    }
    $promisedDate = $orderDate.AddDays($slaTargetDays)

    # Regional SLA reliability (LATAM/APAC slightly higher breach rate for realistic story)
    $baseBreachProb = switch ($cust.region) {
        'North America' { 0.09 }
        'EMEA'          { 0.12 }
        'APAC'          { 0.16 }
        'LATAM'         { 0.21 }
    }
    $isBreach = (RandDouble) -lt $baseBreachProb
    if ($isBreach) {
        $delayDays = RandInt 1 9
        $actualFulfillDate = $promisedDate.AddDays($delayDays)
        $penaltyPct = 0.015 + ((RandInt 0 3) * 0.01) # 1.5% - 3.5%
        $penaltyUsd = [math]::Round($netOrderAmount * $penaltyPct, 2)
        $rootCause = Pick @('Carrier Delay','Stockout / Backorder','Customs Hold','Provisioning Error','Vendor Delay')
        $slaBreachCount++
    } else {
        $delayDays = 0
        $actualFulfillDate = $promisedDate.AddDays(-(RandInt 0 2))
        if ($actualFulfillDate -lt $orderDate) { $actualFulfillDate = $orderDate }
        $penaltyUsd = 0.00
        $rootCause = 'On Time'
    }

    $orderStatus = if ($actualFulfillDate -gt $asOfDate) { 'In Fulfillment' } else { 'Fulfilled' }
    if ($orderStatus -eq 'In Fulfillment') {
        $actualFulfillDateStr = ''
        $isBreach = $false
        $delayDays = 0
        $penaltyUsd = 0.00
        $rootCause = 'Pending'
    } else {
        $actualFulfillDateStr = $actualFulfillDate.ToString('yyyy-MM-dd')
    }

    $orderId = 'ORD-{0:D5}' -f $o
    $orders.Add([pscustomobject]@{
        order_id              = $orderId
        order_date            = $orderDate.ToString('yyyy-MM-dd')
        customer_id           = $cust.customer_id
        product_id            = $prod.product_id
        sales_rep_id          = $rep.sales_rep_id
        region                = $cust.region
        quantity              = $qty
        list_price_usd        = [string]::Format('{0:F2}', $prod.list_price_usd)
        gross_amount_usd      = [string]::Format('{0:F2}', $grossAmount)
        cost_amount_usd       = [string]::Format('{0:F2}', $totalCost)
        discount_pct          = [string]::Format('{0:F4}', $discPct)
        max_approved_disc_pct = [string]::Format('{0:F4}', $approvedMax)
        discount_amount_usd   = [string]::Format('{0:F2}', $discountAmount)
        excess_discount_usd   = [string]::Format('{0:F2}', $excessDiscountLeakage)
        net_order_amount_usd  = [string]::Format('{0:F2}', $netOrderAmount)
        promised_date         = $promisedDate.ToString('yyyy-MM-dd')
        fulfilled_date        = $actualFulfillDateStr
        order_status          = $orderStatus
        is_unauthorized_disc  = if ($isUnauthDisc) { 1 } else { 0 }
        source_updated_at     = $orderDate.AddHours((RandInt 1 18)).ToString('yyyy-MM-dd HH:mm:ss')
    })

    # SLA event row
    $slaEvents.Add([pscustomobject]@{
        sla_event_id       = 'SLA-{0:D5}' -f $slaSeq
        order_id           = $orderId
        customer_id        = $cust.customer_id
        region             = $cust.region
        product_line       = $prod.product_line
        promised_date      = $promisedDate.ToString('yyyy-MM-dd')
        actual_date        = $actualFulfillDateStr
        sla_target_days    = $slaTargetDays
        delay_days         = $delayDays
        is_sla_breach      = if ($isBreach) { 1 } else { 0 }
        sla_penalty_usd    = [string]::Format('{0:F2}', $penaltyUsd)
        root_cause         = $rootCause
    })
    $slaSeq++

    # Skip invoicing for 'In Fulfillment' or intentional unbilled fulfilled orders (~2.5%)
    if ($orderStatus -ne 'Fulfilled') { continue }
    if ((RandDouble) -lt 0.025) {
        $unbilledCount++
        continue
    }

    # Generate primary invoice
    $invoiceDate = $actualFulfillDate.AddDays((RandInt 1 5))
    if ($invoiceDate -gt $asOfDate) { $invoiceDate = $asOfDate }
    $dueDate = $invoiceDate.AddDays([int]$cust.payment_terms_days)

    # Small billing discrepancy leak (~4% under-billed)
    $billingLeak = 0.00
    $invoiceAmt = $netOrderAmount
    if ((RandDouble) -lt 0.04) {
        $underPct = 0.02 + ((RandDouble) * 0.06)
        $billingLeak = [math]::Round($netOrderAmount * $underPct, 2)
        $invoiceAmt = [math]::Round($netOrderAmount - $billingLeak, 2)
    }

    $invId = 'INV-{0:D5}' -f $invSeq
    $invSeq++

    # Payment behavior based on customer risk segment & recency
    $daysOpenToAsOf = ($asOfDate - $dueDate).Days
    $payProb = switch ($cust.risk_segment) {
        'Low'      { 0.94 }
        'Moderate' { 0.85 }
        'Elevated' { 0.68 }
    }
    if ($dueDate -gt $asOfDate) { $payProb = 0.25 }

    $paidTotal = 0.00
    $invStatus = 'Open'
    if ((RandDouble) -lt $payProb) {
        $delayFromDue = switch ($cust.risk_segment) {
            'Low'      { RandInt -12 8 }
            'Moderate' { RandInt -4 26 }
            'Elevated' { RandInt 6 68 }
        }
        $payDate = $dueDate.AddDays($delayFromDue)
        if ($payDate -lt $invoiceDate) { $payDate = $invoiceDate.AddDays(1) }
        if ($payDate -le $asOfDate) {
            # Partial payment ~8% of the time for Moderate/Elevated
            if ($cust.risk_segment -ne 'Low' -and (RandDouble) -lt 0.11) {
                $paidTotal = [math]::Round($invoiceAmt * (0.45 + ((RandDouble) * 0.35)), 2)
                $invStatus = 'Partial'
            } else {
                $paidTotal = $invoiceAmt
                $invStatus = 'Paid'
            }
            $payMethod = Pick @('ACH','Wire Transfer','Corporate Card','SEPA')
            $payments.Add([pscustomobject]@{
                payment_id      = 'PAY-{0:D5}' -f $paySeq
                invoice_id      = $invId
                order_id        = $orderId
                customer_id     = $cust.customer_id
                payment_date    = $payDate.ToString('yyyy-MM-dd')
                payment_amount_usd = [string]::Format('{0:F2}', $paidTotal)
                payment_method  = $payMethod
                settlement_days = ($payDate - $invoiceDate).Days
            })
            $paySeq++
        }
    }

    if ($invStatus -ne 'Paid' -and $dueDate -lt $asOfDate) {
        $invStatus = 'Overdue'
    }

    $outstanding = [math]::Round([math]::Max([double]0, [double]($invoiceAmt - $paidTotal)), 2)
    $overdueDays = if ($invStatus -eq 'Paid' -or $dueDate -ge $asOfDate) { 0 } else { ($asOfDate - $dueDate).Days }

    $invoices.Add([pscustomobject]@{
        invoice_id            = $invId
        order_id              = $orderId
        customer_id           = $cust.customer_id
        region                = $cust.region
        invoice_date          = $invoiceDate.ToString('yyyy-MM-dd')
        due_date              = $dueDate.ToString('yyyy-MM-dd')
        invoice_amount_usd    = [string]::Format('{0:F2}', $invoiceAmt)
        expected_amount_usd   = [string]::Format('{0:F2}', $netOrderAmount)
        billing_undercharge_usd = [string]::Format('{0:F2}', $billingLeak)
        paid_amount_usd       = [string]::Format('{0:F2}', $paidTotal)
        outstanding_usd       = [string]::Format('{0:F2}', $outstanding)
        overdue_days          = $overdueDays
        invoice_status        = $invStatus
        is_duplicate_flag     = 0
        source_updated_at     = $invoiceDate.AddHours((RandInt 2 14)).ToString('yyyy-MM-dd HH:mm:ss')
    })

    # Intentional Duplicate Invoice anomaly (~2.4% of invoices)
    if ((RandDouble) -lt 0.024) {
        $dupInvId = 'INV-{0:D5}' -f $invSeq
        $invSeq++
        $dupCount++
        $dupDate = $invoiceDate.AddDays((RandInt 1 6))
        if ($dupDate -gt $asOfDate) { $dupDate = $asOfDate }
        $dupDue = $dupDate.AddDays([int]$cust.payment_terms_days)
        $dupOverdue = if ($dupDue -ge $asOfDate) { 0 } else { ($asOfDate - $dupDue).Days }
        $invoices.Add([pscustomobject]@{
            invoice_id            = $dupInvId
            order_id              = $orderId
            customer_id           = $cust.customer_id
            region                = $cust.region
            invoice_date          = $dupDate.ToString('yyyy-MM-dd')
            due_date              = $dupDue.ToString('yyyy-MM-dd')
            invoice_amount_usd    = [string]::Format('{0:F2}', $invoiceAmt)
            expected_amount_usd   = [string]::Format('{0:F2}', $netOrderAmount)
            billing_undercharge_usd = '0.00'
            paid_amount_usd       = '0.00'
            outstanding_usd       = [string]::Format('{0:F2}', $invoiceAmt)
            overdue_days          = $dupOverdue
            invoice_status        = if ($dupOverdue -gt 0) { 'Overdue' } else { 'Open' }
            is_duplicate_flag     = 1
            source_updated_at     = $dupDate.AddHours((RandInt 1 10)).ToString('yyyy-MM-dd HH:mm:ss')
        })
    }
}

# Write CSV helper (UTF-8 without BOM)
function Write-CsvClean($rows, [string]$fileName) {
    $path = Join-Path $OutputDir $fileName
    if ($rows.Count -eq 0) { throw "No rows for $fileName" }
    $headers = $rows[0].PSObject.Properties.Name
    $lines = New-Object System.Collections.Generic.List[string]
    $lines.Add(($headers -join ','))
    foreach ($r in $rows) {
        $vals = foreach ($h in $headers) { EscCsv ([string]$r.$h) }
        $lines.Add(($vals -join ','))
    }
    [System.IO.File]::WriteAllLines($path, $lines, (New-Object System.Text.UTF8Encoding($false)))
    Write-Host "Wrote $fileName ($($rows.Count) rows)"
}

Write-CsvClean $customers 'dim_customer.csv'
Write-CsvClean $products 'dim_product.csv'
Write-CsvClean $salesReps 'dim_sales_rep.csv'
Write-CsvClean ($securityRows | ForEach-Object { [pscustomobject]$_ }) 'dim_security_access.csv'
Write-CsvClean $orders 'fact_orders.csv'
Write-CsvClean $invoices 'fact_invoices.csv'
Write-CsvClean $payments 'fact_payments.csv'
Write-CsvClean $slaEvents 'fact_sla_events.csv'

# Compute exact summary metrics for documentation & SVG visual consistency
$grossRev = ($orders | Measure-Object -Property gross_amount_usd -Sum).Sum
$netRev = ($orders | Measure-Object -Property net_order_amount_usd -Sum).Sum
$costTotal = ($orders | Measure-Object -Property cost_amount_usd -Sum).Sum
$excessDiscLeak = ($orders | Measure-Object -Property excess_discount_usd -Sum).Sum
$grossMarginPct = [math]::Round((($netRev - $costTotal) / $netRev) * 100, 1)

$nonDupInvoices = @($invoices | Where-Object { $_.is_duplicate_flag -eq 0 })
$dupInvoices = @($invoices | Where-Object { $_.is_duplicate_flag -eq 1 })
$dupExposure = ($dupInvoices | Measure-Object -Property invoice_amount_usd -Sum).Sum
$billingUndercharge = ($nonDupInvoices | Measure-Object -Property billing_undercharge_usd -Sum).Sum

$invoicedOrderIds = @{}
foreach ($inv in $nonDupInvoices) { $invoicedOrderIds[$inv.order_id] = $true }
$unbilledOrders = @($orders | Where-Object { $_.order_status -eq 'Fulfilled' -and -not $invoicedOrderIds.ContainsKey($_.order_id) })
$unbilledAmount = ($unbilledOrders | Measure-Object -Property net_order_amount_usd -Sum).Sum

$slaPenaltyTotal = ($slaEvents | Measure-Object -Property sla_penalty_usd -Sum).Sum
$fulfilledEvents = @($slaEvents | Where-Object { $_.actual_date -ne '' })
$onTimeEvents = @($fulfilledEvents | Where-Object { $_.is_sla_breach -eq 0 })
$otifPct = [math]::Round(($onTimeEvents.Count / $fulfilledEvents.Count) * 100, 1)

$totalLeakage = [math]::Round($excessDiscLeak + $billingUndercharge + $unbilledAmount + $slaPenaltyTotal, 2)
$leakagePctOfGross = [math]::Round(($totalLeakage / $grossRev) * 100, 2)

# AR Aging (non-duplicate invoices with outstanding balance > 0)
$openInvs = @($nonDupInvoices | Where-Object { [double]$_.outstanding_usd -gt 0 })
$arTotal = ($openInvs | Measure-Object -Property outstanding_usd -Sum).Sum
$arCurrent = ($openInvs | Where-Object { [int]$_.overdue_days -eq 0 } | Measure-Object -Property outstanding_usd -Sum).Sum
$ar1_30 = ($openInvs | Where-Object { [int]$_.overdue_days -ge 1 -and [int]$_.overdue_days -le 30 } | Measure-Object -Property outstanding_usd -Sum).Sum
$ar31_60 = ($openInvs | Where-Object { [int]$_.overdue_days -ge 31 -and [int]$_.overdue_days -le 60 } | Measure-Object -Property outstanding_usd -Sum).Sum
$ar61_90 = ($openInvs | Where-Object { [int]$_.overdue_days -ge 61 -and [int]$_.overdue_days -le 90 } | Measure-Object -Property outstanding_usd -Sum).Sum
$ar90Plus = ($openInvs | Where-Object { [int]$_.overdue_days -gt 90 } | Measure-Object -Property outstanding_usd -Sum).Sum

$avgDso = [math]::Round((($payments | Measure-Object -Property settlement_days -Average).Average), 1)
$invoicedTotal = ($nonDupInvoices | Measure-Object -Property invoice_amount_usd -Sum).Sum
$collectedTotal = ($payments | Measure-Object -Property payment_amount_usd -Sum).Sum
$collectionRatePct = [math]::Round(($collectedTotal / $invoicedTotal) * 100, 1)

# Regional breakdown
$regionalStats = @()
foreach ($reg in $regions) {
    $rOrders = @($orders | Where-Object { $_.region -eq $reg })
    $rNet = ($rOrders | Measure-Object -Property net_order_amount_usd -Sum).Sum
    $rLeakDisc = ($rOrders | Measure-Object -Property excess_discount_usd -Sum).Sum
    $rSla = @($fulfilledEvents | Where-Object { $_.region -eq $reg })
    $rOnTime = @($rSla | Where-Object { $_.is_sla_breach -eq 0 })
    $rPen = ($rSla | Measure-Object -Property sla_penalty_usd -Sum).Sum
    $rOtif = [math]::Round(($rOnTime.Count / $rSla.Count) * 100, 1)
    $rAr = ($openInvs | Where-Object { $_.region -eq $reg } | Measure-Object -Property outstanding_usd -Sum).Sum
    $regionalStats += [ordered]@{
        region             = $reg
        orders             = $rOrders.Count
        net_revenue_usd    = [math]::Round($rNet, 2)
        excess_disc_usd    = [math]::Round($rLeakDisc, 2)
        sla_penalty_usd    = [math]::Round($rPen, 2)
        otif_pct           = $rOtif
        open_ar_usd        = [math]::Round($rAr, 2)
    }
}

# Monthly trend (last 12 months: Jan 2026 - Dec 2026)
$monthly2026 = @()
for ($m = 1; $m -le 12; $m++) {
    $prefix = '2026-{0:D2}' -f $m
    $mOrders = @($orders | Where-Object { $_.order_date.StartsWith($prefix) })
    $mRev = if ($mOrders.Count -gt 0) { ($mOrders | Measure-Object -Property net_order_amount_usd -Sum).Sum } else { 0 }
    $mLeak = if ($mOrders.Count -gt 0) { ($mOrders | Measure-Object -Property excess_discount_usd -Sum).Sum } else { 0 }
    $monthly2026 += [ordered]@{
        month           = $prefix
        net_revenue_usd = [math]::Round($mRev, 2)
        excess_disc_usd = [math]::Round($mLeak, 2)
        orders          = $mOrders.Count
    }
}

$summary = [ordered]@{
    as_of_date                = '2026-12-20'
    seed                      = $Seed
    row_counts                = [ordered]@{
        dim_customer          = $customers.Count
        dim_product           = $products.Count
        dim_sales_rep         = $salesReps.Count
        dim_security_access   = $securityRows.Count
        fact_orders           = $orders.Count
        fact_invoices         = $invoices.Count
        fact_payments         = $payments.Count
        fact_sla_events       = $slaEvents.Count
    }
    kpis                      = [ordered]@{
        gross_revenue_usd     = [math]::Round($grossRev, 2)
        net_revenue_usd       = [math]::Round($netRev, 2)
        gross_margin_pct      = $grossMarginPct
        total_invoiced_usd    = [math]::Round($invoicedTotal, 2)
        total_collected_usd   = [math]::Round($collectedTotal, 2)
        collection_rate_pct   = $collectionRatePct
        avg_dso_days          = $avgDso
        otif_pct              = $otifPct
        total_leakage_usd     = $totalLeakage
        leakage_pct_of_gross  = $leakagePctOfGross
        excess_discount_usd   = [math]::Round($excessDiscLeak, 2)
        billing_undercharge_usd = [math]::Round($billingUndercharge, 2)
        unbilled_orders_usd   = [math]::Round($unbilledAmount, 2)
        sla_penalty_usd       = [math]::Round($slaPenaltyTotal, 2)
        duplicate_invoice_exposure_usd = [math]::Round($dupExposure, 2)
        anomaly_counts        = [ordered]@{
            unauthorized_discounts = $unauthDiscCount
            duplicate_invoices     = $dupCount
            unbilled_orders        = $unbilledOrders.Count
            sla_breaches           = $slaBreachCount
        }
    }
    ar_aging_usd              = [ordered]@{
        total_open_ar         = [math]::Round($arTotal, 2)
        current_0_days        = [math]::Round($arCurrent, 2)
        days_1_30             = [math]::Round($ar1_30, 2)
        days_31_60            = [math]::Round($ar31_60, 2)
        days_61_90            = [math]::Round($ar61_90, 2)
        days_90_plus          = [math]::Round($ar90Plus, 2)
    }
    regional_breakdown        = $regionalStats
    monthly_2026              = $monthly2026
}

$summaryJson = $summary | ConvertTo-Json -Depth 6
[System.IO.File]::WriteAllText((Join-Path $OutputDir 'dataset_summary.json'), $summaryJson, (New-Object System.Text.UTF8Encoding($false)))
Write-Host "Wrote dataset_summary.json"
Write-Host $summaryJson
