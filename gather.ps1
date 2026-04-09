$extensions = @('*.mq5', '*.ex5')
$searchPaths = @(
    "C:\Users\ppnh1\Downloads",
    "C:\Users\ppnh1\Desktop",
    "C:\Users\ppnh1\Documents",
    "C:\Users\ppnh1\AppData\Roaming\MetaQuotes\Terminal"
)
$destFolder = "D:\code\ex5-backtest\Inbox"
New-Item -ItemType Directory -Force -Path $destFolder | Out-Null

$count = 0
foreach ($path in $searchPaths) {
    if (Test-Path $path) {
        Write-Output "Scanning $path..."
        Get-ChildItem -Path $path -Include $extensions -Recurse -File -ErrorAction SilentlyContinue | ForEach-Object {
            # Skip Standard MetaTrader generic files to avoid clutter if they are inside MQL5\Indicators\Examples etc.
            if ($_.FullName -match "\\MQL5\\(Indicators|Experts|Scripts)\\(Examples|Advisors)\\") { return }
            
            $destPath = Join-Path $destFolder $_.Name
            
            if (Test-Path $destPath) {
                # Only copy if sizes are different to avoid unnecessary hashing of large numbers of files, or just overwrite if it's identical
                if ($_.Length -ne (Get-Item $destPath).Length) {
                    $newName = $_.BaseName + "_" + [guid]::NewGuid().ToString().Substring(0,5) + $_.Extension
                    Copy-Item -Path $_.FullName -Destination (Join-Path $destFolder $newName) -Force
                    $count++
                }
            } else {
                Copy-Item -Path $_.FullName -Destination $destPath -Force
                $count++
            }
        }
    }
}
Write-Output "Gathering complete. Copied $count unique files."
