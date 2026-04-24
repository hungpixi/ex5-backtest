//+------------------------------------------------------------------+
//|                                              TelegramSignalEA.mq5 |
//|                                                                  |
//|                                                                  |
//+------------------------------------------------------------------+
#property copyright "Copyright 2024, Antigravity Agent"
#property link      "https://www.mql5.com"
#property description "Telegram Signal Copier (Option B - Pure MQL5)"
#property version   "2.00"
#property strict

#include <Telegram.mqh>
#include <Trade\Trade.mqh>

//+------------------------------------------------------------------+
//| Input Parameters                                                 |
//+------------------------------------------------------------------+
input string   InpBotToken      = "YOUR_BOT_TOKEN_HERE"; // Telegram Bot Token
input long     InpChannelID     = -2163194197; // Authorized Channel ID (Ms. Hana)
input double   InpLotSize       = 0.03;        // Fixed Lot Size
input int      InpSlippage      = 10;          // Max Slippage (points)
input int      InpStopLoss      = 500;         // Default Stop Loss (points) if not in signal
input int      InpTakeProfit    = 1000;        // Default Take Profit (points) if not in signal
input int      InpUpdateInterval = 1;          // Update Interval (seconds)

//+------------------------------------------------------------------+
//| Global Variables                                                 |
//+------------------------------------------------------------------+
CTrade         g_trade;
CCustomBot*    g_bot = NULL;
long           g_last_processed_msg_id = 0;

//+------------------------------------------------------------------+
//| Custom Bot Class                                                 |
//+------------------------------------------------------------------+
class CTradingBot : public CCustomBot
{
public:
   virtual void ProcessMessages(void)
   {
      for(int i = 0; i < ChatsTotal(); i++)
      {
         CCustomChat* chat = m_chats.GetNodeAtIndex(i);
         if(!CheckPointer(chat)) continue;

         // Filter by Authorized Channel ID
         if(chat.m_new_one.chat_id != InpChannelID) 
         {
            // Optional: Print("Ignored message from unauthorized chat: ", chat.m_new_one.chat_id);
            continue;
         }

         // Check if message is new (simple check based on memory, 
         // ideally should save last ID to global var or file)
         if (chat.m_new_one.message_id <= g_last_processed_msg_id) continue;
         
         g_last_processed_msg_id = chat.m_new_one.message_id;

         string msg = chat.m_new_one.message_text;
         if (chat.m_new_one.is_channel_post) msg = chat.m_new_one.channel_post_text;
         
         Print("New Signal Received: ", msg);
         ParseAndExecute(msg);
      }
   }
   
   void ParseAndExecute(string msg)
   {
      // 1. Normalize
      string text = msg;
      StringToUpper(text);
      
      // 2. Detect Operation
      ENUM_ORDER_TYPE op_type = WRONG_VALUE;
      if (StringFind(text, "BUY") >= 0 || StringFind(text, "LONG") >= 0) op_type = ORDER_TYPE_BUY;
      else if (StringFind(text, "SELL") >= 0 || StringFind(text, "SHORT") >= 0) op_type = ORDER_TYPE_SELL;
      
      if (op_type == WRONG_VALUE)
      {
         Print("Could not detect BUY/SELL direction.");
         return;
      }

      // 3. Detect Symbol (Basic Check for Gold)
      string symbol = "XAUUSD"; // Default
      if (StringFind(text, "GOLD") >= 0 || StringFind(text, "XAU") >= 0) symbol = "XAUUSD";
      // Add more symbol mappings here if needed
      
      if (!SymbolSelect(symbol, true))
      {
         Print("Symbol ", symbol, " not found in Market Watch.");
         return;
      }

      // 4. Extract Price, SL, TP (Simple parsing)
      // Generic format assumption: "BUY XAUUSD 2600" or just "BUY NOW"
      // We will implement robust looking for numbers near keywords
      
      double price = 0;
      double sl = 0;
      double tp = 0;
      
      // Parse SL
      int sl_idx = StringFind(text, "SL");
      if (sl_idx == -1) sl_idx = StringFind(text, "STOP");
      if (sl_idx >= 0) sl = ExtractNumber(text, sl_idx);
      
      // Parse TP
      int tp_idx = StringFind(text, "TP");
      if (tp_idx == -1) tp_idx = StringFind(text, "TARGET");
      if (tp_idx >= 0) tp = ExtractNumber(text, tp_idx);
      
      // Execute
      ExecuteTrade(symbol, op_type, price, sl, tp);
   }

   double ExtractNumber(string text, int start_idx)
   {
      // Find first digit after start_idx
      int len = StringLen(text);
      int num_start = -1;
      int num_end = -1;
      
      for (int i = start_idx; i < len; i++)
      {
         ushort code = StringGetCharacter(text, i);
         if ((code >= '0' && code <= '9') || code == '.')
         {
            if (num_start == -1) num_start = i;
            num_end = i;
         }
         else if (num_start != -1)
         {
            break; // Valid number sequence ended
         }
      }
      
      if (num_start != -1)
      {
         string num_str = StringSubstr(text, num_start, num_end - num_start + 1);
         return StringToDouble(num_str);
      }
      
      return 0.0;
   }

   void ExecuteTrade(string symbol, ENUM_ORDER_TYPE type, double entry_price, double sl, double tp)
   {
      double tick_size = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_SIZE);
      double ask = SymbolInfoDouble(symbol, SYMBOL_ASK);
      double bid = SymbolInfoDouble(symbol, SYMBOL_BID);
      
      // Normalize SL/TP
      if (sl == 0) 
      {
         if (type == ORDER_TYPE_BUY) sl = bid - InpStopLoss * tick_size; // Rough estimation using point matches
         else sl = ask + InpStopLoss * tick_size;
      }
      
      if (tp == 0)
      {
         if (type == ORDER_TYPE_BUY) tp = ask + InpTakeProfit * tick_size;
         else tp = bid - InpTakeProfit * tick_size;
      }
      
      g_trade.SetDeviationInPoints(InpSlippage);
      
      bool res = false;
      if (type == ORDER_TYPE_BUY)
      {
         res = g_trade.Buy(InpLotSize, symbol, 0, sl, tp, "Telegram Signal");
      }
      else if (type == ORDER_TYPE_SELL)
      {
         res = g_trade.Sell(InpLotSize, symbol, 0, sl, tp, "Telegram Signal");
      }
      
      if (res) Print("Trade Executed Automatically! Ticket: ", g_trade.ResultOrder());
      else Print("Trade Execution Failed. Error: ", g_trade.ResultRetcodeDescription());
   }
};

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   if(!InitializeTelegramBot()) return INIT_FAILED;
   if(!EventSetTimer(InpUpdateInterval)) return INIT_FAILED;
   
   g_trade.SetExpertMagicNumber(123456);
   
   Print("--------------------------------------------------");
   Print("Telegram Signal Copier (Universal) Initialized");
   Print("Listening to Channel ID: ", InpChannelID);
   Print("--------------------------------------------------");
   
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   EventKillTimer();
   if(g_bot != NULL)
   {
      delete g_bot;
      g_bot = NULL;
   }
   Comment("");
}

//+------------------------------------------------------------------+
//| Timer function                                                   |
//+------------------------------------------------------------------+
void OnTimer()
{
   if(g_bot == NULL) return;
   
   int res = g_bot.GetUpdates();
   if(res == 0)
   {
      g_bot.ProcessMessages();
   }
   else
   {
      Print("GetUpdates Error: ", res);
   }
}

//+------------------------------------------------------------------+
//| Helper: Initialize Bot                                           |
//+------------------------------------------------------------------+
bool InitializeTelegramBot()
{
   if(InpBotToken == "")
   {
      Print("Error: Bot Token missing!");
      return false;
   }

   g_bot = new CTradingBot();
   if(CheckPointer(g_bot) == POINTER_INVALID) return false;

   if(g_bot.Token(InpBotToken) != 0)
   {
      Print("Invalid Bot Token");
      delete g_bot;
      return false;
   }

   if(g_bot.GetMe() != 0)
   {
      Print("Connection Failed. Check internet or Token.");
      delete g_bot;
      return false;
   }

   Print("Bot Connected: ", g_bot.Name());
   return true;
}

double OnTester()
{
   if(!MQLInfoInteger(MQL_TESTER)) return 0;

   double profit = TesterStatistics(STAT_PROFIT);
   double dd     = TesterStatistics(STAT_EQUITY_DD_RELATIVE);

   if(dd > 0.0001) return profit / dd;
   return profit;
}
