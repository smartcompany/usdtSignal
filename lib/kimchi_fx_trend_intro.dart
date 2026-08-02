import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:usdt_signal/dialogs/liquid_glass_dialog.dart';
import 'package:usdt_signal/l10n/app_localizations.dart';

const String _prefsKimchiFxTrendIntroSeen = 'kimchiFxTrendIntroSeen';

Future<bool> loadKimchiFxTrendIntroSeen() async {
  final prefs = await SharedPreferences.getInstance();
  return prefs.getBool(_prefsKimchiFxTrendIntroSeen) ?? false;
}

Future<void> saveKimchiFxTrendIntroSeen(bool seen) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool(_prefsKimchiFxTrendIntroSeen, seen);
}

/// 김프 전략 설정 진입 시 환율 이평 안내를 최초 1회만 표시합니다.
Future<void> showKimchiFxTrendIntroOnceIfNeeded(BuildContext context) async {
  if (await loadKimchiFxTrendIntroSeen()) return;
  if (!context.mounted) return;

  final loc = AppLocalizations.of(context)!;
  await LiquidGlassDialog.show<void>(
    context: context,
    barrierDismissible: false,
    title: Text(loc.kimchiFxTrendIntroTitle),
    content: SingleChildScrollView(
      child: Text(loc.kimchiFxTrendIntroBody, textAlign: TextAlign.start),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: Text(loc.confirm),
      ),
    ],
  );
  await saveKimchiFxTrendIntroSeen(true);
}

/// «NEW» 뱃지를 [child] 우측 상단에 겹칩니다. [show]가 false면 [child]만 반환합니다.
Widget wrapWithNewFeatureBadge({
  required bool show,
  required String semanticLabel,
  required Widget child,
  double iconSize = 28,
  double top = -10,
  double right = -8,
}) {
  if (!show) return child;
  return Stack(
    clipBehavior: Clip.none,
    alignment: Alignment.center,
    children: [
      child,
      Positioned(
        top: top,
        right: right,
        child: IgnorePointer(
          child: Semantics(
            label: semanticLabel,
            child: Tooltip(
              message: semanticLabel,
              child: Icon(
                Icons.fiber_new_outlined,
                size: iconSize,
                color: Colors.red.shade600,
              ),
            ),
          ),
        ),
      ),
    ],
  );
}
