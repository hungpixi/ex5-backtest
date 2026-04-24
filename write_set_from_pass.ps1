param(
    [Parameter(Mandatory=$true)][string]$InputsPath,
    [Parameter(Mandatory=$true)][string]$PassCsv,
    [Parameter(Mandatory=$true)][int]$PassId,
    [Parameter(Mandatory=$true)][string]$OutSetPath
)

$ErrorActionPreference = "Stop"

if (-not (Test-Path $InputsPath)) { Write-Error "Inputs file not found: $InputsPath" }
if (-not (Test-Path $PassCsv)) { Write-Error "Pass CSV not found: $PassCsv" }

$inputs = @(& "$PSScriptRoot\tester_inputs_parser.ps1" -InputPath $InputsPath)
if ($inputs.Count -eq 0) { Write-Error "No tester inputs parsed from $InputsPath" }

$rows = @(Import-Csv $PassCsv)
foreach ($row in $rows) {
    $bomPass = $row.PSObject.Properties | Where-Object { $_.Name.TrimStart([char]0xFEFF) -eq 'Pass' } | Select-Object -First 1
    if ($bomPass -and $bomPass.Name -ne 'Pass') { $row | Add-Member -NotePropertyName 'Pass' -NotePropertyValue $bomPass.Value -Force }
}
$pass = $rows | Where-Object { [int]$_.Pass -eq $PassId } | Select-Object -First 1
if (-not $pass) { Write-Error "Pass $PassId not found in $PassCsv" }

$properties = @($pass.PSObject.Properties.Name | ForEach-Object { $_.TrimStart([char]0xFEFF) })
$lines = @()
foreach ($input in $inputs) {
    $value = $input.Current
    if ($properties -contains $input.Name) {
        $candidate = [string]$pass.($input.Name)
        if ($candidate -ne '') { $value = $candidate }
    }

    if ($null -ne $input.Start -and $null -ne $input.Step -and $null -ne $input.Stop) {
        $flag = if ($input.Optimize) { 'Y' } else { 'N' }
        $lines += "$($input.Name)=$value||$($input.Start)||$($input.Step)||$($input.Stop)||$flag"
    } else {
        $lines += "$($input.Name)=$value"
    }
}

$outDir = Split-Path $OutSetPath -Parent
if ($outDir -and -not (Test-Path $outDir)) { New-Item -ItemType Directory -Path $outDir -Force | Out-Null }
$lines -join "`r`n" | Set-Content -Path $OutSetPath -Encoding Unicode
Write-Host "  [SET] Best pass $PassId written: $OutSetPath" -ForegroundColor Green
Get-Item $OutSetPath
