import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../../core/theme/app_constants.dart';
import '../../../ciro_fuel/presentation/widgets/fuel_assets.dart';
import '../../../ciro_fuel/presentation/widgets/fuel_page_text.dart';
import '../../../ciro_fuel/presentation/widgets/fuel_style.dart';

/// The EdfaPay checkout in a webview (R22). It shows the page's host and a
/// lock, closes by itself on a return URL and can be closed by the user at any
/// time. It decides nothing about the payment.
class CheckoutWebViewPage extends StatefulWidget {
  const CheckoutWebViewPage({
    super.key,
    required this.url,
    required this.returnPrefixes,
  });

  final Uri url;
  final List<String> returnPrefixes;

  /// Opens [url] and completes when the page closes. How it closed says
  /// nothing about the payment: ask the server.
  static Future<void> open(
    BuildContext context,
    Uri url, {
    List<String>? returnPrefixes,
  }) => Navigator.of(context).push<void>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => CheckoutWebViewPage(
        url: url,
        returnPrefixes:
            returnPrefixes ?? AppConstants.fuelCheckoutReturnUrlPrefixes,
      ),
    ),
  );

  /// True when [url] starts with one of the configured return prefixes.
  static bool isReturnUrl(String url, List<String> prefixes) =>
      prefixes.any((p) => p.isNotEmpty && url.startsWith(p));

  /// Links that are not `http(s)` (a banking app, `tel:`) leave the app.
  static bool isExternal(Uri uri) =>
      uri.scheme != 'http' && uri.scheme != 'https' && uri.scheme != 'about';

  @override
  State<CheckoutWebViewPage> createState() => _CheckoutWebViewPageState();
}

class _CheckoutWebViewPageState extends State<CheckoutWebViewPage> {
  late final WebViewController _controller;
  bool _loading = true;
  bool _closed = false;

  void _close() {
    if (_closed || !mounted) return;
    _closed = true;
    Navigator.of(context).pop();
  }

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            if (mounted) setState(() => _loading = false);
          },
          onNavigationRequest: (request) {
            if (CheckoutWebViewPage.isReturnUrl(
              request.url,
              widget.returnPrefixes,
            )) {
              _close();
              return NavigationDecision.prevent;
            }
            final uri = Uri.tryParse(request.url);
            if (uri != null && CheckoutWebViewPage.isExternal(uri)) {
              launchUrl(uri, mode: LaunchMode.externalApplication);
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
        ),
      )
      ..loadRequest(widget.url);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Scaffold(
        backgroundColor: FuelColors.background,
        appBar: FuelAppBar(
          leading: IconButton(
            key: const ValueKey('webview-close'),
            icon: SvgPicture.asset(
              FuelAssets.close,
              width: 18,
              height: 18,
              colorFilter: const ColorFilter.mode(
                FuelColors.textPrimary,
                BlendMode.srcIn,
              ),
            ),
            onPressed: () => _close(),
          ),
          title: Row(
            children: [
              const Icon(Icons.lock, size: 16, color: FuelColors.primaryDark),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  widget.url.host,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14),
                ),
              ),
            ],
          ),
          bottom: _loading
              ? const PreferredSize(
                  preferredSize: Size.fromHeight(2),
                  child: LinearProgressIndicator(minHeight: 2),
                )
              : null,
        ),
        body: SafeArea(child: WebViewWidget(controller: _controller)),
      ),
    );
  }
}
