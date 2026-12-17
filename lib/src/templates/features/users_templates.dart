import '../../state_management.dart';
import 'users/users_bloc_templates.dart';
import 'users/users_getx_templates.dart';
import 'users/users_riverpod_templates.dart';
import 'users/users_shared_templates.dart';

class UsersTemplates {
  static Map<String, String> files(
    StateManagement state, [
    NetworkClient network = NetworkClient.dio,
  ]) {
    final files = <String, String>{
      // Feature documentation & domain layer
      'lib/features/users/README.md': UsersSharedTemplates.readme(),
      'lib/features/users/domain/entities/user_entity.dart':
          UsersSharedTemplates.userEntity(),
      'lib/features/users/domain/repositories/users_repository.dart':
          UsersSharedTemplates.usersRepository(),
      'lib/features/users/domain/usecases/get_users_usecase.dart':
          UsersSharedTemplates.getUsersUsecase(state),
      // Data layer
      'lib/features/users/data/models/user_model.dart':
          UsersSharedTemplates.userModel(),
      'lib/features/users/data/sources/users_remote_data_source.dart':
          UsersSharedTemplates.remoteDataSource(state, network),
      'lib/features/users/data/repositories/users_repository_impl.dart':
          UsersSharedTemplates.usersRepositoryImpl(state),
      // Shared presentation widget
      'lib/features/users/presentation/widgets/user_card.dart':
          UsersSharedTemplates.userCard(),
    };

    switch (state) {
      case StateManagement.bloc:
        files.addAll({
          'lib/features/users/presentation/pages/user_list_screen.dart':
              UsersBlocTemplates.blocUsersScreen(),
          'lib/features/users/presentation/bloc/users_event.dart':
              UsersBlocTemplates.usersEvent(),
          'lib/features/users/presentation/bloc/users_state.dart':
              UsersBlocTemplates.usersState(),
          'lib/features/users/presentation/bloc/users_bloc.dart':
              UsersBlocTemplates.usersBloc(),
        });
      case StateManagement.getx:
        files.addAll({
          'lib/features/users/presentation/pages/user_list_screen.dart':
              UsersGetxTemplates.getxUsersScreen(),
          'lib/features/users/presentation/controller/users_controller.dart':
              UsersGetxTemplates.getxUsersController(),
          'lib/features/users/presentation/bindings/users_binding.dart':
              UsersGetxTemplates.getxBinding(),
        });
      case StateManagement.riverpod:
        files.addAll({
          'lib/features/users/presentation/pages/user_list_screen.dart':
              UsersRiverpodTemplates.riverpodUsersScreen(),
          'lib/features/users/presentation/notifiers/users_notifier.dart':
              UsersRiverpodTemplates.riverpodUsersNotifier(),
          'lib/features/users/presentation/providers/users_providers.dart':
              UsersRiverpodTemplates.riverpodProviders(),
        });
    }

    return files;
  }
}
