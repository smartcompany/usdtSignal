import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';
import 'package:intl/intl.dart';
import 'package:usdt_signal/ChartOnlyPage.dart'; // ChartOnlyPageModel import 추가
import 'package:share_plus/share_plus.dart';
import 'package:usdt_signal/api_service.dart';
import 'package:usdt_signal/kimchi_fx_delta.dart';
import 'package:usdt_signal/kimchi_fx_delta_client_tuning.dart';
import 'package:usdt_signal/kimchi_fx_delta_tuning_dialog.dart';
import 'package:usdt_signal/kimchi_strategy_explain.dart';
import 'package:usdt_signal/kimchi_fx_trend_intro.dart';
import 'package:usdt_signal/l10n/app_localizations.dart';
import 'package:usdt_signal/simulation_model.dart';
import 'utils.dart';
import 'dialogs/liquid_glass_dialog.dart';

String _kimchiFxDeltaMethodSubtitle(AppLocalizations loc) {
  final store = KimchiFxDeltaStore.instance;
  if (store.loadError != null) {
    return loc.kimchiFxDeltaLoadFailed;
  }
  String method;
  final saved = SimulationCondition.instance.kimchiFxDeltaClientTuning;
  if (saved != null) {
    method = saved.method;
  } else {
    final p = store.payload;
    if (p == null) return loc.kimchiFxDeltaMethodSubtitleLoading;
    method = p.method;
  }
  if (method == KimchiFxDeltaClientTuning.methodAffine) {
    return loc.kimchiFxDeltaMethodSubtitleAffine;
  }
  return loc.kimchiFxDeltaMethodSubtitleQuintiles;
}

/// 정수 원화 입력용: 숫자만 받아 천단위 구분자로 표시하고 커서 위치를 맞춥니다.
class _ThousandsSeparatorDigitsFormatter extends TextInputFormatter {
  _ThousandsSeparatorDigitsFormatter(this._fmt);
  final NumberFormat _fmt;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digitsOnly = newValue.text.replaceAll(RegExp(r'[^\d]'), '');
    if (digitsOnly.isEmpty) {
      return const TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
      );
    }

    var d = digitsOnly;
    if (d.length > 15) {
      d = d.substring(0, 15);
    }
    final n = int.tryParse(d);
    if (n == null) {
      return oldValue;
    }
    final formatted = _fmt.format(n);

    final sel = newValue.selection;
    int digitsBeforeCursor = d.length;
    if (sel.isValid && sel.baseOffset <= newValue.text.length) {
      final before = newValue.text.substring(0, sel.baseOffset);
      digitsBeforeCursor = before.replaceAll(RegExp(r'[^\d]'), '').length;
    }

    int newOffset = 0;
    if (digitsBeforeCursor > 0) {
      var digitCount = 0;
      for (var i = 0; i < formatted.length; i++) {
        final ch = formatted[i];
        if (ch == ',' || ch == ' ' || ch == '\u00a0') continue;
        digitCount++;
        if (digitCount == digitsBeforeCursor) {
          newOffset = i + 1;
          break;
        }
      }
      if (digitCount < digitsBeforeCursor) {
        newOffset = formatted.length;
      }
    }

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(
        offset: newOffset.clamp(0, formatted.length),
      ),
    );
  }
}

// ============================================================================
// 시뮬레이션 화면 테마 (다크/라이트 공통 ColorScheme)
// ============================================================================

class _SimUi {
  static const accentGradient = [Color(0xFF667EEA), Color(0xFF764BA2)];

  static List<Color> pageBackground(ColorScheme cs) => [
    cs.surface,
    cs.surfaceContainerLow,
    cs.surfaceContainerHigh,
  ];

  static List<Color> glassCardFill(ColorScheme cs) => [
    cs.surfaceContainerHigh.withValues(alpha: 0.96),
    cs.surfaceContainerHigh.withValues(alpha: 0.85),
  ];

  static Color glassBorder(ColorScheme cs) =>
      cs.outline.withValues(alpha: 0.42);

  static List<Color> glassCardFillLight(ColorScheme cs) => [
    cs.surfaceContainerHighest.withValues(alpha: 0.92),
    cs.surfaceContainerHighest.withValues(alpha: 0.78),
  ];
}

class _TitleStyles {
  static TextStyle appBarTitle(BuildContext context) => TextStyle(
    fontWeight: FontWeight.bold,
    color: Theme.of(context).colorScheme.onSurface,
  );

  static TextStyle sectionTitle(BuildContext context) => TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.bold,
    color: Theme.of(context).colorScheme.onSurface,
  );

  static TextStyle headerCardTitle(BuildContext context) => TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.bold,
    color: Theme.of(context).colorScheme.onSurface,
  );

  static TextStyle dialogTitle(BuildContext context) => TextStyle(
    fontWeight: FontWeight.bold,
    fontSize: 18,
    color: Theme.of(context).colorScheme.onSurface,
  );
}

class _BodyStyles {
  static TextStyle bodyText(BuildContext context) =>
      TextStyle(fontSize: 18, color: Theme.of(context).colorScheme.onSurface);

  static TextStyle labelText(BuildContext context) => TextStyle(
    fontSize: 16,
    color: Theme.of(context).colorScheme.onSurfaceVariant,
  );

  static TextStyle greyLabelText(BuildContext context) => TextStyle(
    fontSize: 16,
    color: Theme.of(context).colorScheme.onSurfaceVariant,
  );
}

class _ButtonStyles {
  static const smallButton = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.bold,
  );

  static TextStyle largeButton(BuildContext context) => TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.bold,
    color: Theme.of(context).colorScheme.onPrimary,
  );
}

class _CardStyles {
  static TextStyle cardTitle(BuildContext context) => TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.bold,
    color: Theme.of(context).colorScheme.onSurface,
  );

  static TextStyle cardDate(BuildContext context) => TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w500,
    color: Theme.of(context).colorScheme.onSurfaceVariant,
  );

  static TextStyle cardPrice(BuildContext context) => TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.bold,
    color: Theme.of(context).colorScheme.onSurface,
  );

  static TextStyle metricLabel(BuildContext context) => TextStyle(
    fontSize: 14,
    color: Theme.of(context).colorScheme.onSurfaceVariant,
    fontWeight: FontWeight.w600,
  );

  static TextStyle metricValue(BuildContext context) => TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.bold,
    color: Theme.of(context).colorScheme.onSurface,
  );

  static TextStyle headerCardValue(BuildContext context) => TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w600,
    color: Theme.of(context).colorScheme.onSurface,
  );
}

class _DialogStyles {
  static TextStyle sectionTitle(BuildContext context) => TextStyle(
    fontWeight: FontWeight.bold,
    fontSize: 15,
    color: Theme.of(context).colorScheme.onSurface,
  );

  static TextStyle bodyText(BuildContext context) => TextStyle(
    fontSize: 14,
    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.9),
  );
}

enum SimulationType { kimchi }

class SimulationPage extends StatefulWidget {
  final SimulationType simulationType;
  final Map<DateTime, USDTChartData> usdtMap;
  final List<StrategyMap> strategyList;
  final List<ChartData> usdExchangeRates;

  // ChartOnlyPageModel을 직접 받는 생성자 추가
  final ChartOnlyPageModel? chartOnlyPageModel;

  // Settings 데이터
  final Map<String, dynamic>? settings;

  /// 시간 봉 모드: 시뮬·전략 팝업 등 날짜 라벨에 년 대신 시각 포함.
  final bool hourlyGranularity;

  const SimulationPage({
    super.key,
    required this.simulationType,
    required this.usdtMap,
    required this.strategyList,
    required this.usdExchangeRates,
    this.chartOnlyPageModel,
    this.settings,
    this.hourlyGranularity = false,
  });

  static Future<void> _showKimchiFxRateHelpDialog(
    BuildContext context, {
    required String title,
    required String body,
  }) {
    return LiquidGlassDialog.show<void>(
      context: context,
      title: Text(title),
      content: SingleChildScrollView(
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(body, textAlign: TextAlign.start),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n(context).confirm),
        ),
      ],
    );
  }

  static Future<bool> showKimchiStrategyUpdatePopup(
    BuildContext context, {
    DateTime? defaultStartDate,
    DateTime? defaultEndDate,
    List<DateTime>? availableDates,
    bool hourlyDateLabels = false,
  }) async {
    await showKimchiFxTrendIntroOnceIfNeeded(context);
    if (!context.mounted) return false;

    final result = await showDialog<Map<String, Object?>>(
      context: context,
      builder: (context) {
        final fxIntFormat = NumberFormat(
          '#,##0',
          Localizations.localeOf(context).toLanguageTag(),
        );
        final fxBuyMaxCtrl = TextEditingController(
          text: fxIntFormat.format(
            SimulationCondition.instance.kimchiFxBuyMax.round(),
          ),
        );
        final fxSellMinCtrl = TextEditingController(
          text: fxIntFormat.format(
            SimulationCondition.instance.kimchiFxSellMin.round(),
          ),
        );
        final fxTrendLookbackCtrl = TextEditingController(
          text: SimulationCondition.instance.kimchiFxTrendLookback.toString(),
        );

        double buy = SimulationCondition.instance.kimchiBuyThreshold;
        double sell = SimulationCondition.instance.kimchiSellThreshold;
        bool useKimchiFxDeltaCorr =
            SimulationCondition.instance.kimchiFxDeltaCorrectionEnabled;
        bool useFxTrendFilter =
            SimulationCondition.instance.kimchiFxTrendFilterEnabled;
        final sortedDates = (availableDates ?? <DateTime>[]).toList()..sort();
        DateTime? startDate =
            SimulationCondition.instance.kimchiStartDate ?? defaultStartDate;
        DateTime? endDate =
            SimulationCondition.instance.kimchiEndDate ?? defaultEndDate;
        double rangeStart = 0;
        double rangeEnd =
            sortedDates.isNotEmpty ? (sortedDates.length - 1).toDouble() : 0;
        if (sortedDates.isNotEmpty) {
          final startIndex =
              startDate != null
                  ? sortedDates.indexWhere((d) => d.isSameDate(startDate!))
                  : -1;
          final endIndex =
              endDate != null
                  ? sortedDates.indexWhere((d) => d.isSameDate(endDate!))
                  : -1;
          rangeStart = (startIndex >= 0 ? startIndex : 0).toDouble();
          rangeEnd =
              (endIndex >= 0 ? endIndex : sortedDates.length - 1).toDouble();
        }

        return StatefulBuilder(
          builder: (context, setState) {
            return LiquidGlassDialog(
              title: Text(l10n(context).changeStrategy),
              content: SingleChildScrollView(
                child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Text(l10n(context).buyBase, maxLines: 2, softWrap: true),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          initialValue: buy.toString(),
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                            signed: true,
                          ),
                          decoration: const InputDecoration(
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          onChanged: (v) {
                            final n = double.tryParse(v);
                            if (n != null && n >= -10 && n <= 10) {
                              setState(() {
                                buy = n;
                              });
                            }
                          },
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.help_outline),
                        tooltip: l10n(context).kimchiFxRateLimitHelpTooltip,
                        onPressed: () {
                          _showKimchiFxRateHelpDialog(
                            context,
                            title: l10n(context).kimchiFxRateLimitHelpTitle,
                            body: l10n(context).kimchiBuyThresholdHelpBody,
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Text(l10n(context).sellBase, maxLines: 2, softWrap: true),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          initialValue: sell.toString(),
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                            signed: true,
                          ),
                          decoration: const InputDecoration(
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          onChanged: (v) {
                            final n = double.tryParse(v);
                            if (n != null && n >= -10 && n <= 10) {
                              setState(() {
                                sell = n;
                              });
                            }
                          },
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.help_outline),
                        tooltip: l10n(context).kimchiFxRateLimitHelpTooltip,
                        onPressed: () {
                          _showKimchiFxRateHelpDialog(
                            context,
                            title: l10n(context).kimchiFxRateLimitHelpTitle,
                            body: l10n(context).kimchiSellThresholdHelpBody,
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Checkbox(
                          value: useKimchiFxDeltaCorr,
                          onChanged: (v) {
                            setState(() {
                              useKimchiFxDeltaCorr = v ?? false;
                            });
                          },
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(l10n(context).kimchiFxDeltaCorrectionLabel),
                            Text(
                              _kimchiFxDeltaMethodSubtitle(l10n(context)),
                              style: Theme.of(
                                context,
                              ).textTheme.bodySmall?.copyWith(
                                color:
                                    Theme.of(
                                      context,
                                    ).colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed: () async {
                          final applied =
                              await openKimchiFxDeltaClientTuningDialog(
                                context,
                              );
                          if (applied == true && context.mounted) {
                            setState(() {});
                          }
                        },
                        child: Text(
                          l10n(context).kimchiFxDeltaTuningDetail,
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.help_outline),
                        tooltip: l10n(context).kimchiFxRateLimitHelpTooltip,
                        onPressed: () {
                          _showKimchiFxRateHelpDialog(
                            context,
                            title: l10n(context).kimchiFxRateLimitHelpTitle,
                            body: l10n(context).kimchiFxDeltaCorrectionHelpBody,
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Text(
                        l10n(context).kimchiFxBuyMaxLabel,
                        maxLines: 2,
                        softWrap: true,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: fxBuyMaxCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: false,
                            signed: false,
                          ),
                          inputFormatters: [
                            _ThousandsSeparatorDigitsFormatter(fxIntFormat),
                          ],
                          decoration: InputDecoration(
                            border: const OutlineInputBorder(),
                            isDense: true,
                            hintText: l10n(context).kimchiFxBuyMaxHint,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.help_outline),
                        tooltip: l10n(context).kimchiFxRateLimitHelpTooltip,
                        onPressed: () {
                          _showKimchiFxRateHelpDialog(
                            context,
                            title: l10n(context).kimchiFxRateLimitHelpTitle,
                            body: l10n(context).kimchiFxBuyMaxHelpBody,
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Text(
                        l10n(context).kimchiFxSellMinLabel,
                        maxLines: 2,
                        softWrap: true,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: fxSellMinCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: false,
                            signed: false,
                          ),
                          inputFormatters: [
                            _ThousandsSeparatorDigitsFormatter(fxIntFormat),
                          ],
                          decoration: InputDecoration(
                            border: const OutlineInputBorder(),
                            isDense: true,
                            hintText: l10n(context).kimchiFxSellMinHint,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.help_outline),
                        tooltip: l10n(context).kimchiFxRateLimitHelpTooltip,
                        onPressed: () {
                          _showKimchiFxRateHelpDialog(
                            context,
                            title: l10n(context).kimchiFxRateLimitHelpTitle,
                            body: l10n(context).kimchiFxSellMinHelpBody,
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Checkbox(
                          value: useFxTrendFilter,
                          onChanged: (v) {
                            setState(() {
                              useFxTrendFilter = v ?? false;
                            });
                          },
                        ),
                      ),
                      Expanded(
                        child: Text(l10n(context).kimchiFxTrendFilterLabel),
                      ),
                      IconButton(
                        icon: const Icon(Icons.help_outline),
                        tooltip: l10n(context).kimchiFxRateLimitHelpTooltip,
                        onPressed: () {
                          _showKimchiFxRateHelpDialog(
                            context,
                            title: l10n(context).kimchiFxRateLimitHelpTitle,
                            body: l10n(context).kimchiFxTrendFilterHelpBody,
                          );
                        },
                      ),
                    ],
                  ),
                  if (useFxTrendFilter) ...[
                    const SizedBox(height: 8),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Text(
                          l10n(context).kimchiFxTrendLookbackLabel,
                          maxLines: 2,
                          softWrap: true,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextFormField(
                            controller: fxTrendLookbackCtrl,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              border: const OutlineInputBorder(),
                              isDense: true,
                              hintText:
                                  l10n(context).kimchiFxTrendLookbackHint,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 20),
                  if (sortedDates.isNotEmpty) ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(l10n(context).kimchiStartDate),
                        Text(
                          startDate?.toSimulationUiString(hourlyDateLabels) ??
                              l10n(context).dash,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(l10n(context).kimchiEndDate),
                        Text(
                          endDate?.toSimulationUiString(hourlyDateLabels) ??
                              l10n(context).dash,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    RangeSlider(
                      values: RangeValues(rangeStart, rangeEnd),
                      min: 0,
                      max: (sortedDates.length - 1).toDouble(),
                      divisions: sortedDates.length - 1,
                      labels: RangeLabels(
                        startDate?.toSimulationUiString(hourlyDateLabels) ??
                            l10n(context).dash,
                        endDate?.toSimulationUiString(hourlyDateLabels) ??
                            l10n(context).dash,
                      ),
                      onChanged: (values) {
                        setState(() {
                          rangeStart = values.start.roundToDouble();
                          rangeEnd = values.end.roundToDouble();
                          final startIndex = rangeStart.toInt();
                          final endIndex = rangeEnd.toInt();
                          startDate = sortedDates[startIndex];
                          endDate = sortedDates[endIndex];
                        });
                      },
                    ),
                  ] else
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(l10n(context).kimchiStartDate),
                        Text(l10n(context).dash),
                      ],
                    ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed:
                          (defaultStartDate == null && defaultEndDate == null)
                              ? null
                              : () {
                                setState(() {
                                  startDate = defaultStartDate;
                                  endDate = defaultEndDate;
                                  if (sortedDates.isNotEmpty) {
                                    rangeStart = 0;
                                    rangeEnd =
                                        (sortedDates.length - 1).toDouble();
                                  }
                                });
                              },
                      child: Text(l10n(context).kimchiResetDateRange),
                    ),
                  ),
                ],
              ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(l10n(context).cancel),
                ),
                ElevatedButton(
                  onPressed: () {
                    final fxBuyDigits = fxBuyMaxCtrl.text.replaceAll(
                      RegExp(r'[^\d]'),
                      '',
                    );
                    final fxBuyParsed =
                        double.tryParse(fxBuyDigits) ??
                        SimulationCondition.defaultKimchiFxBuyMax;

                    final fxSellDigits = fxSellMinCtrl.text.replaceAll(
                      RegExp(r'[^\d]'),
                      '',
                    );
                    final fxSellParsed = double.tryParse(fxSellDigits) ?? 0.0;

                    final lookbackParsed =
                        int.tryParse(fxTrendLookbackCtrl.text.trim()) ??
                        SimulationCondition.defaultKimchiFxTrendLookback;

                    Navigator.of(context).pop({
                      'buy': buy,
                      'sell': sell,
                      'startDate': startDate,
                      'endDate': endDate,
                      'kimchiFxBuyMax': fxBuyParsed,
                      'kimchiFxSellMin': fxSellParsed,
                      'kimchiFxDeltaCorrection': useKimchiFxDeltaCorr,
                      'kimchiFxTrendFilterEnabled': useFxTrendFilter,
                      'kimchiFxTrendLookback': lookbackParsed,
                    });
                  },
                  child: Text(l10n(context).confirm),
                ),
              ],
            );
          },
        );
      },
    );

    if (result != null) {
      final buy = result['buy'] as double;
      final sell = result['sell'] as double;
      final startDate = result['startDate'] as DateTime?;
      final endDate = result['endDate'] as DateTime?;
      final kimchiFxBuyMax =
          (result['kimchiFxBuyMax'] as num?)?.toDouble() ??
          SimulationCondition.defaultKimchiFxBuyMax;
      final kimchiFxSellMin =
          (result['kimchiFxSellMin'] as num?)?.toDouble() ?? 0.0;
      final kimchiFxDeltaCorrection =
          result['kimchiFxDeltaCorrection'] as bool? ?? false;
      final kimchiFxTrendFilterEnabled =
          result['kimchiFxTrendFilterEnabled'] as bool? ??
          SimulationCondition.defaultKimchiFxTrendFilterEnabled;
      final kimchiFxTrendLookback =
          (result['kimchiFxTrendLookback'] as num?)?.toInt() ??
          SimulationCondition.defaultKimchiFxTrendLookback;

      final isSuccess = await ApiService.shared.saveAndSyncUserData({
        UserDataKey.gimchiBuyPercent: buy,
        UserDataKey.gimchiSellPercent: sell,
        UserDataKey.gimchiFxBuyMax: kimchiFxBuyMax,
        UserDataKey.gimchiFxSellMin: kimchiFxSellMin,
        UserDataKey.kimchiFxDeltaCorrection: kimchiFxDeltaCorrection,
        UserDataKey.kimchiFxTrendFilterEnabled: kimchiFxTrendFilterEnabled,
        UserDataKey.kimchiFxTrendLookback: kimchiFxTrendLookback,
      });

      if (isSuccess) {
        await SimulationCondition.instance.saveKimchiBuyThreshold(buy);
        await SimulationCondition.instance.saveKimchiSellThreshold(sell);
        await SimulationCondition.instance.saveKimchiDateRange(
          startDate: startDate,
          endDate: endDate,
        );
        await SimulationCondition.instance.saveKimchiFxBuyMax(kimchiFxBuyMax);
        await SimulationCondition.instance.saveKimchiFxSellMin(kimchiFxSellMin);
        await SimulationCondition.instance.putKimchiFxDeltaCorrectionPrefs(
          kimchiFxDeltaCorrection,
        );
        await SimulationCondition.instance.saveKimchiFxTrendFilterEnabled(
          kimchiFxTrendFilterEnabled,
        );
        await SimulationCondition.instance.saveKimchiFxTrendLookback(
          kimchiFxTrendLookback,
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n(context).failedToSaveSettings)),
        );
      }

      return isSuccess;
    }
    return false;
  }

  @override
  State<SimulationPage> createState() => _SimulationPageState();
}

class _SimulationPageState extends State<SimulationPage>
    with SingleTickerProviderStateMixin {
  List<StrategyMap>? strategies;
  List<SimulationResult> results = [];
  bool loading = true;
  String? error;
  bool isCardExpanded = true; // 카드 확장/축소 상태

  /// null: 아직 prefs 로드 전. `false`이면 전략 설정에 «NEW» 표시.
  bool? _fxTrendIntroSeen;

  // 소수점 4자리까지 표시하는 포맷
  final NumberFormat krwFormat = NumberFormat("#,##0.#", "ko_KR");
  double totalProfitRate = 0; // 총 수익률 변수 추가
  double _initialCapitalKrw = 1000000;

  /// 일별 장부 평가금 기준 최대 낙폭(%). `simulateResults` / `gimchiSimulateResults`와 동일 정의.
  double _maxDrawdownPercent = 0;

  final ScrollController _scrollController = ScrollController();
  bool _showScrollToTop = false;

  static const double _scrollToTopThreshold = 320;

  String _simDateLabel(DateTime? d, {String empty = "-"}) {
    if (d == null) {
      return empty;
    }
    return d.toSimulationUiString(widget.hourlyGranularity);
  }

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    loadKimchiFxTrendIntroSeen().then((seen) {
      if (!mounted) return;
      setState(() => _fxTrendIntroSeen = seen);
    });
    runSimulation();
  }

  void _onScroll() {
    final show = _scrollController.hasClients &&
        _scrollController.offset > _scrollToTopThreshold;
    if (show != _showScrollToTop) {
      setState(() => _showScrollToTop = show);
    }
  }

  void _scrollToTop() {
    if (!_scrollController.hasClients) return;
    _scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> runSimulation() async {
    setState(() {
      loading = true;
      error = null;
    });

    try {
      // apiService 대신 생성자에서 받은 데이터 사용
      final usdtMap = widget.usdtMap;
      final usdExchangeRates = widget.usdExchangeRates;
      final strategyList = widget.strategyList;

      // Settings에서 수수료 정보 추출
      double? buyFee;
      double? sellFee;
      if (widget.settings != null) {
        final upbitFees =
            widget.settings!['upbit_fees'] as Map<String, dynamic>?;
        if (upbitFees != null) {
          buyFee = (upbitFees['buy_fee'] as num?)?.toDouble();
          sellFee = (upbitFees['sell_fee'] as num?)?.toDouble();
          print('시뮬레이션 수수료 설정: buyFee=$buyFee%, sellFee=$sellFee%');
        } else {
          print('시뮬레이션 수수료 설정: upbit_fees가 null입니다.');
        }
      } else {
        print('시뮬레이션 수수료 설정: settings가 null입니다.');
      }

      final initial = await SimulationCondition.instance.getInitialCapitalKrw();

      await KimchiFxDeltaStore.instance.ensureLoaded(ApiService.shared);
      if (SimulationCondition.instance.kimchiFxDeltaCorrectionEnabled &&
          KimchiFxDeltaStore.instance.effectivePayload == null) {
        if (!mounted) return;
        setState(() {
          loading = false;
          error = AppLocalizations.of(context)!.kimchiFxDeltaLoadFailed;
        });
        return;
      }
      final dailyEquity = <double>[];
      final simResults = SimulationModel.gimchiSimulateResults(
        usdExchangeRates,
        strategyList,
        usdtMap,
        initialKRW: initial,
        buyFee: buyFee,
        sellFee: sellFee,
        dailyEquityOut: dailyEquity,
      );
      final mdd = SimulationModel.maxDrawdownPercent(dailyEquity);

      setState(() {
        _initialCapitalKrw = initial;
        strategies = List<StrategyMap>.from(strategyList);
        results = simResults;
        _maxDrawdownPercent = mdd;
        loading = false;
      });
    } catch (e) {
      print('Error during simulation: $e');
      setState(() {
        error = e.toString();
        loading = false;
        _maxDrawdownPercent = 0;
      });
    }
  }

  Future<void> _onEditInitialCapital() async {
    final intFormat = NumberFormat(
      '#,##0',
      Localizations.localeOf(context).toLanguageTag(),
    );
    final controller = TextEditingController(
      text: intFormat.format(_initialCapitalKrw.round()),
    );
    try {
      final result = await LiquidGlassDialog.show<double?>(
        context: context,
        barrierDismissible: false,
        title: Text(l10n(context).editInitialCapitalTitle),
        content: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n(context).editInitialCapitalHint,
                style: _BodyStyles.labelText(context),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: false,
                  signed: false,
                ),
                inputFormatters: [
                  _ThousandsSeparatorDigitsFormatter(intFormat),
                ],
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n(context).cancel),
          ),
          TextButton(
            onPressed: () {
              final raw =
                  controller.text.replaceAll(RegExp(r'[^\d]'), '').trim();
              final v = double.tryParse(raw);
              if (v == null || v < 10000 || v > 1000000000) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(l10n(context).initialCapitalInvalid)),
                );
                return;
              }
              Navigator.of(context).pop(v);
            },
            child: Text(l10n(context).confirm),
          ),
        ],
      );
      if (result != null && mounted) {
        await SimulationCondition.instance.saveSimulationInitialKrw(result);
        if (!mounted) return;
        await runSimulation();
      }
    } finally {
      controller.dispose();
    }
  }

  // 이전 AI 전략을 찾는 헬퍼 함수
  StrategyMap? _findPreviousAIStrategy(DateTime targetDate) {
    if (strategies == null || strategies!.isEmpty) return null;

    // 날짜를 내림차순으로 정렬 (최신순)
    final sortedStrategies = List<StrategyMap>.from(strategies!)..sort((a, b) {
      final dateA = DateTime.parse(a['analysis_date']);
      final dateB = DateTime.parse(b['analysis_date']);
      return dateB.compareTo(dateA);
    });

    // targetDate보다 이전 날짜 중에서 가장 가까운 전략을 찾기
    for (final strategy in sortedStrategies) {
      final strategyDate = DateTime.parse(strategy['analysis_date']);
      if (strategyDate.isBefore(targetDate)) {
        return strategy;
      }
    }

    return null; // 이전 전략이 없으면 null 반환
  }

  Future<void> _showStrategyDialog(
    BuildContext context,
    DateTime date, {
    double? usdKrwHint,
  }) async {
    if (widget.simulationType == SimulationType.kimchi &&
        SimulationCondition.instance.kimchiFxDeltaCorrectionEnabled) {
      await KimchiFxDeltaStore.instance.ensureLoaded(ApiService.shared);
    }
    if (!context.mounted) return;

    final (buyThreshold, sellThreshold) = SimulationModel.getKimchiThresholds();

    final fxForExplain =
        (usdKrwHint != null && usdKrwHint > 0)
            ? usdKrwHint
            : lookupUsdKrwForKimchiDialog(
              rates: widget.usdExchangeRates,
              date: date,
              hourlyGranularity: widget.hourlyGranularity,
            );

    await showDialog(
      context: context,
      builder: (BuildContext context) {
        final cs = Theme.of(context).colorScheme;
        return Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: _SimUi.glassCardFill(cs),
                  ),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: _SimUi.glassBorder(cs), width: 1.5),
                  boxShadow: [
                    BoxShadow(
                      color: cs.primary.withValues(alpha: 0.22),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 16,
                    horizontal: 20,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            '${date.toSimulationUiString(widget.hourlyGranularity)} ${l10n(context).strategy}',
                            style: _TitleStyles.dialogTitle(
                              context,
                            ).copyWith(fontSize: 18),
                          ),
                          const Spacer(),
                          IconButton(
                            icon: Icon(
                              Icons.close,
                              color: cs.primary,
                              size: 22,
                            ),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            onPressed: () => Navigator.of(context).pop(),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      SingleChildScrollView(
                        child: buildKimchiStrategyExplanationContent(
                          context: context,
                          l10n: l10n(context),
                          buyBase: buyThreshold,
                          sellBase: sellThreshold,
                          fx: fxForExplain,
                        ),
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: () => Navigator.of(context).pop(),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: cs.primary,
                            foregroundColor: cs.onPrimary,
                          ),
                          child: Text(l10n(context).close),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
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
    await runSimulation();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: cs.surface,
      appBar: AppBar(
        title: Text(
          l10n(context).gimchBaseTrade,
          style: _TitleStyles.appBarTitle(context),
        ),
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
                ),
              ),
            ),
          ),
        ],
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: _SimUi.pageBackground(cs),
          ),
        ),
        child: SafeArea(
          child:
              loading
                  ? Center(child: CircularProgressIndicator(color: cs.primary))
                  : error != null
                  ? Center(
                    child: Text(
                      '${l10n(context).error}: $error',
                      style: TextStyle(color: cs.error),
                      textAlign: TextAlign.center,
                    ),
                  )
                  : Stack(
                    children: [
                      SingleChildScrollView(
                        controller: _scrollController,
                        padding: const EdgeInsets.all(16.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildHeaderCard(context),
                            const SizedBox(height: 24),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    l10n(context).tradeTimeline,
                                    style: _TitleStyles.sectionTitle(context),
                                  ),
                                ),
                                if (widget.chartOnlyPageModel != null)
                                  OutlinedButton.icon(
                                    icon: Icon(
                                      Icons.show_chart,
                                      color: cs.primary,
                                      size: 16,
                                    ),
                                    label: Text(
                                      l10n(context).seeWithChart,
                                      style: _ButtonStyles.smallButton.copyWith(
                                        color: cs.primary,
                                      ),
                                    ),
                                    style: OutlinedButton.styleFrom(
                                      side: BorderSide(
                                        color: cs.primary.withValues(
                                          alpha: 0.85,
                                        ),
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 6,
                                      ),
                                      minimumSize: const Size(0, 32),
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                    ),
                                    onPressed:
                                        loading ? null : _openChartOnlyPage,
                                  ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            if (results.isEmpty)
                              Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(24.0),
                                  child: Text(
                                    l10n(context).noStrategyData,
                                    style: TextStyle(
                                      color: cs.onSurfaceVariant,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                              )
                            else
                              ...results.expand((r) {
                                List<Widget> widgets = [
                                  _buildBuyCard(context, r),
                                ];
                                if (r.sellDate != null) {
                                  widgets.add(const SizedBox(height: 12));
                                  widgets.add(_buildSellCard(context, r));
                                }
                                // 매도가 있든 없든 평가금액 표시
                                widgets.add(const SizedBox(height: 12));
                                widgets.add(_buildResultCard(context, r));
                                widgets.add(const SizedBox(height: 12));
                                return widgets;
                              }),
                          ],
                        ),
                      ),
                      Positioned(
                        right: 16,
                        bottom: 16,
                        child: IgnorePointer(
                          ignoring: !_showScrollToTop,
                          child: AnimatedOpacity(
                            opacity: _showScrollToTop ? 1 : 0,
                            duration: const Duration(milliseconds: 200),
                            child: AnimatedScale(
                              scale: _showScrollToTop ? 1 : 0.85,
                              duration: const Duration(milliseconds: 200),
                              curve: Curves.easeOutCubic,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (widget.chartOnlyPageModel != null) ...[
                                    FloatingActionButton.extended(
                                      heroTag: 'simulation_see_chart',
                                      tooltip: l10n(context).seeWithChart,
                                      elevation: 2,
                                      highlightElevation: 4,
                                      backgroundColor: cs.primaryContainer
                                          .withValues(alpha: 0.72),
                                      foregroundColor: cs.onPrimaryContainer,
                                      onPressed: _openChartOnlyPage,
                                      icon: const Icon(
                                        Icons.show_chart,
                                        size: 20,
                                      ),
                                      label: Text(
                                        l10n(context).seeWithChart,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                  ],
                                  FloatingActionButton.small(
                                    heroTag: 'simulation_scroll_to_top',
                                    tooltip: l10n(context).scrollToTop,
                                    elevation: 2,
                                    highlightElevation: 4,
                                    backgroundColor: cs.primaryContainer
                                        .withValues(alpha: 0.72),
                                    foregroundColor: cs.onPrimaryContainer,
                                    onPressed: _scrollToTop,
                                    child: const Icon(
                                      Icons.keyboard_arrow_up,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
        ),
      ),
    );
  }

  void _openChartOnlyPage() {
    final model = widget.chartOnlyPageModel;
    if (model == null) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder:
            (_) => ChartOnlyPage.fromModel(
              model,
              initialShowGimchiTrading: true,
              hourlyGranularity: widget.hourlyGranularity,
            ),
        fullscreenDialog: true,
      ),
    );
  }

  /// iPad 등에서 popover 앵커용. 버튼 위젯의 [context]를 넘기세요.
  Rect _sharePositionOrigin(BuildContext originContext) {
    final box = originContext.findRenderObject() as RenderBox?;
    if (box != null && box.hasSize) {
      final r = box.localToGlobal(Offset.zero) & box.size;
      if (r.width > 0 && r.height > 0) return r;
    }
    final s = MediaQuery.sizeOf(originContext);
    return Rect.fromCenter(
      center: Offset(s.width / 2, s.height / 2),
      width: 1,
      height: 1,
    );
  }

  String _shareSimulationHeadline(AppLocalizations loc) {
    final appName = loc.usdt_signal;
    final mode = loc.kimchiSimulatedTradeTitle;
    return '$appName · $mode';
  }

  /// iOS share_plus는 text 전용일 때 [LPLinkMetadata]에 이미지를 넣지 않아 공유 시트가
  /// 기본 격자 아이콘만 씀. 이미지 파일을 같이 넘기면 아이콘 미리보기가 붙음.
  Future<XFile?> _iosSharePreviewIconAsset() async {
    if (!Platform.isIOS) return null;
    try {
      final data = await rootBundle.load('assets/icon/app_icon.png');
      final bytes = data.buffer.asUint8List();
      final dir = await getTemporaryDirectory();
      final path = '${dir.path}/share_app_icon_${const Uuid().v4()}.png';
      await File(path).writeAsBytes(bytes);
      return XFile(path, mimeType: 'image/png');
    } catch (_) {
      return null;
    }
  }

  String _buildShareSimulationBody(AppLocalizations loc) {
    final headline = _shareSimulationHeadline(loc);
    final cap = '₩${krwFormat.format(_initialCapitalKrw.round())}';
    final url = ApiService.shared.downloadUrl;
    if (results.isEmpty) {
      return [
        headline,
        loc.initialCapital(cap),
        '${loc.tradingPerioid}: ${loc.dash}',
        '${loc.totalGain}: ${loc.dash}',
        '${loc.annualAvgReturn}: ${loc.dash}',
        '${loc.stackedFinalKRW}: ${loc.dash}',
        '${loc.simulationMdd}: ${loc.dash}',
        url,
      ].join('\n');
    }
    final startDate = _simDateLabel(results.first.buyDate, empty: '');
    final endDate = _simDateLabel(results.last.analysisDate, empty: '');
    final period = '$startDate - $endDate';
    final compound = SimulationCondition.instance.simulationCompoundInterest;
    final endWealth = SimulationModel.totalEndingWealthKrw(
      results,
      _initialCapitalKrw,
      useCompoundInterest: compound,
    );
    final totalGain = endWealth - _initialCapitalKrw;
    final totalGainPct = SimulationModel.totalReturnPercent(
      results,
      _initialCapitalKrw,
      useCompoundInterest: compound,
    );
    final gainLine =
        '${totalGain >= 0 ? '+' : ''}${krwFormat.format(totalGain.round())} '
        '(${totalGainPct >= 0 ? '+' : ''}${totalGainPct.toStringAsFixed(2)}%)';
    var annualYieldLine = '0.00%';
    final annualYield = SimulationModel.calculateAnnualYield(
      results,
      initialKRW: _initialCapitalKrw,
      useCompoundInterest: compound,
    );
    if (!annualYield.isNaN && !annualYield.isInfinite && annualYield != 0.0) {
      annualYieldLine =
          '${annualYield >= 0 ? '+' : ''}${annualYield.toStringAsFixed(2)}%';
    }
    final finalKrw = '₩${krwFormat.format(endWealth.round())}';
    final mddLine =
        '${loc.simulationMdd}: ${_maxDrawdownPercent.toStringAsFixed(2)}%';
    return [
      headline,
      loc.initialCapital(cap),
      '${loc.tradingPerioid}: $period',
      '${loc.totalGain}: $gainLine',
      '${loc.annualAvgReturn}: $annualYieldLine',
      '${loc.stackedFinalKRW}: $finalKrw',
      mddLine,
      url,
    ].join('\n');
  }

  Future<void> _shareSimulationResults(BuildContext originContext) async {
    if (loading) return;
    final loc = l10n(originContext);
    final text = _buildShareSimulationBody(loc);
    final title = _shareSimulationHeadline(loc);
    final shareOrigin = _sharePositionOrigin(originContext);
    final previewIcon = await _iosSharePreviewIconAsset();
    if (!mounted) return;
    await SharePlus.instance.share(
      ShareParams(
        text: text,
        title: title,
        files: previewIcon != null ? [previewIcon] : null,
        sharePositionOrigin: shareOrigin,
      ),
    );
  }

  Future<void> _onCompoundInterestChanged(bool? value) async {
    if (value == null || loading) return;
    final ok = await SimulationCondition.instance
        .saveSimulationCompoundInterest(value);
    if (!mounted) return;
    if (ok) {
      await runSimulation();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n(context).failedToSaveSettings)),
      );
    }
  }

  Widget _buildHeaderCard(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: _SimUi.glassCardFillLight(cs),
            ),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: _SimUi.glassBorder(cs), width: 1.5),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.35),
                blurRadius: 20,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(20.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: _SimUi.accentGradient,
                        ),
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: _SimUi.accentGradient[0].withValues(
                              alpha: 0.35,
                            ),
                            blurRadius: 8,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Icon(
                        Icons.trending_up,
                        color: cs.onPrimary,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  l10n(context).kimchiSimulatedTradeTitle,
                                  style: _TitleStyles.headerCardTitle(context),
                                ),
                              ),
                              IconButton(
                                tooltip:
                                    l10n(
                                      context,
                                    ).kimchiSimulatedTradeHelpTooltip,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(
                                  minWidth: 32,
                                  minHeight: 32,
                                ),
                                icon: Icon(
                                  Icons.help_outline,
                                  size: 20,
                                  color: cs.onSurfaceVariant,
                                ),
                                onPressed:
                                    () => _showKimchiSimulatedTradeHelpDialog(
                                      context,
                                    ),
                              ),
                              Builder(
                                builder: (btnContext) {
                                  return IconButton(
                                    tooltip:
                                        l10n(context).shareSimulationButton,
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(
                                      minWidth: 32,
                                      minHeight: 32,
                                    ),
                                    icon: Icon(
                                      Icons.ios_share,
                                      size: 20,
                                      color: cs.primary,
                                    ),
                                    onPressed:
                                        loading
                                            ? null
                                            : () => _shareSimulationResults(
                                              btnContext,
                                            ),
                                  );
                                },
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  l10n(context).initialCapital(
                                    '₩${krwFormat.format(_initialCapitalKrw.round())}',
                                  ),
                                  style: _BodyStyles.labelText(context),
                                ),
                              ),
                              IconButton(
                                tooltip: l10n(context).editInitialCapitalTitle,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(
                                  minWidth: 32,
                                  minHeight: 32,
                                ),
                                icon: Icon(
                                  Icons.edit_outlined,
                                  size: 20,
                                  color: cs.primary,
                                ),
                                onPressed: _onEditInitialCapital,
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              SizedBox(
                                width: 28,
                                height: 28,
                                child: Checkbox(
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  visualDensity: VisualDensity.compact,
                                  value:
                                      SimulationCondition
                                          .instance
                                          .simulationCompoundInterest,
                                  onChanged:
                                      loading
                                          ? null
                                          : _onCompoundInterestChanged,
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  l10n(context).simulationCompoundInterestTitle,
                                  style: _BodyStyles.labelText(
                                    context,
                                  ).copyWith(fontWeight: FontWeight.w600),
                                ),
                              ),
                              IconButton(
                                tooltip:
                                    l10n(
                                      context,
                                    ).simulationCompoundInterestHelpTooltip,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(
                                  minWidth: 32,
                                  minHeight: 32,
                                ),
                                icon: Icon(
                                  Icons.help_outline,
                                  size: 20,
                                  color: cs.onSurfaceVariant,
                                ),
                                onPressed:
                                    loading
                                        ? null
                                        : () => _showCompoundInterestHelpDialog(
                                          context,
                                        ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                // 차트 라인 (플레이스홀더)
                Container(
                  height: 3,
                  width: 100,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: _SimUi.accentGradient,
                    ),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 20),
                // Period
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      l10n(context).tradingPerioid,
                      style: _BodyStyles.greyLabelText(context),
                    ),
                    Builder(
                      builder: (context) {
                        if (results.isEmpty) return const Text("-");
                        final startDate = _simDateLabel(
                          results.first.buyDate,
                          empty: "",
                        );
                        final endDate = _simDateLabel(
                          results.last.analysisDate,
                          empty: "",
                        );
                        return Text(
                          "$startDate - $endDate",
                          style: _CardStyles.headerCardValue(context),
                        );
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                // Total Gain
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      l10n(context).totalGain,
                      style: _BodyStyles.greyLabelText(context),
                    ),
                    Builder(
                      builder: (context) {
                        if (results.isEmpty) {
                          return const Text("-");
                        }
                        final compound =
                            SimulationCondition
                                .instance
                                .simulationCompoundInterest;
                        final endWealth = SimulationModel.totalEndingWealthKrw(
                          results,
                          _initialCapitalKrw,
                          useCompoundInterest: compound,
                        );
                        final double totalGain = endWealth - _initialCapitalKrw;
                        final double totalGainPercent =
                            SimulationModel.totalReturnPercent(
                              results,
                              _initialCapitalKrw,
                              useCompoundInterest: compound,
                            );
                        return RichText(
                          text: TextSpan(
                            children: [
                              TextSpan(
                                text:
                                    "${totalGain >= 0 ? '+' : ''}${krwFormat.format(totalGain.round())} ",
                                style: _CardStyles.cardPrice(context).copyWith(
                                  color:
                                      totalGain >= 0
                                          ? const Color(0xFF4ADE80)
                                          : const Color(0xFFF87171),
                                ),
                              ),
                              TextSpan(
                                text:
                                    "(${totalGainPercent.toStringAsFixed(2)}%)",
                                style: _CardStyles.headerCardValue(
                                  context,
                                ).copyWith(
                                  color:
                                      totalGain >= 0
                                          ? const Color(0xFF4ADE80)
                                          : const Color(0xFFF87171),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                // Estimated annual yield
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      l10n(context).extimatedYearGain,
                      style: _BodyStyles.greyLabelText(context),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Builder(
                          builder: (context) {
                            if (results.isEmpty) {
                              return Text(
                                "-",
                                style: _CardStyles.headerCardValue(context),
                              );
                            }
                            final compound =
                                SimulationCondition
                                    .instance
                                    .simulationCompoundInterest;
                            final annualYield =
                                SimulationModel.calculateAnnualYield(
                                  results,
                                  initialKRW: _initialCapitalKrw,
                                  useCompoundInterest: compound,
                                );
                            if (annualYield.isNaN ||
                                annualYield.isInfinite ||
                                annualYield == 0.0) {
                              return Text(
                                "0.00%",
                                style: _CardStyles.headerCardValue(context),
                              );
                            }
                            return Text(
                              "${annualYield.toStringAsFixed(2)}%",
                              style: _CardStyles.headerCardValue(
                                context,
                              ).copyWith(
                                color:
                                    annualYield >= 0
                                        ? const Color(0xFF4ADE80)
                                        : const Color(0xFFF87171),
                              ),
                            );
                          },
                        ),
                        IconButton(
                          tooltip: l10n(context).extimatedYearGain,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          icon: Icon(
                            Icons.help_outline,
                            size: 20,
                            color: cs.onSurfaceVariant,
                          ),
                          onPressed:
                              loading
                                  ? null
                                  : () => _showAnnualYieldInfoDialog(context),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                // Stacked Final KRW (누적 최종 원화)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      l10n(context).stackedFinalKRW,
                      style: _BodyStyles.greyLabelText(context),
                    ),
                    Builder(
                      builder: (context) {
                        if (results.isEmpty) return const Text("-");
                        final compound =
                            SimulationCondition
                                .instance
                                .simulationCompoundInterest;
                        final endWealth = SimulationModel.totalEndingWealthKrw(
                          results,
                          _initialCapitalKrw,
                          useCompoundInterest: compound,
                        );
                        return Text(
                          "₩${krwFormat.format(endWealth.round())}",
                          style: _CardStyles.headerCardValue(context),
                        );
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      l10n(context).simulationMdd,
                      style: _BodyStyles.greyLabelText(context),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Builder(
                          builder: (context) {
                            if (results.isEmpty) {
                              return Text(
                                "-",
                                style: _CardStyles.headerCardValue(context),
                              );
                            }
                            return Text(
                              "${_maxDrawdownPercent.toStringAsFixed(2)}%",
                              style: _CardStyles.headerCardValue(context),
                            );
                          },
                        ),
                        IconButton(
                          tooltip: l10n(context).simulationMddHelpTooltip,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          icon: Icon(
                            Icons.help_outline,
                            size: 20,
                            color: cs.onSurfaceVariant,
                          ),
                          onPressed:
                              loading
                                  ? null
                                  : () => _showMddHelpDialog(context),
                        ),
                      ],
                    ),
                  ],
                ),
                // 수수료 적용 여부 표시
                Builder(
                  builder: (context) {
                    if (widget.settings == null) return const SizedBox.shrink();
                    final upbitFees =
                        widget.settings!['upbit_fees'] as Map<String, dynamic>?;
                    if (upbitFees == null) return const SizedBox.shrink();
                    final buyFee = (upbitFees['buy_fee'] as num?)?.toDouble();
                    final sellFee = (upbitFees['sell_fee'] as num?)?.toDouble();
                    if (buyFee == null || sellFee == null)
                      return const SizedBox.shrink();

                    return Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Row(
                        children: [
                          Icon(
                            Icons.info_outline,
                            size: 14,
                            color: cs.onSurfaceVariant,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            l10n(context).upbitFeeApplied(buyFee, sellFee),
                            style: TextStyle(
                              fontSize: 12,
                              color: cs.onSurfaceVariant,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBuyCard(BuildContext context, SimulationResult r) {
    final gradient = [
      const Color(0xFF7F1D1D).withValues(alpha: 0.92),
      const Color(0xFFB91C1C).withValues(alpha: 0.78),
    ];

    return GestureDetector(
      onTap: () async {
        if (r.buyDate != null) {
          await _showStrategyDialog(
            context,
            r.buyDate!,
            usdKrwHint: r.usdExchangeRateAtBuy,
          );
        }
      },
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [gradient[0], gradient[1]],
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.22),
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: gradient[0].withValues(alpha: 0.35),
                  blurRadius: 15,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.35),
                      width: 1.5,
                    ),
                  ),
                  child: const Icon(
                    Icons.north_east,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 16),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n(context).buy,
                      style: _CardStyles.cardTitle(
                        context,
                      ).copyWith(color: Colors.white),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _simDateLabel(r.buyDate),
                      style: _CardStyles.cardDate(
                        context,
                      ).copyWith(color: Colors.white.withValues(alpha: 0.92)),
                    ),
                  ],
                ),
                const Spacer(),
                Text(
                  "₩${krwFormat.format(r.buyPrice)}",
                  style: _CardStyles.cardPrice(
                    context,
                  ).copyWith(color: Colors.white, fontSize: 15),
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  overflow: TextOverflow.visible,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSellCard(BuildContext context, SimulationResult r) {
    final gradient = [
      const Color(0xFF134E4A).withValues(alpha: 0.92),
      const Color(0xFF0D9488).withValues(alpha: 0.78),
    ];

    return GestureDetector(
      onTap: () async {
        if (r.sellDate != null) {
          await _showStrategyDialog(
            context,
            r.sellDate!,
            usdKrwHint: r.usdExchangeRateAtSell,
          );
        }
      },
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [gradient[0], gradient[1]],
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.22),
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: gradient[0].withValues(alpha: 0.35),
                  blurRadius: 15,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.35),
                      width: 1.5,
                    ),
                  ),
                  child: const Icon(
                    Icons.south_east,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 16),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n(context).sell,
                      style: _CardStyles.cardTitle(
                        context,
                      ).copyWith(color: Colors.white),
                    ),
                    if (r.exitReason == KimchiExitReason.trendStop) ...[
                      const SizedBox(height: 2),
                      Text(
                        l10n(context).kimchiExitReasonTrendStop,
                        style: _CardStyles.cardDate(context).copyWith(
                          color: Colors.white.withValues(alpha: 0.85),
                          fontSize: 11,
                        ),
                      ),
                    ],
                    const SizedBox(height: 4),
                    Text(
                      _simDateLabel(r.sellDate),
                      style: _CardStyles.cardDate(
                        context,
                      ).copyWith(color: Colors.white.withValues(alpha: 0.92)),
                    ),
                  ],
                ),
                const Spacer(),
                Text(
                  r.sellPrice != null
                      ? "₩${krwFormat.format(r.sellPrice!)}"
                      : "-",
                  style: _CardStyles.cardPrice(
                    context,
                  ).copyWith(color: Colors.white, fontSize: 15),
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  overflow: TextOverflow.visible,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildResultCard(BuildContext context, SimulationResult r) {
    // 매도가 없는 경우 수익과 수익률을 다시 계산
    double currentValue = r.finalKRW;
    double profit = r.profit;
    double profitRate = r.profitRate;
    double? currentUsdtPrice; // 매도가 없는 경우 USDT 가격 저장

    if (r.sellDate == null) {
      // 매도가 안된 경우: 현재 USDT 가격 기준으로 평가금액 계산
      final analysisDate = r.analysisDate;
      final usdtData = widget.usdtMap[analysisDate];
      currentUsdtPrice = usdtData?.close ?? 0.0;
      final usdtAmount = r.finalUSDT ?? 0.0;
      currentValue = currentUsdtPrice * usdtAmount;

      // 이전 거래의 finalKRW 또는 초기 자본을 매수 금액으로 사용
      final buyAmount = _getBuyAmountForResult(r);
      profit = currentValue - buyAmount;
      if (buyAmount > 0) {
        profitRate = (profit / buyAmount) * 100;
      }
    }

    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cs.outline.withValues(alpha: 0.38)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 왼쪽 아이콘
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHighest,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.account_balance_wallet,
              color: cs.onSurfaceVariant,
              size: 20,
            ),
          ),
          const SizedBox(width: 16),
          // 오른쪽 텍스트 영역
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 첫 번째 줄: 수익 금액과 수익률
                RichText(
                  text: TextSpan(
                    children: [
                      TextSpan(
                        text: "${l10n(context).gain}: ",
                        style: _CardStyles.cardDate(
                          context,
                        ).copyWith(color: cs.onSurfaceVariant),
                      ),
                      TextSpan(
                        text:
                            "${profit >= 0 ? '+' : ''}₩${krwFormat.format(profit.round())} ",
                        style: _CardStyles.cardDate(context).copyWith(
                          color:
                              profit >= 0
                                  ? const Color(0xFF4ADE80)
                                  : const Color(0xFFF87171),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (profitRate != 0)
                        TextSpan(
                          text:
                              "(${profitRate >= 0 ? '+' : ''}${profitRate.toStringAsFixed(2)}%)",
                          style: _CardStyles.cardDate(context).copyWith(
                            color:
                                profitRate >= 0
                                    ? const Color(0xFF4ADE80)
                                    : const Color(0xFFF87171),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ],
                  ),
                ),
                // 수수료 표시 (매도가 있는 경우만)
                Builder(
                  builder: (context) {
                    if (r.sellDate == null) return const SizedBox.shrink();
                    if (widget.settings == null) return const SizedBox.shrink();
                    final upbitFees =
                        widget.settings!['upbit_fees'] as Map<String, dynamic>?;
                    if (upbitFees == null) return const SizedBox.shrink();
                    final buyFee = (upbitFees['buy_fee'] as num?)?.toDouble();
                    final sellFee = (upbitFees['sell_fee'] as num?)?.toDouble();
                    if (buyFee == null ||
                        sellFee == null ||
                        (buyFee == 0 && sellFee == 0))
                      return const SizedBox.shrink();

                    // 매수 수수료 계산
                    // buyPrice는 USDT 단가이고, 실제 매수 금액은 totalKRW입니다
                    // 매수 시: 실제 매수 금액 기준으로 수수료 계산
                    // 이전 거래의 finalKRW 또는 초기 자본을 매수 금액으로 사용
                    final buyAmount = _getBuyAmountForResult(r);
                    final buyFeeAmount = buyAmount * (buyFee / 100);

                    // 매도 수수료 계산
                    // sellPrice는 USDT 단가이고, 실제 매도 금액은 usdtAmount * sellPrice입니다
                    // 매도 시: 실제 매도 금액 기준으로 수수료 계산
                    // usdtAmount = buyAmount / buyPrice (buyPrice는 수수료 포함 가격)
                    final usdtAmount = buyAmount / r.buyPrice;
                    // 실제 매도 금액 = usdtAmount * sellPrice (sellPrice는 수수료 미적용 가격)
                    final sellAmount = usdtAmount * (r.sellPrice ?? 0);
                    final sellFeeAmount = sellAmount * (sellFee / 100);

                    print(
                      '수수료 계산: buyAmount=$buyAmount, buyFeeAmount=$buyFeeAmount, sellAmount=$sellAmount, sellFeeAmount=$sellFeeAmount, totalFee=${buyFeeAmount + sellFeeAmount}',
                    );

                    // 총 수수료
                    final totalFee = buyFeeAmount + sellFeeAmount;

                    return Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        l10n(
                          context,
                        ).feeWithAmount(krwFormat.format(totalFee.round())),
                        style: _CardStyles.cardDate(
                          context,
                        ).copyWith(color: cs.onSurfaceVariant, fontSize: 13),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 8),
                // 두 번째 줄: 최종원화 또는 평가금액
                RichText(
                  text: TextSpan(
                    children: [
                      TextSpan(
                        text:
                            r.sellDate == null
                                ? "${l10n(context).evaluationAmount} "
                                : "${l10n(context).finalKRW} ",
                        style: _CardStyles.cardDate(
                          context,
                        ).copyWith(color: cs.onSurfaceVariant),
                      ),
                      TextSpan(
                        text: "₩${krwFormat.format(currentValue.round())}",
                        style: _CardStyles.cardDate(
                          context,
                        ).copyWith(color: cs.onSurface),
                      ),
                      if (r.sellDate == null && currentUsdtPrice != null)
                        TextSpan(
                          text:
                              " (${l10n(context).usdt}: ${currentUsdtPrice.toStringAsFixed(1)})",
                          style: _CardStyles.cardDate(
                            context,
                          ).copyWith(color: cs.onSurfaceVariant, fontSize: 12),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // 결과 카드에서 사용할 매수 금액 계산
  double _getBuyAmountForResult(SimulationResult r) {
    if (!SimulationCondition.instance.simulationCompoundInterest) {
      return _initialCapitalKrw;
    }
    final index = results.indexOf(r);
    if (index > 0) {
      return results[index - 1].finalKRW;
    }
    return _initialCapitalKrw;
  }

  void _showKimchiSimulatedTradeHelpDialog(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final loc = l10n(context);
    final priceBasis =
        widget.hourlyGranularity
            ? loc.kimchiSimulatedTradePriceBasisHourly
            : loc.kimchiSimulatedTradePriceBasisDaily;
    LiquidGlassDialog.show(
      context: context,
      title: Row(
        children: [
          Icon(Icons.help_outline, color: cs.primary, size: 24),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              loc.kimchiSimulatedTradeTitle,
              style: _TitleStyles.dialogTitle(context),
            ),
          ),
        ],
      ),
      content: Text(
        loc.kimchiSimulatedTradeHelpBody(priceBasis),
        style: _DialogStyles.bodyText(context),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(loc.confirm, style: TextStyle(color: cs.primary)),
        ),
      ],
    );
  }

  void _showMddHelpDialog(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    LiquidGlassDialog.show(
      context: context,
      title: Row(
        children: [
          Icon(Icons.help_outline, color: cs.primary, size: 24),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              l10n(context).simulationMdd,
              style: _TitleStyles.dialogTitle(context),
            ),
          ),
        ],
      ),
      content: Text(
        l10n(context).simulationMddHelpBody,
        style: _DialogStyles.bodyText(context),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            l10n(context).confirm,
            style: TextStyle(color: cs.primary),
          ),
        ),
      ],
    );
  }

  void _showCompoundInterestHelpDialog(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    LiquidGlassDialog.show(
      context: context,
      title: Row(
        children: [
          Icon(Icons.help_outline, color: cs.primary, size: 24),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              l10n(context).simulationCompoundInterestTitle,
              style: _TitleStyles.dialogTitle(context),
            ),
          ),
        ],
      ),
      content: Text(
        l10n(context).simulationCompoundInterestHelpBody,
        style: _DialogStyles.bodyText(context),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            l10n(context).confirm,
            style: TextStyle(color: cs.primary),
          ),
        ),
      ],
    );
  }

  void _showAnnualYieldInfoDialog(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    LiquidGlassDialog.show(
      context: context,
      title: Row(
        children: [
          Icon(Icons.info_outline, color: cs.primary, size: 24),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              l10n(context).extimatedYearGain,
              style: _TitleStyles.dialogTitle(context),
            ),
          ),
        ],
      ),
      content: Text(
        l10n(context).annualYieldDescription,
        style: _DialogStyles.bodyText(context),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            l10n(context).confirm,
            style: TextStyle(color: cs.primary),
          ),
        ),
      ],
    );
  }

}

class SimulationYieldData {
  final double totalReturn; // 총 수익률 (%)
  final int tradingDays; // 거래 기간 (일)
  final double annualYield; // 연수익률 (%)

  SimulationYieldData({
    required this.totalReturn,
    required this.tradingDays,
    required this.annualYield,
  });
}

/// 김프 시뮬 청산 사유 (익절 / 환율 이평 추세 이탈 손절)
enum KimchiExitReason { takeProfit, trendStop }

class SimulationResult {
  final DateTime analysisDate;
  final DateTime? buyDate;
  final double buyPrice;
  final DateTime? sellDate;
  final double? sellPrice;
  final double profit;
  final double profitRate;
  final double finalKRW;
  final double? finalUSDT;
  final double? usdExchangeRateAtBuy; // ← 추가
  final double? usdExchangeRateAtSell; // ← 추가
  final KimchiExitReason? exitReason;

  SimulationResult({
    required this.analysisDate,
    required this.buyDate,
    required this.buyPrice,
    this.sellDate,
    this.sellPrice,
    required this.profit,
    required this.profitRate,
    required this.finalKRW,
    this.finalUSDT,
    this.usdExchangeRateAtBuy, // ← 추가
    this.usdExchangeRateAtSell, // ← 추가
    this.exitReason,
  });

  // 매도시 김치 프리미엄 계산 함수
  double gimchiPremiumAtSell() {
    if (usdExchangeRateAtSell == null || sellPrice == null) {
      return 0.0; // 매도 가격이 없으면 프리미엄 계산 불가
    }

    return ((sellPrice! - usdExchangeRateAtSell!) /
        usdExchangeRateAtSell! *
        100);
  }

  // 매수시 김치 프리미엄 계산 함수
  double gimchiPremiumAtBuy() {
    if (usdExchangeRateAtBuy == null) {
      return 0.0; // 매수 가격이 없으면 프리미엄 계산 불가
    }

    return ((buyPrice - usdExchangeRateAtBuy!) / usdExchangeRateAtBuy! * 100);
  }
}

class _StrategyDialogRow extends StatelessWidget {
  final String label;
  final String value;
  const _StrategyDialogRow({required this.label, required this.value});
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Text(
            label,
            style: _BodyStyles.labelText(context).copyWith(
              color: Theme.of(context).colorScheme.primary,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(width: 8),
          Text(value, style: _BodyStyles.bodyText(context)),
        ],
      ),
    );
  }
}
