<#
.SYNOPSIS
    Ranking Engine — Scores and ranks backtest results
.EXAMPLE
    .\rank_results.ps1 -ResultsDir "D:\code\ex5-backtest\reports"
#>
param(
    [string]$ResultsDir = "D:\code\ex5-backtest\results",
    [int]$MinTrades = 30,
    [double]$MaxDD = 30.0,
    [double]$MinPF = 1.2,
    [double]$MinTradesPerDay = 0.0,
    [int]$TestDays = 0
)

$csvFile = "$ResultsDir\all_results.csv"
if (-not (Test-Path $csvFile)) {
    Write-Error "No results CSV found at $csvFile. Run backtest_runner.ps1 first."
    return
}

$data = Import-Csv $csvFile
$derivedMinTrades = 0
if ($MinTradesPerDay -gt 0 -and $TestDays -gt 0) {
    $derivedMinTrades = [math]::Ceiling($MinTradesPerDay * $TestDays)
}
$effectiveMinTrades = [math]::Max($MinTrades, $derivedMinTrades)

# Filter
$filtered = $data | Where-Object {
    [int]$_.TotalTrades -ge $effectiveMinTrades -and
    [double]$_.MaxDrawdownPct -le $MaxDD -and
    [double]$_.ProfitFactor -ge $MinPF
}

if ($filtered.Count -eq 0) {
    Write-Warning "No results pass the minimum filters (Trades>=$effectiveMinTrades, DD<=$MaxDD%, PF>=$MinPF)"
    Write-Output "All results:"
    $data | Sort-Object { [double]$_.TotalNetProfit } -Descending | Format-Table EA, Symbol, Period, TotalNetProfit, ProfitFactor, MaxDrawdownPct, TotalTrades -AutoSize
    return
}

# Score: RecoveryFactor * sqrt(TotalTrades) * ProfitFactor
$scored = $filtered | ForEach-Object {
    $rf = if ([double]$_.RecoveryFactor -gt 0) { [double]$_.RecoveryFactor } else { 
        if ([double]$_.MaxDrawdownMoney -gt 0) { [double]$_.TotalNetProfit / [double]$_.MaxDrawdownMoney } else { 0 }
    }
    $avgTradesPerDay = if ($TestDays -gt 0) { [math]::Round(([int]$_.TotalTrades / $TestDays), 2) } else { 0 }
    $score = $rf * [math]::Sqrt([int]$_.TotalTrades) * [double]$_.ProfitFactor
    $_ | Add-Member -NotePropertyName "Score" -NotePropertyValue ([math]::Round($score, 2)) -PassThru
    $_ | Add-Member -NotePropertyName "AvgTradesPerDay" -NotePropertyValue $avgTradesPerDay -PassThru
}

# Rank
$ranked = $scored | Sort-Object { [double]$_.Score } -Descending

Write-Output ""
Write-Output "╔══════════════════════════════════════════════════════════╗"
Write-Output "║           🏆 EA RANKING — TOP PERFORMERS 🏆             ║"
Write-Output "╚══════════════════════════════════════════════════════════╝"
Write-Output ""

$rank = 1
foreach ($r in $ranked | Select-Object -First 10) {
    $medal = switch ($rank) { 1 { "🥇" } 2 { "🥈" } 3 { "🥉" } default { "  " } }
    Write-Output "$medal #$rank | $($r.EA) @ $($r.Symbol) $($r.Period)"
    Write-Output "     Profit: `$$($r.TotalNetProfit) | PF: $($r.ProfitFactor) | DD: $($r.MaxDrawdownPct)% | Trades: $($r.TotalTrades) | Trades/Day: $($r.AvgTradesPerDay) | Score: $($r.Score)"
    Write-Output ""
    $rank++
}

# Export ranked
$ranked | Export-Csv "$ResultsDir\ranked_results.csv" -NoTypeInformation -Encoding UTF8
Write-Output "Ranked results saved to: $ResultsDir\ranked_results.csv"
