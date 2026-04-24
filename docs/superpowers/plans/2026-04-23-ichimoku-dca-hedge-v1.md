# Ichimoku DCA Hedge V1 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a separate XAUUSD-focused EA with Ichimoku breakout entry, DCA and smart hedge controls, then make the current backtest pipeline rank results against strict operator thresholds.

**Architecture:** Add one self-contained EA file under `EAs/` plus one seed `.set` file under `configs/` or `results/` for repeatable runs. Keep `backtest_runner.ps1` as the execution entrypoint and extend `rank_results.ps1` with lane-specific thresholds instead of inventing a new orchestration layer.

**Tech Stack:** MQL5, PowerShell, existing MT5 Strategy Tester pipeline

---

### File Map

**Create**

- `D:\code\ex5-backtest\EAs\IchiDCAHedgeXAU.mq5`
- `D:\code\ex5-backtest\configs\IchiDCAHedgeXAU_2-2_seed.set`

**Modify**

- `D:\code\ex5-backtest\rank_results.ps1`
- `D:\code\ex5-backtest\report_parser.ps1`
- `D:\code\ex5-backtest\backtest_runner.ps1`

### Task 1: Add the new EA source

**Files:**

- Create: `D:\code\ex5-backtest\EAs\IchiDCAHedgeXAU.mq5`

- [ ] Define inputs for Ichimoku, DCA, hedge, and anti-blowup limits
- [ ] Implement closed-candle Ichimoku breakout entry logic
- [ ] Implement same-direction basket tracking and weighted-average TP
- [ ] Implement DCA spacing and soft martingale multiplier
- [ ] Implement smart hedge trigger and unwind rules
- [ ] Implement `OnTester()` fitness output that penalizes large drawdown

### Task 2: Seed the baseline parameter file

**Files:**

- Create: `D:\code\ex5-backtest\configs\IchiDCAHedgeXAU_2-2_seed.set`

- [ ] Convert the useful `2-2` rhythm into a clean seed set for the new EA
- [ ] Keep hedge conservative by default
- [ ] Keep lot growth softer than the CCBSN-style aggressive profile

### Task 3: Tighten report parsing and ranking

**Files:**

- Modify: `D:\code\ex5-backtest\report_parser.ps1`
- Modify: `D:\code\ex5-backtest\rank_results.ps1`

- [ ] Ensure parser returns stable numeric fields used by ranking
- [ ] Add parameters for `MinTradesPerDay` and `TestDays`
- [ ] Reject rows that fail `PF`, `DD`, or derived minimum trades
- [ ] Keep ranking output compatible with existing CSV flow

### Task 4: Make the runner easier for this lane

**Files:**

- Modify: `D:\code\ex5-backtest\backtest_runner.ps1`

- [ ] Add optional ranking thresholds so the same entrypoint can be reused
- [ ] Preserve existing defaults for other EAs
- [ ] Make the XAU lane run explicit for `2026-01-01` to `2026-04-22`

### Task 5: Verify with real runs

**Files:**

- Test via existing entrypoint: `D:\code\ex5-backtest\backtest_runner.ps1`

- [ ] Compile `IchiDCAHedgeXAU`
- [ ] Run `XAUUSD M5`
- [ ] Run `XAUUSD M15`
- [ ] Confirm report files land in `reports/`
- [ ] Confirm parsed rows land in `results/all_results.csv`
- [ ] Confirm `results/ranked_results.csv` only keeps threshold-passing rows

### Task 6: Prepare for scheduled operator runs later

**Files:**

- No new files required in this step

- [ ] Document the exact command that later scheduler/timer should call
- [ ] Confirm output paths and health-check file are obvious from the run
