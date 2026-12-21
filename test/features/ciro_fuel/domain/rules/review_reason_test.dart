import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/rules/review_reason.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('encodes each step as the backend reason', () {
    expect(
      ReviewReason.encode(CaptureStep.dashboardBefore),
      'ciro:photo-suspected:dashboard-before',
    );
    expect(ReviewReason.encode(CaptureStep.pump), 'ciro:photo-suspected:pump');
    expect(
      ReviewReason.encode(CaptureStep.dashboardAfter),
      'ciro:photo-suspected:dashboard-after',
    );
  });

  test('decodes what it encodes', () {
    for (final step in CaptureStep.values) {
      expect(ReviewReason.decode(ReviewReason.encode(step)), step);
    }
  });

  test('any other reason decodes to null (neutral words, FR-008)', () {
    expect(ReviewReason.decode(null), isNull);
    expect(ReviewReason.decode(''), isNull);
    expect(ReviewReason.decode('The pump photo is blurry'), isNull);
    expect(ReviewReason.decode('ciro:photo-suspected:'), isNull);
    expect(ReviewReason.decode('ciro:photo-suspected:engine'), isNull);
  });
}
