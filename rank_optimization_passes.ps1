param(
    [Parameter(Mandatory=$true)][string]$PassCsv,
    [string]$OutDir = "",
    [int]$MinTrades = 30,
    [double]$MaxDD = 30.0,
    [double]$MinPF = 1.2,
    [double]$MinTradesPerDay = 0.0,
    [int]$TestDays = 0
)

$ErrorActionPreference = "Stop"

function To-DoubleValue {
    param($Value, [double]$Default = 0.0)
    if ($null -eq $Value -or $Value -eq '') { return $Default }
    $text = ([string]$Value).Replace('%','').Replace(' ','').Replace(',','')
    $parsed = 0.0
    if ([double]::TryParse($text, [System.Globalization.NumberStyles]::Float, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$parsed)) { return $parsed }
    return $Default
}

function To-IntValue {
    param($Value, [int]$Default = 0)
    return [int][math]::Round((To-DoubleValue -Value $Value -Default $Default))
}

if (-not (Test-Path $PassCsv)) { Write-Error "Pass CSV not found: $PassCsv" }
if (-not $OutDir) { $OutDir = Split-Path $PassCsv -Parent }
if (-not (Test-Path $OutDir)) { New-Item -ItemType Directory -Path $OutDir -Force | Out-Null }

$rows = @(Import-Csv $PassCsv)
foreach ($row in $rows) {
    $bomPass = $row.PSObject.Properties | Where-Object { $_.Name.TrimStart([char]0xFEFF) -eq 'Pass' } | Select-Object -First 1
    if ($bomPass -and $bomPass.Name -ne 'Pass') { $row | Add-Member -NotePropertyName 'Pass' -NotePropertyValue $bomPass.Value -Force }
}
if ($rows.Count -eq 0) { Write-Error "No optimization passes found in $PassCsv" }

$effectiveMinTrades = $MinTrades
if ($TestDays -gt 0 -and $MinTradesPerDay -gt 0) {
    $effectiveMinTrades = [math]::Max($MinTrades, [math]::Ceiling($MinTradesPerDay * $TestDays))
}

$ranked = @()
foreach ($row in $rows) {
    $trades = To-IntValue $row.TotalTrades
    $ddPct = To-DoubleValue $row.MaxDrawdownPct 999999
    $pf = To-DoubleValue $row.ProfitFactor
    if ($trades -lt $effectiveMinTrades -or $ddPct -gt $MaxDD -or $pf -lt $MinPF) { continue }

    $rf = To-DoubleValue $row.RecoveryFactor
    if ($rf -le 0) {
        $profit = To-DoubleValue $row.TotalNetProfit
        $ddMoney = [math]::Abs((To-DoubleValue $row.MaxDrawdownMoney))
        if ($ddMoney -gt 0) { $rf = $profit / $ddMoney }
    }
    $score = $rf * [math]::Sqrt([math]::Max($trades, 1)) * $pf
    $row | Add-Member -NotePropertyName Score -NotePropertyValue ([math]::Round($score, 4)) -Force
    $ranked += $row
}

$ranked = @($ranked | Sort-Object {[double]$_.Score} -Descending)
$out = Join-Path $OutDir 'optimization_ranked.csv'
$ranked | Export-Csv $out -NoTypeInformation -Encoding UTF8

if ($ranked.Count -gt 0) {
    Write-Host "  [RANK] Best pass: $($ranked[0].Pass) | Score: $($ranked[0].Score)" -ForegroundColor Green
    $ranked[0]
} else {
    Write-Warning "  [RANK] No passes passed filters. Output: $out"
}
