# 🤖 MT5 Auto-Backtest & Optimization Pipeline

> Terminal-native, fully automated backtesting and genetic optimization framework for MetaTrader 5 Expert Advisors. Zero GUI interaction required.

[![PowerShell](https://img.shields.io/badge/PowerShell-5.1+-blue?logo=powershell)](https://docs.microsoft.com/powershell/)
[![MetaTrader 5](https://img.shields.io/badge/MetaTrader-5-orange?logo=metatrader)](https://www.metatrader5.com/)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)

---

## 🎯 What Is This?

A **headless backtesting pipeline** that automates the entire MetaTrader 5 Strategy Tester workflow:

```
Compile → Configure → Backtest → Parse Report → Rank → Export CSV
```

Instead of manually clicking through MT5's GUI for each EA/symbol/timeframe combination, this pipeline runs everything from the terminal. One command can batch-test **70 EAs × N symbols × M timeframes** and rank them using a risk-adjusted scoring formula.

### Scoring Formula

Each EA configuration is scored using a composite risk-adjusted metric:

$$Score = RecoveryFactor \times \sqrt{TotalTrades} \times ProfitFactor$$

| Component | What It Measures | Why It Matters |
|---|---|---|
| **Recovery Factor** | Net Profit / Max Drawdown | Reward-to-risk efficiency — how much profit per unit of risk |
| **√(Total Trades)** | Statistical significance | Penalizes overfitting on small samples (e.g., 5 lucky trades) |
| **Profit Factor** | Gross Profit / Gross Loss | Edge consistency — how reliably the strategy extracts profit |

This formula balances **profitability**, **risk management**, and **statistical robustness** — the three pillars of quantitative strategy evaluation.

---

## 📂 Project Structure

```
ex5-backtest/
├── backtest_runner.ps1     # Main orchestrator (Compile → Test → Parse → Rank)
├── ini_generator.ps1       # Generates MT5 Strategy Tester .ini configs
├── report_parser.ps1       # Parses MT5 HTML reports → structured metrics
├── rank_results.ps1        # Ranks EAs by composite risk-adjusted score
├── batch_compile.ps1       # Batch compilation of all MQ5 files
├── EAs/                    # Expert Advisor source files (.mq5)
├── Indicators/             # Custom indicator source files
├── Others/                 # Experimental / DCA / multi-strategy EAs
├── Utilities/              # Helper EAs (auto-attach, position sizer, etc.)
├── configs/                # Generated .ini config files (gitignored)
├── reports/                # MT5 backtest HTML reports (gitignored)
└── results/                # Ranked CSV outputs (gitignored)
```

---

## 🚀 Quick Start

### Prerequisites
- **MetaTrader 5** installed and logged in (any broker)
- **PowerShell 5.1+** (Windows built-in)
- **MetaEditor64.exe** in MT5 installation directory

### 1. Single Backtest
```powershell
.\backtest_runner.ps1 -EAName "PhoenixDCAPro" -Symbol "XAUUSDc" -TF "M5"
```

### 2. Batch Test (All EAs × Multiple Configs)
```powershell
.\backtest_runner.ps1 -Mode Batch -Symbols "XAUUSDc,EURUSDc,GBPUSDc" -TFs "M5,M15,H1"
```

### 3. Genetic Optimization (Find Best Parameters)
```powershell
.\backtest_runner.ps1 -EAName "PhoenixDCAPro" -Symbol "XAUUSDc" -TF "M15" -Mode Optimize
```

### Parameters

| Param | Default | Description |
|---|---|---|
| `-EAName` | — | EA filename (without `.mq5`) |
| `-Symbol` | `XAUUSD` | Trading instrument (**use broker suffix**, e.g., `XAUUSDc` for Exness) |
| `-TF` | `M5` | Timeframe: `M1`, `M5`, `M15`, `M30`, `H1`, `H4`, `D1` |
| `-From` | `2024.01.01` | Backtest start date |
| `-To` | `2024.12.31` | Backtest end date |
| `-Deposit` | `10000` | Initial deposit (USD) |
| `-Mode` | `Single` | `Single` / `Batch` / `Optimize` |
| `-Model` | `OneMinOHLC` | Tick model: `EveryTick`, `OneMinOHLC`, `OpenOnly` |
| `-TimeoutMinutes` | `30` | Max time per test before kill |

---

## 🧬 Pipeline Architecture

```
┌─────────────┐    ┌──────────────┐    ┌─────────────┐    ┌──────────┐    ┌──────────┐
│   Compile   │───▶│  INI Config  │───▶│  MT5 Tester  │───▶│  Parser  │───▶│  Ranker  │
│ MetaEditor  │    │  Generator   │    │ terminal64   │    │ HTML→CSV │    │ Score+   │
│   CLI       │    │              │    │ /config:ini  │    │          │    │ Rank     │
└─────────────┘    └──────────────┘    └─────────────┘    └──────────┘    └──────────┘
       │                                      │                                │
       ▼                                      ▼                                ▼
   .mq5→.ex5                          ShutdownTerminal=1                 all_results.csv
   0 errors                           Auto-close on done                ranked_results.csv
```

### Zero-Trade Detection

The pipeline includes intelligent diagnostics when an EA produces zero trades:

1. **Reads Tester logs** (`[DataDir]\tester\logs\*.log`)
2. **Reads Agent logs** (`Agent-127.0.0.1-3000\logs\*.log`)
3. **Diagnoses root cause**: symbol mismatch, init failure, restrictive params
4. **Suggests fix**: different timeframe, param adjustment, or code review

---

## 📊 EA Library (70 Unique Strategies)

| Category | Count | Description |
|---|---|---|
| **EAs/** | 40+ | Production-grade Expert Advisors (DCA, Grid, Scalper, Trend) |
| **Indicators/** | 10+ | Custom technical indicators (Ichimoku variants, Volume) |
| **Others/** | 15+ | Experimental strategies (CCBSN, PropFirm, SemiAuto) |
| **Utilities/** | 5+ | Tools (AutoAttach, Position Sizer, Session Manager) |

---

## ⚠️ Known Gotchas

| Issue | Solution |
|---|---|
| Symbol not found | Use broker suffix: `XAUUSDc` (Exness), `XAUUSD.a` (ICMarkets) |
| MT5 already running | Pipeline auto-closes existing instance before launch |
| Report not found | Reports save to `AppData\MetaQuotes\Terminal\[ID]\`, not install dir |
| `-EA` parameter error | PowerShell alias conflict — use `-EAName` |
| Zero trades | Check tester logs — likely params too restrictive or wrong symbol |

---

## 🛠️ Technical Notes

### INI Config Format (Official MT5 Docs)
Based on [MetaTrader 5 Start Parameters](https://www.metatrader5.com/en/terminal/help/start_advanced/start):

```ini
[Tester]
Expert=EAName              ; Relative to MQL5\Experts\
Symbol=XAUUSDc
Period=M5
Model=1                    ; 0=EveryTick, 1=1minOHLC, 2=OpenOnly
Optimization=0             ; 0=Off, 1=Slow, 2=Genetic
ShutdownTerminal=1         ; Auto-close after test
Report=EAName_XAUUSDc_M5   ; Saved to terminal data dir
```

### Compile Command
```
MetaEditor64.exe /compile:"path\to\EA.mq5" /include:"MQL5\root" /log
```

---

## 📜 License

MIT License — free for personal and commercial use.

---

## 👤 Author

**Pham Phu Nguyen Hung** — Quantitative Trader & Automation Engineer  
🌐 [comarai.com](https://comarai.com) · Building terminal-native trading infrastructure

> *"The best trades are the ones you don't have to click."*
