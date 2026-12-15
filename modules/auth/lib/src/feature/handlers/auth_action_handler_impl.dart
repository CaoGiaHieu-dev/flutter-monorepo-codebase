import 'package:flutter/widgets.dart';
import 'package:injectable/injectable.dart';
import 'package:platform_ui/platform_ui.dart';

import '../../api/actions/i_auth_action_handler.dart';
import '../provider/auth_provider.dart';

@Injectable(as: IAuthActionHandler)
class AuthActionHandlerImpl implements IAuthActionHandler {
  @override
  Future<void> logout(BuildContext context) =>
      context.read<AuthProvider>().logout();
}
