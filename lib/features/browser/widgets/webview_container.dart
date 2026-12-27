import 'dart:collection';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zoomview/core/constants.dart';
import 'package:zoomview/core/logger/app_logger.dart';
import 'package:zoomview/features/settings/models/settings_model.dart';
import 'package:zoomview/features/settings/providers/settings_provider.dart';
import 'package:zoomview/features/browser/providers/browser_provider.dart';

typedef TabControllers = ({
  InAppWebViewController web,
  FindInteractionController find,
  ValueChanged<double> zoomTo,
});

class WebViewContainer extends ConsumerStatefulWidget {
  final int tabIndex;
  final String initialUrl;
  final ValueChanged<TabControllers> onControllerCreated;
  final void Function(String title, String url)? onPageLoaded;
  final void Function(DownloadStartRequest request)? onDownloadRequested;
  final void Function(String url, String suggestedFilename)?
  onDownloadUrlDetected;

  const WebViewContainer({
    super.key,
    required this.tabIndex,
    required this.initialUrl,
    required this.onControllerCreated,
    this.onPageLoaded,
    this.onDownloadRequested,
    this.onDownloadUrlDetected,
  });

  @override
  ConsumerState<WebViewContainer> createState() => _WebViewContainerState();
}

class _WebViewContainerState extends ConsumerState<WebViewContainer> {
  InAppWebViewController? _controller;
  late final String _tabId;
  late final SettingsModel _initialSettings;
  late SettingsModel _appliedSettings;
  late bool _dark;
  bool? _appliedDark;
  Future<void> _pendingSettings = Future.value();
  final _findController = FindInteractionController();
  double? _baseScale;
  bool _waitingForViewport = true;
  bool _waitingBeforeLoad = false;
  bool _applyingZoom = false;
  int _loadId = 0;
  double _appliedZoom = 1.0;
  Future<void> _zoomQueue = Future.value();
  bool _scrollRestored = false;

  @override
  void initState() {
    super.initState();
    _tabId = ref.read(browserProvider).tabs[widget.tabIndex].id;
    _initialSettings = _appliedSettings = ref.read(settingsProvider);
    ref.listenManual(
      settingsProvider.select((s) => (s.uaMode, s.viewportWidth)),
      (_, _) => _syncSettings(),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _dark = Theme.of(context).brightness == Brightness.dark;
    _appliedDark ??= _dark;
    if (_dark != _appliedDark) _syncSettings();
  }

  int? _pageIndex([int? loadId]) {
    if (!mounted || (loadId != null && loadId != _loadId)) return null;
    return ref.read(browserProvider).pageIndex(_tabId);
  }

  Future<void> _zoomTo(double zoom) {
    final next = _zoomQueue.then((_) => _applyZoom(zoom));
    _zoomQueue = next;
    return next;
  }

  Future<void> _applyZoom(double zoom) async {
    if (_waitingForViewport || _pageIndex() == null) return;
    final factor = zoom / _appliedZoom;
    if ((factor - 1).abs() < 0.001) return;
    final previous = _appliedZoom;
    _appliedZoom = zoom;
    _applyingZoom = true;
    try {
      await _controller?.zoomBy(zoomFactor: factor, animated: false);
      await Future<void>.delayed(Duration.zero);
    } catch (e) {
      _appliedZoom = previous;
      AppLogger.instance.w('WebView', 'zoomTo $zoom failed: $e');
    } finally {
      _applyingZoom = false;
    }
  }

  // Native settings are read-modify-write. Serialize changes across app and OS events.
  Future<void> _syncSettings() {
    _pendingSettings = _pendingSettings
        .then((_) => _applySettings())
        .catchError(
          (Object error) =>
              AppLogger.instance.w('WebView', 'Settings update failed: $error'),
        );
    return _pendingSettings;
  }

  Future<void> _applySettings() async {
    final controller = _controller;
    if (!mounted || controller == null) return;
    final next = ref.read(settingsProvider);
    final dark = _dark;
    final desktop = next.uaMode == UaMode.desktop;
    final reload =
        next.uaMode != _appliedSettings.uaMode ||
        (desktop && next.viewportWidth != _appliedSettings.viewportWidth);
    if (!reload && dark == _appliedDark) return;
    final loadId = _loadId;
    final settings = await controller.getSettings();
    if (!mounted || controller != _controller) return;
    if (settings != null) {
      if (reload) {
        settings.userAgent = desktop
            ? AppConstants.desktopUserAgent
            : AppConstants.mobileUserAgent;
        settings.preferredContentMode = desktop
            ? UserPreferredContentMode.DESKTOP
            : UserPreferredContentMode.MOBILE;
      }
      settings.forceDark = dark ? ForceDark.ON : ForceDark.OFF;
      settings.algorithmicDarkeningAllowed = dark;
      await controller.setSettings(settings: settings);
      if (!mounted || controller != _controller) return;
      _appliedSettings = next;
    }
    if (dark != _appliedDark) {
      await controller.removeUserScriptsByGroupName(groupName: _themeGroup);
      if (!mounted || controller != _controller) return;
      await controller.addUserScript(userScript: _themeScript(dark));
      if (!mounted || controller != _controller) return;
      await controller.evaluateJavascript(source: _pageTheme(dark));
      _appliedDark = dark;
    }
    if (reload && loadId > 0 && _pageIndex(loadId) != null) {
      await controller.reload();
    }
  }

  static const _themeGroup = 'zoomview.theme';

  String _pageTheme(bool dark) =>
      '''
    (function() {
      var scheme = '${dark ? 'dark' : 'light'}';
      var root = document.documentElement;
      if (!root) return;
      root.style.colorScheme = scheme;
      if (document.head) {
        var meta = document.querySelector('meta[name="color-scheme"]');
        if (!meta) {
          meta = document.createElement('meta');
          meta.name = 'color-scheme';
          document.head.appendChild(meta);
        }
        meta.content = scheme;
      }
      if (window.__zoomviewSyncColorScheme) window.__zoomviewSyncColorScheme();
    })();
  ''';

  UserScript _themeScript(bool dark) => UserScript(
    groupName: _themeGroup,
    injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
    source:
        '''
${_pageTheme(dark)}
(function() {
  var scheme = '${dark ? 'dark' : 'light'}';
  var orig = window.matchMedia;
  var registry = [];
  function currentScheme() {
    var root = document.documentElement;
    return (root && root.style.colorScheme) || scheme;
  }
  function matchesQuery(q) {
    return q.indexOf(currentScheme()) !== -1;
  }
  function changeEvent(q, matched) {
    try {
      return new MediaQueryListEvent('change', {media: q, matches: matched});
    } catch (e) {
      var event = new Event('change');
      event.media = q;
      event.matches = matched;
      return event;
    }
  }
  // Notification only depends on the effective match, so a repeated sync
  // without a real change stays silent.
  function sync() {
    for (var i = 0; i < registry.length; i++) {
      var entry = registry[i];
      var next = matchesQuery(entry.query);
      if (next === entry.matches) continue;
      entry.matches = next;
      for (var j = 0; j < entry.callbacks.length; j++) {
        try {
          entry.callbacks[j].call(entry.list, changeEvent(entry.query, next));
        } catch (e) {}
      }
    }
  }
  try {
    Object.defineProperty(window, '__zoomviewSyncColorScheme', {value: sync, configurable: true});
  } catch (e) {
    window.__zoomviewSyncColorScheme = sync;
  }
  function entryFor(q, target) {
    for (var i = 0; i < registry.length; i++) {
      if (registry[i].query === q) return registry[i];
    }
    var entry = {query: q, callbacks: [], matches: matchesQuery(q), list: null};
    // One callback list for both APIs so a listener registered twice fires once.
    function add(cb) {
      if (typeof cb === 'function' && entry.callbacks.indexOf(cb) === -1) {
        entry.callbacks.push(cb);
      }
    }
    function remove(cb) {
      var i = entry.callbacks.indexOf(cb);
      if (i !== -1) entry.callbacks.splice(i, 1);
    }
    entry.list = new Proxy(target, {
      get: function(t, prop) {
        if (prop === 'matches') return matchesQuery(q);
        if (prop === 'addListener') return add;
        if (prop === 'removeListener') return remove;
        if (prop === 'addEventListener') return function(type, listener) {
          if (type === 'change') add(listener);
        };
        if (prop === 'removeEventListener') return function(type, listener) {
          if (type === 'change') remove(listener);
        };
        var val = t[prop];
        return typeof val === 'function' ? val.bind(t) : val;
      }
    });
    registry.push(entry);
    return entry;
  }
  window.matchMedia = function(q) {
    var target = orig.call(window, q);
    if (typeof q !== 'string' || q.indexOf('prefers-color-scheme') === -1) return target;
    return entryFor(q, target).list;
  };
})();
    ''',
  );

  @override
  Widget build(BuildContext context) {
    final settings = _initialSettings;
    final ua = settings.uaMode == UaMode.desktop
        ? AppConstants.desktopUserAgent
        : AppConstants.mobileUserAgent;
    final stealthScript = UserScript(
      source: '''
(function() {
  // --- anti-detection ---
  try { Object.defineProperty(navigator, 'webdriver', {get: () => false}); } catch(e) {}

  // realistic plugins (matches Chrome on iOS)
  var FakePlugin = function(n, d, f) { this.name = n; this.description = d; this.filename = f; this.length = 0; };
  var fakePlugins = [
    new FakePlugin('Chrome PDF Plugin', 'Portable Document Format', 'internal-pdf-viewer'),
    new FakePlugin('Chrome PDF Viewer', '', 'mhjfbmdgcfjbbpaeojofohoefgiehjai'),
    new FakePlugin('Native Client', '', 'internal-nacl-plugin'),
  ];
  fakePlugins.refresh = function() {};
  fakePlugins.item = function(i) { return this[i] || null; };
  fakePlugins.namedItem = function(n) { for (var i=0;i<this.length;i++) if(this[i].name===n) return this[i]; return null; };
  try { Object.defineProperty(navigator, 'plugins', {get: () => fakePlugins}); } catch(e) {}

  try { Object.defineProperty(navigator, 'languages', {get: () => ['zh-CN', 'zh', 'en-US', 'en']}); } catch(e) {}

  // hide automation markers
  try { delete navigator.__proto__.webdriver; } catch(e) {}
  try { delete window.cdc_adoQpoasnfa76pfcZLmcfl_Array; } catch(e) {}
  try { delete window.cdc_adoQpoasnfa76pfcZLmcfl_Promise; } catch(e) {}
  try { delete window.cdc_adoQpoasnfa76pfcZLmcfl_Symbol; } catch(e) {}

  // chrome object
  if (!window.chrome) window.chrome = {};
  window.chrome.app = {isInstalled: false, InstallState: {DISABLED:'disabled',INSTALLED:'installed',NOT_INSTALLED:'not_installed'}, RunningState: {CANNOT_RUN:'cannot_run',READY_TO_RUN:'ready_to_run',RUNNING:'running'}};
  window.chrome.runtime = {OnInstalledReason: {CHROME_UPDATE:'chrome_update',INSTALL:'install',SHARED_MODULE_UPDATE:'shared_module_update',UPDATE:'update'}, OnRestartRequiredReason: {APP_UPDATE:'app_update',OS_UPDATE:'os_update',PERIODIC:'periodic'}, PlatformArch: {ARM:'arm',MIPS:'mips',MIPS64:'mips64',X86_32:'x86-32',X86_64:'x86-64'}, PlatformNaclArch: {ARM:'arm',MIPS:'mips',MIPS64:'mips64',X86_32:'x86-32',X86_64:'x86-64'}, PlatformOs: {ANDROID:'android',CROS:'cros',LINUX:'linux',MAC:'mac',OPENBSD:'openbsd',WIN:'win'}, RequestUpdateCheckStatus: {NO_UPDATE:'no_update',THROTTLED:'throttled',UPDATE_AVAILABLE:'update_available'}};
  window.chrome.csi = function() { return {startE: Date.now(), onloadT: Date.now(), pageT: 0, tran: 15}; };
  window.chrome.loadTimes = function() { return {commitLoadTime: Date.now()/1000, connectionInfo: 'h2', finishDocumentLoadTime: 0, finishLoadTime: 0, firstPaintAfterLoadTime: 0, firstPaintTime: 0, navigationType: 'Other', npnNegotiatedProtocol: 'h2', requestTime: Date.now()/1000-0.3, startLoadTime: Date.now()/1000-0.3, wasAlternateProtocolAvailable: false, wasFetchedViaSpdy: true, wasNpnNegotiated: true}; };

  // hardware fingerprint consistency
  try { Object.defineProperty(navigator, 'hardwareConcurrency', {get: () => 8}); } catch(e) {}
  try { Object.defineProperty(navigator, 'deviceMemory', {get: () => 8}); } catch(e) {}
  try { Object.defineProperty(navigator, 'maxTouchPoints', {get: () => 5}); } catch(e) {}
  try { Object.defineProperty(navigator, 'vendor', {get: () => 'Apple Computer, Inc.'}); } catch(e) {}
  try { Object.defineProperty(navigator, 'platform', {get: () => 'iPhone'}); } catch(e) {}

  // Permissions API
  if (!navigator.permissions) {
    navigator.permissions = {
      query: function(desc) {
        return Promise.resolve({state: desc.name === 'notifications' ? 'denied' : 'prompt', onchange: null});
      }
    };
  }

  // Notification API stub
  if (!window.Notification) {
    window.Notification = function() {};
    window.Notification.permission = 'default';
    window.Notification.requestPermission = function() { return Promise.resolve('default'); };
  }

  // hide InAppWebView markers (keep flutter_inappwebview bridge functional)
  try { delete window.__InAppBrowser; } catch(e) {}
  try { Object.defineProperty(window, 'flutter_inappwebview', { enumerable: false }); } catch(e) {}

  // WebGL vendor/renderer consistency (Apple GPU)
  var origGetParameter = WebGLRenderingContext.prototype.getParameter;
  WebGLRenderingContext.prototype.getParameter = function(p) {
    if (p === 37445) return 'Apple Inc.';
    if (p === 37446) return 'Apple GPU';
    return origGetParameter.call(this, p);
  };
  if (typeof WebGL2RenderingContext !== 'undefined') {
    var origGetParameter2 = WebGL2RenderingContext.prototype.getParameter;
    WebGL2RenderingContext.prototype.getParameter = function(p) {
      if (p === 37445) return 'Apple Inc.';
      if (p === 37446) return 'Apple GPU';
      return origGetParameter2.call(this, p);
    };
  }
})();
      ''',
      injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
    );

    return InAppWebView(
      findInteractionController: _findController,
      initialUrlRequest: URLRequest(
        url: WebUri(
          widget.initialUrl.isEmpty ? 'about:blank' : widget.initialUrl,
        ),
      ),
      initialUserScripts: UnmodifiableListView([
        _themeScript(_dark),
        stealthScript,
      ]),
      initialSettings: InAppWebViewSettings(
        userAgent: ua,
        builtInZoomControls: true,
        displayZoomControls: false,
        useWideViewPort: true,
        loadWithOverviewMode: true,
        supportZoom: true,
        javaScriptEnabled: true,
        javaScriptCanOpenWindowsAutomatically: true,
        domStorageEnabled: true,
        databaseEnabled: true,
        useShouldOverrideUrlLoading: true,
        useOnDownloadStart: true,
        allowsBackForwardNavigationGestures: true,
        preferredContentMode: settings.uaMode == UaMode.desktop
            ? UserPreferredContentMode.DESKTOP
            : UserPreferredContentMode.MOBILE,
        forceDark: _dark ? ForceDark.ON : ForceDark.OFF,
        forceDarkStrategy:
            ForceDarkStrategy.PREFER_WEB_THEME_OVER_USER_AGENT_DARKENING,
        algorithmicDarkeningAllowed: _dark,
      ),
      shouldOverrideUrlLoading: (controller, navigationAction) async {
        final uri = navigationAction.request.url;
        AppLogger.instance.d(
          'Download',
          'shouldOverrideUrlLoading: url=$uri isDownload=${uri != null ? _isDownloadUrl(uri) : false}',
        );
        if (uri != null && _isDownloadUrl(uri)) {
          final fileName = _extractFileName(uri);
          AppLogger.instance.i(
            'Download',
            'INTERCEPTED download url=$uri fileName=$fileName',
          );
          widget.onDownloadUrlDetected?.call(uri.toString(), fileName);
          return NavigationActionPolicy.CANCEL;
        }
        return NavigationActionPolicy.ALLOW;
      },
      onReceivedError: (controller, request, error) {
        AppLogger.instance.e(
          'WebView',
          'error: isMainFrame=${request.isForMainFrame} type=${error.type} desc=${error.description} url=${request.url}',
        );
      },
      onConsoleMessage: (controller, consoleMessage) {
        AppLogger.instance.d(
          'WebView',
          'JS ${consoleMessage.messageLevel}: ${consoleMessage.message}',
        );
      },
      onWebViewCreated: (controller) async {
        if (!mounted) return;
        _controller = controller;
        controller.addJavaScriptHandler(
          handlerName: 'onDownloadLink',
          callback: (args) {
            AppLogger.instance.i(
              'Download',
              'JS bridge onDownloadLink: args=$args',
            );
            if (args.isNotEmpty) {
              final url = args[0].toString();
              final fileName = args.length > 1
                  ? args[1].toString()
                  : 'download';
              widget.onDownloadUrlDetected?.call(url, fileName);
            }
            return null;
          },
        );
        widget.onControllerCreated((
          web: controller,
          find: _findController,
          zoomTo: _zoomTo,
        ));
        // Stored settings can arrive while the platform view is being created.
        await _syncSettings();
        if (!mounted || controller != _controller) return;
        final s = await controller.getSettings();
        AppLogger.instance.i(
          'WebView',
          'created: forceDark=${s?.forceDark}, algorithmicDarkening=${s?.algorithmicDarkeningAllowed}, darkMode=$_dark',
        );
      },
      onLoadStart: (controller, url) {
        final index = _pageIndex();
        if (index == null || url?.toString() == 'about:blank') return;
        _waitingBeforeLoad = _waitingForViewport;
        _waitingForViewport = true;
        _baseScale = null;
        _appliedZoom = 1.0;
        _loadId++;
        final browser = ref.read(browserProvider.notifier);
        browser.setLoading(index, true);
        if (url != null) browser.updateUrl(index, url.toString());
      },
      onUpdateVisitedHistory: (controller, url, isReload) {
        final index = _pageIndex();
        if (index != null && url != null) {
          ref.read(browserProvider.notifier).updateUrl(index, url.toString());
        }
      },
      onLoadStop: (controller, url) async {
        final index = _pageIndex();
        if (index == null || url?.toString() == 'about:blank') return;
        final myLoadId = _loadId;
        final browser = ref.read(browserProvider.notifier);
        browser.setLoading(index, false);
        if (url != null) browser.updateUrl(index, url.toString());
        final title = await controller.getTitle() ?? '';
        final titleIndex = _pageIndex(myLoadId);
        if (titleIndex == null) return;
        browser.updateTitle(titleIndex, title);

        if (url != null && title.isNotEmpty) {
          widget.onPageLoaded?.call(title, url.toString());
        }

        await controller.evaluateJavascript(source: _pageTheme(_dark));

        if (_pageIndex(myLoadId) == null) return;
        // Force desktop viewport and enable zoom
        final viewportSettings = ref.read(settingsProvider);
        final viewportWidth = viewportSettings.uaMode == UaMode.desktop
            ? viewportSettings.viewportWidth
            : 0;
        if (viewportWidth > 0) {
          await controller.evaluateJavascript(
            source:
                '''
            var meta = document.querySelector('meta[name="viewport"]');
            if (!meta) {
              meta = document.createElement('meta');
              meta.name = 'viewport';
              document.head.appendChild(meta);
            }
            meta.setAttribute('content', 'width=$viewportWidth, initial-scale=0.25, maximum-scale=10.0, user-scalable=yes');
          ''',
          );
        } else {
          await controller.evaluateJavascript(
            source: '''
            var meta = document.querySelector('meta[name="viewport"]');
            if (meta) {
              meta.setAttribute('content', 'width=device-width, initial-scale=1.0, maximum-scale=10.0, user-scalable=yes');
            }
          ''',
          );
        }

        if (_pageIndex(myLoadId) == null) return;
        await controller.evaluateJavascript(
          source: '''
          (function() {
            if (window.__dlInterceptorInstalled) return;
            window.__dlInterceptorInstalled = true;
            var exts = ['.zip','.gz','.tgz','.bz2','.xz','.rar','.7z','.apk','.ipa','.dmg','.exe','.msi','.pkg','.deb','.rpm','.iso','.img','.bin','.tar'];
            function isDl(href) {
              try {
                var u = new URL(href, location.href);
                var p = u.pathname.toLowerCase();
                for (var i = 0; i < exts.length; i++) { if (p.endsWith(exts[i])) return true; }
                var h = u.hostname;
                if (h === 'github.com') {
                  if (p.indexOf('/releases/download/') !== -1) return true;
                  if (p.indexOf('/archive/') !== -1) return true;
                  if (p.indexOf('/actions/') !== -1 && p.indexOf('/artifacts/') !== -1) return true;
                  if (p.indexOf('/suites/') !== -1 && p.indexOf('/artifacts/') !== -1) return true;
                }
                if (h.endsWith('.githubusercontent.com') || h === 'codeload.github.com') return true;
              } catch(e) {}
              return false;
            }
            document.addEventListener('click', function(e) {
              var el = e.target;
              var tag = el ? (el.tagName || '') + '.' + (el.className || '') : 'null';
              var link = el ? el.closest('a[href]') : null;
              if (!link) {
                console.log('[DL-INTERCEPT] click on non-link: tag=' + tag + ' outerHTML=' + (el ? el.outerHTML.substring(0, 200) : 'null'));
                return;
              }
              var href = link.getAttribute('href');
              if (!href) return;
              var hasDlAttr = link.hasAttribute('download');
              var matchesDl = isDl(href);
              console.log('[DL-INTERCEPT] click on link: href=' + href + ' download=' + hasDlAttr + ' isDl=' + matchesDl);
              if (hasDlAttr || matchesDl) {
                try {
                  var u = new URL(href, location.href);
                  var name = u.pathname.split('/').pop() || 'download';
                  var bridgeOk = !!(window.flutter_inappwebview && window.flutter_inappwebview.callHandler);
                  console.log('[DL-INTERCEPT] MATCH: url=' + u.href + ' name=' + name + ' bridge=' + bridgeOk);
                  if (bridgeOk) {
                    e.preventDefault();
                    e.stopPropagation();
                    window.flutter_inappwebview.callHandler('onDownloadLink', u.href, name);
                  }
                } catch(err) { console.log('[DL-INTERCEPT] ERROR: ' + err.message); }
              }
            }, true);
          })();
        ''',
        );

        if (_pageIndex(myLoadId) == null) return;
        Future.delayed(const Duration(milliseconds: 500), () async {
          final index = _pageIndex(myLoadId);
          if (index == null || !_waitingForViewport) return;
          _waitingForViewport = false;
          final tab = ref.read(browserProvider).tabs[index];
          // The fitted viewport is 100% even when its native scale is 0.25.
          await _zoomTo(tab.zoomLevel);
          if (_pageIndex(myLoadId) == null) return;
          if (!_scrollRestored && tab.scrollPosition > 0) {
            await controller.scrollTo(
              x: 0,
              y: tab.scrollPosition.toInt(),
              animated: false,
            );
            if (_pageIndex(myLoadId) == null) return;
          }
          _scrollRestored = true;
        });
      },
      onZoomScaleChanged: (controller, oldScale, newScale) {
        final index = _pageIndex();
        if (index == null || newScale <= 0 || !newScale.isFinite) return;
        if (_waitingForViewport) {
          _baseScale = newScale;
          return;
        }
        if (_applyingZoom) return;
        // Use callback units throughout. Android getZoomScale divides by density.
        _baseScale ??= oldScale > 0 ? oldScale : newScale / _appliedZoom;
        final currentZoom = ref.read(browserProvider).tabs[index].zoomLevel;
        final logicalZoom = newScale / _baseScale!;
        final clamped = logicalZoom.clamp(
          AppConstants.minZoom,
          AppConstants.maxZoom,
        );
        final rounded = double.parse(clamped.toStringAsFixed(1));
        _appliedZoom = logicalZoom;
        if ((rounded - currentZoom).abs() >= 0.05) {
          ref.read(browserProvider.notifier).updateZoom(index, rounded);
        }
      },
      onNavigationResponse: (controller, navigationResponse) async {
        if (!navigationResponse.isForMainFrame) {
          return NavigationResponseAction.ALLOW;
        }
        final response = navigationResponse.response;
        if (response == null) return NavigationResponseAction.ALLOW;

        final mimeType = response.mimeType?.toLowerCase() ?? '';
        final url = response.url;
        final headers = response.headers ?? {};
        final contentDisposition =
            headers['Content-Disposition']?.toLowerCase() ??
            headers['content-disposition']?.toLowerCase() ??
            '';
        final isAttachment = contentDisposition.contains('attachment');

        AppLogger.instance.d(
          'Download',
          'onNavigationResponse: url=$url mime=$mimeType canShow=${navigationResponse.canShowMIMEType} isAttachment=$isAttachment isDownloadUrl=${url != null ? _isDownloadUrl(url) : false}',
        );

        if (!navigationResponse.canShowMIMEType ||
            isAttachment ||
            (mimeType.isNotEmpty && !_isWebMimeType(mimeType)) ||
            (url != null && _isDownloadUrl(url))) {
          final fileName =
              response.suggestedFilename ??
              _fileNameFromDisposition(contentDisposition) ??
              (url != null ? _extractFileName(url) : 'download');
          widget.onDownloadUrlDetected?.call(url?.toString() ?? '', fileName);
          // CANCEL leaves the page that is on screen, so undo the pending
          // url/loading that onLoadStart recorded for the download request.
          WebUri? page;
          try {
            page = await controller.getUrl();
          } catch (_) {}
          final index = _pageIndex();
          if (index != null) {
            final browser = ref.read(browserProvider.notifier);
            browser.setLoading(index, false);
            if (page != null) browser.updateUrl(index, page.toString());
            _waitingForViewport = _waitingBeforeLoad;
            _baseScale = null;
            _appliedZoom = ref.read(browserProvider).tabs[index].zoomLevel;
          }
          return NavigationResponseAction.CANCEL;
        }
        return NavigationResponseAction.ALLOW;
      },
      onProgressChanged: (controller, progress) {
        final index = _pageIndex();
        if (index == null) return;
        ref.read(browserProvider.notifier).setProgress(index, progress / 100.0);
      },
      onDownloadStartRequest: (controller, request) {
        AppLogger.instance.i(
          'Download',
          'onDownloadStartRequest: url=${request.url} mime=${request.mimeType} filename=${request.suggestedFilename} contentLength=${request.contentLength}',
        );
        widget.onDownloadRequested?.call(request);
      },
    );
  }
}

bool _isDownloadUrl(Uri uri) {
  final path = uri.path.toLowerCase();
  const exts = [
    '.zip',
    '.gz',
    '.tgz',
    '.bz2',
    '.xz',
    '.rar',
    '.7z',
    '.apk',
    '.ipa',
    '.dmg',
    '.exe',
    '.msi',
    '.pkg',
    '.deb',
    '.rpm',
    '.iso',
    '.img',
    '.bin',
    '.tar',
  ];
  for (final ext in exts) {
    if (path.endsWith(ext)) return true;
  }
  final host = uri.host;
  if (host == 'github.com') {
    if (path.contains('/releases/download/')) return true;
    if (path.contains('/archive/')) return true;
    if (path.contains('/actions/') && path.contains('/artifacts/')) return true;
    if (path.contains('/suites/') && path.contains('/artifacts/')) return true;
  }
  if (host.endsWith('.githubusercontent.com') ||
      host == 'codeload.github.com') {
    return true;
  }
  return false;
}

bool _isWebMimeType(String mimeType) {
  if (mimeType.startsWith('text/')) return true;
  if (mimeType.startsWith('image/')) return true;
  if (mimeType.startsWith('audio/')) return true;
  if (mimeType.startsWith('video/')) return true;
  const webTypes = [
    'application/json',
    'application/javascript',
    'application/xml',
    'application/xhtml+xml',
    'application/pdf',
    'application/x-javascript',
    'application/ecmascript',
    'application/rss+xml',
    'application/atom+xml',
    'application/wasm',
    'application/manifest+json',
    'multipart/form-data',
  ];
  return webTypes.contains(mimeType);
}

String? _fileNameFromDisposition(String disposition) {
  if (disposition.isEmpty) return null;
  final regex = RegExp(
    r'''filename\*?=(?:UTF-8''|"?)([^";]+)"?''',
    caseSensitive: false,
  );
  final match = regex.firstMatch(disposition);
  if (match != null) {
    final name = Uri.decodeFull(match.group(1)!.trim());
    if (name.isNotEmpty) return name;
  }
  return null;
}

String _extractFileName(Uri uri) {
  final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
  if (segments.isEmpty) return 'download';
  return segments.last;
}
