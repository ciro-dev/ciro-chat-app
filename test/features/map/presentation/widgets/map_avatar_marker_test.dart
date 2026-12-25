import 'package:ciro_chat_app/features/map/domain/entities/map_user.dart';
import 'package:ciro_chat_app/features/map/presentation/widgets/map_avatar_marker.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../family_allowance/presentation/ui_test_helpers.dart';

void main() {
  setUpAll(initUiTests);

  testWidgets('shows the letter while there is no picture', (tester) async {
    await pumpUi(
      tester,
      MapAvatarMarker(
        user: MapUser(
          id: 'u1',
          name: 'Anna',
          avatarUrl: 'https://example.invalid/avatar.png',
          isOnline: true,
          latitude: 30,
          longitude: 31,
          lastUpdatedAt: DateTime(2026),
        ),
      ),
    );

    expect(find.text('A'), findsOneWidget);
  });
}
