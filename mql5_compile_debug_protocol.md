# MQL5 Agentic Operations: Compile, Debug & Backtest Protocol (Evidence-Based v2)

Tài liệu này đã qua kiểm chứng thực tế trên máy User (Windows 11, MT5 EXNESS) ngày 2026-04-09.

---

## Skill 1: Tự động Compile EA (MQ5 → EX5) ✅ VERIFIED

### Điều kiện tiên quyết (Critical!)
- MetaEditor64 **yêu cầu** tệp `.mq5` phải nằm trong cây thư mục MQL5 gốc của Terminal (AppData), KHÔNG compile được file nằm ở thư mục ngoài (như `D:\code\...`).
- Phải trỏ `/include` vào đúng thư mục MQL5 root chứa thư mục `Include\` để MetaEditor tìm được các header `.mqh` chuẩn.

### Đường dẫn thực tế (Proven)
```
MetaEditor: C:\Program Files\MetaTrader 5 EXNESS\MetaEditor64.exe
MQL5 Root:  C:\Users\ppnh1\AppData\Roaming\MetaQuotes\Terminal\<TERMINAL_HASH>\MQL5
Experts:    <MQL5_ROOT>\Experts\
```

### Quy trình thực thi (Proven CLI)
```powershell
# 1. Tìm MQL5 Root tự động
$mql5Root = (Get-ChildItem "C:\Users\ppnh1\AppData\Roaming\MetaQuotes\Terminal" -Directory `
    | Where-Object { Test-Path (Join-Path $_.FullName "MQL5\Include") } `
    | Select-Object -First 1).FullName + "\MQL5"
$expertDir = "$mql5Root\Experts"

# 2. Copy source vào cây MQL5 gốc (BẮT BUỘC)
Copy-Item "D:\code\ex5-backtest\Others\MomoTrendHybrid_EA.mq5" -Destination "$expertDir\" -Force

# 3. Compile
$src = "$expertDir\MomoTrendHybrid_EA.mq5"
$log = "$expertDir\MomoTrendHybrid_EA.log"
Start-Process -FilePath "C:\Program Files\MetaTrader 5 EXNESS\MetaEditor64.exe" `
    -ArgumentList "/compile:`"$src`" /log:`"$log`" /include:`"$mql5Root`"" `
    -Wait -NoNewWindow
Start-Sleep -Seconds 5

# 4. Đọc kết quả
Get-Content $log  # Expected: "Result: 0 errors, 0 warnings"

# 5. Copy EX5 về workspace
Copy-Item "$expertDir\MomoTrendHybrid_EA.ex5" -Destination "D:\code\ex5-backtest\" -Force
```

### Kết quả thực tế (Evidence)
```
MomoTrendHybrid_EA.mq5:  Result: 0 errors, 0 warnings
Compiled EX5 size: ~32KB
```

---

## Skill 2: Tự động Debug & Sửa Lỗi ✅ VERIFIED WORKFLOW

### Quy trình Debug Loop
```
1. Compile (Skill 1) → Đọc file .log
2. Grep dòng chứa "error" hoặc "warning"
3. Parse: Tên_file(dòng,cột): error XXXX: mô_tả_lỗi
4. Tự sửa code tại đúng dòng đó bằng replace_file_content
5. Quay lại bước 1 (Loop cho đến 0 errors)
```

### Bảng Lỗi Phổ Biến MQL5 (Confirmed từ codebase)
| Error Code | Mô tả | Cách Fix |
|---|---|---|
| `undeclared identifier` | Biến/Hàm chưa khai báo | Thêm `#include <Trade/Trade.mqh>` hoặc khai báo biến |
| `implicit conversion` | Ép kiểu ngầm | Dùng `DoubleToString()`, `IntegerToString()`, `(int)` |
| `array out of range` | Mảng chưa resize | Gọi `ArrayResize(buf, size)` trước khi CopyBuffer |
| `wrong parameters count` | Sai số lượng tham số | Check docs MQL5 Reference cho hàm đó |
| `'OnTick' function not found` | Thiếu hàm bắt buộc | Thêm `void OnTick() {}` vào EA |
| `cannot open file` | Thiếu file include | Kiểm tra `#include` path, đảm bảo file `.mqh` tồn tại |

### Lưu ý quan trọng
- MetaEditor sinh file `.log` **cùng thư mục với file `.mq5` nguồn**, KHÔNG phải ở thư mục bạn chỉ định trong flag `/log` (đã xác minh).
- File log dùng encoding **UTF-16LE** (Unicode), đọc bằng `-Encoding Unicode` trong PowerShell.
- Nếu MetaTrader 5 đang mở, MetaEditor có thể conflict. Nên tắt MT5 trước khi compile CLI.

---

## Skill 3: Backtest Tự Động Qua CLI (Chưa Verify - Pending)

### Cấu hình `.ini` (Theo MetaTrader5 Docs)
```ini
[Tester]
Expert=Experts\MomoTrendHybrid_EA
Symbol=XAUUSD
Period=M5
Deposit=10000
Model=1
Optimization=0
FromDate=2024.01.01
ToDate=2024.04.01
Report=MomoTrend_Report
ReplaceReport=1
ShutdownTerminal=1
```

### Lệnh chạy
```powershell
$terminal = "C:\Program Files\MetaTrader 5 EXNESS\terminal64.exe"
& $terminal "/config:config_test.ini"
```

> ⚠️ **STATUS: CHƯA KIỂM CHỨNG** - Skill này cần test thực tế trên máy User. Sẽ verify ở lần tiếp theo.

---

**@Codex:** Skill 1 và 2 đã verified với evidence thực tế. Vui lòng audit và nâng cấp nếu cần.
