import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../data/payment_repository.dart';
import '../utils/app_theme.dart';

enum CheckoutResult {
  /// Paystack sent the customer back after a charge attempt. This does NOT mean
  /// it was paid: the server verifies that separately.
  returned,

  /// The customer cancelled or closed the page.
  cancelled,
}

/// Paystack's hosted checkout in an in-app browser. It ends when Paystack
/// redirects to [PaymentSession.callbackUrl], which is caught here and never
/// loaded.
class PaymentScreen extends StatefulWidget {
  const PaymentScreen({super.key, required this.session});

  final PaymentSession session;

  static Future<CheckoutResult> open(
    BuildContext context,
    PaymentSession session,
  ) async {
    final result = await Navigator.of(context).push<CheckoutResult>(
      MaterialPageRoute(builder: (_) => PaymentScreen(session: session)),
    );
    return result ?? CheckoutResult.cancelled;
  }

  /// Only ever load Paystack's own pages, whatever the server returned.
  static bool isTrustedCheckoutUrl(String url) {
    final uri = Uri.tryParse(url);
    return uri != null &&
        uri.scheme == 'https' &&
        (uri.host == 'paystack.com' || uri.host.endsWith('.paystack.com'));
  }

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  late final WebViewController _controller;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            if (request.url.startsWith(widget.session.callbackUrl)) {
              final cancelled = request.url.contains('cancelled=1');
              _finish(
                cancelled ? CheckoutResult.cancelled : CheckoutResult.returned,
              );
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
          onPageStarted: (_) {
            if (mounted) setState(() => _loading = true);
          },
          onPageFinished: (_) {
            if (mounted) setState(() => _loading = false);
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame ?? true) {
              if (mounted) {
                setState(() {
                  _failed = true;
                  _loading = false;
                });
              }
            }
          },
        ),
      );
    _load();
  }

  void _load() {
    if (!PaymentScreen.isTrustedCheckoutUrl(widget.session.authorizationUrl)) {
      setState(() {
        _failed = true;
        _loading = false;
      });
      return;
    }
    setState(() {
      _failed = false;
      _loading = true;
    });
    _controller.loadRequest(Uri.parse(widget.session.authorizationUrl));
  }

  void _finish(CheckoutResult result) {
    if (mounted) Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _finish(CheckoutResult.cancelled);
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Secure payment'),
          leading: IconButton(
            tooltip: 'Close',
            icon: const Icon(Icons.close_rounded),
            onPressed: () => _finish(CheckoutResult.cancelled),
          ),
        ),
        body: SafeArea(
          child: _failed
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('We couldn\'t load the payment page.'),
                      TextButton(
                        onPressed: _load,
                        child: const Text('Try again'),
                      ),
                    ],
                  ),
                )
              : Stack(
                  children: [
                    WebViewWidget(controller: _controller),
                    if (_loading)
                      const Align(
                        alignment: Alignment.topCenter,
                        child: LinearProgressIndicator(
                          color: AppColors.text,
                          backgroundColor: AppColors.surfaceHigh,
                        ),
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}
