<#
.SYNOPSIS
    MT5 Auto-Backtest & Optimization Pipeline v2.0 — Main Orchestrator
.DESCRIPTION
    Based on official MT5 docs: https://www.metatrader5.com/en/terminal/help/start_advanced/start
    CRITICAL: MT5 must NOT be already running. Script will close it first.
.EXAMPLE
    .\backtest_runner.ps1 -EAName "PhoenixDCAPro" -Symbol "XAUUSD" -TF "M5"
    .\backtest_runner.ps1 -Mode Batch -Symbols "XAUUSD,EURUSD" -TFs "M5,M15"
    .\backtest_runner.ps1 -EAName "PhoenixDCAPro" -Symbol "XAUUSD" -TF "M5" -Mode Optimize
#>
param(
    [string]$EAName = "",
    [string]$Symbol = "XAUUSD",
    [string]$TF = "M5",
    [string]$From = "2024.01.01",
    [string]$To = "2024.12.31",
    [int]$Deposit = 10000,
    [ValidateSet("Single","Batch","Optimize")][string]$Mode = "Single",
    [string]$Symbols = "XAUUSD",
    [string]$TFs = "M5",
    [string]$Model = "OneMinOHLC",
    [int]$TimeoutMinutes = 30
)

$ErrorActionPreference = "Stop"
$BaseDir = "D:\code\ex5-backtest"
$MT5InstallDir = "C:\Program Files\MetaTrader 5 EXNESS"
$MetaEditor = "$MT5InstallDir\MetaEditor64.exe"
$Terminal = "$MT5InstallDir\terminal64.exe"

# MT5 data dir (where MQL5\Experts, MQL5\Include live)
$Mql5Root = (Get-ChildItem "C:\Users\ppnh1\AppData\Roaming\MetaQuotes\Terminal" -Directory `
    | Where-Object { Test-Path (Join-Path $_.FullName "MQL5\Include") } `
    | Select-Object -First 1).FullName + "\MQL5"
$ExpertDir = "$Mql5Root\Experts"

# Report saved in terminal DATA dir (AppData), NOT install dir!
$TerminalDataDir = (Get-ChildItem "C:\Users\ppnh1\AppData\Roaming\MetaQuotes\Terminal" -Directory `
    | Where-Object { Test-Path (Join-Path $_.FullName "MQL5\Include") } `
    | Select-Object -First 1).FullName
$MT5ReportDir = $TerminalDataDir

$ConfigDir = "$BaseDir\configs"
$ResultsDir = "$BaseDir\results"
$LocalReportDir = "$BaseDir\reports"

@($ConfigDir, $ResultsDir, $LocalReportDir) | ForEach-Object {
    if (-not (Test-Path $_)) { New-Item -ItemType Directory -Path $_ -Force | Out-Null }
}

# ══════════════════════════════════════════════
# COMPILE (MetaEditor64 CLI)
# ══════════════════════════════════════════════
function Compile-EA {
    param([string]$Name)
    $src = Get-ChildItem $BaseDir -Recurse -Filter "$Name.mq5" -File | Select-Object -First 1
    if (-not $src) { Write-Error "Source not found: $Name.mq5"; return $false }

    # Copy to MQL5\Experts
    $dest = "$ExpertDir\$($src.Name)"
    Copy-Item $src.FullName -Destination $dest -Force

    Write-Host "  [COMPILE] $Name..." -ForegroundColor Cyan

    # MetaEditor syntax: /compile:"path" /include:"path" /log
    $compArgs = @(
        "/compile:$dest"
        "/include:$Mql5Root"
        "/log"
    )
    $proc = Start-Process -FilePath $MetaEditor -ArgumentList $compArgs -Wait -PassThru -NoNewWindow
    Start-Sleep -Seconds 3

    $logFile = [System.IO.Path]::ChangeExtension($dest, ".log")
    $success = $false
    if (Test-Path $logFile) {
        $logContent = Get-Content $logFile -Encoding Unicode -ErrorAction SilentlyContinue
        $resultLine = ($logContent | Where-Object { $_ -match "Result:" }) -join ""
        if ($resultLine -match "0 error") {
            Write-Host "  [COMPILE] OK: $resultLine" -ForegroundColor Green
            $success = $true
        } else {
            Write-Host "  [COMPILE] FAIL: $resultLine" -ForegroundColor Red
        }
        Remove-Item $logFile -ErrorAction SilentlyContinue
    } else {
        Write-Host "  [COMPILE] WARN: No log file found. Check MetaEditor." -ForegroundColor Yellow
    }

    if (-not $success) {
        Remove-Item $dest -ErrorAction SilentlyContinue
        Remove-Item ([System.IO.Path]::ChangeExtension($dest, ".ex5")) -ErrorAction SilentlyContinue
    }
    return $success
}

# ══════════════════════════════════════════════
# CLOSE MT5 (required before /config launch)
# ══════════════════════════════════════════════
function Close-MT5 {
    $existing = Get-Process -Name "terminal64" -ErrorAction SilentlyContinue
    if ($existing) {
        Write-Host "  [MT5] Closing existing MT5 instance (PID: $($existing.Id))..." -ForegroundColor Yellow
        $existing | ForEach-Object { $_.CloseMainWindow() | Out-Null }
        Start-Sleep -Seconds 5
        $still = Get-Process -Name "terminal64" -ErrorAction SilentlyContinue
        if ($still) {
            Write-Host "  [MT5] Force killing..." -ForegroundColor Red
            $still | Stop-Process -Force
            Start-Sleep -Seconds 3
        }
        Write-Host "  [MT5] Closed." -ForegroundColor Green
    }
}

# ══════════════════════════════════════════════
# BACKTEST (terminal64.exe /config:ini)
# ══════════════════════════════════════════════
function Run-Backtest {
    param([string]$Name, [string]$Sym, [string]$Timeframe, [string]$OptMode = "Off")

    Write-Host "  [BACKTEST] $Name @ $Sym $Timeframe (Opt: $OptMode)..." -ForegroundColor Yellow

    # Generate INI (report path will be "reports\<name>" relative to MT5 install dir)
    $iniFile = & "$BaseDir\ini_generator.ps1" -EAName $Name -Symbol $Sym -TF $Timeframe `
        -From $From -To $To -Deposit $Deposit -Optimization $OptMode -Model $Model `
        -OutputDir $ConfigDir

    Write-Host "  [CONFIG] $iniFile" -ForegroundColor DarkGray

    # Close MT5 first (CRITICAL: /config doesn't work well with existing instance)
    Close-MT5

    # Launch terminal with config
    $proc = Start-Process -FilePath $Terminal -ArgumentList "/config:$iniFile" -PassThru
    Start-Sleep -Seconds 10

    if ($proc.HasExited) {
        Write-Warning "  [ERROR] Terminal exited immediately (code: $($proc.ExitCode)). Check INI file."
        return $null
    }

    Write-Host "  [MT5] Terminal running (PID: $($proc.Id)). Waiting for test to complete..." -ForegroundColor Green

    # Wait for terminal to close (ShutdownTerminal=1 in INI)
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $timeout = [TimeSpan]::FromMinutes($TimeoutMinutes)
    while (-not $proc.HasExited -and $sw.Elapsed -lt $timeout) {
        Start-Sleep -Seconds 10
        $elapsed = [math]::Round($sw.Elapsed.TotalMinutes, 1)
        Write-Host "`r  [TESTING] ${elapsed}m / ${TimeoutMinutes}m..." -NoNewline -ForegroundColor DarkGray
    }
    Write-Host ""

    if (-not $proc.HasExited) {
        Write-Warning "  [TIMEOUT] Killing after $TimeoutMinutes min"
        $proc.Kill()
        return $null
    }

    $elapsed = [math]::Round($sw.Elapsed.TotalMinutes, 1)
    Write-Host "  [DONE] Test completed in ${elapsed}m" -ForegroundColor Green

    # Find report in MT5 install dir (Report= is relative to MT5 install dir)
    $reportName = "${Name}_${Sym}_${Timeframe}"
    $report = Get-ChildItem $MT5ReportDir -Filter "$reportName*" -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1

    if ($report) {
        # Copy to our local reports dir
        $localCopy = "$LocalReportDir\$($report.Name)"
        Copy-Item $report.FullName -Destination $localCopy -Force
        Write-Host "  [REPORT] $localCopy" -ForegroundColor Green
        return $localCopy
    }

    Write-Warning "  [WARN] Report not found: $reportName in $MT5ReportDir"
    # Fallback: check any htm file in MT5 install dir
    $fallback = Get-ChildItem $MT5InstallDir -Filter "$reportName*" -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($fallback) {
        $localCopy = "$LocalReportDir\$($fallback.Name)"
        Copy-Item $fallback.FullName -Destination $localCopy -Force
        Write-Host "  [REPORT-FALLBACK] $localCopy" -ForegroundColor Yellow
        return $localCopy
    }

    return $null
}

# ══════════════════════════════════════════════
# PARSE REPORT
# ══════════════════════════════════════════════
function Parse-Report {
    param([string]$ReportPath, [string]$Name, [string]$Sym, [string]$Timeframe)
    $result = & "$BaseDir\report_parser.ps1" -ReportPath $ReportPath
    if ($result) {
        # Use Add-Member in case properties don't exist or are read-only
        $result | Add-Member -NotePropertyName "EA" -NotePropertyValue $Name -Force
        $result | Add-Member -NotePropertyName "Symbol" -NotePropertyValue $Sym -Force
        $result | Add-Member -NotePropertyName "Period" -NotePropertyValue $Timeframe -Force
        return $result
    }
    return $null
}

# ══════════════════════════════════════════════
# ZERO-TRADE DETECTION & LOG ANALYSIS
# ══════════════════════════════════════════════
function Analyze-ZeroTrades {
    param([string]$Name, [string]$Sym, [string]$Timeframe, $ParsedResult)
    
    $trades = if ($ParsedResult) { [int]$ParsedResult.TotalTrades } else { 0 }
    if ($trades -gt 0) { return $true }
    
    Write-Host ""
    Write-Host "  ⚠️  ZERO TRADES DETECTED — Analyzing logs..." -ForegroundColor Red
    Write-Host "  ────────────────────────────────────────────" -ForegroundColor Red
    
    # Read tester logs
    $testerLogDir = "$TerminalDataDir\tester\logs"
    $agentLogDir = "$TerminalDataDir\tester"
    $diagnosis = @()
    
    # 1. Main tester log
    $testerLog = Get-ChildItem $testerLogDir -Filter "*.log" -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($testerLog) {
        $lines = Get-Content $testerLog.FullName -Tail 50 -ErrorAction SilentlyContinue
        $relevant = $lines | Where-Object { 
            $_ -match "error|fail|cannot|not exist|not found|invalid|warning|stopped|crash" -and
            $_ -notmatch "Cloud servers"
        }
        if ($relevant) {
            Write-Host "  [TESTER LOG] Errors found:" -ForegroundColor Yellow
            $relevant | ForEach-Object { Write-Host "    $_" -ForegroundColor DarkYellow }
            $diagnosis += $relevant
        }
    }
    
    # 2. Agent logs (where EA actually runs)
    $agentLogs = Get-ChildItem $agentLogDir -Filter "*.log" -Recurse -ErrorAction SilentlyContinue |
        Where-Object { $_.DirectoryName -match "Agent" } |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($agentLogs) {
        $alines = Get-Content $agentLogs.FullName -Tail 50 -ErrorAction SilentlyContinue
        $eaOutput = $alines | Where-Object { $_ -match "$Name|error|warning|failed|invalid|not found" }
        if ($eaOutput) {
            Write-Host "  [AGENT LOG] EA output:" -ForegroundColor Yellow
            $eaOutput | ForEach-Object { Write-Host "    $_" -ForegroundColor DarkYellow }
            $diagnosis += $eaOutput
        }
    }
    
    # 3. Provide diagnosis
    Write-Host "" -ForegroundColor Red
    $diagText = $diagnosis -join "`n"
    if ($diagText -match "not exist") {
        Write-Host "  📋 DIAGNOSIS: Symbol '$Sym' may not exist in this broker" -ForegroundColor Red
    } elseif ($diagText -match "init") {
        Write-Host "  📋 DIAGNOSIS: EA failed to initialize — check params or dependencies" -ForegroundColor Red
    } elseif ($diagText -match "error") {
        Write-Host "  📋 DIAGNOSIS: Runtime errors detected — EA may have code bugs" -ForegroundColor Red  
    } else {
        Write-Host "  📋 DIAGNOSIS: EA ran OK but params too restrictive for $Sym $Timeframe" -ForegroundColor Yellow
        Write-Host "     → Try different timeframe (M15/H1) or adjust entry signal params" -ForegroundColor DarkYellow
    }
    Write-Host "  ────────────────────────────────────────────" -ForegroundColor Red
    Write-Host ""
    
    return $false
}

# ══════════════════════════════════════════════
# MAIN
# ══════════════════════════════════════════════
Write-Host ""
Write-Host "╔════════════════════════════════════════════════════╗" -ForegroundColor Magenta
Write-Host "║   Antigravity Auto-Backtest Pipeline v2.0         ║" -ForegroundColor Magenta
Write-Host "╚════════════════════════════════════════════════════╝" -ForegroundColor Magenta
Write-Host "  Mode: $Mode | Model: $Model" -ForegroundColor White
Write-Host "  Period: $From -> $To | Deposit: $Deposit" -ForegroundColor White
Write-Host ""

$allResults = @()

switch ($Mode) {
    "Single" {
        if (-not $EAName) { Write-Error "Specify -EAName"; return }
        if (-not (Compile-EA -Name $EAName)) { Write-Error "Compile failed"; return }
        $report = Run-Backtest -Name $EAName -Sym $Symbol -Timeframe $TF
        if ($report) {
            $result = Parse-Report -ReportPath $report -Name $EAName -Sym $Symbol -Timeframe $TF
            if ($result) {
                $allResults += $result; Write-Host ""; $result | Format-List
                # Zero-trade detection
                Analyze-ZeroTrades -Name $EAName -Sym $Symbol -Timeframe $TF -ParsedResult $result
            }
        } else {
            Write-Host "  ⚠️  No report generated — test likely failed" -ForegroundColor Red
            Analyze-ZeroTrades -Name $EAName -Sym $Symbol -Timeframe $TF -ParsedResult $null
        }
        Remove-Item "$ExpertDir\$EAName.ex5" -ErrorAction SilentlyContinue
        Remove-Item "$ExpertDir\$EAName.mq5" -ErrorAction SilentlyContinue
    }
    "Batch" {
        $symbolList = $Symbols -split ","
        $tfList = $TFs -split ","
        $eaFiles = Get-ChildItem "$BaseDir\EAs","$BaseDir\Others" -Filter "*.mq5" -File -ErrorAction SilentlyContinue
        $uniqueEAs = @{}
        foreach ($f in $eaFiles) {
            $n = $f.BaseName -replace '_[0-9a-f]{5}$', ''
            if (-not $uniqueEAs.ContainsKey($n)) { $uniqueEAs[$n] = $f }
        }
        $total = $uniqueEAs.Count * $symbolList.Count * $tfList.Count
        Write-Host "  EAs: $($uniqueEAs.Count) | Total runs: $total" -ForegroundColor White
        $idx = 0
        foreach ($entry in $uniqueEAs.GetEnumerator()) {
            if (-not (Compile-EA -Name $entry.Key)) { $idx += $symbolList.Count * $tfList.Count; continue }
            foreach ($sym in $symbolList) { foreach ($tf in $tfList) {
                $idx++; Write-Host "`n[$idx/$total] $($entry.Key) @ $sym $tf" -ForegroundColor Cyan
                $report = Run-Backtest -Name $entry.Key -Sym $sym -Timeframe $tf
                if ($report) { $r = Parse-Report -ReportPath $report -Name $entry.Key -Sym $sym -Timeframe $tf; if ($r) { $allResults += $r } }
            }}
            Remove-Item "$ExpertDir\$($entry.Key).ex5" -ErrorAction SilentlyContinue
            Remove-Item "$ExpertDir\$($entry.Key).mq5" -ErrorAction SilentlyContinue
        }
    }
    "Optimize" {
        if (-not $EAName) { Write-Error "Specify -EAName"; return }
        if (-not (Compile-EA -Name $EAName)) { Write-Error "Compile failed"; return }
        Write-Host "  Running Genetic Optimization..." -ForegroundColor Magenta
        $report = Run-Backtest -Name $EAName -Sym $Symbol -Timeframe $TF -OptMode "Genetic"
        if ($report) {
            $result = Parse-Report -ReportPath $report -Name $EAName -Sym $Symbol -Timeframe $TF
            if ($result) { $allResults += $result; $result | Format-List }
        }
        # Copy best params .set file
        $setFile = Get-ChildItem "$Mql5Root\Profiles\Tester" -Filter "$EAName*.set" -ErrorAction SilentlyContinue |
            Sort-Object LastWriteTime -Descending | Select-Object -First 1
        if ($setFile) {
            Copy-Item $setFile.FullName -Destination "$ResultsDir\$($setFile.Name)" -Force
            Write-Host "  Best params: $ResultsDir\$($setFile.Name)" -ForegroundColor Green
        }
        Remove-Item "$ExpertDir\$EAName.ex5" -ErrorAction SilentlyContinue
        Remove-Item "$ExpertDir\$EAName.mq5" -ErrorAction SilentlyContinue
    }
}

if ($allResults.Count -gt 0) {
    $csvOut = "$ResultsDir\all_results.csv"
    $allResults | Export-Csv $csvOut -NoTypeInformation -Encoding UTF8 -Append
    Write-Host "`n  Results: $csvOut ($($allResults.Count) entries)" -ForegroundColor Green
    & "$BaseDir\rank_results.ps1" -ResultsDir $ResultsDir
}

Write-Host "`nPipeline complete!" -ForegroundColor Green
Write-Host "NOTE: MT5 has been shut down. Reopen it manually if needed." -ForegroundColor Yellow
