import 'package:injectable/injectable.dart';
import 'package:platform_core/domain.dart';

import '../entities/user_entity.dart';
import '../params/login_params.dart';
import '../repositories/i_auth_repository.dart';

/// Authenticates a user with email and password.
@injectable
class LoginUseCase extends BaseUseCase<UserEntity, LoginParams> {
  LoginUseCase(this._repository);

  final IAuthRepository _repository;

  @override
  Future<Result<UserEntity>> call(LoginParams params) =>
      _repository.login(params);
}
