import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../theme/app_theme.dart';

/// Shows a website (HTML text) inside the app, like a small browser.
///
/// - [html]: the full page to show. It reloads whenever the text changes.
/// - [revision]: change this number to force a reload of the same page.
/// - [onError]: called with a short message when the page has a problem
///   (a JavaScript error, a file that did not load...). The same message is
///   reported only once per load, so the AI is not flooded.
/// - [onBlockedLink]: called when the page tries to open another web address.
///   Links are blocked so the preview never leaves your page.
class LivePreview extends StatefulWidget {
  const LivePreview({
    super.key,
    required this.html,
    this.revision = 0,
    this.onError,
    this.onBlockedLink,
    this.radius = 18,
  });

  final String html;
  final int revision;
  final void Function(String message)? onError;
  final void Function(String url)? onBlockedLink;
  final double radius;

  /// Adds a tiny script that reports errors back to the app.
  /// It is added on ONE line, so the line numbers in error messages stay correct.
  static String prepare(String html) {
    const script = '<script>(function(){'
        'function r(m){try{OrbitBridge.postMessage(String(m));}catch(e){}}'
        'window.addEventListener("error",function(e){'
        'var t=e.target;'
        'if(t&&t!==window&&(t.src||t.href)){r("Failed to load: "+(t.src||t.href));return;}'
        'r("JS error: "+e.message+" (line "+e.lineno+")");'
        '},true);'
        'window.addEventListener("unhandledrejection",function(e){'
        'var x=e.reason;r("Promise error: "+(x&&x.message?x.message:x));'
        '});'
        'var ce=console.error;'
        'console.error=function(){'
        'r("console.error: "+Array.prototype.join.call(arguments," "));'
        'ce.apply(console,arguments);};'
        '})();</script>';

    final head = RegExp(r'<head[^>]*>', caseSensitive: false).firstMatch(html);
    if (head != null) {
      return html.replaceRange(head.end, head.end, script);
    }
    final htmlTag = RegExp(r'<html[^>]*>', caseSensitive: false).firstMatch(html);
    if (htmlTag != null) {
      return html.replaceRange(htmlTag.end, htmlTag.end, script);
    }
    final doctype =
        RegExp(r'<!doctype[^>]*>', caseSensitive: false).firstMatch(html);
    if (doctype != null) {
      return html.replaceRange(doctype.end, doctype.end, script);
    }
    return '$script$html';
  }

  @override
  State<LivePreview> createState() => _LivePreviewState();
}

class _LivePreviewState extends State<LivePreview> {
  late final WebViewController _controller;
  final Set<String> _seen = <String>{};
  bool _loading = false;

  @override
  void initState() {
    super.initState();

    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..addJavaScriptChannel(
        'OrbitBridge',
        onMessageReceived: (JavaScriptMessage message) {
          final text = message.message.trim();
          if (text.isEmpty) return;
          if (_seen.length >= 20) return; // too many different errors, stop
          if (_seen.add(text)) widget.onError?.call(text);
        },
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (NavigationRequest request) {
            final url = request.url;
            if (url.startsWith('about:blank') || url.startsWith('data:')) {
              return NavigationDecision.navigate;
            }
            widget.onBlockedLink?.call(url);
            return NavigationDecision.prevent;
          },
          onPageStarted: (_) {
            if (mounted) setState(() => _loading = true);
          },
          onPageFinished: (_) {
            if (mounted) setState(() => _loading = false);
          },
          onWebResourceError: (WebResourceError error) {
            if (error.isForMainFrame == false) return;
            final text = 'Page error: ${error.description}';
            if (_seen.add(text)) widget.onError?.call(text);
          },
        ),
      );

    _load();
  }

  @override
  void didUpdateWidget(covariant LivePreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.html != widget.html ||
        oldWidget.revision != widget.revision) {
      _load();
    }
  }

  void _load() {
    _seen.clear();
    if (widget.html.trim().isEmpty) return;
    _controller.loadHtmlString(LivePreview.prepare(widget.html));
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final empty = widget.html.trim().isEmpty;

    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.radius),
      child: Stack(
        children: [
          Positioned.fill(
            child: empty
                ? Container(
                    color: AppTheme.surface(isDark),
                    alignment: Alignment.center,
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'No website yet.\nAsk the AI to build something.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 15,
                        height: 1.4,
                        color: AppTheme.textSecondary(isDark),
                      ),
                    ),
                  )
                : ColoredBox(
                    color: Colors.white,
                    child: WebViewWidget(controller: _controller),
                  ),
          ),
          if (_loading && !empty)
            const Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: LinearProgressIndicator(minHeight: 2),
            ),
        ],
      ),
    );
  }
}
