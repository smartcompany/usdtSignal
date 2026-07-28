import 'package:flutter/material.dart';
import 'package:usdt_signal/l10n/app_localizations.dart';
import 'package:usdt_signal/utils.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// coinpang.org 인앱 브라우저. 외부 도메인으로 이탈하지 않도록 가드합니다.
class InAppBrowserPage extends StatefulWidget {
  const InAppBrowserPage({
    super.key,
    this.initialUrl = 'https://coinpang.org/usdt-fx?embed=1',
    this.title,
  });

  static const String usdtFxNewsEmbedUrl =
      'https://coinpang.org/usdt-fx?embed=1';

  final String initialUrl;
  final String? title;

  /// iOS present 스타일(아래에서 올라오는 모달)로 뉴스 보드 열기
  static Future<void> present(BuildContext context) {
    return Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const InAppBrowserPage(),
        fullscreenDialog: true,
      ),
    );
  }

  @override
  State<InAppBrowserPage> createState() => _InAppBrowserPageState();
}

class _InAppBrowserPageState extends State<InAppBrowserPage> {
  late final WebViewController _controller;
  var _loading = true;
  var _canGoBack = false;
  String? _pageTitle;

  static bool _isAllowedHost(String host) {
    final h = host.toLowerCase();
    return h == 'coinpang.org' || h == 'www.coinpang.org';
  }

  Uri _readProxyUri(Uri external) {
    return Uri.https('coinpang.org', '/read', {
      'url': external.toString(),
      'embed': '1',
    });
  }

  @override
  void initState() {
    super.initState();
    _controller =
        WebViewController()
          ..setJavaScriptMode(JavaScriptMode.unrestricted)
          ..setNavigationDelegate(
            NavigationDelegate(
              onPageStarted: (_) {
                if (mounted) setState(() => _loading = true);
              },
              onPageFinished: (url) async {
                if (!mounted) return;
                final title = await _controller.getTitle();
                final canBack = await _controller.canGoBack();
                setState(() {
                  _loading = false;
                  _pageTitle = title;
                  _canGoBack = canBack;
                });
              },
              onNavigationRequest: (request) {
                final uri = Uri.tryParse(request.url);
                if (uri == null) {
                  return NavigationDecision.prevent;
                }
                if (uri.scheme == 'about' || uri.scheme == 'data') {
                  return NavigationDecision.navigate;
                }
                if (uri.scheme != 'http' && uri.scheme != 'https') {
                  return NavigationDecision.prevent;
                }
                if (_isAllowedHost(uri.host)) {
                  return NavigationDecision.navigate;
                }
                // 외부 링크 → coinpang 리더로 우회 (앱 밖 이탈 방지)
                final proxy = _readProxyUri(uri);
                _controller.loadRequest(proxy);
                return NavigationDecision.prevent;
              },
            ),
          )
          ..loadRequest(Uri.parse(widget.initialUrl));
  }

  Future<void> _handleBack() async {
    if (await _controller.canGoBack()) {
      await _controller.goBack();
      return;
    }
    if (mounted) Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final loc = l10n(context);
    final title =
        widget.title ??
        _pageTitle ??
        loc.coinInfoSite;

    return Scaffold(
      appBar: AppBar(
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: _handleBack,
        ),
        actions: [
          if (_canGoBack)
            IconButton(
              tooltip: loc.previous,
              icon: const Icon(Icons.replay),
              onPressed: () => _controller.reload(),
            ),
          IconButton(
            tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ],
      ),
      body: Stack(
        children: [
          WebViewWidget(controller: _controller),
          if (_loading)
            LinearProgressIndicator(
              minHeight: 2,
              color: cs.primary,
              backgroundColor: cs.surfaceContainerHighest,
            ),
        ],
      ),
    );
  }
}
