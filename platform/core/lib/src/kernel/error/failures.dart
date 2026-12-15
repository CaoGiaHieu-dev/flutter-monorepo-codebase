/// Convenience re-export — [AppFailure] is declared in `platform_core`.
///
/// Failures are part of the `Result` contract, so they belong at the centre of
/// the architecture alongside it, not in an infrastructure package. Declaring
/// them there is what allows `platform_core` to depend on nothing — not on
/// `platform_core`, and so not on Flutter either — which is the Clean
/// Architecture direction: Domain depends on nothing, every other layer may
/// depend on Domain.
///
/// This file lets a `package:platform_core/core_common.dart` import resolve
/// `AppFailure` without also importing `platform_core`. Prefer importing
/// `package:platform_core/domain_core.dart` directly in new code.
library;

export 'package:platform_core/src/domain/entities/base_entity.dart';
export 'package:platform_core/src/domain/entities/paginated_entity.dart';
export 'package:platform_core/src/domain/failures/app_failure.dart';
export 'package:platform_core/src/domain/params/no_params.dart';
export 'package:platform_core/src/domain/result/result.dart';
export 'package:platform_core/src/domain/usecases/base_use_case.dart';
export 'package:platform_core/src/domain/utils/domain_constants.dart';
