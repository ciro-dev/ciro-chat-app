import '../entities/fuel_enums.dart';

/// Statuses only move forward (constitution II, state promotion).
bool canReplacePaymentStatus(PaymentStatus old, PaymentStatus next) =>
    next == old || next.weight > old.weight;

/// The status to keep when [incoming] arrives while [current] is held.
PaymentStatus promotePaymentStatus(
  PaymentStatus? current,
  PaymentStatus incoming,
) => current == null || canReplacePaymentStatus(current, incoming)
    ? incoming
    : current;
