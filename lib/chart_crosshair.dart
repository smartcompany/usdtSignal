import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:intl/intl.dart';
import 'package:syncfusion_flutter_charts/charts.dart';

/// iOS/Android는 핀치 줌을 쓰므로 +/- 버튼은 웹·데스크톱만 표시.
bool get showChartZoomButtons {
  if (kIsWeb) return true;
  return defaultTargetPlatform != TargetPlatform.iOS &&
      defaultTargetPlatform != TargetPlatform.android;
}

/// 차트 ZoomPanBehavior.
/// [enablePanning]: 가이드가 꺼져 있을 때만 true — 줌 후 가려진 구간을 드래그로 이동.
ZoomPanBehavior createChartZoomPanBehavior({bool enablePanning = true}) {
  return ZoomPanBehavior(
    enablePinching: true,
    enablePanning: enablePanning,
    enableDoubleTapZooming: true,
    enableMouseWheelZooming: true,
    zoomMode: ZoomMode.x,
  );
}

/// 한 번 탭 → 가이드 표시, 다시 탭 → 숨김.
/// 가이드 ON + 드래그 → 점선 이동 / 가이드 OFF + 드래그 → 차트 팬.
///
/// Syncfusion `singleTap`은 숨김 토글과 충돌하므로 [ActivationMode.none]으로 직접 제어합니다.
class ChartGuideController {
  ChartGuideController({
    Color? lineColor,
    this.onVisibilityChanged,
  })
    : crosshair = CrosshairBehavior(
        enable: true,
        activationMode: ActivationMode.none,
        lineType: CrosshairLineType.both,
        lineDashArray: const <double>[5, 4],
        lineWidth: 1,
        lineColor: lineColor,
        shouldAlwaysShow: true,
      ) {
    trackball = TrackballBehavior(
      enable: true,
      activationMode: ActivationMode.none,
      lineType: TrackballLineType.none,
      tooltipDisplayMode: TrackballDisplayMode.groupAllPoints,
      shouldAlwaysShow: true,
      builder: _buildTooltip,
    );
  }

  /// 가이드 show/hide 시 팬 on/off 전환용 setState.
  final VoidCallback? onVisibilityChanged;

  final CrosshairBehavior crosshair;
  late final TrackballBehavior trackball;

  bool visible = false;
  bool _visibleAtTouchDown = false;
  bool _draggedThisGesture = false;
  Offset? _touchDown;
  /// 현재 가이드(점선) 픽셀 위치.
  Offset? _lastPosition;
  /// 이번 드래그 시작 시점의 가이드 위치 (손가락으로 점프하지 않고 델타만 적용).
  Offset? _guideAtDragStart;
  /// 이번 제스처 중 손가락이 움직인 최대 거리 (왕복해도 드래그로 인식).
  double _maxDragDistance = 0;
  /// 핀치/더블탭 줌 직후 pointer up이 탭으로 오인되어 가이드가 켜지는 것 방지.
  DateTime? _suppressShowUntil;

  static const double _tapSlop = 28;
  static const Duration _zoomSuppressDuration = Duration(milliseconds: 450);

  String usdtLabel = '';
  num? Function(DateTime time)? usdtPriceAt;
  String Function(DateTime time)? formatTime;
  String Function(num price)? formatPrice;
  Color? backgroundColor;
  Color? foregroundColor;

  void bind({
    required String usdtLabel,
    required num? Function(DateTime time) usdtPriceAt,
    required String Function(DateTime time) formatTime,
    required String Function(num price) formatPrice,
    Color? backgroundColor,
    Color? foregroundColor,
  }) {
    this.usdtLabel = usdtLabel;
    this.usdtPriceAt = usdtPriceAt;
    this.formatTime = formatTime;
    this.formatPrice = formatPrice;
    this.backgroundColor = backgroundColor;
    this.foregroundColor = foregroundColor;
  }

  void onTouchDown(ChartTouchInteractionArgs args) {
    final local = _toCrosshairLocal(args.position);
    _touchDown = local;
    _visibleAtTouchDown = visible;
    _draggedThisGesture = false;
    _maxDragDistance = 0;
    // 이미 보이는 가이드를 드래그할 때는 현재 위치에서 이어 이동
    _guideAtDragStart = visible ? _lastPosition : null;
  }

  void onTouchMove(ChartTouchInteractionArgs args) {
    if (!visible) return;
    if (_isShowSuppressed) return;
    final local = _toCrosshairLocal(args.position);
    final touchStart = _touchDown;
    if (touchStart != null) {
      final d = (local - touchStart).distance;
      if (d > _maxDragDistance) _maxDragDistance = d;
      if (_maxDragDistance > _tapSlop) {
        _draggedThisGesture = true;
      }
    }
    final guideStart = _guideAtDragStart ?? _lastPosition;
    if (touchStart == null || guideStart == null) {
      _lastPosition = local;
      _moveTo(local);
      return;
    }
    final next = guideStart + (local - touchStart);
    _lastPosition = next;
    _moveTo(next);
  }

  void onTouchUp(ChartTouchInteractionArgs args) {
    final local = _toCrosshairLocal(args.position);
    final start = _touchDown;
    final dragged = _draggedThisGesture || _maxDragDistance > _tapSlop;
    _touchDown = null;
    _guideAtDragStart = null;
    _draggedThisGesture = false;
    _maxDragDistance = 0;

    final dragDistance = start == null ? 0.0 : (local - start).distance;
    final isTap = !dragged && dragDistance <= _tapSlop;

    // 줌 제스처가 끝난 직후의 up은 탭으로 보지 않음
    if (_isShowSuppressed) {
      return;
    }

    if (_visibleAtTouchDown) {
      // 드래그(또는 드래그 중 손 뗌)면 유지. 짧은 탭만 숨김.
      if (isTap) {
        hide();
      } else {
        // 드래그 종료 후에도 마지막 위치에 다시 그려 깜빡임/소실 방지
        final p = _lastPosition;
        if (visible && p != null) _moveTo(p);
      }
      return;
    }

    // 가이드 꺼짐: 짧은 탭만 표시. 드래그는 차트 팬에 맡김.
    if (isTap) {
      show(local);
    }
  }

  /// 핀치·더블탭·버튼 줌 등 ZoomPan 이벤트. 가이드를 끄고 잠시 탭 표시를 막습니다.
  void onZoomEvent([ZoomPanArgs? _]) {
    // 가이드 드래그 중이면 줌 콜백으로 가이드를 끄지 않음
    if (_visibleAtTouchDown && (_draggedThisGesture || _maxDragDistance > 0)) {
      return;
    }
    _suppressShowUntil = DateTime.now().add(_zoomSuppressDuration);
    if (visible) {
      hide();
    }
  }

  bool get _isShowSuppressed {
    final until = _suppressShowUntil;
    if (until == null) return false;
    if (DateTime.now().isBefore(until)) return true;
    _suppressShowUntil = null;
    return false;
  }

  void show(Offset localPosition) {
    _lastPosition = localPosition;
    final wasVisible = visible;
    visible = true;
    if (!wasVisible) {
      // 팬 OFF로 바꾼 뒤 다음 프레임에 점선 표시 (rebuild에 안 지워지게)
      onVisibilityChanged?.call();
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (!visible) return;
        final p = _lastPosition;
        if (p != null) _moveTo(p);
      });
    } else {
      _moveTo(localPosition);
    }
  }

  void hide() {
    crosshair.hide();
    trackball.hide();
    _lastPosition = null;
    if (!visible) return;
    visible = false;
    // 팬 ON 복구
    onVisibilityChanged?.call();
  }

  void _moveTo(Offset localPosition) {
    crosshair.show(localPosition.dx, localPosition.dy, 'pixel');
    trackball.show(localPosition.dx, localPosition.dy, 'pixel');
  }

  /// ChartTouchInteraction 좌표(차트 영역) → Crosshair parentBox 좌표.
  /// 축·여백 때문에 변환 없이 쓰면 십자가 터치보다 오른쪽으로 어긋납니다.
  Offset _toCrosshairLocal(Offset chartAreaLocal) {
    final behavior = crosshair.parentBox;
    if (behavior == null || !behavior.attached || !behavior.hasSize) {
      return chartAreaLocal;
    }
    final parent = behavior.parent;
    if (parent is! RenderBox || !parent.hasSize) {
      return chartAreaLocal;
    }
    try {
      final global = parent.localToGlobal(chartAreaLocal);
      return behavior.globalToLocal(global);
    } catch (_) {
      return chartAreaLocal;
    }
  }

  Widget _buildTooltip(BuildContext context, TrackballDetails details) {
    final time = chartGuideDateTime(details);
    if (time == null) return const SizedBox.shrink();

    final price = usdtPriceAt?.call(time) ?? chartGuidePointPrice(details);
    final cs = Theme.of(context).colorScheme;
    final bg = backgroundColor ?? cs.inverseSurface;
    final fg = foregroundColor ?? cs.onInverseSurface;
    final timeText = formatTime?.call(time) ?? time.toLocal().toString();
    final lines = <String>[
      timeText,
      if (price != null)
        '$usdtLabel  ${formatPrice?.call(price) ?? price.toString()}',
    ];

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: bg.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(8),
      ),
      child: DefaultTextStyle(
        style: TextStyle(
          color: fg,
          fontSize: 12,
          fontWeight: FontWeight.w600,
          height: 1.35,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [for (final line in lines) Text(line)],
        ),
      ),
    );
  }
}

/// Crosshair 축 라벨: X는 날짜·시간, 주 Y축은 가격 포맷.
void formatChartCrosshairLabels(
  CrosshairRenderArgs args, {
  required bool hourlyGranularity,
  String? localeTag,
}) {
  final value = args.value;
  if (args.orientation == AxisOrientation.horizontal) {
    final time = _asDateTime(value);
    if (time == null) return;
    final pattern = hourlyGranularity ? 'yyyy-MM-dd HH:mm' : 'yyyy-MM-dd';
    args.text = DateFormat(pattern, localeTag).format(time.toLocal());
    return;
  }

  if (args.axisName == 'kimchiAxis') return;

  final num? n = value is num ? value : num.tryParse('$value');
  if (n == null) return;
  args.text = NumberFormat('###,##0.0', localeTag).format(n);
}

DateTime? chartGuideDateTime(TrackballDetails details) {
  final points = details.groupingModeInfo?.points;
  final point =
      (points != null && points.isNotEmpty) ? points.first : details.point;
  return _asDateTime(point?.x);
}

num? chartGuidePointPrice(TrackballDetails details) {
  final group = details.groupingModeInfo;
  if (group != null) {
    for (final point in group.points) {
      final y = point.close ?? point.y;
      if (y != null) return y;
    }
  }
  return details.point?.close ?? details.point?.y;
}

DateTime? _asDateTime(dynamic value) {
  if (value is DateTime) return value;
  if (value is num) {
    return DateTime.fromMillisecondsSinceEpoch(value.toInt());
  }
  return null;
}

/// 축 라벨(InteractiveTooltip) 공통 스타일.
InteractiveTooltip chartAxisInteractiveTooltip({
  bool enable = true,
  Color? color,
  Color? textColor,
}) {
  return InteractiveTooltip(
    enable: enable,
    color: color,
    textStyle: TextStyle(
      color: textColor,
      fontSize: 11,
      fontWeight: FontWeight.w600,
    ),
    borderRadius: 6,
    decimalPlaces: 1,
  );
}
