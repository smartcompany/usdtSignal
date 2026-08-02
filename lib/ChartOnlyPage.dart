import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:syncfusion_flutter_charts/charts.dart';
import 'package:usdt_signal/simulation_page.dart';
import 'package:usdt_signal/widgets.dart';
import 'package:usdt_signal/l10n/app_localizations.dart';
import 'api_service.dart';
import 'chart_crosshair.dart';
import 'chart_visible_y_range.dart';
import 'kimchi_fx_delta.dart';
import 'kimchi_fx_trend_intro.dart';
import 'kimchi_chart_tooltip.dart';
import 'utils.dart';
import 'simulation_model.dart';
import 'dialogs/liquid_glass_dialog.dart';

class ChartOnlyPage extends StatefulWidget {
  final List<ChartData> exchangeRates;
  final List<ChartData> kimchiPremium;
  final List<StrategyMap> strategyList;
  final Map<DateTime, USDTChartData> usdtMap; // USDT 데이터 맵
  final List<USDTChartData> usdtChartData;
  final double kimchiMin;
  final double kimchiMax;

  // AI/김프 매매 체크박스 초기값을 받을 수 있도록 파라미터 추가
  final bool initialShowGimchiTrading;

  /// 시간 기준 차트일 때 X축에 년도 없이 시간 표시 (`M/d HH:mm`).
  final bool hourlyGranularity;

  static const buyMarkerImage = AssetImage('assets/markers/arrow_shape_up.png');
  static const sellMarkerImage = AssetImage(
    'assets/markers/arrow_shape_down.png',
  );
  /// 손절(손실 매도)용 하락 아이콘
  static const sellStopLossMarkerImage = AssetImage(
    'assets/markers/arrow_shape_down_stoploss.png',
  );

  // 기존 생성자
  const ChartOnlyPage({
    super.key,
    required this.exchangeRates,
    required this.kimchiPremium,
    required this.usdtMap,
    required this.usdtChartData,
    required this.kimchiMin,
    required this.kimchiMax,
    required this.strategyList,
    this.initialShowGimchiTrading = false,
    this.hourlyGranularity = false,
  });

  // 모델을 받는 생성자도 초기값 전달 가능하게 수정
  ChartOnlyPage.fromModel(
    ChartOnlyPageModel model, {
    Key? key,
    this.initialShowGimchiTrading = false,
    this.hourlyGranularity = false,
  }) : exchangeRates = model.exchangeRates,
       kimchiPremium = model.kimchiPremium,
       strategyList = model.strategyList,
       usdtMap = model.usdtMap,
       usdtChartData = model.usdtChartData,
       kimchiMin = model.kimchiMin,
       kimchiMax = model.kimchiMax,
       super(key: key);

  @override
  State<ChartOnlyPage> createState() => _ChartOnlyPageState();
}

class _ChartOnlyPageState extends State<ChartOnlyPage> {
  /// 상단 차트 패널과 하단 체크 카드의 좌우 인셋을 동일하게 유지 (시각 정렬).
  static const double _panelPadH = 16;

  bool showUsdt = true;
  bool showKimchiPremium = true;
  bool showGimchiTrading = false;
  bool showExchangeRate = true;
  bool showFxMa = false;
  bool showKimchiPlotBands = false;
  List aiTradeResults = [];
  bool _markersVisible = true;

  /// null: 아직 prefs 로드 전. `false`이면 전략 설정에 «NEW» 표시.
  bool? _fxTrendIntroSeen;

  /// 현재 보이는 X 구간에 맞춘 Y축 (줌/팬마다 갱신).
  double? _primaryYMin;
  double? _primaryYMax;
  double? _kimchiYMin;
  double? _kimchiYMax;
  Timer? _yFitDebounce;
  DateTime? _lastFitFrom;
  DateTime? _lastFitTo;

  /// X축(시간)만 줌/팬 — 보이는 구간의 고저에 맞춰 Y축이 자동 맞춤(업비트식).
  final _zoomPanBehavior = createChartZoomPanBehavior(enablePanning: true);

  /// 가이드 표시 중에는 팬 대신 점선 이동.
  final _zoomPanWhileGuide = createChartZoomPanBehavior(enablePanning: false);

  /// 한 번 탭 → 가로·세로 점선 + 날짜/테더 가격, 다시 탭 → 숨김.
  late final ChartGuideController _chartGuide;

  ZoomPanBehavior get _activeZoomPan =>
      _chartGuide.visible ? _zoomPanWhileGuide : _zoomPanBehavior;

  late DateTimeAxis primaryXAxis;

  void _syncPrimaryXAxisZoomTemplate() {
    primaryXAxis = DateTimeAxis(
      edgeLabelPlacement: EdgeLabelPlacement.shift,
      intervalType:
          widget.hourlyGranularity
              ? DateTimeIntervalType.hours
              : DateTimeIntervalType.days,
      dateFormat:
          widget.hourlyGranularity ? DateFormat('M/d HH:mm') : DateFormat.yMd(),
      rangePadding: ChartRangePadding.additionalEnd,
      initialZoomFactor: 0.9,
      initialZoomPosition: 0.8,
    );
  }

  @override
  void initState() {
    super.initState();
    _chartGuide = ChartGuideController(
      onVisibilityChanged: () {
        if (mounted) setState(() {});
      },
    );
    _syncPrimaryXAxisZoomTemplate();

    // 초기 체크박스 상태를 위젯 파라미터로부터 세팅
    showGimchiTrading = widget.initialShowGimchiTrading;

    // 체크박스에 따라 필요한 동작 자동 실행
    if (showGimchiTrading) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _loadTradeSimulationMarkers();
      });
    }

    loadKimchiFxTrendIntroSeen().then((seen) {
      if (!mounted) return;
      setState(() => _fxTrendIntroSeen = seen);
    });
  }

  @override
  void didUpdateWidget(covariant ChartOnlyPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.hourlyGranularity != widget.hourlyGranularity) {
      _syncPrimaryXAxisZoomTemplate();
    }
  }

  Future<void> _loadTradeSimulationMarkers() async {
    final cap = await SimulationCondition.instance.getInitialCapitalKrw();
    if (!mounted) return;
    if (!showGimchiTrading) return;
    await KimchiFxDeltaStore.instance.ensureLoaded(ApiService.shared);
    setState(() {
      showUsdt = true;
      showKimchiPremium = false;
      showExchangeRate = false;
      aiTradeResults = SimulationModel.gimchiSimulateResults(
        widget.exchangeRates,
        widget.strategyList,
        widget.usdtMap,
        initialKRW: cap,
      );
    });
    _autoZoomToAITrades();
  }

  @override
  void dispose() {
    _yFitDebounce?.cancel();
    // 마커를 숨겨서 크래시 방지
    _markersVisible = false;
    super.dispose();
  }

  void _onActualRangeChanged(ActualRangeChangedArgs args) {
    if (args.orientation != AxisOrientation.horizontal) return;
    final from = ChartVisibleYRange.parseAxisDate(args.visibleMin);
    final to = ChartVisibleYRange.parseAxisDate(args.visibleMax);
    if (from == null || to == null || !to.isAfter(from)) return;
    _scheduleYAxisFit(from, to);
  }

  void _scheduleYAxisFit(DateTime from, DateTime to) {
    _yFitDebounce?.cancel();
    _yFitDebounce = Timer(const Duration(milliseconds: 24), () {
      if (!mounted) return;
      _applyYAxisFit(from, to);
    });
  }

  void _applyYAxisFit(DateTime from, DateTime to) {
    _lastFitFrom = from;
    _lastFitTo = to;

    final hourly = widget.hourlyGranularity;
    final fxMaDays = SimulationCondition.instance.kimchiFxTrendLookback;
    final fxMa =
        showFxMa
            ? computeFxSmaSeries(
              widget.exchangeRates,
              fxMaBarsForDays(fxMaDays, hourly: hourly),
            )
            : const <ChartData>[];

    final primary = ChartVisibleYRange.primaryPrice(
      usdt: widget.usdtChartData,
      exchangeRates: widget.exchangeRates,
      from: from,
      to: to,
      includeUsdt: showUsdt,
      includeExchangeRate: showExchangeRate,
      includeFxMa: showFxMa,
      fxMa: fxMa,
      useCandleExtremes: showGimchiTrading,
    );
    final kimchi =
        showKimchiPremium
            ? ChartVisibleYRange.kimchiPremium(
              kimchiPremium: widget.kimchiPremium,
              from: from,
              to: to,
            )
            : null;

    final nextPrimaryMin = primary?.min;
    final nextPrimaryMax = primary?.max;
    final nextKimchiMin = kimchi?.min;
    final nextKimchiMax = kimchi?.max;

    if (nextPrimaryMin == _primaryYMin &&
        nextPrimaryMax == _primaryYMax &&
        nextKimchiMin == _kimchiYMin &&
        nextKimchiMax == _kimchiYMax) {
      return;
    }

    setState(() {
      _primaryYMin = nextPrimaryMin;
      _primaryYMax = nextPrimaryMax;
      _kimchiYMin = nextKimchiMin;
      _kimchiYMax = nextKimchiMax;
    });
  }

  void _refitYForLastWindow() {
    final from = _lastFitFrom;
    final to = _lastFitTo;
    if (from == null || to == null) return;
    _applyYAxisFit(from, to);
  }

  Future<void> _openKimchiStrategySettings() async {
    final sortedDates = widget.usdtMap.keys.toList()..sort();
    final changed = await SimulationPage.showKimchiStrategyUpdatePopup(
      context,
      defaultStartDate: sortedDates.isNotEmpty ? sortedDates.first : null,
      defaultEndDate: sortedDates.isNotEmpty ? sortedDates.last : null,
      availableDates: sortedDates,
      hourlyDateLabels: widget.hourlyGranularity,
    );
    if (!mounted) return;
    setState(() => _fxTrendIntroSeen = true);
    if (!changed) return;
    setState(() {});
    _refitYForLastWindow();
    if (showGimchiTrading) {
      await _loadTradeSimulationMarkers();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final mediaQuery = MediaQuery.of(context);
    final isLandscape = mediaQuery.orientation == Orientation.landscape;
    final double chartHeight =
        isLandscape
            ? mediaQuery.size.height *
                0.8 // 가로모드: 화면 높이의 80%
            : mediaQuery.size.height * 0.6; // 세로모드: 기존 60%

    return PopScope(
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) {
          setState(() {
            _markersVisible = false;
          });
        }
      },
      child: Scaffold(
        backgroundColor: Colors.transparent,
        extendBodyBehindAppBar: true,
        appBar: AppBar(
          toolbarHeight: 48,
          title: Text(
            l10n(context).chartTrendAnalysis,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 18,
              color: cs.onSurface,
            ),
          ),
          backgroundColor: Colors.transparent,
          elevation: 0,
          centerTitle: true,
          iconTheme: IconThemeData(color: cs.onSurface, size: 22),
          actions: [
            wrapWithNewFeatureBadge(
              show: _fxTrendIntroSeen == false,
              semanticLabel: l10n(context).kimchiFxTrendNewBadgeSemanticLabel,
              iconSize: 26,
              top: -8,
              right: -6,
              child: TextButton.icon(
                onPressed: _openKimchiStrategySettings,
                icon: Icon(Icons.tune, size: 18, color: cs.primary),
                label: Text(
                  l10n(context).seeStrategy,
                  style: TextStyle(
                    color: cs.primary,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ),
            ),
          ],
          flexibleSpace: ClipRRect(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      cs.surface.withValues(alpha: 0.92),
                      cs.surface.withValues(alpha: 0.78),
                    ],
                  ),
                  border: Border(
                    bottom: BorderSide(
                      color: cs.outline.withValues(alpha: 0.4),
                      width: 0.5,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        body: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                cs.surface,
                cs.surfaceContainerLow,
                cs.surfaceContainerHigh,
              ],
            ),
          ),
          child: SafeArea(
            child: SingleChildScrollView(
              // 가이드 조작 중 가로 모드 등에서 페이지 스크롤과 충돌 방지
              physics:
                  _chartGuide.visible
                      ? const NeverScrollableScrollPhysics()
                      : null,
              padding: const EdgeInsets.symmetric(
                horizontal: 12.0,
                vertical: 8,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildChartCard(chartHeight, l10n(context)),
                  const SizedBox(height: 8),
                  _buildCheckboxCard(l10n(context)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // 3. 차트 카드
  Widget _buildChartCard(double chartHeight, AppLocalizations l10n) {
    final cs = Theme.of(context).colorScheme;
    List<PlotBand> kimchiPlotBands =
        showKimchiPlotBands ? getKimchiPlotBands() : [];

    return Stack(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
            child: Container(
              height: chartHeight,
              width: double.infinity,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    cs.surfaceContainerHigh.withValues(alpha: 0.96),
                    cs.surfaceContainerHighest.withValues(alpha: 0.88),
                  ],
                ),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: cs.outline.withValues(alpha: 0.4),
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: cs.primary.withValues(alpha: 0.14),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  _panelPadH,
                  8,
                  _panelPadH,
                  10,
                ),
                child: _buildMainChart(l10n, kimchiPlotBands),
              ),
            ),
          ),
        ),
        // 왼쪽 상단에 리셋 버튼 추가
        Positioned(
          top: 10,
          left: 10,
          child: Container(
            decoration: BoxDecoration(
              color: cs.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: cs.outline.withValues(alpha: 0.4)),
            ),
            child: IconButton(
              icon: Icon(Icons.refresh, color: cs.primary),
              tooltip: l10n.resetChart,
              onPressed: () {
                setState(() {
                  _activeZoomPan.reset();
                });
              },
            ),
          ),
        ),
        // 오른쪽 상단에 닫기 버튼
        Positioned(
          top: 10,
          right: 10,
          child: Container(
            decoration: BoxDecoration(
              color: cs.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: cs.outline.withValues(alpha: 0.4)),
            ),
            child: IconButton(
              icon: Icon(Icons.close, color: cs.primary),
              tooltip: l10n.backToPreviousChart,
              onPressed: () {
                Navigator.of(context).pop();
              },
            ),
          ),
        ),
        // 줌 인/아웃 버튼 (웹·데스크톱만 — 모바일은 핀치 줌)
        if (showChartZoomButtons)
          Positioned(
            left: 0,
            right: 0,
            bottom: 60,
            child: Center(child: _buildZoomControls(cs, l10n)),
          ),
      ],
    );
  }

  /// 차트 위에 떠 있는 줌 인/아웃 컨트롤.
  Widget _buildZoomControls(ColorScheme cs, AppLocalizations l10n) {
    return Container(
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh.withValues(alpha: 0.82),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: cs.outline.withValues(alpha: 0.4)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.all(6),
            constraints: const BoxConstraints(),
            icon: Icon(Icons.remove, color: cs.primary, size: 20),
            tooltip: l10n.zoomOut,
            onPressed: () {
              _activeZoomPan.zoomOut();
            },
          ),
          Container(
            width: 1,
            height: 20,
            color: cs.outline.withValues(alpha: 0.3),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.all(6),
            constraints: const BoxConstraints(),
            icon: Icon(Icons.add, color: cs.primary, size: 20),
            tooltip: l10n.zoomIn,
            onPressed: () {
              _activeZoomPan.zoomIn();
            },
          ),
        ],
      ),
    );
  }

  // 메인 차트 빌드 함수
  Widget _buildMainChart(
    AppLocalizations l10n,
    List<PlotBand> kimchiPlotBands,
  ) {
    ({double price, double kimchiPremium})? buyPoint;
    ({double price, double kimchiPremium})? sellPoint;

    final currentExchangeRate =
        (widget.exchangeRates.isNotEmpty)
            ? widget.exchangeRates.last.value
            : 0.0;

    double markerExchangeRate = currentExchangeRate;

    if (showGimchiTrading) {
      if (widget.exchangeRates.isNotEmpty && widget.usdtChartData.isNotEmpty) {
        final exchangeRateValue = widget.exchangeRates.last.value;
        if (exchangeRateValue > 0) {
          final (buyThreshold, sellThreshold) =
              SimulationModel.getKimchiThresholds();

          markerExchangeRate = exchangeRateValue;
          final prices = SimulationModel.getKimchiTradingPrices(
            exchangeRateValue: exchangeRateValue,
          );
          final dAdj = KimchiFxDeltaStore.instance.deltaForFxWhenEnabled(
            exchangeRateValue,
          );

          if (dAdj != null && prices.buyPrice > 0) {
            buyPoint = (
              price: prices.buyPrice,
              kimchiPremium: buyThreshold - dAdj,
            );
          }
          if (dAdj != null && prices.sellPrice > 0) {
            sellPoint = (
              price: prices.sellPrice,
              kimchiPremium: sellThreshold - dAdj,
            );
          }
        }
      }
    } else {
      final nextPoint = SimulationModel.getNextTradingPoint(
        exchangeRates: widget.exchangeRates,
        usdtChartData: widget.usdtChartData,
        currentPrice: widget.usdtChartData.safeLast?.close,
      );

      if (nextPoint != null) {
        if (nextPoint.isBuy) {
          buyPoint = (
            price: nextPoint.price,
            kimchiPremium: nextPoint.kimchiPremium,
          );
        } else {
          sellPoint = (
            price: nextPoint.price,
            kimchiPremium: nextPoint.kimchiPremium,
          );
        }
      }
    }

    const simulationType = SimulationType.kimchi;

    final cs = Theme.of(context).colorScheme;
    final chartSurface = cs.surfaceContainerHighest;
    final axisLabelColor = cs.onSurfaceVariant;
    final axisLineColor = cs.outline.withValues(alpha: 0.55);

    final localeTag = Localizations.localeOf(context).toLanguageTag();
    final priceFormat = NumberFormat('###,##0.0', localeTag);

    _chartGuide.bind(
      usdtLabel: l10n.usdt,
      usdtPriceAt: (time) {
        final v = getUsdtValue(time);
        return v > 0 ? v : null;
      },
      formatTime:
          (time) => formatGuideAxisTime(
            time,
            hourlyGranularity: widget.hourlyGranularity,
            localeTag: localeTag,
          ),
      formatPrice: priceFormat.format,
      backgroundColor: cs.inverseSurface,
      foregroundColor: cs.onInverseSurface,
    );

    return ChartGuideGestureLayer(
      controller: _chartGuide,
      child: SfCartesianChart(
      onTooltipRender:
          (TooltipArgs args) => _handleTooltipRender(context, args, l10n),
      onActualRangeChanged: _onActualRangeChanged,
      onCrosshairPositionChanging:
          (args) => formatChartCrosshairLabels(
            args,
            hourlyGranularity: widget.hourlyGranularity,
            localeTag: localeTag,
          ),
      onZoomStart: _chartGuide.onZoomEvent,
      onZooming: _chartGuide.onZoomEvent,
      onZoomEnd: _chartGuide.onZoomEvent,
      enableAxisAnimation: false,
      plotAreaBackgroundColor: chartSurface,
      plotAreaBorderColor: axisLineColor,
      plotAreaBorderWidth: 0,
      legend: const Legend(isVisible: false),
      margin: EdgeInsets.zero,
      primaryXAxis: _buildPrimaryXAxis(kimchiPlotBands, cs),
      primaryYAxis: _buildPrimaryYAxis(cs),
      axes: _buildAxes(cs),
      zoomPanBehavior: _activeZoomPan,
      crosshairBehavior: _chartGuide.crosshair,
      trackballBehavior: _chartGuide.trackball,
      tooltipBehavior: TooltipBehavior(enable: true, duration: 20000),
      annotations: [
        if (buyPoint != null)
          CartesianChartAnnotation(
            widget: BlinkingMarker(
              image: ChartOnlyPage.buyMarkerImage,
              tooltipMessage: getTooltipMessage(
                l10n,
                simulationType,
                true, // isBuy
                buyPoint.price,
                buyPoint.kimchiPremium,
                exchangeRate:
                    markerExchangeRate > 0 ? markerExchangeRate : null,
                localeTag: Localizations.localeOf(context).toLanguageTag(),
              ),
            ),
            coordinateUnit: CoordinateUnit.point,
            x: DateTime.now(),
            y: buyPoint.price,
          ),
        if (sellPoint != null)
          CartesianChartAnnotation(
            widget: BlinkingMarker(
              image: ChartOnlyPage.sellMarkerImage,
              tooltipMessage: getTooltipMessage(
                l10n,
                simulationType,
                false, // isBuy
                sellPoint.price,
                sellPoint.kimchiPremium,
                exchangeRate:
                    markerExchangeRate > 0 ? markerExchangeRate : null,
                localeTag: Localizations.localeOf(context).toLanguageTag(),
              ),
            ),
            coordinateUnit: CoordinateUnit.point,
            x: DateTime.now(),
            y: sellPoint.price,
          ),
        if (widget.usdtChartData.isNotEmpty)
          CartesianChartAnnotation(
            widget: const BlinkingDot(color: Color(0xFF7EB8FF), size: 8),
            coordinateUnit: CoordinateUnit.point,
            x: widget.usdtChartData.last.time,
            y: widget.usdtChartData.last.close,
          ),
      ],
      series: [..._buildChartSeries(l10n)],
    ),
    );
  }

  // X축 설정
  DateTimeAxis _buildPrimaryXAxis(
    List<PlotBand> kimchiPlotBands,
    ColorScheme cs,
  ) {
    final axisLabelColor = cs.onSurfaceVariant;
    final gridColor = cs.outline.withValues(alpha: 0.28);
    final axisLineColor = cs.outline.withValues(alpha: 0.55);
    return DateTimeAxis(
      edgeLabelPlacement: EdgeLabelPlacement.shift,
      intervalType:
          widget.hourlyGranularity
              ? DateTimeIntervalType.hours
              : DateTimeIntervalType.days,
      dateFormat:
          widget.hourlyGranularity ? DateFormat('M/d HH:mm') : DateFormat.yMd(),
      rangePadding: ChartRangePadding.additionalEnd,
      initialZoomFactor: 0.9,
      initialZoomPosition: 0.8,
      plotBands: kimchiPlotBands,
      axisLine: AxisLine(color: axisLineColor, width: 1),
      majorGridLines: MajorGridLines(color: gridColor, width: 1),
      labelStyle: TextStyle(color: axisLabelColor, fontSize: 11),
      interactiveTooltip: chartAxisInteractiveTooltip(
        color: cs.inverseSurface,
        textColor: cs.onInverseSurface,
      ),
    );
  }

  // Y축 설정 — 줌된 구간의 고저에 맞춤
  NumericAxis _buildPrimaryYAxis(ColorScheme cs) {
    final axisLabelColor = cs.onSurfaceVariant;
    final gridColor = cs.outline.withValues(alpha: 0.28);
    final axisLineColor = cs.outline.withValues(alpha: 0.55);
    return NumericAxis(
      rangePadding: ChartRangePadding.none,
      anchorRangeToVisiblePoints: true,
      minimum: _primaryYMin,
      maximum: _primaryYMax,
      labelFormat: '{value}',
      numberFormat: NumberFormat("###,##0.0"),
      axisLine: AxisLine(color: axisLineColor, width: 1),
      majorGridLines: MajorGridLines(color: gridColor, width: 1),
      labelStyle: TextStyle(color: axisLabelColor, fontSize: 11),
      interactiveTooltip: chartAxisInteractiveTooltip(
        color: cs.inverseSurface,
        textColor: cs.onInverseSurface,
      ),
    );
  }

  // 추가 축들 설정
  List<ChartAxis> _buildAxes(ColorScheme cs) {
    final axisLabelColor = cs.onSurfaceVariant;
    final gridColor = cs.outline.withValues(alpha: 0.28);
    final axisLineColor = cs.outline.withValues(alpha: 0.55);
    return <ChartAxis>[
      if (showKimchiPremium)
        NumericAxis(
          name: 'kimchiAxis',
          opposedPosition: true,
          labelFormat: '{value}%',
          numberFormat: NumberFormat("##0.0"),
          axisLine: AxisLine(color: axisLineColor, width: 1),
          majorGridLines: MajorGridLines(color: gridColor, width: 1),
          labelStyle: TextStyle(color: axisLabelColor, fontSize: 11),
          majorTickLines: MajorTickLines(size: 2, color: cs.error),
          rangePadding: ChartRangePadding.none,
          anchorRangeToVisiblePoints: true,
          minimum: _kimchiYMin,
          maximum: _kimchiYMax,
          interactiveTooltip: chartAxisInteractiveTooltip(enable: false),
        ),
    ];
  }

  // 차트 시리즈들 빌드
  List<CartesianSeries> _buildChartSeries(AppLocalizations l10n) {
    List<CartesianSeries> series = [];

    // USDT 차트 (라인 또는 캔들)
    if (showUsdt) {
      if (showGimchiTrading) {
        series.add(_buildUSDTCandleSeries(l10n));
      } else {
        series.add(_buildUSDTLineSeries(l10n));
      }
    }

    // 환율 차트
    if (showExchangeRate) {
      series.add(_buildExchangeRateSeries(l10n));
    }

    if (showFxMa) {
      series.addAll(_buildFxMaSeries(l10n));
    }

    // 김치 프리미엄 차트
    if (showKimchiPremium) {
      series.add(_buildKimchiPremiumSeries(l10n));
    }

    if (showGimchiTrading && aiTradeResults.isNotEmpty) {
      series.addAll(_buildKimchiTradingSeries(l10n));
    }

    return series;
  }

  // USDT 라인 시리즈
  LineSeries<USDTChartData, DateTime> _buildUSDTLineSeries(
    AppLocalizations l10n,
  ) {
    return LineSeries<USDTChartData, DateTime>(
      name: l10n.usdt,
      dataSource: widget.usdtChartData,
      xValueMapper: (USDTChartData data, _) => data.time,
      yValueMapper: (USDTChartData data, _) => data.close,
      color: const Color(0xFF7EB8FF),
      animationDuration: 0,
    );
  }

  // USDT 캔들 시리즈
  CandleSeries<USDTChartData, DateTime> _buildUSDTCandleSeries(
    AppLocalizations l10n,
  ) {
    return CandleSeries<USDTChartData, DateTime>(
      name: l10n.usdt,
      dataSource: widget.usdtChartData,
      xValueMapper: (USDTChartData data, _) => data.time,
      lowValueMapper: (USDTChartData data, _) => data.low,
      highValueMapper: (USDTChartData data, _) => data.high,
      openValueMapper: (USDTChartData data, _) => data.open,
      closeValueMapper: (USDTChartData data, _) => data.close,
      bearColor: const Color(0xFF7EB8FF),
      bullColor: const Color(0xFFF87171),
      animationDuration: 0,
    );
  }

  // 환율 시리즈
  LineSeries<ChartData, DateTime> _buildExchangeRateSeries(
    AppLocalizations l10n,
  ) {
    return LineSeries<ChartData, DateTime>(
      name: l10n.exchangeRate,
      dataSource: widget.exchangeRates,
      xValueMapper: (ChartData data, _) => data.time,
      yValueMapper: (ChartData data, _) => data.value,
      color: const Color(0xFF86EFAC),
      animationDuration: 0,
    );
  }

  List<LineSeries<ChartData, DateTime>> _buildFxMaSeries(
    AppLocalizations l10n,
  ) {
    final hourly = widget.hourlyGranularity;
    final days = SimulationCondition.instance.kimchiFxTrendLookback;
    final ma = computeFxSmaSeries(
      widget.exchangeRates,
      fxMaBarsForDays(days, hourly: hourly),
    );
    return [
      LineSeries<ChartData, DateTime>(
        name: l10n.kimchiFxMaDaysLabel(days),
        dataSource: ma,
        xValueMapper: (ChartData data, _) => data.time,
        yValueMapper: (ChartData data, _) => data.value,
        color: const Color(0xFF0D9488),
        width: 2,
        dashArray: const <double>[8, 4],
        animationDuration: 0,
      ),
    ];
  }

  // 김치 프리미엄 시리즈
  LineSeries<ChartData, DateTime> _buildKimchiPremiumSeries(
    AppLocalizations l10n,
  ) {
    return LineSeries<ChartData, DateTime>(
      name: l10n.kimchiPremiumPercent,
      dataSource: widget.kimchiPremium,
      xValueMapper: (ChartData data, _) => data.time,
      yValueMapper: (ChartData data, _) => data.value,
      color: const Color(0xFFFBBF24),
      yAxisName: 'kimchiAxis',
      animationDuration: 0,
    );
  }

  List<ScatterSeries> _buildKimchiTradingSeries(AppLocalizations l10n) {
    final sold =
        aiTradeResults
            .where((r) => r.sellDate != null && r.sellPrice != null)
            .toList();
    final fxStopLossSells =
        sold.where((r) => r.exitReason == KimchiExitReason.trendStop).toList();
    final kimchiStopLossSells =
        sold
            .where((r) => r.exitReason == null && r.profitRate < 0)
            .toList();
    final profitSells =
        sold
            .where(
              (r) =>
                  !fxStopLossSells.contains(r) &&
                  !kimchiStopLossSells.contains(r),
            )
            .toList();

    return [
      ScatterSeries<dynamic, DateTime>(
        name: l10n.kimchiPremiumBuy,
        dataSource: aiTradeResults.toList(),
        xValueMapper: (r, _) => r.buyDate,
        yValueMapper: (r, _) => r.buyPrice,
        markerSettings: MarkerSettings(
          isVisible: _markersVisible,
          shape: DataMarkerType.image,
          image: ChartOnlyPage.buyMarkerImage, // 매수 신호 - 위쪽 화살표
          width: 24,
          height: 24,
        ),
      ),
      ScatterSeries<dynamic, DateTime>(
        name: l10n.kimchiPremiumSell,
        dataSource: profitSells,
        xValueMapper: (r, _) => r.sellDate!,
        yValueMapper: (r, _) => r.sellPrice!,
        markerSettings: MarkerSettings(
          isVisible: _markersVisible,
          shape: DataMarkerType.image,
          image: ChartOnlyPage.sellMarkerImage,
          width: 24,
          height: 24,
        ),
      ),
      if (kimchiStopLossSells.isNotEmpty)
        ScatterSeries<dynamic, DateTime>(
          name: l10n.kimchiPremiumStopLoss,
          dataSource: kimchiStopLossSells,
          xValueMapper: (r, _) => r.sellDate!,
          yValueMapper: (r, _) => r.sellPrice!,
          markerSettings: MarkerSettings(
            isVisible: _markersVisible,
            shape: DataMarkerType.image,
            image: ChartOnlyPage.sellStopLossMarkerImage,
            width: 24,
            height: 24,
          ),
        ),
      if (fxStopLossSells.isNotEmpty)
        ScatterSeries<dynamic, DateTime>(
          name: l10n.kimchiExitReasonTrendStop,
          dataSource: fxStopLossSells,
          xValueMapper: (r, _) => r.sellDate!,
          yValueMapper: (r, _) => r.sellPrice!,
          markerSettings: MarkerSettings(
            isVisible: _markersVisible,
            shape: DataMarkerType.image,
            image: ChartOnlyPage.sellStopLossMarkerImage,
            width: 24,
            height: 24,
          ),
        ),
    ];
  }

  // 툴팁 렌더링 처리
  void _handleTooltipRender(
    BuildContext context,
    TooltipArgs args,
    AppLocalizations l10n,
  ) {
    final pointIndex = args.pointIndex?.toInt() ?? 0;
    final clickedPoint = args.dataPoints?[pointIndex];
    if (clickedPoint == null) return;

    // Date로 부터 환율 정보를 얻는다.
    final exchangeRate = getExchangeRate(clickedPoint.x);
    final usdtValue = getUsdtValue(clickedPoint.x);
    // 김치 프리미엄 계산은 USDT 값과 환율을 이용
    double kimchiPremiumValue;

    // 김프 매도/손절 일 경우 김치 프리미엄은 simulationResult의 usdExchageRateAtSell을 사용 계산
    if (args.header == l10n.aiSell ||
        args.header == l10n.kimchiPremiumSell ||
        args.header == l10n.kimchiPremiumStopLoss ||
        args.header == l10n.kimchiExitReasonTrendStop) {
      final simulationResult = getSimulationResult(clickedPoint.x);
      kimchiPremiumValue = simulationResult?.gimchiPremiumAtSell() ?? 0.0;
    } else if (args.header == l10n.aiBuy ||
        args.header == l10n.kimchiPremiumBuy) {
      final simulationResult = getSimulationResult(clickedPoint.x);
      kimchiPremiumValue = simulationResult?.gimchiPremiumAtBuy() ?? 0.0;
    } else {
      if (exchangeRate != 0) {
        kimchiPremiumValue = ((usdtValue - exchangeRate) / exchangeRate * 100);
      } else {
        kimchiPremiumValue = 0.0;
      }
    }

    final nfFx = NumberFormat(
      '#,##0.#',
      Localizations.localeOf(context).toLanguageTag(),
    );
    final localeTag = Localizations.localeOf(context).toLanguageTag();
    final fxLine =
        exchangeRate > 0
            ? '\n${l10n.exchangeRate}: ${nfFx.format(exchangeRate)}'
            : '';
    String newText =
        '${args.text}$fxLine\n${l10n.gimchiPremiem}: ${kimchiPremiumValue.toStringAsFixed(2)}%';

    final isUsdtSeries =
        args.header == l10n.usdt ||
        args.header == l10n.aiBuy ||
        args.header == l10n.aiSell ||
        args.header == l10n.kimchiPremiumBuy ||
        args.header == l10n.kimchiPremiumSell;
    if (isUsdtSeries && exchangeRate > 0) {
      final recLines = kimchiTradeRecommendLinesForTooltip(
        l10n: l10n,
        localeTag: localeTag,
        exchangeRate: exchangeRate,
      );
      if (recLines != null) {
        newText += '\n$recLines';
      }
    }

    // '환율' 시리즈의 툴팁에만 변동률 추가
    if (args.header == l10n.exchangeRate && pointIndex > 0) {
      final prevRate = widget.exchangeRates[pointIndex - 1].value;
      final currentRate = widget.exchangeRates[pointIndex].value;
      if (prevRate != 0) {
        final changePercent = (currentRate - prevRate) / prevRate * 100;
        final sign = changePercent >= 0 ? '+' : '';
        newText +=
            '\n${l10n.changeFromPreviousDay('$sign${changePercent.toStringAsFixed(2)}')}';
      }
    }
    // 툴팁 텍스트를 기존 텍스트에 김치 프리미엄 값을 추가
    args.text = newText;
  }

  void _autoZoomToAITrades() {
    if (showGimchiTrading &&
        aiTradeResults.isNotEmpty &&
        widget.usdtChartData.isNotEmpty) {
      // AI 매수/매도 날짜 리스트
      final allDates = [
        ...aiTradeResults.where((r) => r.buyDate != null).map((r) => r.buyDate),
        ...aiTradeResults
            .where((r) => r.sellDate != null)
            .map((r) => r.sellDate!),
      ];
      if (allDates.isNotEmpty) {
        allDates.sort();
        DateTime aiStart = allDates.first;
        DateTime aiEnd = allDates.last;

        // 여유를 위해 좌우로 2~3일 추가
        aiStart = aiStart.subtract(const Duration(days: 2));
        aiEnd = aiEnd.add(const Duration(days: 2));

        // 전체 차트 날짜 범위
        final chartStart = widget.usdtChartData.first.time;
        final chartEnd = widget.usdtChartData.last.time;
        final totalSpan =
            chartEnd.difference(chartStart).inMilliseconds.toDouble();
        final aiSpan = aiEnd.difference(aiStart).inMilliseconds.toDouble();

        // AI 매매 구간이 전체의 150%만 보이도록 줌 (여유 있게)
        final zoomFactor = (aiSpan / totalSpan) * 2; // 더 크게 줌인
        final zoomPosition = (aiStart
                    .difference(chartStart)
                    .inMilliseconds
                    .toDouble() /
                totalSpan)
            .clamp(0.0, 1.0);

        print('zoomFactor: $zoomFactor');
        print('zoomPosition: $zoomPosition');

        WidgetsBinding.instance.addPostFrameCallback((_) {
          _activeZoomPan.zoomToSingleAxis(
            primaryXAxis,
            zoomPosition,
            zoomFactor.clamp(0.01, 1.0), // 최소 5%까지 줌인 허용
          );
        });
      }
    }
  }

  Widget _buildCheckboxCard(AppLocalizations l10n) {
    final cs = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          width: double.infinity,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                cs.surfaceContainerHigh.withValues(alpha: 0.96),
                cs.surfaceContainerHighest.withValues(alpha: 0.88),
              ],
            ),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: cs.outline.withValues(alpha: 0.4),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: cs.primary.withValues(alpha: 0.12),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(_panelPadH, 12, _panelPadH, 12),
            child: Wrap(
              alignment: WrapAlignment.start,
              spacing: 16,
              runSpacing: 12,
              children: [
                CheckBoxItem(
                  value: showUsdt,
                  label: l10n.usdt,
                  color: const Color(0xFF7EB8FF),
                  onChanged: (val) {
                    setState(() => showUsdt = val ?? true);
                    _refitYForLastWindow();
                  },
                ),
                CheckBoxItem(
                  value: showExchangeRate,
                  label: l10n.exchangeRate,
                  color: const Color(0xFF86EFAC),
                  onChanged: (val) {
                    setState(() => showExchangeRate = val ?? true);
                    _refitYForLastWindow();
                  },
                ),
                CheckBoxItem(
                  value: showFxMa,
                  label: l10n.kimchiFxMaCheckboxLabel(
                    SimulationCondition.instance.kimchiFxTrendLookback,
                  ),
                  color: const Color(0xFF2DD4BF),
                  onChanged: (val) {
                    setState(() => showFxMa = val ?? false);
                    _refitYForLastWindow();
                  },
                ),
                CheckBoxItem(
                  value: showKimchiPremium,
                  label: l10n.kimchiPremium,
                  color: const Color(0xFFFBBF24),
                  onChanged: (val) {
                    setState(() => showKimchiPremium = val ?? true);
                    _refitYForLastWindow();
                  },
                ),
                CheckBoxItem(
                  value: showGimchiTrading,
                  label: l10n.kimchiPremiumBuySell,
                  color: const Color(0xFF5EEAD4),
                  onChanged: (val) async {
                    setState(() {
                      showGimchiTrading = val ?? false;
                    });
                    if (showGimchiTrading) {
                      setState(() {
                        showUsdt = true;
                        showKimchiPremium = false;
                        showExchangeRate = false;
                      });

                      final cap =
                          await SimulationCondition.instance
                              .getInitialCapitalKrw();
                      if (!mounted) return;
                      await KimchiFxDeltaStore.instance.ensureLoaded(
                        ApiService.shared,
                      );
                      final results = SimulationModel.gimchiSimulateResults(
                        widget.exchangeRates,
                        widget.strategyList,
                        widget.usdtMap,
                        initialKRW: cap,
                      );
                      setState(() {
                        aiTradeResults = results;
                      });
                      _autoZoomToAITrades();
                      _refitYForLastWindow();
                    } else {
                      setState(() {
                        aiTradeResults = [];
                      });
                      _refitYForLastWindow();
                    }
                  },
                ),
                // === 프리미엄 배경 PlotBand 표시/숨김 체크박스 + 도움말 버튼 추가 ===
                SizedBox(
                  height: 36, // 다른 CheckBoxItem 높이와 맞추기 (필요시 조정)
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      CheckBoxItem(
                        value: showKimchiPlotBands,
                        label: l10n.kimchiPremiumBackground,
                        color: const Color(0xFF7EB8FF),
                        onChanged: (val) {
                          setState(() {
                            showKimchiPlotBands = val ?? true;
                            if (showKimchiPlotBands) {
                              showKimchiPremium = false; // 배경이 켜지면 김치 프리미엄도 켜짐
                            }
                          });
                        },
                      ),
                      Container(
                        decoration: BoxDecoration(
                          color: cs.secondaryContainer.withValues(alpha: 0.55),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: cs.outline.withValues(alpha: 0.35),
                          ),
                        ),
                        child: IconButton(
                          icon: Icon(
                            Icons.help_outline,
                            color: cs.onSecondaryContainer,
                            size: 16,
                          ),
                          tooltip:
                              l10n.kimchiPremiumBackgroundDescriptionTooltip,
                          padding: const EdgeInsets.all(4),
                          constraints: const BoxConstraints(
                            minWidth: 24,
                            minHeight: 24,
                          ),
                          onPressed: () {
                            LiquidGlassDialog.show(
                              context: context,
                              title: Text(l10n.whatIsKimchiPremiumBackground),
                              content: Text(
                                l10n.kimchiPremiumBackgroundDescription,
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.of(context).pop(),
                                  child: Text(l10n.confirm),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // 환율 데이터를 날짜로 조회하는 함수 추가
  double getExchangeRate(DateTime date) {
    if (widget.hourlyGranularity) {
      for (final rate in widget.exchangeRates) {
        if (rate.time == date) return rate.value;
      }
      return 0.0;
    }
    // 일봉: 같은 날짜의 환율
    for (final rate in widget.exchangeRates) {
      if (rate.time.year == date.year &&
          rate.time.month == date.month &&
          rate.time.day == date.day) {
        return rate.value;
      }
    }
    return 0.0;
  }

  // USDT 데이터를 날짜로 조회하는 함수 추가
  double getUsdtValue(DateTime date) {
    if (widget.hourlyGranularity) {
      final bar = widget.usdtMap[date];
      if (bar != null) return bar.close;
      for (final usdt in widget.usdtChartData) {
        if (usdt.time == date) return usdt.close;
      }
      return 0.0;
    }
    for (final usdt in widget.usdtChartData) {
      if (usdt.time.year == date.year &&
          usdt.time.month == date.month &&
          usdt.time.day == date.day) {
        return usdt.close;
      }
    }
    return 0.0;
  }

  // 시뮬레이션 결과를 날짜로 조회하는 함수 추가
  SimulationResult? getSimulationResult(DateTime date) {
    for (final result in aiTradeResults) {
      if (result.buyDate != null) {
        final buyDate = result.buyDate;
        if (buyDate.year == date.year &&
            buyDate.month == date.month &&
            buyDate.day == date.day) {
          return result;
        }
      }
      if (result.sellDate != null) {
        final sellDate = result.sellDate!;
        if (sellDate.year == date.year &&
            sellDate.month == date.month &&
            sellDate.day == date.day) {
          return result;
        }
      }
    }
    return null;
  }

  List<PlotBand> getKimchiPlotBands() {
    List<PlotBand> kimchiPlotBands = [];
    DateTime bandStart = widget.kimchiPremium.first.time;

    double maxGimchRange = widget.kimchiMax - widget.kimchiMin;
    Color? previousColor;
    for (int i = 0; i < widget.kimchiPremium.length; i++) {
      final data = widget.kimchiPremium[i];
      double t = ((data.value - widget.kimchiMin) / maxGimchRange).clamp(
        0.0,
        1.0,
      );
      Color bandColor = Color.lerp(
        const Color(0xFF2563EB),
        const Color(0xFFDC2626),
        t,
      )!.withValues(alpha: 0.55);

      kimchiPlotBands.add(
        PlotBand(
          isVisible: true,
          start: bandStart,
          end: data.time,
          gradient: LinearGradient(
            colors: [(previousColor ?? bandColor), bandColor],
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
          ),
        ),
      );

      bandStart = data.time;
      previousColor = bandColor;
    }
    return kimchiPlotBands;
  }
}

class ChartOnlyPageModel {
  final List<ChartData> exchangeRates;
  final List<ChartData> kimchiPremium;
  final List<StrategyMap> strategyList;
  final Map<DateTime, USDTChartData> usdtMap;
  final List<USDTChartData> usdtChartData;
  final double kimchiMin;
  final double kimchiMax;

  ChartOnlyPageModel({
    required this.exchangeRates,
    required this.kimchiPremium,
    required this.strategyList,
    required this.usdtMap,
    required this.usdtChartData,
    required this.kimchiMin,
    required this.kimchiMax,
  });
}
