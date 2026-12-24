import 'package:equatable/equatable.dart';

/// Where a payment stands. Only the server decides it.
enum CheckoutStatus {
  pending,
  completed,
  failed;

  /// `initiating`, and any status this version doesn't know, is still pending.
  static CheckoutStatus fromWire(Object? wire) => switch (wire) {
    'completed' => completed,
    'failed' => failed,
    _ => pending,
  };
}

/// What the app does after the server started a payment (`next`).
sealed class PaymentNext extends Equatable {
  const PaymentNext();

  static PaymentNext fromJson(Object? json) {
    if (json is! Map) return const PaymentNone();
    switch (json['kind']) {
      case 'none':
        return const PaymentNone();
      case 'store':
        return PaymentStore(
          storeProductId: '${json['storeProductId'] ?? ''}',
          accountToken: '${json['accountToken'] ?? ''}',
        );
      default:
        return PaymentRedirect(Uri.tryParse('${json['url'] ?? ''}'));
    }
  }

  @override
  List<Object?> get props => [];
}

/// The user pays on the provider's own page.
class PaymentRedirect extends PaymentNext {
  const PaymentRedirect(this.url);

  final Uri? url;

  /// The host rule the backend applies too: `https` and `edfapay.com` or a
  /// subdomain of it. The app opens nothing else.
  bool get isTrusted {
    final url = this.url;
    if (url == null || url.scheme != 'https') return false;
    final host = url.host.toLowerCase();
    return host == 'edfapay.com' || host.endsWith('.edfapay.com');
  }

  @override
  List<Object?> get props => [url];
}

/// The user pays in the phone's app store.
class PaymentStore extends PaymentNext {
  const PaymentStore({
    required this.storeProductId,
    required this.accountToken,
  });

  final String storeProductId;

  /// The server's random id for this user, to trace the store purchase.
  final String accountToken;

  @override
  List<Object?> get props => [storeProductId, accountToken];
}

/// Nothing to pay on: read the result from the server.
class PaymentNone extends PaymentNext {
  const PaymentNone();
}

/// A payment the server started.
class StartedPayment extends Equatable {
  const StartedPayment({
    required this.paymentId,
    required this.status,
    required this.next,
  });

  final String paymentId;
  final CheckoutStatus status;
  final PaymentNext next;

  @override
  List<Object?> get props => [paymentId, status, next];
}
