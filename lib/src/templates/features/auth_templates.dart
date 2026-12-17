import '../../state_management.dart';
import 'auth/auth_bloc_templates.dart';
import 'auth/auth_getx_templates.dart';
import 'auth/auth_riverpod_templates.dart';
import 'auth/auth_shared_templates.dart';

class AuthTemplates {
  static Map<String, String> files(
    StateManagement state, [
    NetworkClient network = NetworkClient.dio,
  ]) {
    final files = <String, String>{
      // Feature documentation & domain layer
      'lib/features/auth/README.md': AuthSharedTemplates.readme(),
      'lib/features/auth/domain/repositories/auth_repository.dart':
          AuthSharedTemplates.authRepository(),
      'lib/features/auth/domain/usecases/login_usecase.dart':
          AuthSharedTemplates.loginUsecase(state),
      'lib/features/auth/domain/usecases/logout_usecase.dart':
          AuthSharedTemplates.logoutUsecase(state),
      'lib/features/auth/domain/usecases/check_auth_usecase.dart':
          AuthSharedTemplates.checkAuthUsecase(state),
      // Data layer
      'lib/features/auth/data/models/login_request.dart':
          AuthSharedTemplates.loginRequest(),
      'lib/features/auth/data/sources/auth_remote_data_source.dart':
          AuthSharedTemplates.remoteDataSource(state, network),
      'lib/features/auth/data/repositories/auth_repository_impl.dart':
          AuthSharedTemplates.authRepositoryImpl(state),
      // Shared presentation widgets
      'lib/features/auth/presentation/widgets/login_form.dart':
          AuthSharedTemplates.loginFormWidget(state),
    };

    switch (state) {
      case StateManagement.bloc:
        files.addAll({
          'lib/features/auth/presentation/pages/splash_screen.dart':
              AuthBlocTemplates.blocSplashScreen(),
          'lib/features/auth/presentation/pages/login_screen.dart':
              AuthBlocTemplates.blocLoginScreen(),
          'lib/features/auth/presentation/bloc/auth_event.dart':
              AuthBlocTemplates.authEvent(),
          'lib/features/auth/presentation/bloc/auth_state.dart':
              AuthBlocTemplates.blocAuthState(),
          'lib/features/auth/presentation/bloc/auth_bloc.dart':
              AuthBlocTemplates.authBloc(),
        });
      case StateManagement.getx:
        files.addAll({
          'lib/features/auth/presentation/pages/splash_screen.dart':
              AuthGetxTemplates.getxSplashScreen(),
          'lib/features/auth/presentation/pages/login_screen.dart':
              AuthGetxTemplates.getxLoginScreen(),
          'lib/features/auth/presentation/controller/auth_controller.dart':
              AuthGetxTemplates.getxAuthController(),
          'lib/features/auth/presentation/bindings/auth_binding.dart':
              AuthGetxTemplates.getxBinding(),
        });
      case StateManagement.riverpod:
        files.addAll({
          'lib/features/auth/presentation/pages/splash_screen.dart':
              AuthRiverpodTemplates.riverpodSplashScreen(),
          'lib/features/auth/presentation/pages/login_screen.dart':
              AuthRiverpodTemplates.riverpodLoginScreen(),
          'lib/features/auth/presentation/state/auth_state.dart':
              AuthRiverpodTemplates.riverpodAuthState(),
          'lib/features/auth/presentation/notifiers/auth_notifier.dart':
              AuthRiverpodTemplates.riverpodAuthNotifier(),
          'lib/features/auth/presentation/providers/auth_providers.dart':
              AuthRiverpodTemplates.riverpodProviders(),
        });
    }

    return files;
  }
}
