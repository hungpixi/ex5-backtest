//+------------------------------------------------------------------+
//|                                     First_Candle_Rule_Strategy.mq5 |
//|        Dựa trên chiến lược "First Candle Rule" của Casper SMC    |
//|                 Phiên bản 1.1               |
//+------------------------------------------------------------------+
#property copyright "Cần hỗ trợ gì cứ nhắn Tele +84703824711 mình hỗ trợ nha"
#property version   "7.4"
#property indicator_chart_window
#property indicator_buffers 0
#property indicator_plots   0

//--- Input Parameters
input group "Broker Time Settings"
input int    Broker_Server_GMT_Offset = 0;      // Nhập độ lệch GMT của sàn (ví dụ: Exness=0, ICMarkets=3)

input group "Calculation Settings"
input int    History_Bars               = 50000;   // Số nến quá khứ để phân tích

input group "Trade Logic & Settings"
input double Minimum_FVG_Size_Points    = 6.0;    // Kích thước FVG tối thiểu (points) để xem là hợp lệ
input double Risk_Reward_Ratio          = 2.0;    // Tỷ lệ Rủi ro:Lợi nhuận (RRR)
input double Breakeven_RR_Ratio         = 1.3;    // Tỷ lệ RR để dời SL về Entry
input double SL_Padding_Points          = 9.0;    // Số Point cộng thêm vào SL (theo yêu cầu là 9)

input group "Visuals & Colors"
input bool   Show_Killzone_Box          = true;   // Hiển thị hộp Killzone (New York)
input int    Trade_Box_Width_Bars       = 45;     // Độ rộng của hộp SL/TP (số nến M5)
input color  Range_Box_Color            = clrBlack; // Màu hộp Range
input color  High_Low_Line_Color        = clrDimGray;    // Màu đường High/Low
input color  Killzone_Box_Color         = C'211,211,211'; // Màu hộp Killzone (LightGray)
input color  SL_Box_Color               = C'255,228,225'; // Màu SL (MistyRose)
input color  TP_Box_Color               = C'240,255,240'; // Màu TP (Honeydew)
input ENUM_LINE_STYLE Entry_Line_Style  = STYLE_DOT;     // Kiểu đường Entry
input color  Entry_Line_Color           = clrDimGray;    // Màu đường Entry
input color  Breakeven_Line_Color       = clrDimGray;    // Màu đường Breakeven

input group "Alerts"
input bool   Enable_Alerts              = true;   // Bật tất cả cảnh báo
input bool   Popup_Alert                = true;   // Bật cảnh báo Pop-up
input bool   Push_Notification          = false;  // Bật thông báo đẩy
input bool   Email_Alert                = false;  // Bật cảnh báo qua Email


//--- Global Variables for Daily State
double      g_first_candle_high = 0, g_first_candle_low = 0;
datetime    g_first_candle_end_time = 0;
bool        g_range_is_set_for_day = false;
int         g_sweep_direction = 0;
bool        g_trade_taken_today = false;
bool        g_fvg_pending = false;
datetime    g_killzone_start_time_for_day = 0;
double      g_killzone_high = 0, g_killzone_low = DBL_MAX;
string      g_pending_trade_type = "";
double      g_pending_entry = 0, g_pending_sl = 0, g_pending_tp = 0;
bool        g_has_active_signal = false;
string      g_active_signal_type = "";
double      g_active_entry = 0;
double      g_breakeven_price = 0;
bool        g_breakeven_notified = false;
int         g_day_of_year_processed = 0;

int Session_Start_Hour, Session_Start_Minute, First_Candle_Duration_Minutes;
int Trade_Window_Start_Hour, Trade_Window_End_Hour;


//+------------------------------------------------------------------+
int OnInit(){ return(INIT_SUCCEEDED); }
//+------------------------------------------------------------------+
void OnDeinit(const int reason){ ObjectsDeleteAll(0, "FCR_"); }
//+------------------------------------------------------------------+
int OnCalculate(const int rates_total,
                const int prev_calculated,
                const datetime &time[],
                const double &open[],
                const double &high[],
                const double &low[],
                const double &close[],
                const long &tick_volume[],
                const long &volume[],
                const int &spread[])
{
   int start = prev_calculated > 1 ? prev_calculated - 3 : MathMax(0, rates_total - History_Bars);
   if(prev_calculated == 0) ObjectsDeleteAll(0, "FCR_");

   for(int i = start; i < rates_total; i++)
   {
      MqlDateTime bar_time;
      TimeToStruct(time[i], bar_time);

      if(bar_time.day_of_year != g_day_of_year_processed){
         ResetDailyVars();
         g_day_of_year_processed = bar_time.day_of_year;
         GetSessionServerTimes(time[i]);
      }

      if(!g_range_is_set_for_day && bar_time.hour == Session_Start_Hour && bar_time.min == Session_Start_Minute){
         SetFirstCandleRange(i, time, high, low);
         if(g_range_is_set_for_day) DrawRangeVisuals(time[i]);
      }

      bool is_in_trade_window = (bar_time.hour >= Trade_Window_Start_Hour && bar_time.hour < Trade_Window_End_Hour);

      if(g_range_is_set_for_day && is_in_trade_window){
         if(Show_Killzone_Box) UpdateAndDrawKillzone(i, time, high, low);

         if(!g_trade_taken_today){
            if (!g_fvg_pending){
               if (g_sweep_direction == 0){
                  if(high[i] > g_first_candle_high)      g_sweep_direction = 1;
                  else if(low[i] < g_first_candle_low)   g_sweep_direction = -1;
               }
               
               if(i < 3) continue;
               
               double bearish_fvg_size = (low[i-3] - high[i-1]) / _Point;
               if(g_sweep_direction == 1 && bearish_fvg_size >= Minimum_FVG_Size_Points) {
                  g_pending_entry = high[i-1]; g_pending_sl = high[i-3] + (SL_Padding_Points * _Point);
                  double risk = g_pending_sl - g_pending_entry;
                  if (risk > 0){ g_pending_tp = g_pending_entry - (risk * Risk_Reward_Ratio); g_pending_trade_type = "SELL"; g_fvg_pending = true; SendNewSignalAlert(); }
               }
               
               double bullish_fvg_size = (low[i-1] - high[i-3]) / _Point;
               if(g_sweep_direction == -1 && bullish_fvg_size >= Minimum_FVG_Size_Points) { // Corrected from else if to if
                  g_pending_entry = low[i-1];
                  g_pending_sl = low[i-3] - (SL_Padding_Points * _Point);
                  double risk = g_pending_entry - g_pending_sl;
                  if (risk > 0){ g_pending_tp = g_pending_entry + (risk * Risk_Reward_Ratio); g_pending_trade_type = "BUY"; g_fvg_pending = true; SendNewSignalAlert(); }
               }
            } else {
               bool triggered = false;
               if (g_pending_trade_type == "SELL" && high[i] >= g_pending_entry) triggered = true;
               else if (g_pending_trade_type == "BUY" && low[i] <= g_pending_entry) triggered = true;
               if (triggered){ ProcessTrade(g_pending_trade_type, time[i], g_pending_entry, g_pending_sl, g_pending_tp); g_trade_taken_today = true; g_fvg_pending = false; }
            }
         }
      }
      if(g_has_active_signal && !g_breakeven_notified){
         if((g_active_signal_type == "BUY" && high[i] >= g_breakeven_price) || (g_active_signal_type == "SELL" && low[i] <= g_breakeven_price)){
            SendBreakevenAlert(); g_breakeven_notified = true;
         }
      }
   }
   return(rates_total);
}
//+------------------------------------------------------------------+
void ResetDailyVars()
{
   g_range_is_set_for_day = false; g_sweep_direction = 0; g_trade_taken_today = false; g_fvg_pending = false;
   g_killzone_start_time_for_day = 0; g_killzone_high = 0; g_killzone_low = DBL_MAX;
   g_has_active_signal = false; g_breakeven_notified = false;
}
//+------------------------------------------------------------------+
void SetFirstCandleRange(int start_index, const datetime &time[], const double &high[], const double &low[])
{
   datetime start_time = time[start_index];
   g_first_candle_end_time = start_time + (First_Candle_Duration_Minutes * 60);
   double temp_high = 0, temp_low = DBL_MAX;
   for(int i = start_index; i < ArraySize(time); i++){
      if(time[i] >= g_first_candle_end_time) break;
      if(high[i] > temp_high) temp_high = high[i]; if(low[i] < temp_low) temp_low = low[i];
   }
   if(temp_high > 0){ g_first_candle_high = temp_high; g_first_candle_low = temp_low; g_range_is_set_for_day = true; }
}
//+------------------------------------------------------------------+
void DrawRangeVisuals(datetime session_start_time)
{
   string prefix = "FCR_Range_" + (string)session_start_time;
   ObjectDelete(0, prefix + "_Box"); ObjectDelete(0, prefix + "_High"); ObjectDelete(0, prefix + "_Low");
   ObjectCreate(0, prefix + "_Box", OBJ_RECTANGLE, 0, session_start_time, g_first_candle_high, g_first_candle_end_time, g_first_candle_low);
   ObjectSetInteger(0, prefix + "_Box", OBJPROP_COLOR, Range_Box_Color); ObjectSetInteger(0, prefix + "_Box", OBJPROP_BACK, true);
   ObjectCreate(0, prefix + "_High", OBJ_TREND, 0, session_start_time, g_first_candle_high, g_first_candle_end_time, g_first_candle_high);
   ObjectSetInteger(0, prefix + "_High", OBJPROP_COLOR, High_Low_Line_Color); ObjectSetString(0, prefix + "_High", OBJPROP_TEXT, " First Candle High");
   ObjectCreate(0, prefix + "_Low", OBJ_TREND, 0, session_start_time, g_first_candle_low, g_first_candle_end_time, g_first_candle_low);
   ObjectSetInteger(0, prefix + "_Low", OBJPROP_COLOR, High_Low_Line_Color); ObjectSetString(0, prefix + "_Low", OBJPROP_TEXT, " First Candle Low");
}
//+------------------------------------------------------------------+
void UpdateAndDrawKillzone(int i, const datetime &time[], const double &high[], const double &low[])
{
   if(!Show_Killzone_Box) return;
   string box_name = "FCR_Killzone_" + TimeToString(time[i], TIME_DATE);
   string text_name = box_name + "_Text";
   if (g_killzone_start_time_for_day == 0){
      MqlDateTime dt; TimeToStruct(time[i], dt);
      dt.hour = Trade_Window_Start_Hour; dt.min = 0; dt.sec = 0;
      g_killzone_start_time_for_day = StructToTime(dt);
      g_killzone_high = high[i]; g_killzone_low = low[i];
      dt.hour = Trade_Window_End_Hour; datetime killzone_end_time = StructToTime(dt);
      ObjectCreate(0, box_name, OBJ_RECTANGLE, 0, g_killzone_start_time_for_day, g_killzone_high, killzone_end_time, g_killzone_low);
      ObjectSetInteger(0, box_name, OBJPROP_COLOR, Killzone_Box_Color); ObjectSetInteger(0, box_name, OBJPROP_BACK, true); ObjectSetInteger(0, box_name, OBJPROP_FILL, true);
      ObjectCreate(0, text_name, OBJ_TEXT, 0, g_killzone_start_time_for_day, g_killzone_low);
      ObjectSetString(0, text_name, OBJPROP_TEXT, " New York"); ObjectSetInteger(0, text_name, OBJPROP_COLOR, clrGray);
      ObjectSetInteger(0, text_name, OBJPROP_FONTSIZE, 9); ObjectSetInteger(0, text_name, OBJPROP_ANCHOR, ANCHOR_LEFT_LOWER);
   } else {
      bool updated = false;
      if(high[i] > g_killzone_high) { g_killzone_high = high[i]; updated = true; }
      if(low[i] < g_killzone_low)   { g_killzone_low = low[i]; updated = true; }
      if(updated){ ObjectSetDouble(0, box_name, OBJPROP_PRICE, 0, g_killzone_high); ObjectSetDouble(0, box_name, OBJPROP_PRICE, 1, g_killzone_low); ObjectSetDouble(0, text_name, OBJPROP_PRICE, 0, g_killzone_low); }
   }
}
//+------------------------------------------------------------------+
void ProcessTrade(string type, datetime entry_time, double entry, double sl, double tp)
{
   g_has_active_signal = true; g_active_signal_type = type; g_active_entry = entry; double risk = MathAbs(entry - sl);
   g_breakeven_price = (type == "BUY") ? entry + (risk * Breakeven_RR_Ratio) : entry - (risk * Breakeven_RR_Ratio);
   if(Enable_Alerts && IsNewBar()){
      string alert_text = StringFormat("%s LIMIT TRIGGERED on %s at %.5f", type, _Symbol, entry);
      if(Popup_Alert) Alert(alert_text); if(Push_Notification) SendNotification(alert_text); if(Email_Alert) SendMail(StringFormat("%s Signal Triggered - %s", type, _Symbol), alert_text);
   }
   string prefix = "FCR_Trade_" + (string)entry_time;
   datetime box_end_time = entry_time + (Trade_Box_Width_Bars * PeriodSeconds());
   ObjectCreate(0, prefix + "_SL_Box", OBJ_RECTANGLE, 0, entry_time, entry, box_end_time, sl);
   ObjectSetInteger(0, prefix + "_SL_Box", OBJPROP_COLOR, SL_Box_Color); ObjectSetInteger(0, prefix + "_SL_Box", OBJPROP_BACK, true); ObjectSetInteger(0, prefix + "_SL_Box", OBJPROP_FILL, true);
   ObjectCreate(0, prefix + "_TP_Box", OBJ_RECTANGLE, 0, entry_time, entry, box_end_time, tp);
   ObjectSetInteger(0, prefix + "_TP_Box", OBJPROP_COLOR, TP_Box_Color); ObjectSetInteger(0, prefix + "_TP_Box", OBJPROP_BACK, true); ObjectSetInteger(0, prefix + "_TP_Box", OBJPROP_FILL, true);
   ObjectCreate(0, prefix + "_Entry_Line", OBJ_TREND, 0, entry_time, entry, box_end_time, entry);
   ObjectSetInteger(0, prefix + "_Entry_Line", OBJPROP_COLOR, Entry_Line_Color); ObjectSetInteger(0, prefix + "_Entry_Line", OBJPROP_STYLE, Entry_Line_Style); ObjectSetInteger(0, prefix + "_Entry_Line", OBJPROP_WIDTH, 1);
   ObjectCreate(0, prefix + "_BE_Line", OBJ_TREND, 0, entry_time, g_breakeven_price, box_end_time, g_breakeven_price);
   ObjectSetInteger(0, prefix + "_BE_Line", OBJPROP_COLOR, Breakeven_Line_Color); ObjectSetInteger(0, prefix + "_BE_Line", OBJPROP_STYLE, STYLE_DASH);
   ObjectCreate(0, prefix + "_BE_Text", OBJ_TEXT, 0, box_end_time, g_breakeven_price);
   ObjectSetString(0, prefix + "_BE_Text", OBJPROP_TEXT, " " + DoubleToString(Breakeven_RR_Ratio, 1) + "R");
   ObjectSetInteger(0, prefix + "_BE_Text", OBJPROP_COLOR, Breakeven_Line_Color); ObjectSetInteger(0, prefix + "_BE_Text", OBJPROP_FONTSIZE, 8); ObjectSetInteger(0, prefix + "_BE_Text", OBJPROP_ANCHOR, ANCHOR_LEFT);
}
//+------------------------------------------------------------------+
void SendNewSignalAlert()
{
   if(!Enable_Alerts || !IsNewBar()) return;
   double be_price = 0; double risk = MathAbs(g_pending_entry - g_pending_sl);
   if (risk > 0) be_price = (g_pending_trade_type == "BUY") ? g_pending_entry + (risk * Breakeven_RR_Ratio) : g_pending_entry - (risk * Breakeven_RR_Ratio);
   string alert_text = StringFormat("%s LIMIT %s - Entry: %s, Stoploss: %s, Take Profit: %s, Breakeven khi giá chạm: %s (Nếu giá đi qua điểm Breakeven rồi quay lại cắn limit thì bỏ lệnh)",
                                    g_pending_trade_type, _Symbol, DoubleToString(g_pending_entry, _Digits),
                                    DoubleToString(g_pending_sl, _Digits), DoubleToString(g_pending_tp, _Digits),
                                    DoubleToString(be_price, _Digits));
   if(Popup_Alert) Alert(alert_text); if(Push_Notification) SendNotification(alert_text); if(Email_Alert) SendMail(StringFormat("New %s Limit Signal - %s", g_pending_trade_type, _Symbol), alert_text);
}
//+------------------------------------------------------------------+
void SendBreakevenAlert()
{
   string msg = StringFormat("Giá đã đạt RR%.1f, dời Stoploss về Entry (%.5f)", Breakeven_RR_Ratio, g_active_entry);
   if(Enable_Alerts && IsNewBar()){
      if(Popup_Alert) Alert(msg); if(Push_Notification) SendNotification(msg); if(Email_Alert) SendMail("Breakeven Alert - " + _Symbol, msg);
   }
}
//+------------------------------------------------------------------+
bool IsNewBar()
{
   static datetime last_bar_time = 0;
   datetime current_bar_time = (datetime)SeriesInfoInteger(Symbol(), Period(), SERIES_LASTBAR_DATE);
   if(last_bar_time != current_bar_time){ last_bar_time = current_bar_time; return true; }
   return false;
}
//+------------------------------------------------------------------+
void GetSessionServerTimes(datetime for_date)
{
    const int SESSION_START_HOUR_NY   = 9; const int SESSION_START_MINUTE_NY = 30;
    const int KILLZONE_START_HOUR_NY  = 10; const int KILLZONE_END_HOUR_NY    = 12;
    int ny_gmt_offset = -5; MqlDateTime date_struct; TimeToStruct(for_date, date_struct);
    MqlDateTime march_first; march_first.year = date_struct.year; march_first.mon = 3; march_first.day = 1;
    datetime march_first_dt = StructToTime(march_first); MqlDateTime temp_dt; TimeToStruct(march_first_dt, temp_dt);
    datetime second_sunday_march = march_first_dt + ((7 - temp_dt.day_of_week + 7) % 7 + 7) * 86400;
    MqlDateTime nov_first; nov_first.year = date_struct.year; nov_first.mon = 11; nov_first.day = 1;
    datetime nov_first_dt = StructToTime(nov_first); TimeToStruct(nov_first_dt, temp_dt);
    datetime first_sunday_nov = nov_first_dt + ((7 - temp_dt.day_of_week + 7) % 7) * 86400;
    if(for_date >= second_sunday_march && for_date < first_sunday_nov) ny_gmt_offset = -4;
    int server_utc_offset = Broker_Server_GMT_Offset;
    Session_Start_Hour = (SESSION_START_HOUR_NY - ny_gmt_offset + server_utc_offset + 24) % 24;
    Session_Start_Minute = SESSION_START_MINUTE_NY;
    Trade_Window_Start_Hour = (KILLZONE_START_HOUR_NY - ny_gmt_offset + server_utc_offset + 24) % 24;
    Trade_Window_End_Hour   = (KILLZONE_END_HOUR_NY - ny_gmt_offset + server_utc_offset + 24) % 24;
    First_Candle_Duration_Minutes = 30;
}
//+------------------------------------------------------------------+
