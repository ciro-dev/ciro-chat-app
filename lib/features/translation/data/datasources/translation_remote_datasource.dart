import 'package:injectable/injectable.dart';

import '../../../../core/network/dio_client.dart';

@injectable
class TranslationRemoteDataSource {
  final DioClient _dioClient;

  TranslationRemoteDataSource(this._dioClient);

  /// `GET /translation/balance` — the seconds of translation left.
  Future<int> remainingSeconds() async {
    final response = await _dioClient.dio.get<dynamic>('/translation/balance');
    final body = response.data as Map;
    final data = (body['data'] ?? body) as Map;
    return (data['remainingSeconds'] as num).toInt();
  }
}
