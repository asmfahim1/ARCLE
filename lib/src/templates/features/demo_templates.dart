import '../../state_management.dart';
import 'demo/demo_bloc_templates.dart';
import 'demo/demo_getx_templates.dart';
import 'demo/demo_riverpod_templates.dart';
import 'demo/demo_shared_templates.dart';

class DemoTemplates {
  static Map<String, String> files(
    StateManagement state, [
    NetworkClient network = NetworkClient.dio,
  ]) {
    final files = <String, String>{
      // Shared README and domain layer files
      'lib/features/demo/README.md': DemoSharedTemplates.readme(),
      'lib/features/demo/domain/entities/user_entity.dart':
          DemoSharedTemplates.userEntity(),
      'lib/features/demo/domain/repositories/demo_repository.dart':
          DemoSharedTemplates.demoRepository(),
      'lib/features/demo/domain/usecases/login_usecase.dart':
          DemoSharedTemplates.loginUsecase(state),
      'lib/features/demo/domain/usecases/get_users_usecase.dart':
          DemoSharedTemplates.getUsersUsecase(state),
      'lib/features/demo/domain/usecases/logout_usecase.dart':
          DemoSharedTemplates.logoutUsecase(state),
      'lib/features/demo/domain/usecases/check_auth_usecase.dart':
          DemoSharedTemplates.checkAuthUsecase(state),
      // Data layer files
      'lib/features/demo/data/models/login_request.dart':
          DemoSharedTemplates.loginRequest(),
      'lib/features/demo/data/models/user_model.dart':
          DemoSharedTemplates.userModel(),
      'lib/features/demo/data/sources/demo_remote_data_source.dart':
          DemoSharedTemplates.remoteDataSource(state, network),
      'lib/features/demo/data/repositories/demo_repository_impl.dart':
          DemoSharedTemplates.demoRepositoryImpl(state),
      // Shared widgets
      'lib/features/demo/presentation/widgets/user_card.dart':
          DemoSharedTemplates.userCard(),
      'lib/features/demo/presentation/widgets/login_form.dart':
          DemoSharedTemplates.loginFormWidget(state),
    };

    switch (state) {
      case StateManagement.bloc:
        files.addAll({
          'lib/features/demo/presentation/pages/splash_screen.dart':
              DemoBlocTemplates.blocSplashScreen(),
          'lib/features/demo/presentation/pages/login_screen.dart':
              DemoBlocTemplates.blocLoginScreen(),
          'lib/features/demo/presentation/pages/user_list_screen.dart':
              DemoBlocTemplates.blocUsersScreen(),
          'lib/features/demo/presentation/bloc/auth_event.dart':
              DemoBlocTemplates.authEvent(),
          'lib/features/demo/presentation/bloc/auth_state.dart':
              DemoBlocTemplates.blocAuthState(),
          'lib/features/demo/presentation/bloc/auth_bloc.dart':
              DemoBlocTemplates.authBloc(),
          'lib/features/demo/presentation/bloc/users_event.dart':
              DemoBlocTemplates.usersEvent(),
          'lib/features/demo/presentation/bloc/users_state.dart':
              DemoBlocTemplates.usersState(),
          'lib/features/demo/presentation/bloc/users_bloc.dart':
              DemoBlocTemplates.usersBloc(),
        });
      case StateManagement.getx:
        files.addAll({
          'lib/features/demo/presentation/pages/splash_screen.dart':
              DemoGetxTemplates.getxSplashScreen(),
          'lib/features/demo/presentation/pages/login_screen.dart':
              DemoGetxTemplates.getxLoginScreen(),
          'lib/features/demo/presentation/pages/user_list_screen.dart':
              DemoGetxTemplates.getxUsersScreen(),
          'lib/features/demo/presentation/controller/auth_controller.dart':
              DemoGetxTemplates.getxAuthController(),
          'lib/features/demo/presentation/controller/users_controller.dart':
              DemoGetxTemplates.getxUsersController(),
          'lib/features/demo/presentation/bindings/demo_binding.dart':
              DemoGetxTemplates.getxBinding(),
        });
      case StateManagement.riverpod:
        files.addAll({
          'lib/features/demo/presentation/pages/splash_screen.dart':
              DemoRiverpodTemplates.riverpodSplashScreen(),
          'lib/features/demo/presentation/pages/login_screen.dart':
              DemoRiverpodTemplates.riverpodLoginScreen(),
          'lib/features/demo/presentation/pages/user_list_screen.dart':
              DemoRiverpodTemplates.riverpodUsersScreen(),
          'lib/features/demo/presentation/state/auth_state.dart':
              DemoRiverpodTemplates.riverpodAuthState(),
          'lib/features/demo/presentation/notifiers/auth_notifier.dart':
              DemoRiverpodTemplates.riverpodAuthNotifier(),
          'lib/features/demo/presentation/notifiers/users_notifier.dart':
              DemoRiverpodTemplates.riverpodUsersNotifier(),
          'lib/features/demo/presentation/providers/demo_providers.dart':
              DemoRiverpodTemplates.riverpodProviders(),
        });
    }

    return files;
  }
}
