import 'package:usdt_signal/api_service.dart';

/// 줌된 X(시간) 구간에 맞춰 Y축 min/max를 계산합니다. (업비트식 자동 맞춤)
class ChartVisibleYRange {
  const ChartVisibleYRange({
    required this.min,
    required this.max,
  });

  final double min;
  final double max;

  /// [padFraction]만큼 위·아래 여유 (0이면 고저가 차트 상·하단에 딱 맞춤).
  static ChartVisibleYRange? fromValues(
    Iterable<double> values, {
    double padFraction = 0.02,
  }) {
    var lo = double.infinity;
    var hi = double.negativeInfinity;
    var any = false;
    for (final v in values) {
      if (v.isNaN || v.isInfinite) continue;
      any = true;
      if (v < lo) lo = v;
      if (v > hi) hi = v;
    }
    if (!any) return null;
    if (hi <= lo) {
      final pad = lo.abs() < 1e-9 ? 1.0 : lo.abs() * 0.01;
      return ChartVisibleYRange(min: lo - pad, max: hi + pad);
    }
    final pad = (hi - lo) * padFraction;
    return ChartVisibleYRange(min: lo - pad, max: hi + pad);
  }

  static bool inWindow(DateTime t, DateTime from, DateTime to) {
    return !t.isBefore(from) && !t.isAfter(to);
  }

  /// 주 Y축(USDT ± 환율 ± 환율 이평) 범위.
  static ChartVisibleYRange? primaryPrice({
    required List<USDTChartData> usdt,
    required List<ChartData> exchangeRates,
    required DateTime from,
    required DateTime to,
    bool includeUsdt = true,
    bool includeExchangeRate = true,
    bool includeFxMa = false,
    List<ChartData> fxMa = const [],
    List<ChartData> fxMaExtra = const [],
    bool useCandleExtremes = false,
    double padFraction = 0.02,
  }) {
    final values = <double>[];
    if (includeUsdt) {
      for (final c in usdt) {
        if (!inWindow(c.time, from, to)) continue;
        if (useCandleExtremes) {
          values.add(c.high);
          values.add(c.low);
        } else {
          values.add(c.close);
        }
      }
    }
    if (includeExchangeRate) {
      for (final r in exchangeRates) {
        if (!inWindow(r.time, from, to)) continue;
        values.add(r.value);
      }
    }
    if (includeFxMa) {
      for (final r in fxMa) {
        if (!inWindow(r.time, from, to)) continue;
        values.add(r.value);
      }
      for (final r in fxMaExtra) {
        if (!inWindow(r.time, from, to)) continue;
        values.add(r.value);
      }
    }
    return fromValues(values, padFraction: padFraction);
  }

  /// 김프 보조축 범위.
  static ChartVisibleYRange? kimchiPremium({
    required List<ChartData> kimchiPremium,
    required DateTime from,
    required DateTime to,
    double padFraction = 0.05,
  }) {
    final values = <double>[];
    for (final p in kimchiPremium) {
      if (!inWindow(p.time, from, to)) continue;
      values.add(p.value);
    }
    return fromValues(values, padFraction: padFraction);
  }

  static DateTime? parseAxisDate(dynamic value) {
    if (value is DateTime) return value;
    if (value is num) {
      return DateTime.fromMillisecondsSinceEpoch(value.round());
    }
    return null;
  }
}
