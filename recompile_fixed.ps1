# Recompile Fixed Files
$metaEditor = "C:\Program Files\MetaTrader 5 EXNESS\MetaEditor64.exe"
$mql5Root = (Get-ChildItem "C:\Users\ppnh1\AppData\Roaming\MetaQuotes\Terminal" -Directory `
    | Where-Object { Test-Path (Join-Path $_.FullName "MQL5\Include") } `
    | Select-Object -First 1).FullName + "\MQL5"
$expertDir = "$mql5Root\Experts"

$fixedFiles = @(
    "D:\code\ex5-backtest\Others\PhoenixDCAPro.mq5",
    "D:\code\ex5-backtest\Utilities\AutoAttach.mq5",
    "D:\code\ex5-backtest\Others\SingleIchi_PropFirm.mq5",
    "D:\code\ex5-backtest\Others\SemiAuto_IchiDCA.mq5"
)

foreach ($file in $fixedFiles) {
    $name = [System.IO.Path]::GetFileNameWithoutExtension($file)
    Write-Output "===== Compiling: $name ====="
    
    # Copy to MQL5 Experts
    $dest = "$expertDir\$([System.IO.Path]::GetFileName($file))"
    Copy-Item $file -Destination $dest -Force
    
    # Compile
    Start-Process -FilePath $metaEditor `
        -ArgumentList "/compile:`"$dest`" /log /include:`"$mql5Root`"" `
        -Wait -NoNewWindow
    Start-Sleep -Seconds 3
    
    # Read log
    $logFile = "$expertDir\$name.log"
    if (Test-Path $logFile) {
        $content = Get-Content $logFile -Encoding Unicode -ErrorAction SilentlyContinue
        $resultLine = $content | Where-Object { $_ -match "Result:" } | Select-Object -Last 1
        Write-Output "  $resultLine"
        
        # Show errors if any
        $errors = $content | Where-Object { $_ -match "error \d+" }
        foreach ($e in $errors) { Write-Output "  ERROR: $e" }
        
        # Save log
        $utf8Log = "D:\code\ex5-backtest\compile_logs\${name}_refix.log"
        $content | Set-Content $utf8Log -Encoding UTF8
    } else {
        Write-Output "  NO LOG FOUND"
    }
    
    # Cleanup
    Remove-Item $dest -ErrorAction SilentlyContinue
    Remove-Item "$expertDir\$name.ex5" -ErrorAction SilentlyContinue
    Remove-Item $logFile -ErrorAction SilentlyContinue
    Write-Output ""
}
