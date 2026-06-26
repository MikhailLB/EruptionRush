import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../core/theme.dart';
import '../flow/ember_push_hub.dart';
import '../flow/lava_http.dart';
import '../flow/local_vault.dart';
import '../flow/net_pulse.dart';
import 'offline_ember_page.dart';

/// Full-bleed WebView shell.
///
/// Critical invariants — DO NOT regress these:
///   * `resizeToAvoidBottomInset: false` (Android keyboard handling
///     is delegated to `adjustResize` in the Manifest + the JS shim).
///   * Status-bar height is applied as top padding in portrait only;
///     landscape stays full-bleed.
///   * Connectivity drop fires the offline page after a 700 ms debounce
///     (instant flips on VPN bring-up would otherwise produce phantoms).
class PortalStage extends StatefulWidget {
  const PortalStage({
    super.key,
    required this.url,
    required this.vault,
    required this.pushHub,
    required this.pulse,
  });

  final String url;
  final LocalVault vault;
  final EmberPushHub pushHub;
  final NetPulse pulse;

  @override
  State<PortalStage> createState() => _PortalStageState();
}

class _PortalStageState extends State<PortalStage>
    with WidgetsBindingObserver {
  late final WebViewController _web;
  StreamSubscription<List<ConnectivityResult>>? _connSub;
  Timer? _offlineDebounce;

  bool _spinning = true;
  bool _offlineLaunched = false;
  String? _lastMainFrameUrl;
  int _redirectRetries = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    _applySystemUi();

    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setUserAgent(lavaHttp.userAgent)
      ..setBackgroundColor(Colors.black)
      ..enableZoom(false)
      ..setNavigationDelegate(NavigationDelegate(
        onPageStarted: (_) {
          if (mounted) setState(() => _spinning = true);
        },
        onPageFinished: (_) {
          if (mounted) setState(() => _spinning = false);
          _redirectRetries = 0;
          _wipeSafeAreaCss();
          _attachKeyboardShim();
        },
        onWebResourceError: _onResourceError,
        onNavigationRequest: _gateNavigation,
      ));

    _configureAndroidExtras();
    _web.loadRequest(Uri.parse(widget.url));

    widget.pushHub.onWarmPushUrl = (url) {
      if (mounted) _web.loadRequest(Uri.parse(url));
    };

    _connSub = widget.pulse.stream.listen(_onConnectivityChange);
  }

  void _applySystemUi() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _applySystemUi();
  }

  void _configureAndroidExtras() {
    if (!Platform.isAndroid) return;
    if (_web.platform is! AndroidWebViewController) return;
    final ctrl = _web.platform as AndroidWebViewController;
    ctrl.setMediaPlaybackRequiresUserGesture(false);
    ctrl.setOnShowFileSelector(_onFileChooser);

    final cookies = AndroidWebViewCookieManager(
      AndroidWebViewCookieManagerCreationParams
          .fromPlatformWebViewCookieManagerCreationParams(
        const PlatformWebViewCookieManagerCreationParams(),
      ),
    );
    cookies.setAcceptThirdPartyCookies(ctrl, true);
  }

  Future<List<String>> _onFileChooser(FileSelectorParams params) async {
    try {
      final result = await FilePicker.platform.pickFiles(
        allowMultiple: params.mode == FileSelectorMode.openMultiple,
        type: FileType.any,
      );
      if (result == null) return const [];
      return result.files
          .where((f) => f.path != null)
          .map((f) => Uri.file(f.path!).toString())
          .toList();
    } catch (_) {
      return const [];
    }
  }

  NavigationDecision _gateNavigation(NavigationRequest request) {
    final uri = Uri.tryParse(request.url);
    if (uri == null) return NavigationDecision.prevent;
    final scheme = uri.scheme.toLowerCase();

    const internal = {'http', 'https', 'about', 'data', 'blob'};
    if (internal.contains(scheme)) {
      if (request.isMainFrame) _lastMainFrameUrl = request.url;
      return NavigationDecision.navigate;
    }

    _openExternally(uri);
    return NavigationDecision.prevent;
  }

  Future<void> _openExternally(Uri uri) async {
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  void _onResourceError(WebResourceError error) {
    if (error.isForMainFrame != true) return;

    final desc = error.description.toLowerCase();
    final isRedirectLoop = desc.contains('too_many_redirects') ||
        desc.contains('too many redirects') ||
        error.errorCode == -1007 ||
        error.errorCode == -9;
    if (isRedirectLoop &&
        _lastMainFrameUrl != null &&
        _redirectRetries < 3) {
      _redirectRetries++;
      _web.loadRequest(Uri.parse(_lastMainFrameUrl!));
      return;
    }

    // Cover the WebView's native error page IMMEDIATELY with our spinner
    // so the user never sees the "Webpage not available" black canvas.
    if (mounted) setState(() => _spinning = true);

    final dnsFamily = desc.contains('name_not_resolved') ||
        desc.contains('err_name_not_resolved') ||
        desc.contains('internet_disconnected') ||
        desc.contains('network_changed') ||
        error.errorCode == -105 ||
        error.errorCode == -106 ||
        error.errorCode == -21;

    if (dnsFamily) {
      _gotoOfflineDirect();
    } else {
      _gotoOfflineIfDown();
    }
  }

  void _onConnectivityChange(List<ConnectivityResult> results) {
    final allNone = results.every((r) => r == ConnectivityResult.none);
    if (!allNone) {
      _offlineDebounce?.cancel();
      return;
    }
    _offlineDebounce?.cancel();
    _offlineDebounce = Timer(const Duration(milliseconds: 700), () {
      _gotoOfflineDirect();
    });
  }

  Future<void> _gotoOfflineIfDown() async {
    if (_offlineLaunched) return;
    final ok = await widget.pulse.isReachable();
    if (ok || !mounted) return;
    _gotoOfflineDirect();
  }

  Future<void> _gotoOfflineDirect() async {
    if (_offlineLaunched || !mounted) return;
    _offlineLaunched = true;
    final currentUrl = await _web.currentUrl() ?? widget.url;
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => OfflineEmberPage(
          retryBuilder: (_) => PortalStage(
            url: currentUrl,
            vault: widget.vault,
            pushHub: widget.pushHub,
            pulse: widget.pulse,
          ),
        ),
      ),
    );
  }

  void _wipeSafeAreaCss() {
    _web.runJavaScript(r'''
(function() {
  if (window.__erSafeAreaArmed) return;
  window.__erSafeAreaArmed = true;
  var STYLE_ID = '__erSafeArea';
  var CSS =
    ':root{' +
      '--safe-area-inset-top:0px!important;' +
      '--safe-area-inset-right:0px!important;' +
      '--safe-area-inset-bottom:0px!important;' +
      '--safe-area-inset-left:0px!important;' +
      '--sat:0px!important;--sar:0px!important;' +
      '--sab:0px!important;--sal:0px!important;' +
    '}' +
    'html,body,#__nuxt,#__layout,#app,#root{' +
      'padding-top:0!important;padding-left:0!important;' +
      'padding-right:0!important;margin-top:0!important;' +
    '}';

  function keyboardOpen() {
    if (!window.visualViewport) return false;
    return window.visualViewport.height < window.innerHeight * 0.75;
  }

  function paint() {
    if (keyboardOpen()) return;
    var head = document.head || document.documentElement;
    if (!head) return;
    var meta = document.querySelector('meta[name="viewport"]');
    if (meta && !/viewport-fit\s*=\s*contain/i.test(meta.getAttribute('content') || '')) {
      var c = (meta.getAttribute('content') || '')
        .replace(/,?\s*viewport-fit\s*=\s*\w+/ig, '').trim();
      meta.setAttribute('content', c + (c ? ', ' : '') + 'viewport-fit=contain');
    }
    var node = document.getElementById(STYLE_ID);
    if (!node) {
      node = document.createElement('style');
      node.id = STYLE_ID;
      head.appendChild(node);
    }
    if (node.textContent !== CSS) node.textContent = CSS;
    if (head.lastElementChild !== node) head.appendChild(node);
  }

  paint();

  ['pushState','replaceState'].forEach(function(name){
    var prev = history[name];
    history[name] = function(){
      var r = prev.apply(this, arguments);
      setTimeout(paint, 80);
      setTimeout(paint, 400);
      return r;
    };
  });
  window.addEventListener('popstate', function(){ setTimeout(paint, 80); });
  setInterval(paint, 2500);
})();
''');
  }

  void _attachKeyboardShim() {
    _web.runJavaScript(r'''
(function() {
  if (window.__erKbArmed) return;
  window.__erKbArmed = true;

  function isField(el) {
    if (!el) return false;
    var tag = el.tagName;
    return tag === 'INPUT' || tag === 'TEXTAREA' || el.isContentEditable === true;
  }

  function bringIntoView() {
    var node = document.activeElement;
    if (!isField(node)) return;
    var vv = window.visualViewport;
    if (vv) {
      var rect = node.getBoundingClientRect();
      var bottom = vv.offsetTop + vv.height;
      if (rect.bottom > bottom - 20 || rect.top < vv.offsetTop) {
        node.scrollIntoView({ behavior: 'auto', block: 'nearest' });
      }
    } else {
      node.scrollIntoView({ behavior: 'auto', block: 'nearest' });
    }
  }

  document.addEventListener('focusin', function(ev) {
    if (isField(ev.target)) setTimeout(bringIntoView, 350);
  });

  if (window.visualViewport) {
    var lastH = window.visualViewport.height;
    window.visualViewport.addEventListener('resize', function() {
      var h = window.visualViewport.height;
      if (h < lastH) setTimeout(bringIntoView, 120);
      lastH = h;
    });
  }
})();
''');
  }

  Future<bool> _swallowBack() async {
    if (await _web.canGoBack()) {
      await _web.goBack();
    }
    return false;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _offlineDebounce?.cancel();
    _connSub?.cancel();
    widget.pushHub.onWarmPushUrl = null;
    SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.manual,
      overlays: SystemUiOverlay.values,
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final orientation = MediaQuery.of(context).orientation;
    final viewPadding = MediaQuery.of(context).viewPadding;
    final landscape = orientation == Orientation.landscape;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (!didPop) await _swallowBack();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        resizeToAvoidBottomInset: false,
        body: Stack(
          fit: StackFit.expand,
          children: [
            Padding(
              padding: landscape
                  ? EdgeInsets.only(
                      left: viewPadding.left,
                      right: viewPadding.right,
                    )
                  : EdgeInsets.only(top: viewPadding.top),
              child: WebViewWidget(controller: _web),
            ),
            if (_spinning)
              Container(
                color: Colors.black.withValues(alpha: 0.55),
                child: const Center(
                  child: CircularProgressIndicator(
                    valueColor:
                        AlwaysStoppedAnimation<Color>(AppColors.lavaBright),
                    strokeWidth: 3,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
