import 'package:ciro_chat_app/features/reels/data/models/creator_profile_model.dart';
import 'package:ciro_chat_app/features/reels/data/models/search_user_model.dart';
import 'package:flutter_test/flutter_test.dart';

/// The backend renamed `username` to `ciroId` in every response.
void main() {
  test('search results read ciroId', () {
    final user = SearchUserModel.fromJson(const {
      '_id': 'u1',
      'name': 'Sara',
      'ciroId': 'sara_1',
      'username': 'old',
    });
    expect(user.ciroId, 'sara_1');
  });

  test('a creator without a Ciro ID still loads', () {
    CreatorProfileModel read(Map<String, dynamic> user) =>
        CreatorProfileModel.fromJson({'user': user});

    expect(read({'id': 'u1', 'name': 'Sara'}).ciroId, '');
    expect(read({'id': 'u1', 'ciroId': 'sara_1'}).ciroId, 'sara_1');
  });
}
