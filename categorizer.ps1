$inbox = "D:\code\ex5-backtest\Inbox"
$eas = "D:\code\ex5-backtest\EAs"
$indis = "D:\code\ex5-backtest\Indicators"
$utils = "D:\code\ex5-backtest\Utilities"
$others = "D:\code\ex5-backtest\Others"

# Create directories
$eas, $indis, $utils, $others | ForEach-Object {
    if (-not (Test-Path $_)) { New-Item -ItemType Directory -Path $_ | Out-Null }
}

# Function to move pair
function Move-MqlPair ($BaseName, $DestDir) {
    if (Test-Path "$inbox\$BaseName.mq5") { Move-Item -Path "$inbox\$BaseName.mq5" -Destination $DestDir -Force }
    if (Test-Path "$inbox\$BaseName.ex5") { Move-Item -Path "$inbox\$BaseName.ex5" -Destination $DestDir -Force }
}

# 1. Categorize by parsing .mq5 files
Get-ChildItem -Path $inbox -Filter *.mq5 | ForEach-Object {
    $content = Get-Content $_.FullName -TotalCount 200 -ErrorAction SilentlyContinue
    $isIndicator = $content -match "#property\s+indicator_"
    $isEA = $content -match "OnTick\s*\("
    $isScript = $content -match "OnStart\s*\("
    
    $dest = $others
    if ($isIndicator) { $dest = $indis }
    elseif ($isEA) { $dest = $eas }
    elseif ($isScript) { $dest = $utils }
    
    Move-MqlPair $_.BaseName $dest
}

# 2. Categorize remaining .ex5 files by heuristics
Get-ChildItem -Path $inbox -Filter *.ex5 | ForEach-Object {
    $name = $_.BaseName.ToLower()
    $dest = $others
    
    if ($name -match "indicator|indi|channel|band|oscillator|macd|rsi|sma|ema") {
        $dest = $indis
    } elseif ($name -match "ea|bot|auto|trade|manager|close|grid|hedge|mgr") {
        # 'close all' is usually a utility script
        if ($name -match "close all") { $dest = $utils } else { $dest = $eas }
    }
    
    Move-Item -Path $_.FullName -Destination $dest -Force
}

# Delete empty Inbox
if ((Get-ChildItem -Path $inbox).Count -eq 0) {
    Remove-Item -Path $inbox -Force
}

Write-Output "Categorization complete."
$eaCount = (Get-ChildItem -Path $eas).Count
$indCount = (Get-ChildItem -Path $indis).Count
$utilsCount = (Get-ChildItem -Path $utils).Count
$othersCount = (Get-ChildItem -Path $others).Count
Write-Output "EAs: $eaCount, Indicators: $indCount, Utilities: $utilsCount, Others: $othersCount"
