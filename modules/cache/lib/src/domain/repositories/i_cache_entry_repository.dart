import 'package:platform_core/domain.dart';

import '../entities/cache_entry_entity.dart';

/// SAMPLE — repository contract for cached rows. Implemented in `cache`.
abstract class ICacheEntryRepository {
  Future<Result<CacheEntryEntity?>> getByKey(String key);

  Future<Result<void>> save(String key, String value);
}
