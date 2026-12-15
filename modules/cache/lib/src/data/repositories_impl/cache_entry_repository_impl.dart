import 'package:injectable/injectable.dart';
import 'package:platform_core/platform_core.dart';

import '../../domain/entities/cache_entry_entity.dart';
import '../../domain/repositories/i_cache_entry_repository.dart';
import '../data_sources/local/cache_entry_local_data_source.dart';
import '../models/cache_entry_model.dart';

/// SAMPLE — wraps the data source in `execute()` so nothing throws past the
/// data layer, and maps [CacheEntryModel] to the domain entity.
@LazySingleton(as: ICacheEntryRepository)
class CacheEntryRepositoryImpl extends BaseRepository
    implements ICacheEntryRepository {
  CacheEntryRepositoryImpl(this._local);

  final ICacheEntryLocalDataSource _local;

  @override
  Future<Result<CacheEntryEntity?>> getByKey(String key) {
    return execute<CacheEntryModel?, CacheEntryEntity?>(
      () => _local.getEntry(key),
      mapper: (model) => model?.toEntity(),
    );
  }

  @override
  Future<Result<void>> save(String key, String value) {
    return execute<void, void>(() => _local.save(key, value));
  }
}
