class UsersBlocTemplates {
  static String usersEvent() => '''
import 'package:equatable/equatable.dart';

abstract class UsersEvent extends Equatable {
  const UsersEvent();

  @override
  List<Object?> get props => [];
}

class LoadUsers extends UsersEvent {
  const LoadUsers();
}

class RefreshUsers extends UsersEvent {
  const RefreshUsers();
}
''';

  static String usersState() => '''
import 'package:equatable/equatable.dart';

import '../../domain/entities/user_entity.dart';

enum UsersStatus { initial, loading, refreshing, success, failure }

class UsersState extends Equatable {
  const UsersState({
    this.status = UsersStatus.initial,
    this.users = const [],
    this.message,
  });

  final UsersStatus status;
  final List<UserEntity> users;
  final String? message;

  UsersState copyWith({
    UsersStatus? status,
    List<UserEntity>? users,
    String? message,
    bool clearMessage = false,
  }) {
    return UsersState(
      status: status ?? this.status,
      users: users ?? this.users,
      message: clearMessage ? null : (message ?? this.message),
    );
  }

  @override
  List<Object?> get props => [status, users, message];
}
''';

  static String usersBloc() => '''
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/usecases/get_users_usecase.dart';
import 'users_event.dart';
import 'users_state.dart';

class UsersBloc extends Bloc<UsersEvent, UsersState> {
  UsersBloc(this._getUsersUseCase) : super(const UsersState()) {
    on<LoadUsers>(_onLoad);
    on<RefreshUsers>(_onRefresh);
  }

  final GetUsersUseCase _getUsersUseCase;

  Future<void> _onLoad(LoadUsers event, Emitter<UsersState> emit) async {
    emit(state.copyWith(status: UsersStatus.loading, clearMessage: true));
    final result = await _getUsersUseCase();
    result.fold(
      (failure) => emit(
        state.copyWith(
          status: UsersStatus.failure,
          message: failure.message,
        ),
      ),
      (users) => emit(
        state.copyWith(
          status: UsersStatus.success,
          users: users,
        ),
      ),
    );
  }

  Future<void> _onRefresh(
    RefreshUsers event,
    Emitter<UsersState> emit,
  ) async {
    emit(state.copyWith(status: UsersStatus.refreshing, clearMessage: true));
    final result = await _getUsersUseCase();
    result.fold(
      (failure) => emit(
        state.copyWith(
          status: UsersStatus.failure,
          message: failure.message,
        ),
      ),
      (users) => emit(
        state.copyWith(
          status: UsersStatus.success,
          users: users,
        ),
      ),
    );
  }
}
''';

  static String blocUsersScreen() => '''
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/common_widgets/common_app_bar.dart';
import '../../../../core/common_widgets/common_button.dart';
import '../../../../core/common_widgets/common_loader.dart';
import '../../../../core/localization/app_strings.dart';
import '../../../../core/route_handler/app_routes.dart';
import '../../../../core/theme_manager/dimensions.dart';
import '../../../auth/presentation/bloc/auth_bloc.dart';
import '../../../auth/presentation/bloc/auth_event.dart';
import '../bloc/users_bloc.dart';
import '../bloc/users_event.dart';
import '../bloc/users_state.dart';
import '../widgets/user_card.dart';

/// Users list screen for BLoC state management.
///
/// This screen is a StatelessWidget that consumes the UsersBloc
/// provided by MultiBlocProvider at the app level.
class UsersListScreen extends StatelessWidget {
  const UsersListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: CommonAppBar(
        title: context.tr('user_list'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () =>
                context.read<UsersBloc>().add(const RefreshUsers()),
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () {
              context.read<AuthBloc>().add(const LogoutRequested());
              Navigator.pushReplacementNamed(context, AppRoutes.login);
            },
          ),
        ],
      ),
      body: BlocBuilder<UsersBloc, UsersState>(
        builder: (context, state) {
          switch (state.status) {
            case UsersStatus.loading:
            case UsersStatus.refreshing:
              return const CommonLoader();
            case UsersStatus.failure:
              return Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(state.message ?? 'Error'),
                    SizedBox(height: Dimensions.height(12)),
                    CommonButton(
                      label: context.tr('retry'),
                      onPressed: () =>
                          context.read<UsersBloc>().add(const LoadUsers()),
                    ),
                  ],
                ),
              );
            case UsersStatus.success:
              return ListView.builder(
                padding: Dimensions.allPadding(16),
                itemCount: state.users.length,
                itemBuilder: (_, index) => UserCard(user: state.users[index]),
              );
            case UsersStatus.initial:
              return const SizedBox.shrink();
          }
        },
      ),
    );
  }
}
''';
}
