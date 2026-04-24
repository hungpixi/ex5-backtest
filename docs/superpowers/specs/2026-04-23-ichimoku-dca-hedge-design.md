# Ichimoku DCA Hedge Design

**Date:** 2026-04-23

**Goal**

Build a separate EA for `ex5-backtest` that targets `XAUUSD` on `M5` and `M15` using `Ichimoku breakout + DCA + smart hedge`, then rank results against strict operator targets instead of the repo's generic filters.

**Success Criteria**

- Backtest period is fixed to `2026-01-01` through `2026-04-22`
- Primary evaluation targets are:
  - `Profit Factor >= 2.0`
  - `Max Drawdown < 20%`
  - average `>= 10 trades/day`
- Output artifacts must be easy to inspect:
  - MT5 report in `reports/`
  - parsed row in `results/all_results.csv`
  - ranked output in `results/ranked_results.csv`
- The new work must not overwrite or depend on the existing CCBSN source tree

**Non-Goals**

- Do not retrofit CCBSN into a directly compilable bot
- Do not replace the existing backtest orchestration
- Do not claim "24/7" autonomy yet; first make one measurable loop produce valid artifacts

**References**

- CCBSN orchestration ideas: `D:\code\ccbsn\CCBSN_EA.mq5`
- Existing backtest entrypoint: `D:\code\ex5-backtest\backtest_runner.ps1`
- Existing ranking script: `D:\code\ex5-backtest\rank_results.ps1`
- Baseline parameter rhythm: `C:\Users\ppnh1\Downloads\2-2-test.set`

**Architecture**

The implementation will introduce one new EA source file under `EAs/` and keep it self-contained so it can compile inside the current `backtest_runner.ps1` flow. Entry logic will be native Ichimoku breakout logic rather than borrowed from CCBSN. Basket and risk behavior will borrow the useful ideas from CCBSN: staggered averaging, chain-level basket exits, and stress management.

The backtest pipeline will be extended, not replaced. The ranker will be updated to support operator-grade thresholds for this lane, including a trades-per-day constraint derived from the test period. This keeps the operator loop observable and easy to automate later.

**EA Design**

**1. Entry Logic**

- Use closed-candle confirmation only
- Buy when:
  - close breaks above cloud top with a configurable buffer
  - `Tenkan > Kijun`
  - `Chikou` confirms bullish structure
- Sell is the inverse
- Entries are blocked when spread is above threshold

**2. DCA Layer**

- DCA is enabled only after a first entry exists
- Additional layers open only in the same basket direction
- Initial spacing and rhythm will use the `2-2` set as a starting reference
- Lot growth is configurable and intentionally softer than an unrestricted martingale
- A hard cap on total layers and total lots prevents runaway exposure

**3. Smart Hedge Layer**

- Hedge does not open on the first sign of loss
- Hedge activates only when basket stress crosses defined thresholds
- Hedge size is a fraction of the basket exposure, not a full mirror by default
- Hedge unwind logic closes or reduces hedge as the main basket recovers
- DCA can pause while hedge is active

**4. Anti-Blowup Controls**

- Max spread
- Max layers
- Max total lots
- Max floating drawdown percent
- Optional cooldown after closing a basket
- Pause new entries while a stressed basket is unresolved

**5. Exit Logic**

- Basket-level take profit based on weighted average entry
- Optional emergency equity or drawdown stop
- Partial hedge unwind before full basket release when recovery occurs

**Backtest and Ranking Changes**

- Add support for operator thresholds:
  - `MinProfitFactor`
  - `MaxDrawdownPct`
  - `MinTradesPerDay`
  - `TestDays`
- Derived minimum trade count for this lane:
  - test window `2026-01-01` to `2026-04-22`
  - 112 days
  - minimum total trades = `1120`
- Ranking should reject configurations that fail any hard threshold before scoring

**Assumptions**

- MT5 terminal path and current broker data already work with the existing pipeline
- `XAUUSD` history for the requested period is available in the installed terminal
- The user wants a new experimental EA, not a drop-in production bot yet

**Risks**

- Ichimoku breakout plus frequent trading can under-trade unless filters are relaxed carefully
- DCA plus hedge can hide risk temporarily while degrading PF if exits are too slow
- MT5 report parsing may need small adjustments if the generated report layout differs by terminal build

**Operator Output**

The first usable loop for this project is:

1. Compile the new EA
2. Run backtests on `XAUUSD` for `M5` and `M15`
3. Parse reports into CSV
4. Rank only strategies that meet the hard thresholds

If this loop works, it becomes the foundation for later scheduled runs every 30 minutes.
