// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get usdt => 'USDT';

  @override
  String get exchangeRate => 'FX';

  @override
  String get gimchiPremiem => 'K-Premium';

  @override
  String chartTooltipBuyRecommend(String price, String premium) {
    return 'Buy target: $price ($premium%)';
  }

  @override
  String chartTooltipSellRecommend(String price, String premium) {
    return 'Sell target: $price ($premium%)';
  }

  @override
  String get xrpFundingRateTitle => 'XRP Funding (Y)';

  @override
  String fundingRateInterval(Object hours) {
    return '(${hours}h)';
  }

  @override
  String get fundingRateSourceBinance => 'Binance';

  @override
  String get fundingRateSourceBybit => 'Bybit';

  @override
  String get fundingRateLoading => 'Loading funding rate...';

  @override
  String get fundingRateFailed => 'Failed to load funding rate';

  @override
  String get cancel => 'Cancel';

  @override
  String get changeStrategy => 'Kimchi strategy settings';

  @override
  String get close => 'Close';

  @override
  String get failedToSaveAlarm => 'Failed to save alarm setting';

  @override
  String get failedToload => 'Failed to load';

  @override
  String get loadingFail => 'Loading failed';

  @override
  String get exchangeRateLoadFailed => 'Couldn\'t load the exchange rate.';

  @override
  String get serviceMaintenanceNotice => 'Currently under maintenance.';

  @override
  String get moveToSetting => 'Go to settings';

  @override
  String get needPermission => 'Permission required';

  @override
  String get permissionRequiredMessage =>
      'To receive notifications, you need to allow notification permissions in device settings.\nWould you like to go to settings?';

  @override
  String get no => 'No';

  @override
  String get yes => 'Yes';

  @override
  String get error => 'Error';

  @override
  String get dash => '-';

  @override
  String get kimchiStrategy => 'K-Premium Strategy';

  @override
  String get viewAllStrategyHistory => 'View History';

  @override
  String get kimchiStrategyHistory => 'K-Premium History';

  @override
  String get aiStrategyHistory => 'AI History';

  @override
  String get strategy => 'Strategy';

  @override
  String get noStrategyData => 'No strategy data available';

  @override
  String get seeAdsAndStrategy => 'Watch ad to view strategy';

  @override
  String get todayStrategyAfterAds => 'Watch Ad & View Strategy';

  @override
  String get todayStrategyDirect => 'View Strategy Now';

  @override
  String get aiReturn => 'AI ROI';

  @override
  String get gimchiReturn => 'K-Premium ROI';

  @override
  String get throwTestException => 'Throw Test Exception';

  @override
  String get throw_test_exception => 'Throw Test Exception';

  @override
  String get usdtSignal => 'USDT Signal';

  @override
  String get usdt_signal => 'USDT Signal';

  @override
  String get buyWin => 'Favorable time to buy';

  @override
  String get sellWin => 'Favorable time to sell';

  @override
  String get justSee => 'A wait-and-see period';

  @override
  String get aiStrategy => 'AI Strategy';

  @override
  String get gimchiStrategy => 'K-Premium Strategy';

  @override
  String get buy => 'Buy';

  @override
  String get sell => 'Sell';

  @override
  String get gain => 'Gain';

  @override
  String get runSimulation => 'Run simulation';

  @override
  String get seeStrategy => 'Strategy settings';

  @override
  String get aiTradingSimulation => 'AI Simulated Trade (₩1M)';

  @override
  String get gimchTradingSimulation => 'K-Premium AI Simulated Trade (₩1M)';

  @override
  String get finalKRW => 'Final KRW';

  @override
  String get tradingPerioid => 'Period';

  @override
  String get stackedFinalKRW => 'Final ₩';

  @override
  String get simulationMdd => 'MDD';

  @override
  String get simulationMddHelpTooltip => 'About MDD';

  @override
  String get simulationMddHelpBody =>
      'Maximum drawdown (MDD) is the largest peak-to-trough drop of the simulated book value, measured day by day over the period.\n\nCash days use your KRW balance; while holding USDT we mark to market using that day’s close. Fees follow your simulation settings, but slippage, taxes, and other real-world effects are not modeled, so this may differ from a live account’s MDD.';

  @override
  String get currencyWonSuffix => ' KRW';

  @override
  String get totalGain => 'Total Gain';

  @override
  String get annualAvgReturn => 'Annual avg. return';

  @override
  String get extimatedYearGain => 'Est. %/yr';

  @override
  String get annualYieldDescription =>
      'Estimated annual yield is the current trading performance converted to an annualized rate using compound interest.\n\nFor example, if you earned 5% over 6 months, this would be approximately 10.25% when annualized.';

  @override
  String get chartTrendAnalysis => 'Chart Trend Analysis';

  @override
  String get aiSell => 'AI Sell';

  @override
  String get kimchiPremiumSell => 'K-Premium Sell';

  @override
  String get aiBuy => 'AI Buy';

  @override
  String get kimchiPremiumBuy => 'K-Premium Buy';

  @override
  String get kimchiPremiumStopLoss => 'K-Premium Stop-Loss';

  @override
  String changeFromPreviousDay(Object change) {
    return 'D-1: $change%';
  }

  @override
  String get kimchiPremiumPercent => 'K-Premium (%)';

  @override
  String get resetChart => 'Reset Chart';

  @override
  String get backToPreviousChart => 'Previous Chart';

  @override
  String get zoomIn => 'Zoom In';

  @override
  String get zoomOut => 'Zoom Out';

  @override
  String get kimchiPremium => 'K-Premium';

  @override
  String get aiBuySell => 'AI Buy/Sell';

  @override
  String get kimchiPremiumBuySell => 'K-Premium Buy/Sell';

  @override
  String get kimchiPremiumBackground => 'K-Premium Background';

  @override
  String get kimchiPremiumBackgroundDescriptionTooltip => 'K-Premium Explained';

  @override
  String get whatIsKimchiPremiumBackground =>
      'What is the K-Premium Background?';

  @override
  String get kimchiPremiumBackgroundDescription =>
      'The background color of the chart changes depending on the K-Premium value. The higher the premium, the redder it becomes; the lower the premium, the bluer it becomes. This allows you to visually assess buy/sell timing based on the K-Premium. It helps you grasp the volatility at a glance.';

  @override
  String get confirm => 'Confirm';

  @override
  String get chatRoom => 'Chat Room';

  @override
  String get gimchBaseTrade => 'K-Premium Base Trade';

  @override
  String get aiBaseTrade => 'AI Base Trade';

  @override
  String get seeWithChart => 'Show Chart';

  @override
  String get buyBase => 'Buy Threshold (%)';

  @override
  String get sellBase => 'Sell Threshold (%)';

  @override
  String get sameAsAI => 'Use AI Schedule';

  @override
  String get kimchiStartDate => 'Start date';

  @override
  String get kimchiEndDate => 'End date';

  @override
  String get kimchiResetDateRange => 'Full period';

  @override
  String get failedToSaveSettings => 'Failed to save settings.';

  @override
  String get buyPrice => 'Buy Price';

  @override
  String get sellPrice => 'Sell Price';

  @override
  String get expectedGain => 'Expected Return';

  @override
  String get summary => 'Summary';

  @override
  String kimchiStrategyComment(double buyThreshold, double sellThreshold) {
    return 'Buy when the K-Premium is below $buyThreshold%, and sell when it is above $sellThreshold%.';
  }

  @override
  String get strategySummaryEmpty => 'No strategy summary available.';

  @override
  String kimchiStrategyDetailSettingsLine(String buyPct, String sellPct) {
    return 'Settings · buy ≤ $buyPct% · sell ≥ $sellPct% (adjusted premium)';
  }

  @override
  String kimchiStrategyDetailFxLine(String fx) {
    return 'USD/KRW · $fx';
  }

  @override
  String kimchiStrategyDetailDeltaLine(String deltaSigned) {
    return 'Bucket Δ · $deltaSigned pp';
  }

  @override
  String kimchiStrategyDetailAppliedLine(String buyApp, String sellApp) {
    return 'Price-line % (setting − Δ) · buy $buyApp% · sell $sellApp%';
  }

  @override
  String get kimchiStrategyDetailDeltaUnavailable =>
      '(USD/KRW not found for this bar; Δ and applied % omitted.)';

  @override
  String get kimchiStrategyDetailFootnote =>
      'These percentages match simulation: target KRW = USD/KRW × (1 + p/100). Values shown use the same logic as the app.';

  @override
  String get sellIfCurrentPrice => 'Sell if current price';

  @override
  String get onboardingTitle1 => 'The Hidden Price Difference of USDT';

  @override
  String get onboardingBody1 =>
      'While 1 USDT = 1 USD overseas, Korean exchanges show different prices due to exchange rates and \'K-Premium\'. Understanding this difference can help you profit.';

  @override
  String get onboardingImageDesc1 =>
      'Korean USDT Price = Exchange Rate + K-Premium';

  @override
  String get onboardingTitle2 => 'Profiting from K-Premium';

  @override
  String get onboardingBody2 =>
      'When USDT trades higher in Korea than abroad (K-Premium), selling can be profitable. Our app analyzes K-Premium and exchange rates in real-time to find the best buy/sell timing.';

  @override
  String get onboardingImageDesc2 =>
      'Buy Low → Sell When Premium is High → Profit';

  @override
  String get onboardingTitle3 => 'K-Premium Trade Timing Alerts';

  @override
  String get onboardingBody3 =>
      'Get buy and sell timing alerts based on the K-Premium strategy. View real-time charts at a glance and review historical returns.';

  @override
  String get onboardingImageDesc3 => 'K-Premium Strategy Alerts';

  @override
  String get onboardingTitle4 => 'Verified Returns with Past Data';

  @override
  String get onboardingBody4 =>
      'What if you started with ₩1,000,000? Simulate K-Premium strategy returns using actual past data.';

  @override
  String get onboardingImageDesc4 => 'K-Premium Simulated Returns';

  @override
  String get previous => 'Previous';

  @override
  String get start => 'Get Started';

  @override
  String get next => 'Next';

  @override
  String get selectReceiveAlert => 'Select alert to receive';

  @override
  String get selectReceiveAlertSubtitle =>
      'Choose the type of notification to receive';

  @override
  String get aIalert => 'AI Alert';

  @override
  String get aIalertDescription =>
      'Receive notifications for AI-analyzed trading strategies';

  @override
  String get gimpAlert => 'K-Premium Alert';

  @override
  String get gimpAlertDescription =>
      'Receive notifications for K-Premium based trading strategies';

  @override
  String get turnOffAlert => 'Turn off alert';

  @override
  String get unFilled => 'Unfilled';

  @override
  String get coinInfoSite => 'USDT & FX News';

  @override
  String get adClickInstruction => 'Click X to check buy/sell signals';

  @override
  String get removeAdsCta => 'Ad-Free View';

  @override
  String get removeAdsTitle => 'View Without Ads';

  @override
  String get removeAdsSubtitle =>
      'See the trading strategy with zero distractions.';

  @override
  String get removeAdsDescription =>
      'After payment, you can view trading strategies immediately without watching ads.';

  @override
  String get purchaseButton => 'Purchase';

  @override
  String get restoreButton => 'Restore Purchases';

  @override
  String get restoreSuccess => 'Success';

  @override
  String get restoreNoPurchases => 'No purchases to restore';

  @override
  String get adLoadingMessage => 'Loading ad. Please try again later.';

  @override
  String get privacyPolicy => 'Privacy Policy';

  @override
  String get termsOfService => 'Terms';

  @override
  String get nextBuyPoint => 'Next Buy Point';

  @override
  String get nextSellPoint => 'Next Sell Point';

  @override
  String get priceLabel => 'Price';

  @override
  String get basePremium => 'Base Premium';

  @override
  String get kimchiPremiumShort => 'K-Prem';

  @override
  String get tradeTimeline => 'Trade Timeline';

  @override
  String get scrollToTop => 'Back to top';

  @override
  String get performanceMetrics => 'Performance Metrics';

  @override
  String initialCapital(String amount) {
    return 'Initial capital: $amount';
  }

  @override
  String get editInitialCapitalTitle => 'Simulation starting capital';

  @override
  String get editInitialCapitalHint =>
      'Enter an amount between ₩10,000 and ₩1 billion.';

  @override
  String get initialCapitalInvalid => 'Please enter a valid number.';

  @override
  String get finalValue => 'Final Value';

  @override
  String get aiSimulatedTradeTitle => 'AI Simulated Trade';

  @override
  String get kimchiSimulatedTradeTitle => 'K-Premium Simulated Trade';

  @override
  String get kimchiSimulatedTradeHelpTooltip => 'About K-Premium simulation';

  @override
  String kimchiSimulatedTradeHelpBody(String priceBasis) {
    return 'K-Premium simulated trade applies your kimchi-premium buy/sell rules to historical chart data to estimate how an initial stake would have performed.\n\n※ The simulation uses $priceBasis. Intraday highs/lows and live USD/KRW or USDT moves are not modeled, so results can differ from real trading.';
  }

  @override
  String get kimchiSimulatedTradePriceBasisDaily =>
      'each daily candle’s close (that day’s closing price)';

  @override
  String get kimchiSimulatedTradePriceBasisHourly =>
      'each hourly candle’s close (that hour’s closing price)';

  @override
  String get shareSimulationButton => 'Share';

  @override
  String get simulationCompoundInterestTitle => 'Compound returns';

  @override
  String get simulationCompoundInterestHelpTooltip => 'About compound mode';

  @override
  String get simulationCompoundInterestHelpBody =>
      'When on, each buy uses the full balance after the previous sell. When off, each buy uses only the initial capital.';

  @override
  String get profitRate => 'Profit Rate';

  @override
  String get evaluationAmount => 'Evaluation Amount';

  @override
  String get fee => 'Fee';

  @override
  String upbitFeeApplied(double buyFee, double sellFee) {
    return 'Upbit fee applied (Buy $buyFee%, Sell $sellFee%)';
  }

  @override
  String feeWithAmount(String amount) {
    return 'Fee: ₩$amount';
  }

  @override
  String get chartGranularityDaily => 'By day';

  @override
  String get chartGranularityHourly => 'By hour';

  @override
  String get hourlyChartLoadFailed => 'Could not load hourly chart data.';

  @override
  String get hourlyGranularityIntroTitle => 'About hourly charts';

  @override
  String hourlyGranularityIntroBody(int maxDays) {
    return 'Hourly mode aligns Upbit USDT with USD/KRW by the hour for K-premium simulation. The history window is limited to about $maxDays days, but finer timestamps reduce the timing and averaging gaps you can get on daily candles alone. Trade-off: a shorter range for a closer, more precise read—use it when that matters to you.';
  }

  @override
  String get hourlyGranularityNewBadgeSemanticLabel =>
      'New: hourly chart guide available';

  @override
  String get kimchiFxTrendIntroTitle => 'FX MA trend filter';

  @override
  String get kimchiFxTrendIntroBody =>
      'Large FX moves can cause losses even when kimchi premium looks fine. An «FX MA trend filter & stop» was added to reduce FX risk.\n\nBelow your N-day USD/KRW moving average, buys are blocked and open holds are stopped out. Trade alerts use the same rule. You can turn it on or off in K-premium strategy settings.';

  @override
  String get kimchiFxTrendNewBadgeSemanticLabel => 'New: FX MA trend filter';

  @override
  String get kimchiFxBuyMaxLabel => 'Max buy FX (₩)';

  @override
  String get kimchiFxBuyMaxHint => 'e.g. 2,000';

  @override
  String get kimchiFxSellMinLabel => 'Min sell FX (₩)';

  @override
  String get kimchiFxSellMinHint => 'e.g. 0';

  @override
  String get kimchiFxRateLimitHelpTitle => 'About';

  @override
  String get kimchiFxRateLimitHelpTooltip => 'Show explanation';

  @override
  String get kimchiFxBuyMaxHelpBody =>
      'When the exchange rate is at or above this value, K-premium buys are skipped to help improve returns.';

  @override
  String get kimchiFxSellMinHelpBody =>
      'When the exchange rate is at or below this value, K-premium sells are skipped to help improve returns.';

  @override
  String get kimchiFxTrendFilterLabel => 'FX MA trend filter & stop';

  @override
  String get kimchiFxTrendFilterHelpBody =>
      'Uses an N-day USD/KRW SMA. Daily = N bars; hourly = N×24. Below the MA: skip buys and exit holds. Early bars before the MA is ready still allow buys. Chart overlay shows the configured N-day MA.';

  @override
  String get kimchiFxTrendLookbackLabel => 'Trend MA (days)';

  @override
  String get kimchiFxTrendLookbackHint => 'e.g. 50';

  @override
  String kimchiFxMaCheckboxLabel(int days) {
    return 'FX MA (${days}d)';
  }

  @override
  String kimchiFxMaDaysLabel(int days) {
    return 'FX ${days}d';
  }

  @override
  String get kimchiExitReasonTrendStop => 'FX stop-loss';

  @override
  String get kimchiBuyThresholdHelpBody =>
      'Kimchi premium (how much Korea’s USDT price sits above the USD/KRW rate) at or below this percent is treated as a buy signal. Lower values aim to buy when the premium is smaller; higher values allow buying sooner.';

  @override
  String get kimchiSellThresholdHelpBody =>
      'Premium at or above this percent is treated as a sell signal. Higher values wait for a larger premium before selling; lower values may sell on smaller premiums.';

  @override
  String get kimchiFxDeltaCorrectionLabel => 'Kimchi adjustment by FX';

  @override
  String get kimchiFxDeltaMethodSubtitleQuintiles => 'Range table';

  @override
  String get kimchiFxDeltaMethodSubtitleAffine => 'FX ratio formula';

  @override
  String get kimchiFxDeltaMethodSubtitleLoading => 'Loading…';

  @override
  String get kimchiFxDeltaCorrectionHelpBody =>
      'Uses `/api/kimchi-fx-delta` deltas (either USD/KRW quintile buckets or the `affine_fx_ratio` formula from JSON) added to raw premium before comparing to your buy/sell % thresholds (prem_adj ≈ raw + Δ). Applies to kimchi simulation, chart trade lines, and today’s kimchi commentary.';

  @override
  String get kimchiFxDeltaTuningDetail => 'Details';

  @override
  String get kimchiFxDeltaTuningTitle => 'Kimchi delta tuning';

  @override
  String get kimchiFxDeltaTuningMethod => 'Method';

  @override
  String get kimchiFxDeltaTuningMethodQuintiles =>
      'Buckets (equal_count_quintiles)';

  @override
  String get kimchiFxDeltaTuningMethodAffine => 'FX ratio (affine_fx_ratio)';

  @override
  String get kimchiFxDeltaTuningFxReference =>
      'fx_reference (baseline USD/KRW)';

  @override
  String get kimchiFxDeltaTuningKPerFxPercent => 'k_pp_per_fx_percent';

  @override
  String get kimchiFxDeltaTuningBiasPp => 'bias_pp';

  @override
  String get kimchiFxDeltaTuningHighFxOnset => 'High-FX boost onset (₩)';

  @override
  String get kimchiFxDeltaTuningHighFxOnsetHint => 'Empty = linear only';

  @override
  String get kimchiFxDeltaTuningKHiFx2 => 'k_hi (high-FX quadratic, pp/%²)';

  @override
  String get kimchiFxDeltaTuningKHiFx2Hint => '0 = no quadratic boost';

  @override
  String get kimchiFxDeltaTuningClampMin => 'clamp_min (empty = none)';

  @override
  String get kimchiFxDeltaTuningClampMax => 'clamp_max (empty = none)';

  @override
  String get kimchiFxDeltaTuningDeltaPp => 'Δ (pp)';

  @override
  String get kimchiFxDeltaTuningApply => 'Apply';

  @override
  String get kimchiFxDeltaTuningReset => 'Reset to server defaults';

  @override
  String get kimchiFxDeltaTuningNoPayload =>
      'Could not load server delta JSON. Check network and try again.';

  @override
  String get kimchiFxDeltaPayloadInvalid =>
      'Server delta JSON is invalid or incomplete.';

  @override
  String get kimchiFxDeltaLoadFailed => 'Could not load server delta settings.';

  @override
  String get kimchiFxDeltaTuningInvalidFields => 'Check your input values.';

  @override
  String get kimchiFxDeltaTuningSaved => 'Saved.';

  @override
  String get kimchiFxDeltaTuningSaveFailed => 'Save failed.';

  @override
  String get kimchiFxDeltaPreviewTitle =>
      'Correction curve preview (USD/KRW 1,300–1,600)';

  @override
  String kimchiFxDeltaPreviewFx(String fx) {
    return 'FX · $fx KRW';
  }

  @override
  String kimchiFxDeltaPreviewDelta(String delta) {
    return 'K-premium Δ · $delta pp';
  }
}
