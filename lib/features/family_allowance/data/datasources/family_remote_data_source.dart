import 'package:injectable/injectable.dart';

import '../../domain/entities/money.dart';
import '../models/child_list_item_model.dart';
import '../models/json_read.dart';
import '../models/family_state_model.dart';
import '../models/link_code_model.dart';
import 'allowance_api.dart';

@lazySingleton
class FamilyRemoteDataSource {
  FamilyRemoteDataSource(this._api);

  final AllowanceApi _api;

  Future<FamilyStateModel> getMe() async {
    final data = await _api.get('/family/me');
    return FamilyStateModel.fromJson(
      AllowanceApi.requireMap(data),
      syncedAt: DateTime.now(),
    );
  }

  Future<LinkCodeModel> createLinkCode() async {
    final data = await _api.post('/family/link-codes');
    return LinkCodeModel.fromJson(AllowanceApi.requireMap(data));
  }

  Future<LinkCodeModel> getCurrentLinkCode() async {
    final data = await _api.get('/family/link-codes/current');
    return LinkCodeModel.fromJson(AllowanceApi.requireMap(data));
  }

  Future<void> cancelLinkCode() async {
    await _api.delete('/family/link-codes/current');
  }

  Future<LinkPreviewModel> preview(String code) async {
    final data = await _api.post(
      '/family/link-codes/preview',
      body: {'code': code},
    );
    return LinkPreviewModel.fromJson(AllowanceApi.requireMap(data));
  }

  Future<void> claim(String code) async {
    await _api.post('/family/link-codes/claim', body: {'code': code});
  }

  /// `DELETE /family/children/{childId}` → the balance returned to the parent.
  Future<Money> unlinkChild(String childId) async {
    final data = await _api.delete(
      '/family/children/${Uri.encodeComponent(childId)}',
    );
    return readMoney(AllowanceApi.requireMap(data)['returnedHalalas']);
  }

  Future<ChildListItemModel> confirm() async {
    final data = AllowanceApi.requireMap(
      await _api.post('/family/link-codes/current/confirm'),
    );
    return ChildListItemModel.fromJson(AllowanceApi.requireMap(data['child']));
  }
}
