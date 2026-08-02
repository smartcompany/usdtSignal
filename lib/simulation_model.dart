import 'dart:math';
import 'kimchi_fx_delta.dart';
import 'utils.dart';
import 'simulation_page.dart';
import 'api_service.dart';

class SimulationModel {
  // 임계값 조정 민감도 계수 (필요시 손쉽게 조정 가능)
  static const double buyTrendCoefficient = 0.6; // 매수: 추세 반응 강도
  static const double buyMa5Coefficient = 0.3; // 매수: MA5 반응 강도
  static const double sellTrendCoefficient = 1.2; // 매도: 추세 반응 강도
  static const double sellMa5Coefficient = 0.5; // 매도: MA5 반응 강도
  // 특정 날짜부터 usdtMap 데이터를 조회하는 함수
  static List<MapEntry<DateTime, dynamic>> getEntriesFromDate(
    Map<DateTime, dynamic> usdtMap,
    DateTime? startDate,
  ) {
    if (startDate == null) {
      // startDate가 null인 경우 전체 데이터를 반환
      return usdtMap.entries.toList();
    }

    // 날짜 오름차순 정렬
    final sortedEntries =
        usdtMap.entries.toList()..sort((a, b) => a.key.compareTo(b.key));

    // 특정 날짜 이후의 데이터 필터링
    return sortedEntries
        .where((entry) => entry.key.compareTo(startDate) >= 0)
        .toList();
  }

  /// 일별 장부 평가금(현금 또는 보유 시 종가 기준 USDT 평가). `buyPrice <= 0`이면 현금만.
  static double _bookEquityKrw(
    DateTime date,
    Map<DateTime, USDTChartData> usdtMap,
    DateTime? buyDate,
    double buyPrice,
    double totalKRW,
  ) {
    if (buyDate == null || buyPrice <= 0) return totalKRW;
    final close = usdtMap[date]?.close ?? 0.0;
    return (totalKRW / buyPrice) * close;
  }

  static double _bookEquityKrwGimchi(
    DateTime date,
    Map<DateTime, USDTChartData> usdtMap,
    double? buyPrice,
    double totalKRW,
  ) {
    if (buyPrice == null || buyPrice <= 0) return totalKRW;
    final close = usdtMap[date]?.close ?? 0.0;
    return (totalKRW / buyPrice) * close;
  }

  /// 피크 대비 최대 낙폭(%). `equity`가 비어 있으면 0.
  static double maxDrawdownPercent(List<double> equitySeries) {
    if (equitySeries.isEmpty) return 0;
    var peak = equitySeries.first;
    var maxDd = 0.0;
    for (final e in equitySeries) {
      if (e > peak) peak = e;
      if (peak <= 0) continue;
      final dd = (peak - e) / peak;
      if (dd > maxDd) maxDd = dd;
    }
    if (maxDd.isNaN || maxDd.isInfinite) return 0;
    return maxDd * 100;
  }

  static (double, double) getKimchiThresholds() {
    return (
      SimulationCondition.instance.kimchiBuyThreshold,
      SimulationCondition.instance.kimchiSellThreshold,
    );
  }

  /// 시리즈 끝 구간의 SMA. 봉 부족이면 null.
  static double? fxSmaAtEnd(List<double> fxValuesEndingAtCurrent, int lookbackBars) {
    if (lookbackBars < 2 ||
        fxValuesEndingAtCurrent.length < lookbackBars) {
      return null;
    }
    final window = fxValuesEndingAtCurrent.sublist(
      fxValuesEndingAtCurrent.length - lookbackBars,
    );
    var sum = 0.0;
    for (final v in window) {
      if (v <= 0) return null;
      sum += v;
    }
    final sma = sum / lookbackBars;
    if (sma <= 0 || sma.isNaN) return null;
    return sma;
  }

  /// 현재 환율이 SMA보다 낮으면 true. 이평 계산 불가면 false.
  static bool fxBelowSma(List<double> fxValuesEndingAtCurrent, int lookbackBars) {
    final sma = fxSmaAtEnd(fxValuesEndingAtCurrent, lookbackBars);
    if (sma == null) return false;
    final current = fxValuesEndingAtCurrent.last;
    return current > 0 && current < sma;
  }

  static int _fxTrendLookbackBars({required bool hourly}) {
    final days = SimulationCondition.instance.kimchiFxTrendLookback;
    return fxMaBarsForDays(days, hourly: hourly);
  }

  /// 추세 필터 ON + 이평 아래이면 매수 차단.
  /// 이평을 아직 못 구하면(초기 구간) 차단하지 않음 → 매수 가능.
  static bool fxTrendBlocksBuyFromValues(
    List<double> fxValuesEndingAtCurrent, {
    required bool hourly,
  }) {
    if (!SimulationCondition.instance.kimchiFxTrendFilterEnabled) return false;
    final lookback = _fxTrendLookbackBars(hourly: hourly);
    return fxBelowSma(fxValuesEndingAtCurrent, lookback);
  }

  /// [fxPoints] 간격으로 일/시간봉 판별 후, 이평 아래이면 매수 차단.
  static bool fxTrendBlocksBuyFromRates(List<ChartData> exchangeRates) {
    if (exchangeRates.isEmpty) return false;
    if (!SimulationCondition.instance.kimchiFxTrendFilterEnabled) return false;
    final hourly = fxSeriesLooksHourly(exchangeRates);
    return fxTrendBlocksBuyFromValues(
      exchangeRates.map((e) => e.value).toList(),
      hourly: hourly,
    );
  }

  /// 보유 중 이평 하향 이탈 손절.
  static bool fxTrendShouldExitFromValues(
    List<double> fxValuesEndingAtCurrent, {
    required bool hourly,
  }) {
    if (!SimulationCondition.instance.kimchiFxTrendFilterEnabled) return false;
    final lookback = _fxTrendLookbackBars(hourly: hourly);
    return fxBelowSma(fxValuesEndingAtCurrent, lookback);
  }

  // 김치 시뮬레이션 결과 계산
  static List<SimulationResult> gimchiSimulateResults(
    List<ChartData> usdExchangeRates,
    List<StrategyMap> strategyList,
    Map<DateTime, USDTChartData> usdtMap, {
    double initialKRW = 1000000,
    double? buyFee,
    double? sellFee,
    bool? useCompoundInterest,
    List<double>? dailyEquityOut,
  }) {
    final compound =
        useCompoundInterest ?? SimulationCondition.instance.simulationCompoundInterest;
    List<SimulationResult> simResults = [];
    double totalKRW = initialKRW;
    SimulationResult? unselledResult;

    DateTime? sellDate;
    DateTime? buyDate;
    double? buyPrice;
    double? sellPrice;
    double? buyFx;

    // 날짜 오름차순 정렬
    final sortedDates = usdtMap.keys.toList()..sort();

    // 날짜 오름차순 정렬
    strategyList.sort((a, b) {
      final dateA = a['analysis_date'];
      final dateB = b['analysis_date'];
      if (dateA == null || dateB == null) return 0;
      return dateA.compareTo(dateB);
    });

    final kimchiStartDate = SimulationCondition.instance.kimchiStartDate;
    final kimchiEndDate = SimulationCondition.instance.kimchiEndDate;
    if (SimulationCondition.instance.kimchiFxDeltaCorrectionEnabled &&
        KimchiFxDeltaStore.instance.effectivePayload == null) {
      return simResults;
    }
    if (kimchiStartDate != null) {
      sortedDates.removeWhere(
        (date) =>
            date.isBefore(kimchiStartDate) &&
            !date.isSameDate(kimchiStartDate),
      );
    }
    if (kimchiEndDate != null) {
      sortedDates.removeWhere(
        (date) =>
            date.isAfter(kimchiEndDate) && !date.isSameDate(kimchiEndDate),
      );
    }

    final usdExchangeRatesMap = {
      for (var rate in usdExchangeRates) rate.time: rate.value,
    };

    final fxBuyMax = SimulationCondition.instance.kimchiFxBuyMax;
    final fxSellMin = SimulationCondition.instance.kimchiFxSellMin;
    final fxTrendExitEnabled =
        SimulationCondition.instance.kimchiFxTrendFilterEnabled;

    final fxSeriesAligned = <double>[];
    for (final date in sortedDates) {
      fxSeriesAligned.add(usdExchangeRatesMap[date] ?? 0.0);
    }
    final fxAsChartData = [
      for (var i = 0; i < sortedDates.length; i++)
        ChartData(sortedDates[i], fxSeriesAligned[i]),
    ];
    final fxHourly = fxSeriesLooksHourly(fxAsChartData);

    void clearPosition() {
      buyDate = null;
      buyPrice = null;
      buyFx = null;
      sellPrice = null;
      unselledResult = null;
    }

    void recordSell({
      required DateTime date,
      required double fillPrice,
      required KimchiExitReason exitReason,
      required double usdExchangeRate,
    }) {
      sellDate = date;
      sellPrice = fillPrice;
      double actualSellPrice = fillPrice;
      if (sellFee != null && sellFee > 0) {
        actualSellPrice = actualSellPrice * (1 - sellFee / 100);
      }

      final usdtAmount = totalKRW / buyPrice!;
      final finalKRW = usdtAmount * actualSellPrice;
      final profit = finalKRW - totalKRW;
      final profitRate = profit / totalKRW * 100;

      simResults.add(
        SimulationResult(
          analysisDate: date,
          buyDate: buyDate,
          buyPrice: buyPrice!,
          sellDate: sellDate,
          sellPrice: sellPrice,
          profit: profit,
          profitRate: profitRate,
          finalKRW: finalKRW,
          finalUSDT: null,
          usdExchangeRateAtBuy: buyFx ?? usdExchangeRatesMap[buyDate],
          usdExchangeRateAtSell: usdExchangeRate,
          exitReason: exitReason,
        ),
      );

      totalKRW = compound ? finalKRW : initialKRW;
      dailyEquityOut?.add(totalKRW);
      clearPosition();
    }

    for (var i = 0; i < sortedDates.length; i++) {
      final date = sortedDates[i];
      final usdtDay = usdtMap[date];
      final usdExchangeRate = fxSeriesAligned[i];
      final usdtLow = usdtDay?.low ?? 0.0;
      final usdtHigh = usdtDay?.high ?? 0.0;
      final usdtClose = usdtDay?.close ?? 0.0;

      final (buyThreshold, sellThreshold) = getKimchiThresholds();

      final d =
          KimchiFxDeltaStore.instance.deltaForFxWhenEnabled(usdExchangeRate)!;
      final buyTargetPrice =
          usdExchangeRate * (1 + (buyThreshold - d) / 100);
      final sellTargetPrice =
          usdExchangeRate * (1 + (sellThreshold - d) / 100);

      // 매수: 김프 + (추세 필터) 이평 아래가 아닐 것. 이평 미계산(초기)은 허용.
      if (buyPrice == null) {
        if (sellPrice == null) {
          final fxBlocksBuy =
              fxBuyMax > 0 &&
              usdExchangeRate > 0 &&
              usdExchangeRate >= fxBuyMax;
          final fxWindow = fxSeriesAligned.sublist(0, i + 1);
          final trendBlocksBuy = fxTrendBlocksBuyFromValues(
            fxWindow,
            hourly: fxHourly,
          );
          if (!fxBlocksBuy &&
              !trendBlocksBuy &&
              buyTargetPrice >= usdtLow) {
            buyPrice = min(buyTargetPrice, usdtHigh);
            if (buyFee != null && buyFee > 0) {
              buyPrice = buyPrice! * (1 + buyFee / 100);
            }
            buyDate = date;
            buyFx = usdExchangeRate > 0 ? usdExchangeRate : null;
            print(
              'Buy condition met: buyDate=$buyDate, buyPrice=$buyPrice, buyTargetPrice=$buyTargetPrice, usdtLow=$usdtLow',
            );
          }
        }
      }

      if (buyPrice == null) {
        dailyEquityOut?.add(
          _bookEquityKrwGimchi(date, usdtMap, buyPrice, totalKRW),
        );
        continue;
      }

      final canSell = _isSellCondition(usdtMap, date, buyDate);
      final fxWindow = fxSeriesAligned.sublist(0, i + 1);

      // 환율 N일 SMA 하향 이탈 손절
      if (canSell &&
          fxTrendExitEnabled &&
          fxTrendShouldExitFromValues(fxWindow, hourly: fxHourly)) {
        final fill = usdtClose > 0 ? usdtClose : usdtLow;
        print(
          'FX SMA trend stop: date=$date, fx=$usdExchangeRate, fill=$fill',
        );
        recordSell(
          date: date,
          fillPrice: fill,
          exitReason: KimchiExitReason.trendStop,
          usdExchangeRate: usdExchangeRate,
        );
        continue;
      }

      final fxBlocksSell =
          fxSellMin > 0 &&
          usdExchangeRate > 0 &&
          usdExchangeRate <= fxSellMin;

      // 김프 익절
      if (canSell && !fxBlocksSell && sellTargetPrice <= usdtHigh) {
        final fill = max(sellTargetPrice, usdtLow);
        print(
          'Sell condition met: sellDate=$date, buyDate=$buyDate, buyPrice=$buyPrice, sellPrice=$fill',
        );
        recordSell(
          date: date,
          fillPrice: fill,
          exitReason: KimchiExitReason.takeProfit,
          usdExchangeRate: usdExchangeRate,
        );
      } else {
        final usdtPrice = usdtMap[date]?.close;
        final usdtCount = totalKRW / buyPrice!;
        final finalKRW = usdtCount * (usdtPrice ?? 0);

        unselledResult = SimulationResult(
          analysisDate: date,
          buyDate: buyDate,
          buyPrice: buyPrice!,
          sellDate: null,
          sellPrice: null,
          profit: 0,
          profitRate: 0,
          finalKRW: finalKRW,
          finalUSDT: usdtCount,
          usdExchangeRateAtBuy: buyFx ?? usdExchangeRatesMap[buyDate],
          usdExchangeRateAtSell: null,
        );
        dailyEquityOut?.add(
          _bookEquityKrwGimchi(date, usdtMap, buyPrice, totalKRW),
        );
      }
    }

    if (unselledResult != null) {
      simResults.add(unselledResult!);
    }

    return simResults;
  }

  static bool _isSellCondition(
    Map<dynamic, dynamic> usdtMap,
    DateTime date,
    DateTime? buyDate,
  ) {
    final open = usdtMap[date]?.open ?? 0;
    final close = usdtMap[date]?.close ?? 0;
    final canSell = (buyDate == date) ? (open < close) : true;

    return canSell;
  }

  static double? _toDouble(dynamic v) {
    if (v == null) return null;
    if (v is double) return v;
    if (v is int) return v.toDouble();
    if (v is String) return double.tryParse(v);
    return null;
  }

  /// 비복리: 완료된 매도마다 `profit` 합산 + 미매도 구간은 평가금(`finalKRW - initialKRW`).
  static double nonCompoundTotalProfitKrw(
    List<SimulationResult> results,
    double initialKRW,
  ) {
    var sum = 0.0;
    for (final r in results) {
      if (r.sellDate != null) {
        sum += r.profit;
      } else {
        sum += r.finalKRW - initialKRW;
      }
    }
    return sum;
  }

  /// 총 수익률(%). 복리는 마지막 누적 대비, 비복리는 라운드별 손익 합 / 초기자본.
  static double totalReturnPercent(
    List<SimulationResult> results,
    double initialKRW, {
    bool? useCompoundInterest,
  }) {
    if (results.isEmpty || initialKRW <= 0) return 0;
    final compound =
        useCompoundInterest ??
        SimulationCondition.instance.simulationCompoundInterest;
    if (compound) {
      return (results.last.finalKRW / initialKRW - 1) * 100;
    }
    return (nonCompoundTotalProfitKrw(results, initialKRW) / initialKRW) * 100;
  }

  /// 누적(또는 평가) 최종 원화. 비복리는 초기자본 + 실현·평가 손익 합.
  static double totalEndingWealthKrw(
    List<SimulationResult> results,
    double initialKRW, {
    bool? useCompoundInterest,
  }) {
    if (results.isEmpty) return initialKRW;
    final compound =
        useCompoundInterest ??
        SimulationCondition.instance.simulationCompoundInterest;
    if (compound) {
      return results.last.finalKRW;
    }
    return initialKRW + nonCompoundTotalProfitKrw(results, initialKRW);
  }

  // 시뮬레이션 결과를 기반으로 수익률 데이터를 계산하는 내부 함수
  static SimulationYieldData _calculateYieldData(
    List<SimulationResult> results, {
    required double initialKRW,
    bool? useCompoundInterest,
  }) {
    if (results.isEmpty) {
      return SimulationYieldData(
        totalReturn: 0.0,
        tradingDays: 0,
        annualYield: 0.0,
      );
    }

    final firstDate = results.first.buyDate;
    final lastDate = results.last.analysisDate;

    if (firstDate == null) {
      return SimulationYieldData(
        totalReturn: 0.0,
        tradingDays: 0,
        annualYield: 0.0,
      );
    }

    final days = lastDate.difference(firstDate).inDays;
    final totalReturn = totalReturnPercent(
      results,
      initialKRW,
      useCompoundInterest: useCompoundInterest,
    );
    final annualYield = calculateAnnualYield(
      results,
      initialKRW: initialKRW,
      useCompoundInterest: useCompoundInterest,
    );

    return SimulationYieldData(
      totalReturn: totalReturn,
      tradingDays: days,
      annualYield: annualYield,
    );
  }

  // results를 입력으로 받아 annualYield를 리턴하는 static 함수
  static double calculateAnnualYield(
    List<SimulationResult> results, {
    required double initialKRW,
    bool? useCompoundInterest,
  }) {
    if (results.isEmpty) return 0.0;

    final firstDate = results.first.buyDate;
    final lastDate = results.last.analysisDate;
    if (firstDate == null) return 0.0;

    final days = lastDate.difference(firstDate).inDays;
    if (days < 1) return 0.0;

    final years = days / 365.0;
    final compound =
        useCompoundInterest ??
        SimulationCondition.instance.simulationCompoundInterest;
    final double wealthRatio = compound
        ? results.last.finalKRW / initialKRW
        : (initialKRW + nonCompoundTotalProfitKrw(results, initialKRW)) /
            initialKRW;
    final annualYield =
        (years > 0) ? (pow(wealthRatio, 1 / years) - 1) * 100 : 0.0;

    return (annualYield.isNaN || annualYield.isInfinite ? 0.0 : annualYield)
        .toDouble();
  }

  // 김치 시뮬레이션 수익률 계산
  static SimulationYieldData? getYieldForGimchiSimulation(
    List<ChartData> usdExchangeRates,
    List<StrategyMap> strategyList,
    Map<DateTime, USDTChartData> usdtMap, {
    double initialKRW = 1000000,
    double? buyFee,
    double? sellFee,
    bool? useCompoundInterest,
  }) {
    final simResults = gimchiSimulateResults(
      usdExchangeRates,
      strategyList,
      usdtMap,
      initialKRW: initialKRW,
      buyFee: buyFee,
      sellFee: sellFee,
      useCompoundInterest: useCompoundInterest,
    );

    return _calculateYieldData(
      simResults,
      initialKRW: initialKRW,
      useCompoundInterest: useCompoundInterest,
    );
  }

  // 다음 매수/매도 시점 가져오기 (현재 가격 기준으로 하나만 반환)
  static ({double price, bool isBuy, double kimchiPremium})?
  getNextTradingPoint({
    List<ChartData>? exchangeRates,
    List<USDTChartData>? usdtChartData,
    double? currentPrice,
  }) {
    if (currentPrice == null || currentPrice == 0) {
      return null;
    }

    // 현재 환율 (김프 계산용)
    final currentExchangeRate =
        (exchangeRates != null && exchangeRates.isNotEmpty)
            ? exchangeRates.last.value
            : 0.0;

    {
        if (exchangeRates == null || exchangeRates.isEmpty) {
          return null;
        }
        if (usdtChartData == null || usdtChartData.isEmpty) {
          return null;
        }

        final exchangeRateValue = exchangeRates.last.value;
        if (exchangeRateValue == 0) {
          return null;
        }

        final fxBuyMax = SimulationCondition.instance.kimchiFxBuyMax;
        final fxSellMin = SimulationCondition.instance.kimchiFxSellMin;
        final fxBlocksBuyKimchi =
            fxBuyMax > 0 &&
            exchangeRateValue > 0 &&
            exchangeRateValue >= fxBuyMax;
        final fxTrendBlocksBuyKimchi = fxTrendBlocksBuyFromRates(exchangeRates);
        final fxBlocksSellKimchi =
            fxSellMin > 0 &&
            exchangeRateValue > 0 &&
            exchangeRateValue <= fxSellMin;

        // 오늘 날짜 (targetDate로 사용)
        final todayUsdtTime = usdtChartData.last.time;

        final (buyThreshold, sellThreshold) = getKimchiThresholds();

        final dAdj =
            KimchiFxDeltaStore.instance.deltaForFxWhenEnabled(exchangeRateValue)!;

        // 김치 프리미엄 매수/매도 가격 계산 (환율 구간 보정 적용 시 임계 = 설정값 − delta)
        final buyPriceKimchi =
            exchangeRateValue * (1 + (buyThreshold - dAdj) / 100);
        final sellPriceKimchi =
            exchangeRateValue * (1 + (sellThreshold - dAdj) / 100);

        if (buyPriceKimchi == 0 || sellPriceKimchi == 0) {
          return null;
        }

        if (currentPrice > buyPriceKimchi) {
          if (fxBlocksBuyKimchi || fxTrendBlocksBuyKimchi) {
            return null;
          }
          return (
            price: buyPriceKimchi,
            isBuy: true,
            kimchiPremium: buyThreshold - dAdj,
          );
        }
        if (fxBlocksSellKimchi) {
          return null;
        }
        return (
          price: sellPriceKimchi,
          isBuy: false,
          kimchiPremium: sellThreshold - dAdj,
        );
    }
  }

  // 김치 프리미엄 매수/매도 가격 계산 (main.dart의 _buildTodayComment와 동일한 로직)
  static ({double buyPrice, double sellPrice}) getKimchiTradingPrices({
    required double exchangeRateValue,
  }) {
    final (buyThreshold, sellThreshold) = getKimchiThresholds();

    if (SimulationCondition.instance.kimchiFxDeltaCorrectionEnabled &&
        KimchiFxDeltaStore.instance.effectivePayload == null) {
      return (buyPrice: 0.0, sellPrice: 0.0);
    }

    final d = KimchiFxDeltaStore.instance.deltaForFxWhenEnabled(exchangeRateValue)!;
    final buyPrice =
        exchangeRateValue * (1 + (buyThreshold - d) / 100);
    final sellPrice =
        exchangeRateValue * (1 + (sellThreshold - d) / 100);

    return (buyPrice: buyPrice, sellPrice: sellPrice);
  }

  static double _getKimchiBuyPrice({
    List<ChartData>? exchangeRates,
  }) {
    if (exchangeRates == null || exchangeRates.isEmpty) return 0;
    final exchangeRateValue = exchangeRates.last.value;
    if (exchangeRateValue == 0) return 0;

    final (buyThreshold, _) = getKimchiThresholds();
    if (SimulationCondition.instance.kimchiFxDeltaCorrectionEnabled &&
        KimchiFxDeltaStore.instance.effectivePayload == null) {
      return 0;
    }
    final d = KimchiFxDeltaStore.instance.deltaForFxWhenEnabled(exchangeRateValue)!;
    return exchangeRateValue * (1 + (buyThreshold - d) / 100);
  }

  static double _getKimchiSellPrice({
    List<ChartData>? exchangeRates,
  }) {
    if (exchangeRates == null || exchangeRates.isEmpty) return 0;
    final exchangeRateValue = exchangeRates.last.value;
    if (exchangeRateValue == 0) return 0;

    final (_, sellThreshold) = getKimchiThresholds();
    if (SimulationCondition.instance.kimchiFxDeltaCorrectionEnabled &&
        KimchiFxDeltaStore.instance.effectivePayload == null) {
      return 0;
    }
    final d = KimchiFxDeltaStore.instance.deltaForFxWhenEnabled(exchangeRateValue)!;
    return exchangeRateValue * (1 + (sellThreshold - d) / 100);
  }
}
