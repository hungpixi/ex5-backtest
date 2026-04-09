//+------------------------------------------------------------------+
//|                                                  AutoAttach.mq5  |
//|   Utility script: open a chart and attempt to apply a template   |
//|   that already has Sender.mq5 attached.                          |
//|   If the template is missing, it simply opens the chart and logs |
//|   instructions to attach Sender manually once.                   |
//+------------------------------------------------------------------+
#property copyright "Antigravity AI"
#property link      "https://www.mql5.com"
#property version   "1.00"
#property script_show_inputs

input string TemplateName   = "SenderAuto.tpl"; // Template containing Sender EA
input string SymbolToOpen   = "EURUSD";
input ENUM_TIMEFRAMES Tf    = PERIOD_H1;

string SenderName = "Sender_v2"; // The compiled EA name expected on chart

// Check if any chart already has Sender EA attached
bool HasSenderAttached()
{
  long chart_id = ChartFirst();
  while(chart_id != -1)
  {
    string expertName = ChartGetString(chart_id, CHART_EXPERT_NAME);
    if(StringFind(StringToLower(expertName), "sender") >= 0)
      return true;
    chart_id = ChartNext(chart_id);
  }
  return false;
}

// Try apply template if exists
bool TryApplyTemplate(long chart_id)
{
  string tplPath = TerminalInfoString(TERMINAL_DATA_PATH) + "\\MQL5\\Profiles\\Templates\\" + TemplateName;
  if(FileIsExist(tplPath))
  {
    bool ok = ChartApplyTemplate(chart_id, TemplateName);
    if(ok)
      Print("AutoAttach: applied template ", TemplateName, " to chart ", chart_id);
    else
      Print("AutoAttach: failed to apply template ", TemplateName, " on chart ", chart_id, " error=", GetLastError());
    return ok;
  }
  Print("AutoAttach: template not found at ", tplPath, ". Please attach Sender.mq5 once and save template ", TemplateName);
  return false;
}

void OnStart()
{
  // If already attached somewhere, nothing to do
  if(HasSenderAttached())
  {
    Print("AutoAttach: Sender EA already attached on a chart. No action needed.");
    return;
  }

  // Open or reuse chart
  long chart_id = ChartFirst();
  if(chart_id == -1)
  {
    chart_id = ChartOpen(SymbolToOpen, Tf);
    if(chart_id == 0)
    {
      Print("AutoAttach: failed to open chart for ", SymbolToOpen, " error=", GetLastError());
      return;
    }
  }

  // Ensure timeframe
  ChartSetSymbolPeriod(chart_id, SymbolToOpen, Tf);

  // Attempt to apply template that should contain Sender EA
  bool applied = TryApplyTemplate(chart_id);

  if(!applied)
  {
    Print("AutoAttach: Please attach Sender.mq5 manually to this chart once, then save template '", TemplateName, "' for future auto-attach.");
  }
}
//+------------------------------------------------------------------+

