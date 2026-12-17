class UsersRiverpodTemplates {
  static String riverpodProviders() => '''
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/di/providers.dart';
import '../../data/repositories/users_repository_impl.dart';
import '../../data/sources/users_remote_data_source.dart';
import '../../domain/repositories/users_repository.dart';
import '../../domain/usecases/get_users_usecase.dart';

/// Remote data source provider for users feature.
final usersRemoteDataSourceProvider = Provider<UsersRemoteDataSource>((ref) {
  return UsersRemoteDataSource(ref.watch(apiServiceProvider));
});

/// Repository provider for users feature.
final usersRepositoryProvider = Provider<UsersRepository>((ref) {
  return UsersRepositoryImpl(ref.watch(usersRemoteDataSourceProvider));
});

/// Get users use case provider.
final getUsersUseCaseProvider = Provider<GetUsersUseCase>((ref) {
  return GetUsersUseCase(ref.watch(usersRepositoryProvider));
});
''';

  static String riverpodUsersNotifier() => '''
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/user_entity.dart';
import '../../domain/usecases/get_users_usecase.dart';
import '../providers/users_providers.dart';

/// State class for users list.
class UsersState {
  const UsersState({
    this.loading = false,
    this.users = const [],
    this.message,
  });

  final bool loading;
  final List<UserEntity> users;
  final String? message;

  bool get hasError => message != null;
  bool get isEmpty => users.isEmpty && !loading && !hasError;

  UsersState copyWith({
    bool? loading,
    List<UserEntity>? users,
    String? message,
    bool clearMessage = false,
  }) {
    return UsersState(
      loading: loading ?? this.loading,
      users: users ?? this.users,
      message: clearMessage ? null : (message ?? this.message),
    );
  }
}

/// Users notifier for managing user list (Riverpod 3+).
class UsersNotifier extends Notifier<UsersState> {
  @override
  UsersState build() => const UsersState();

  GetUsersUseCase get _getUsersUseCase => ref.read(getUsersUseCaseProvider);

  /// Load users from the API.
  Future<void> load() async {
    state = state.copyWith(loading: true, clearMessage: true);
    final result = await _getUsersUseCase();
    result.fold(
      (failure) => state = state.copyWith(
        loading: false,
        message: failure.message,
      ),
      (users) => state = state.copyWith(
        loading: false,
        users: users,
      ),
    );
  }

  /// Refresh users (alias for load with visual feedback).
  Future<void> refresh() async => load();

  /// Clear the users list.
  void clear() {
    state = const UsersState();
  }
}

/// Users provider using NotifierProvider.
final usersProvider = NotifierProvider<UsersNotifier, UsersState>(
  UsersNotifier.new,
);
''';

  static String riverpodUsersScreen() => '''
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/common_widgets/common_app_bar.dart';
import '../../../../core/common_widgets/common_button.dart';
import '../../../../core/common_widgets/common_loader.dart';
import '../../../../core/di/providers.dart';
import '../../../../core/localization/app_strings.dart';
import '../../../../core/route_handler/app_routes.dart';
import '../../../auth/presentation/notifiers/auth_notifier.dart';
import '../notifiers/users_notifier.dart';
import '../widgets/user_card.dart';

/// Users list screen for Riverpod state management.
///
/// Uses ConsumerStatefulWidget to load users on mount cleanly.
class UsersListScreen extends ConsumerStatefulWidget {
  const UsersListScreen({super.key});

  @override
  ConsumerState<UsersListScreen> createState() => _UsersListScreenState();
}

class _UsersListScreenState extends ConsumerState<UsersListScreen> {
  @override
  void initState() {
    super.initState();
    // Load users when screen initializes
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => unawaited(ref.read(usersProvider.notifier).load()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final usersState = ref.watch(usersProvider);
    final usersNotifier = ref.read(usersProvider.notifier);
    final authNotifier = ref.read(authProvider.notifier);

    return Scaffold(
      appBar: CommonAppBar(
        title: context.tr('user_list'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: usersNotifier.load,
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () async {
              await authNotifier.logout();
              if (context.mounted) {
                unawaited(
                  Navigator.pushReplacementNamed(context, AppRoutes.login),
                );
              }
            },
          ),
        ],
      ),
      body: _buildBody(context, usersState, usersNotifier),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showSessionInfo(context),
        child: const Icon(Icons.info_outline),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    UsersState usersState,
    UsersNotifier usersNotifier,
  ) {
    if (usersState.loading && usersState.users.isEmpty) {
      return const CommonLoader();
    }

    if (usersState.hasError && usersState.users.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.error_outline,
              size: 64,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(height: 16),
            Text(usersState.message ?? 'Error'),
            const SizedBox(height: 12),
            CommonButton(
              label: context.tr('retry'),
              onPressed: usersNotifier.load,
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: usersNotifier.refresh,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        itemCount: usersState.users.length,
        itemBuilder: (_, index) => UserCard(user: usersState.users[index]),
      ),
    );
  }

  Future<void> _showSessionInfo(BuildContext context) async {
    final session = ref.read(sessionManagerProvider);
    final token = await session.getToken() ?? 'No token';

    if (!context.mounted) return;

    await showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(context.tr('session_info')),
        content: SelectableText('Token: \$token'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.tr('close')),
          ),
        ],
      ),
    );
  }
}
''';
}
