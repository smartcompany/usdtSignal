import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:advertising_id/advertising_id.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';
import 'package:usdt_signal/l10n/app_localizations.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'api_service.dart';
import 'kimchi_fx_delta_client_tuning.dart';

AppLocalizations l10n(BuildContext context) {
  return AppLocalizations.of(context)!;
}

// 사용자 ID 가져오기/생성 함수
Future<String> getOrCreateUserId() async {
  final prefs = await SharedPreferences.getInstance();
  String? userId = prefs.getString('user_id');
  if (userId == null) {
    userId = const Uuid().v4();
    await prefs.setString('user_id', userId);
  }
  return userId;
}

double gimchiPremium(double usdtPrice, double exchangerate) {
  return ((usdtPrice - exchangerate) / exchangerate * 100);
}

/// 환율 SMA(단순이동평균). [lookback]봉 미만 구간은 생략.
List<ChartData> computeFxSmaSeries(List<ChartData> rates, int lookback) {
  if (lookback < 2 || rates.isEmpty) return const [];
  final out = <ChartData>[];
  var sum = 0.0;
  for (var i = 0; i < rates.length; i++) {
    sum += rates[i].value;
    if (i >= lookback) {
      sum -= rates[i - lookback].value;
    }
    if (i >= lookback - 1) {
      out.add(ChartData(rates[i].time, sum / lookback));
    }
  }
  return out;
}

/// 차트/시뮬 봉 간격이 시간봉에 가까우면 true.
bool fxSeriesLooksHourly(List<ChartData> rates) {
  if (rates.length < 3) return false;
  final n = rates.length < 24 ? rates.length : 24;
  final gapsMin = <int>[];
  for (var i = 1; i < n; i++) {
    final m = rates[i].time.difference(rates[i - 1].time).inMinutes.abs();
    if (m > 0) gapsMin.add(m);
  }
  if (gapsMin.isEmpty) return false;
  gapsMin.sort();
  return gapsMin[gapsMin.length ~/ 2] <= 90;
}

/// N일 이평 → 실제 봉 개수. 시간봉이면 N×24, 일봉이면 N.
int fxMaBarsForDays(int days, {required bool hourly}) {
  final d = days < 1 ? 1 : days;
  return hourly ? d * 24 : d;
}

// iOS 시뮬레이터 여부 확인 함수
Future<bool> isIOSSimulator() async {
  if (!Platform.isIOS) return false;
  final deviceInfo = DeviceInfoPlugin();
  final iosInfo = await deviceInfo.iosInfo;
  return !iosInfo.isPhysicalDevice;
}

// IDFA 출력 함수 (iOS 전용)
Future<void> printIDFA() async {
  if (!kDebugMode) return;

  if (!Platform.isIOS) {
    print('IDFA는 iOS에서만 지원됩니다.');
    return;
  }
  try {
    final idfa = await AdvertisingId.id(true);
    print('IDFA: $idfa');
  } catch (e) {
    print('IDFA 가져오기 실패: $e');
  }
}

extension DateTimeCustomString on DateTime {
  /// 문자열이 DateTime으로 변환 가능하면 yyyy/MM/dd 포맷으로 반환, 아니면 null 반환
  String toCustomString() {
    return DateFormat('yyyy/MM/dd').format(this);
  }

  /// 시뮬/차트 라벨: 시간 봉이면 년도 없이 `M/d HH:mm`, 일봉이면 [toCustomString]과 동일 계열.
  String toSimulationUiString(bool hourlyGranularity) {
    if (hourlyGranularity) {
      return DateFormat('M/d HH:mm').format(this);
    }
    return toCustomString();
  }

  bool isSameDate(DateTime other) {
    return year == other.year && month == other.month && day == other.day;
  }
}

enum AdsStatus { unload, load, shown }

enum TodayCommentAlarmType { off, kimchi }

class SimulationCondition {
  SimulationCondition._internal();
  static final SimulationCondition instance = SimulationCondition._internal();

  double _kimchiBuyThreshold = 0;
  double get kimchiBuyThreshold => _kimchiBuyThreshold;
  double _kimchiSellThreshold = 1;
  double get kimchiSellThreshold => _kimchiSellThreshold;
  DateTime? _kimchiStartDate;
  DateTime? get kimchiStartDate => _kimchiStartDate;
  DateTime? _kimchiEndDate;
  DateTime? get kimchiEndDate => _kimchiEndDate;

  /// USD/KRW가 이 값 **이상**이면 김프 매수 안 함. `0`이면 제한 없음. 기본 2,000.
  static const double defaultKimchiFxBuyMax = 2000;
  double _kimchiFxBuyMax = defaultKimchiFxBuyMax;
  double get kimchiFxBuyMax => _kimchiFxBuyMax;

  /// USD/KRW가 이 값 **이하**이면 김프 매도 안 함. `0`이면 제한 없음.
  static const double defaultKimchiFxSellMin = 0;
  double _kimchiFxSellMin = defaultKimchiFxSellMin;
  double get kimchiFxSellMin => _kimchiFxSellMin;

  /// 환율 하락 추세(현재 < N일 SMA)일 때 김프 매수 차단 + 보유 시 이평 이탈 손절.
  /// 기존 사용자 호환을 위해 기본 OFF (명시적으로 켠 경우만 적용).
  static const bool defaultKimchiFxTrendFilterEnabled = false;
  bool _kimchiFxTrendFilterEnabled = defaultKimchiFxTrendFilterEnabled;
  bool get kimchiFxTrendFilterEnabled => _kimchiFxTrendFilterEnabled;

  /// 추세 판정용 이평 **일수** (일봉=N일, 시간봉=N×24봉). 기본 50일.
  static const int defaultKimchiFxTrendLookback = 50;
  static const int minKimchiFxTrendLookback = 2;
  static const int maxKimchiFxTrendLookback = 200;
  int _kimchiFxTrendLookback = defaultKimchiFxTrendLookback;
  int get kimchiFxTrendLookback => _kimchiFxTrendLookback;

  double _simulationInitialKrw = 1000000;
  double get simulationInitialKrw => _simulationInitialKrw;

  /// `true`: 매도 후 누적 금액으로 재매수(복리). `false`: 매수마다 초기 자본만 사용.
  bool _simulationCompoundInterest = true;
  bool get simulationCompoundInterest => _simulationCompoundInterest;

  /// `true`: USD/KRW 구간별 델타(`/api/kimchi-fx-delta`)로 김프 임계 매칭 보정.
  bool _kimchiFxDeltaCorrectionEnabled = true;
  bool get kimchiFxDeltaCorrectionEnabled => _kimchiFxDeltaCorrectionEnabled;

  KimchiFxDeltaClientTuning? _kimchiFxDeltaClientTuning;
  KimchiFxDeltaClientTuning? get kimchiFxDeltaClientTuning =>
      _kimchiFxDeltaClientTuning;

  /// 앱 시작 시 호출: 최초 설치 기본값 기록 후 prefs 반영.
  Future<void> initialize() async {
    await ensureFreshInstallKimchiDefaults();
    await _loadFromPrefs();
  }

  void load() {
    initialize();
  }

  Future<void> _loadFromPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    _kimchiBuyThreshold = prefs.getDouble('kimchiBuyThreshold') ?? 0;
    _kimchiSellThreshold = prefs.getDouble('kimchiSellThreshold') ?? 1;
    final startDateRaw = prefs.getString('kimchiStartDate');
    final endDateRaw = prefs.getString('kimchiEndDate');
    _kimchiStartDate =
        startDateRaw != null ? DateTime.tryParse(startDateRaw) : null;
    _kimchiEndDate =
        endDateRaw != null ? DateTime.tryParse(endDateRaw) : null;
    _kimchiFxBuyMax =
        prefs.getDouble('kimchiFxBuyMax') ??
        prefs.getDouble('kimchiFxNoBuyAbove') ??
        defaultKimchiFxBuyMax;
    _kimchiFxSellMin =
        prefs.getDouble('kimchiFxSellMin') ?? defaultKimchiFxSellMin;
    _kimchiFxTrendFilterEnabled = _readKimchiFxTrendFilterEnabledSync(prefs);
    _kimchiFxTrendLookback = _readKimchiFxTrendLookbackSync(prefs);
    _simulationInitialKrw = _readSimulationInitialKrwSync(prefs);
    _simulationCompoundInterest = _readSimulationCompoundInterestSync(prefs);
    _kimchiFxDeltaCorrectionEnabled = _readKimchiFxDeltaCorrectionSync(prefs);
    SimulationCondition.readKimchiFxDeltaClientTuningSync(prefs);
  }

  /// 최초 설치 시 김프 전략 기본값(매수 0%, 매도 1%, 환율 보정 ON, FX 한도, 전체 일정).
  static Future<void> ensureFreshInstallKimchiDefaults() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('kimchiStrategyDefaultsInstalled') == true) return;

    final hasExisting =
        prefs.containsKey('kimchiBuyThreshold') ||
        prefs.containsKey('kimchiSellThreshold') ||
        prefs.containsKey('kimchiFxDeltaCorrection') ||
        prefs.containsKey('kimchiFxBuyMax') ||
        prefs.containsKey('kimchiFxSellMin') ||
        prefs.containsKey('kimchiStartDate') ||
        prefs.containsKey('kimchiEndDate');
    if (hasExisting) {
      await prefs.setBool('kimchiStrategyDefaultsInstalled', true);
      return;
    }

    await prefs.setDouble('kimchiBuyThreshold', 0);
    await prefs.setDouble('kimchiSellThreshold', 1);
    await prefs.setBool('kimchiFxDeltaCorrection', true);
    await prefs.setDouble('kimchiFxBuyMax', defaultKimchiFxBuyMax);
    await prefs.setDouble('kimchiFxSellMin', defaultKimchiFxSellMin);
    await prefs.setBool(
      'kimchiFxTrendFilterEnabled',
      defaultKimchiFxTrendFilterEnabled,
    );
    await prefs.setInt('kimchiFxTrendLookback', defaultKimchiFxTrendLookback);
    await prefs.setBool('kimchiStrategyDefaultsInstalled', true);

    try {
      await ApiService.shared.saveAndSyncUserData({
        UserDataKey.gimchiBuyPercent: 0,
        UserDataKey.gimchiSellPercent: 1,
        UserDataKey.kimchiFxDeltaCorrection: true,
        UserDataKey.gimchiFxBuyMax: defaultKimchiFxBuyMax,
        UserDataKey.gimchiFxSellMin: defaultKimchiFxSellMin,
        UserDataKey.kimchiFxTrendFilterEnabled: defaultKimchiFxTrendFilterEnabled,
        UserDataKey.kimchiFxTrendLookback: defaultKimchiFxTrendLookback,
      });
    } catch (_) {}
  }

  static void readKimchiFxDeltaClientTuningSync(SharedPreferences prefs) {
    String? js = prefs.getString('kimchiFxDeltaClientTuningJson');
    if (!prefs.containsKey('kimchiFxDeltaClientTuningJson')) {
      final raw = prefs.getString('userData');
      if (raw != null) {
        try {
          final map = Map<String, dynamic>.from(jsonDecode(raw) as Map);
          final s = map['kimchiFxDeltaClientTuningJson'];
          if (s is String) js = s;
        } catch (_) {}
      }
    }
    instance._kimchiFxDeltaClientTuning =
        KimchiFxDeltaClientTuning.tryDecode(js);
  }

  static bool _readKimchiFxDeltaCorrectionSync(SharedPreferences prefs) {
    if (prefs.containsKey('kimchiFxDeltaCorrection')) {
      return prefs.getBool('kimchiFxDeltaCorrection') ?? false;
    }
    final raw = prefs.getString('userData');
    if (raw != null) {
      try {
        final map = Map<String, dynamic>.from(jsonDecode(raw) as Map);
        final v = map['kimchiFxDeltaCorrection'];
        if (v is bool) return v;
        if (v is int) return v != 0;
      } catch (_) {}
    }
    return true;
  }

  static bool _readKimchiFxTrendFilterEnabledSync(SharedPreferences prefs) {
    if (prefs.containsKey('kimchiFxTrendFilterEnabled')) {
      return prefs.getBool('kimchiFxTrendFilterEnabled') ??
          defaultKimchiFxTrendFilterEnabled;
    }
    final raw = prefs.getString('userData');
    if (raw != null) {
      try {
        final map = Map<String, dynamic>.from(jsonDecode(raw) as Map);
        final v = map['kimchiFxTrendFilterEnabled'];
        if (v is bool) return v;
        if (v is int) return v != 0;
      } catch (_) {}
    }
    return defaultKimchiFxTrendFilterEnabled;
  }

  static int _readKimchiFxTrendLookbackSync(SharedPreferences prefs) {
    final direct = prefs.getInt('kimchiFxTrendLookback');
    if (direct != null) {
      return direct.clamp(minKimchiFxTrendLookback, maxKimchiFxTrendLookback);
    }
    final raw = prefs.getString('userData');
    if (raw != null) {
      try {
        final map = Map<String, dynamic>.from(jsonDecode(raw) as Map);
        final v = map['kimchiFxTrendLookback'];
        if (v is int) {
          return v.clamp(minKimchiFxTrendLookback, maxKimchiFxTrendLookback);
        }
        if (v is num) {
          return v
              .toInt()
              .clamp(minKimchiFxTrendLookback, maxKimchiFxTrendLookback);
        }
      } catch (_) {}
    }
    return defaultKimchiFxTrendLookback;
  }

  static bool _readSimulationCompoundInterestSync(SharedPreferences prefs) {
    if (prefs.containsKey('simulationCompoundInterest')) {
      return prefs.getBool('simulationCompoundInterest') ?? true;
    }
    final raw = prefs.getString('userData');
    if (raw != null) {
      try {
        final map = Map<String, dynamic>.from(jsonDecode(raw) as Map);
        final v = map['simulationCompoundInterest'];
        if (v is bool) return v;
        if (v is int) return v != 0;
      } catch (_) {}
    }
    return true;
  }

  static double _readSimulationInitialKrwSync(SharedPreferences prefs) {
    final direct = prefs.getDouble('simulationInitialKrw');
    if (direct != null && direct >= 10000) {
      return direct;
    }
    final raw = prefs.getString('userData');
    if (raw != null) {
      try {
        final map = Map<String, dynamic>.from(jsonDecode(raw) as Map);
        final v = map['simulationInitialKrw'];
        if (v is num && v.toDouble() >= 10000) {
          return v.toDouble();
        }
      } catch (_) {}
    }
    return 1000000;
  }

  /// 모의 투자 초기 자본 (원). SharedPreferences + 서버 userData 동기화.
  Future<double> getInitialCapitalKrw() async {
    final prefs = await SharedPreferences.getInstance();
    _simulationInitialKrw = _readSimulationInitialKrwSync(prefs);
    _simulationCompoundInterest = _readSimulationCompoundInterestSync(prefs);
    _kimchiFxDeltaCorrectionEnabled = _readKimchiFxDeltaCorrectionSync(prefs);
    SimulationCondition.readKimchiFxDeltaClientTuningSync(prefs);
    return _simulationInitialKrw;
  }

  Future<bool> saveSimulationCompoundInterest(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('simulationCompoundInterest', value);
    _simulationCompoundInterest = value;
    try {
      return await ApiService.shared.saveAndSyncUserData({
        UserDataKey.simulationCompoundInterest: value,
      });
    } catch (_) {
      return false;
    }
  }

  static const double _minInitialKrw = 10000;
  static const double _maxInitialKrw = 1000000000;

  Future<bool> saveSimulationInitialKrw(double value) async {
    final clamped = value.clamp(_minInitialKrw, _maxInitialKrw);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('simulationInitialKrw', clamped);
    _simulationInitialKrw = clamped;
    try {
      return await ApiService.shared.saveAndSyncUserData({
        UserDataKey.simulationInitialKrw: clamped,
      });
    } catch (_) {
      return false;
    }
  }

  Future<void> saveKimchiBuyThreshold(double value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('kimchiBuyThreshold', value);
    _kimchiBuyThreshold = value;
  }

  Future<void> saveKimchiSellThreshold(double value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('kimchiSellThreshold', value);
    _kimchiSellThreshold = value;
  }

  Future<void> saveKimchiStartDate(DateTime? value) async {
    final prefs = await SharedPreferences.getInstance();
    if (value == null) {
      await prefs.remove('kimchiStartDate');
    } else {
      await prefs.setString('kimchiStartDate', value.toIso8601String());
    }
    _kimchiStartDate = value;
  }

  Future<void> saveKimchiEndDate(DateTime? value) async {
    final prefs = await SharedPreferences.getInstance();
    if (value == null) {
      await prefs.remove('kimchiEndDate');
    } else {
      await prefs.setString('kimchiEndDate', value.toIso8601String());
    }
    _kimchiEndDate = value;
  }

  Future<void> saveKimchiDateRange({
    required DateTime? startDate,
    required DateTime? endDate,
  }) async {
    await saveKimchiStartDate(startDate);
    await saveKimchiEndDate(endDate);
  }

  static const double _minKimchiFxBuyMax = 0;
  static const double _maxKimchiFxBuyMax = 999999;

  Future<void> saveKimchiFxBuyMax(double value) async {
    final v = value.clamp(_minKimchiFxBuyMax, _maxKimchiFxBuyMax);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('kimchiFxBuyMax', v);
    _kimchiFxBuyMax = v;
  }

  Future<void> saveKimchiFxSellMin(double value) async {
    final v = value.clamp(_minKimchiFxBuyMax, _maxKimchiFxBuyMax);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('kimchiFxSellMin', v);
    _kimchiFxSellMin = v;
  }

  Future<void> saveKimchiFxTrendFilterEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('kimchiFxTrendFilterEnabled', value);
    _kimchiFxTrendFilterEnabled = value;
  }

  Future<void> saveKimchiFxTrendLookback(int value) async {
    final v = value.clamp(minKimchiFxTrendLookback, maxKimchiFxTrendLookback);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('kimchiFxTrendLookback', v);
    _kimchiFxTrendLookback = v;
  }

  Future<void> putKimchiFxDeltaCorrectionPrefs(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('kimchiFxDeltaCorrection', value);
    _kimchiFxDeltaCorrectionEnabled = value;
  }

  /// 세부 설정 적용 시 저장·서버 userData 동기화.
  Future<bool> saveKimchiFxDeltaClientTuning(
    KimchiFxDeltaClientTuning tuning,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = tuning.encode();
    await prefs.setString('kimchiFxDeltaClientTuningJson', encoded);
    _kimchiFxDeltaClientTuning = tuning;
    try {
      return await ApiService.shared.saveAndSyncUserData({
        UserDataKey.kimchiFxDeltaClientTuningJson: encoded,
      });
    } catch (_) {
      return false;
    }
  }

  Future<String?> _getFcmToken() async {
    try {
      return await FirebaseMessaging.instance.getToken();
    } catch (e) {
      return null;
    }
  }
}

extension TodayCommentAlarmTypePrefs on TodayCommentAlarmType {
  static const _prefsKey = 'todayCommentAlarmType';

  /// SharedPreferences에서 값을 읽어 TodayCommentAlarmType으로 반환
  static Future<TodayCommentAlarmType> loadFromPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_prefsKey);
    if (saved != null) {
      if (saved == 'ai') {
        await prefs.setString(_prefsKey, TodayCommentAlarmType.kimchi.name);
        return TodayCommentAlarmType.kimchi;
      }
      return TodayCommentAlarmType.values.firstWhere(
        (e) => e.name == saved,
        orElse: () => TodayCommentAlarmType.off,
      );
    }
    return TodayCommentAlarmType.off;
  }

  /// 예전 AI 분석 알림 설정을 김프 알림으로 한 번 마이그레이션합니다.
  static Future<void> migrateLegacyAiAlarmSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('userData');
    if (raw == null) return;
    try {
      final data = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      if (data['pushType'] != 'ai') return;
      data['pushType'] = 'kimchi';
      await prefs.setString('userData', jsonEncode(data));
      await ApiService.shared.saveAndSyncUserData({
        UserDataKey.pushType: TodayCommentAlarmType.kimchi.name,
      });
    } catch (_) {}
  }

  /// SharedPreferences에 값 저장
  Future<void> saveToPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, name);
  }
}

const String _prefsHourlyGranularityIntroSeen = 'hourlyGranularityIntroSeen';

/// 시간 단위 차트 안내를 확인했는지 (UserDefaults / SharedPreferences).
Future<bool> loadHourlyGranularityIntroSeen() async {
  final prefs = await SharedPreferences.getInstance();
  return prefs.getBool(_prefsHourlyGranularityIntroSeen) ?? false;
}

Future<void> saveHourlyGranularityIntroSeen(bool seen) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool(_prefsHourlyGranularityIntroSeen, seen);
}

// List<T>에 대해 안전하게 마지막 원소를 반환하는 extension
extension SafeList<T> on List<T> {
  T? get safeLast => isNotEmpty ? last : null;
}
