param(
    [Parameter(Mandatory=$true)][string]$OptPath,
    [string]$InputsPath = "",
    [string]$EAName = "",
    [string]$Symbol = "",
    [string]$TF = "",
    [string]$OutDir = "",
    [switch]$AsJson
)

$ErrorActionPreference = "Stop"

function Get-PrintableFragments {
    param([string]$Text, [int]$MinLength = 4)
    if (-not $Text) { return @() }
    $matches = [regex]::Matches($Text, "[\x20-\x7E]{$MinLength,}")
    return @($matches | ForEach-Object { $_.Value } | Select-Object -Unique -First 200)
}

function Count-FragmentHits {
    param([string[]]$Fragments, [string[]]$Needles)
    $hits = @()
    foreach ($needle in $Needles) {
        if (-not $needle) { continue }
        if ($Fragments | Where-Object { $_ -like "*$needle*" } | Select-Object -First 1) { $hits += $needle }
    }
    return @($hits | Select-Object -Unique)
}

if (-not (Test-Path $OptPath)) { Write-Error "OPT file not found: $OptPath" }
$file = Get-Item $OptPath
$bytes = [System.IO.File]::ReadAllBytes($file.FullName)
$sha = (Get-FileHash $file.FullName -Algorithm SHA256).Hash

$asciiText = [System.Text.Encoding]::ASCII.GetString($bytes)
$utf8Text = [System.Text.Encoding]::UTF8.GetString($bytes)
$utf16Text = if ($bytes.Length -ge 2) { [System.Text.Encoding]::Unicode.GetString($bytes) } else { "" }

$asciiFragments = Get-PrintableFragments -Text $asciiText
$utf8Fragments = Get-PrintableFragments -Text $utf8Text
$utf16Fragments = Get-PrintableFragments -Text $utf16Text
$allFragments = @($asciiFragments + $utf8Fragments + $utf16Fragments | Where-Object { $_ } | Select-Object -Unique)

$inputNames = @()
if ($InputsPath -and (Test-Path $InputsPath)) {
    $inputNames = @(& "$PSScriptRoot\tester_inputs_parser.ps1" -InputPath $InputsPath | ForEach-Object { $_.Name })
}

$metricNeedles = @('Balance','Profit','Profit Factor','Expected Payoff','Recovery Factor','Sharpe','Drawdown','Trades','Result','Pass')
$identityNeedles = @($EAName, $Symbol, $TF) | Where-Object { $_ }
$metricHits = Count-FragmentHits -Fragments $allFragments -Needles $metricNeedles
$inputHits = Count-FragmentHits -Fragments $allFragments -Needles $inputNames
$identityHits = Count-FragmentHits -Fragments $allFragments -Needles $identityNeedles

$encodingCandidates = @()
if ($asciiFragments.Count -gt 0) { $encodingCandidates += 'ASCII' }
if ($utf8Fragments.Count -gt $asciiFragments.Count) { $encodingCandidates += 'UTF-8' }
if ($utf16Fragments.Count -gt 0) { $encodingCandidates += 'UTF-16LE' }

$parseConfidence = 'None'
$recommended = 'None'
if ($metricHits.Count -ge 3 -and ($inputHits.Count -gt 0 -or $identityHits.Count -gt 0)) {
    $parseConfidence = 'Medium'
    $recommended = 'TextFragments'
} elseif ($metricHits.Count -gt 0 -or $inputHits.Count -gt 0 -or $identityHits.Count -gt 0) {
    $parseConfidence = 'Low'
    $recommended = 'TextFragments'
}

$result = [PSCustomObject]@{
    OptPath = $file.FullName
    FileName = $file.Name
    SizeBytes = $file.Length
    LastWriteTime = $file.LastWriteTime.ToString('o')
    Sha256 = $sha
    EAName = $EAName
    Symbol = $Symbol
    Period = $TF
    InputsPath = $InputsPath
    EncodingCandidates = $encodingCandidates
    FragmentCounts = [PSCustomObject]@{
        ASCII = $asciiFragments.Count
        UTF8 = $utf8Fragments.Count
        UTF16LE = $utf16Fragments.Count
        Unique = $allFragments.Count
    }
    ContainsInputNames = ($inputHits.Count -gt 0)
    InputNameHits = $inputHits
    ContainsMetricNames = ($metricHits.Count -gt 0)
    MetricHits = $metricHits
    IdentityHits = $identityHits
    ParseConfidence = $parseConfidence
    RecommendedParserMode = $recommended
    SampleFragments = @($allFragments | Select-Object -First 40)
}

if ($OutDir) {
    if (-not (Test-Path $OutDir)) { New-Item -ItemType Directory -Path $OutDir -Force | Out-Null }
    $result | ConvertTo-Json -Depth 6 | Set-Content -Path (Join-Path $OutDir 'opt_inspection.json') -Encoding UTF8
}

if ($AsJson) {
    $result | ConvertTo-Json -Depth 6
} else {
    $result
}
