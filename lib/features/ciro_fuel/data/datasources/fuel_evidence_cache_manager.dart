import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/network/dio_client.dart';
import 'dio_file_service.dart';

/// Cache for fetched evidence photos. It is emptied at logout
/// (`FuelLocalDataSource.clearAll()`, constitution V-A step 8).
@lazySingleton
class FuelEvidenceCacheManager extends CacheManager {
  FuelEvidenceCacheManager(DioClient client)
    : super(
        Config(
          'ciroFuelEvidence',
          stalePeriod: const Duration(days: 1),
          maxNrOfCacheObjects: 120,
          fileService: DioFileService(client),
        ),
      );
}
