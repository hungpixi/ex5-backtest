# MetaTrader 5 (MQL5) Personal Library

Thư viện này chứa tổng cộng **~680+ tệp EX5 & MQ5** được rút trích và thu thập từ toàn bộ thư mục cá nhân (Downloads, Desktop, Documents, MetaQuotes Terminal) để làm nguồn tài nguyên Backtest và nghiên cứu code.

## 📂 Kiến trúc thư mục

- `📁 EAs/`: Thư mục ưu tiên cao nhất, chứa khoảng gần 300+ Expert Advisors (Bot giao dịch tự động). Đã phân chia bao gồm Hedge bot, Grid, Scalper, Trade Manager.
- `📁 Indicators/`: Chứa các chỉ báo kỹ thuật tùy chỉnh (VD: ATR, MACD advanced, Channel). Thường có tiền tố hoặc yếu tố tính toán trực tiếp lên Chart.
- `📁 Utilities/`: Các Scripts hỗ trợ thao tác nhanh (Chốt lời toàn bộ, dời SL, cài đặt Panel UI, v.v). Rất hữu hiệu để chạy một lần hoặc thao tác Dashboard.
- `📁 Others/`: Các file EX5 hoặc tệp có tên không tuân theo quy chuẩn đặt tên rõ ràng (Không có cụm từ "EA", "Indicator", "Close" trong tên) và không đính kèm mã nguồn để phân loại chính xác.

## 🧠 Sàng lọc Tệp trùng lặp
Trong quá trình clone vào thư viện lớn, mã MD5 Hash đã được áp dụng để tránh copy lại các file hoàn toàn giống nhau 100%. Các file trùng tên được nối thêm dãy GUID ngắn ở đuôi (VD: `Bot_12345.ex5`) để giữ lại các phiên bản versioning khác nhau.

## 🚀 Hướng Backtest và Đọc Code Cốt Lõi
Đối với các tệp đi kèm mã nguồn **`.mq5`**, bạn có thể lập tức mở MetaEditor 5 để học trực tiếp code bên trong:
- Tìm hàm `#property indicator_...` -> Là chỉ báo vẽ biểu đồ.
- Có hàm `OnTick()` -> Chắc chắn là Bot giao dịch tự động.
- Có hàm `OnStart()` -> Thường là Script chạy tay 1 lần (Ví dụ script CloseAll).

Bạn có thể nhờ AI trực tiếp chui vào thư mục `EAs/` và yêu cầu "Nghiên cứu giúp tệp `Ten_Con_Bot.mq5`" để AI phân tách lõi giao dịch của nó ra trước khi bạn ném `.ex5` vào môi trường MT5 Backtest thực tế!
