param(
    [Parameter(Mandatory=$true)][string]$InputPath,
    [switch]$AsJson
)

$ErrorActionPreference = "Stop"

function Read-TextLines {
    param([string]$Path)
    $bytes = [System.IO.File]::ReadAllBytes($Path)
    if ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFF -and $bytes[1] -eq 0xFE) {
        return [System.Text.Encoding]::Unicode.GetString($bytes) -split "`r?`n"
    }
    if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) {
        return [System.Text.Encoding]::UTF8.GetString($bytes) -split "`r?`n"
    }
    return [System.Text.Encoding]::Default.GetString($bytes) -split "`r?`n"
}

function Parse-TesterInputs {
    param([string]$Path)
    if (-not (Test-Path $Path)) { Write-Error "Input file not found: $Path" }

    $lines = Read-TextLines -Path $Path
    $inTesterInputs = $false
    $seenSection = $false
    $results = @()

    foreach ($line in $lines) {
        $trimmed = $line.Trim()
        if (-not $trimmed -or $trimmed -match '^\s*[;#]') { continue }

        if ($trimmed -match '^\[(.+)\]$') {
            $section = $Matches[1]
            $inTesterInputs = ($section -eq 'TesterInputs')
            if ($inTesterInputs) { $seenSection = $true }
            continue
        }

        if ($seenSection -and -not $inTesterInputs) { continue }
        if ($trimmed -notmatch '=') { continue }
        if (-not $seenSection -and $trimmed -match '^(Expert|Symbol|Period|Model|Optimization|OptimizationCriterion|FromDate|ToDate|ForwardMode|Deposit|Leverage|Currency|Report|ReplaceReport|ShutdownTerminal|UseLocal|UseRemote|UseCloud|Visual)=') { continue }

        $name, $rawValue = $trimmed -split '=', 2
        $name = $name.Trim().TrimStart([char]0xFEFF)
        if (-not $name) { continue }
        $parts = $rawValue -split '\|\|'
        $current = $parts[0]
        $start = $null
        $step = $null
        $stop = $null
        $optimize = $false

        if ($parts.Count -ge 5) {
            $start = $parts[1]
            $step = $parts[2]
            $stop = $parts[3]
            $optimize = ($parts[4].Trim().ToUpperInvariant() -eq 'Y')
        }

        $results += [PSCustomObject]@{
            Name = $name
            Current = $current
            Start = $start
            Step = $step
            Stop = $stop
            Optimize = $optimize
            RawLine = $trimmed
        }
    }

    return $results
}

$parsed = Parse-TesterInputs -Path $InputPath
if ($AsJson) {
    $parsed | ConvertTo-Json -Depth 4
} else {
    $parsed
}
