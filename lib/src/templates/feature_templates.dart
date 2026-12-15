import '../state_management.dart';
import '../utils/string_helpers.dart';
import 'project_docs_templates.dart';

class FeatureTemplates {
  static Map<String, String> files(
    StateManagement state,
    String name, {
    NetworkClient network = NetworkClient.dio,
  }) {
    final snake = StringHelpers.snakeCase(name);
    final className = StringHelpers.pascalCase(name);

    final files = <String, String>{
      'lib/features/$snake/docs/${snake}_plan.md':
          ProjectDocsTemplates.featurePlan(name),
      'lib/features/$snake/docs/${snake}_history.md':
          ProjectDocsTemplates.featureHistory(name),
      'lib/features/$snake/data/model/${snake}_model.dart': _model(
        snake,
        className,
      ),
      'lib/features/$snake/data/source/${snake}_remote_source.dart':
          _remoteSource(state, snake, className),
      'lib/features/$snake/data/source/${snake}_local_source.dart':
          _localSource(state, snake, className),
      'lib/features/$snake/data/repository/${snake}_repository_impl.dart':
          _repositoryImpl(state, snake, className),
      'lib/features/$snake/domain/entity/${snake}_entity.dart': _entity(
        snake,
        className,
      ),
      'lib/features/$snake/domain/repository/${snake}_repository.dart':
          _repositoryContract(snake, className),
      'lib/features/$snake/domain/usecase/${snake}_usecase.dart': _usecase(
        state,
        snake,
        className,
      ),
      'lib/features/$snake/presentation/widgets/${snake}_card.dart':
          _cardWidget(snake, className),
      'test/features/$snake/data/model/${snake}_model_test.dart': _modelTest(
        snake,
        className,
      ),
      'test/features/$snake/data/source/${snake}_remote_source_test.dart':
          _remoteSourceTest(snake, className, network),
      'test/features/$snake/data/source/${snake}_local_source_test.dart':
          _localSourceTest(snake, className),
      'test/features/$snake/data/repository/${snake}_repository_impl_test.dart':
          _repositoryImplTest(snake, className),
      'test/features/$snake/domain/usecase/${snake}_usecase_test.dart':
          _usecaseTest(snake, className),
      'test/features/$snake/presentation/widgets/${snake}_card_test.dart':
          _cardWidgetTest(snake, className),
    };

    switch (state) {
      case StateManagement.bloc:
        files.addAll(_blocPresentation(snake, className));
        break;
      case StateManagement.getx:
        files.addAll(_getxPresentation(snake, className));
        break;
      case StateManagement.riverpod:
        files.addAll(_riverpodPresentation(snake, className));
        break;
    }

    return files;
  }

  static Map<String, String> _blocPresentation(String snake, String className) {
    return {
      'lib/features/$snake/presentation/pages/${snake}_screen.dart':
          _blocScreen(snake, className),
      'lib/features/$snake/presentation/bloc/${snake}_bloc.dart': _blocBloc(
        snake,
        className,
      ),
      'lib/features/$snake/presentation/bloc/${snake}_event.dart': _blocEvent(
        snake,
        className,
      ),
      'lib/features/$snake/presentation/bloc/${snake}_state.dart': _blocState(
        snake,
        className,
      ),
      'test/features/$snake/presentation/bloc/${snake}_bloc_test.dart':
          _blocBlocTest(snake, className),
      'test/features/$snake/presentation/pages/${snake}_screen_test.dart':
          _blocScreenTest(snake, className),
    };
  }

  static Map<String, String> _getxPresentation(String snake, String className) {
    return {
      'lib/features/$snake/presentation/pages/${snake}_screen.dart':
          _getxScreen(snake, className),
      'lib/features/$snake/presentation/controller/${snake}_controller.dart':
          _getxController(snake, className),
      'lib/features/$snake/presentation/bindings/${snake}_binding.dart':
          _getxBinding(snake, className),
      'test/features/$snake/presentation/controller/${snake}_controller_test.dart':
          _getxControllerTest(snake, className),
      'test/features/$snake/presentation/pages/${snake}_screen_test.dart':
          _getxScreenTest(snake, className),
    };
  }

  static Map<String, String> _riverpodPresentation(
    String snake,
    String className,
  ) {
    return {
      'lib/features/$snake/presentation/pages/${snake}_screen.dart':
          _riverpodScreen(snake, className),
      'lib/features/$snake/presentation/providers/${snake}_providers.dart':
          _riverpodProviders(snake, className),
      'lib/features/$snake/presentation/state/${snake}_state.dart':
          _riverpodState(snake, className),
      'test/features/$snake/presentation/providers/${snake}_providers_test.dart':
          _riverpodProvidersTest(snake, className),
      'test/features/$snake/presentation/pages/${snake}_screen_test.dart':
          _riverpodScreenTest(snake, className),
    };
  }

  static String _model(String snake, String className) =>
      '''
import '../../domain/entity/${snake}_entity.dart';

class ${className}Model {
  ${className}Model({
    required this.id,
    required this.title,
  });

  factory ${className}Model.fromJson(Map<String, dynamic> json) {
    return ${className}Model(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
    );
  }

  final String id;
  final String title;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
      };

  ${className}Entity toEntity() {
    return ${className}Entity(id: id, title: title);
  }
}
''';

  static String _entity(String snake, String className) =>
      '''
class ${className}Entity {
  ${className}Entity({
    required this.id,
    required this.title,
  });

  final String id;
  final String title;
}
''';

  static String _repositoryContract(String snake, String className) =>
      '''
import '../../../../core/network/result.dart';
import '../entity/${snake}_entity.dart';

abstract class ${className}Repository {
  Future<Result<List<${className}Entity>>> get${className}Data();
}
''';

  static String _remoteSource(
    StateManagement state,
    String snake,
    String className,
  ) {
    final injectableImport = state == StateManagement.bloc
        ? "import 'package:injectable/injectable.dart';\n"
        : '';
    final injectableAnno = state == StateManagement.bloc
        ? '@lazySingleton\n'
        : '';
    // Use the snake name to preserve word boundaries for endpoints.
    final camelName = StringHelpers.camelCase(snake);
    return '''
import '../../../../core/network/api_service.dart';
import '../../../../core/network/base_response.dart';
import '../../../../core/utils/endpoints.dart';
$injectableImport

$injectableAnno
class ${className}RemoteSource {
  ${className}RemoteSource(this._api);

  final ApiService _api;

  /// Calls the API and wraps the raw response into a [BaseResponse].
  ///
  /// No model parsing happens here — only [${className}RepositoryImpl] is
  /// responsible for turning [BaseResponse.data] into [${className}Model].
  Future<BaseResponse<dynamic>> fetchData() async {
    final response = await _api.get(ApiEndpoints.${camelName}List);

    final raw = response.data;
    if (raw is Map<String, dynamic>) {
      return BaseResponse<dynamic>.fromJson(raw, (d) => d);
    }
    return BaseResponse<dynamic>.success(raw);
  }
}
''';
  }

  static String _localSource(
    StateManagement state,
    String snake,
    String className,
  ) {
    final injectableImport = state == StateManagement.bloc
        ? "import 'package:injectable/injectable.dart';\n"
        : '';
    final injectableAnno = state == StateManagement.bloc ? '@injectable\n' : '';
    return '''
import 'dart:convert';
$injectableImport
import '../../../../core/services/secure_storage_service.dart';
import '../model/${snake}_model.dart';

/// Encrypted cache-aside local data source backed by [SecureStorageService].
$injectableAnno
class ${className}LocalSource {
  ${className}LocalSource(this._storage);

  static const _cacheKey = '${snake}_cache_v1';

  final SecureStorageService _storage;

  /// Persists serialized [$className] models in encrypted storage.
  Future<void> cacheItems(List<${className}Model> items) async {
    final encoded = jsonEncode(items.map((item) => item.toJson()).toList());
    await _storage.saveString(_cacheKey, encoded);
  }

  /// Reads cached [$className] models, returning an empty list when absent.
  List<${className}Model> getCachedItems() {
    final raw = _storage.getString(_cacheKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map(
            (item) => ${className}Model.fromJson(
              Map<String, dynamic>.from(item),
            ),
          )
          .toList();
    } catch (_) {
      return const [];
    }
  }

  /// Clears cached records for this feature.
  Future<void> clearCache() => _storage.remove(_cacheKey);
}
''';
  }

  static String _repositoryImpl(
    StateManagement state,
    String snake,
    String className,
  ) {
    final injectableImport = state == StateManagement.bloc
        ? "import 'package:injectable/injectable.dart';\n"
        : '';
    final injectableAnno = state == StateManagement.bloc
        ? '@LazySingleton(as: ${className}Repository)\n'
        : '';
    return '''
import '../../../../core/network/api_failure.dart';
import '../../../../core/network/result.dart';
import '../../domain/entity/${snake}_entity.dart';
import '../../domain/repository/${snake}_repository.dart';
import '../model/${snake}_model.dart';
import '../source/${snake}_local_source.dart';
import '../source/${snake}_remote_source.dart';
$injectableImport

$injectableAnno
class ${className}RepositoryImpl implements ${className}Repository {
  ${className}RepositoryImpl(this._remote, this._local);

  final ${className}RemoteSource _remote;
  final ${className}LocalSource _local;

  @override
  Future<Result<List<${className}Entity>>> get${className}Data() async {
    try {
      final baseResponse = await _remote.fetchData();
      if (!baseResponse.success) {
        final cached = _local.getCachedItems();
        if (cached.isNotEmpty) {
          return Success(cached.map((model) => model.toEntity()).toList());
        }
        return Failure(ServerFailure(baseResponse.message));
      }

      final rawList = _extractRawList(baseResponse.data);
      if (rawList == null) {
        final cached = _local.getCachedItems();
        if (cached.isNotEmpty) {
          return Success(cached.map((model) => model.toEntity()).toList());
        }
        return const Failure(ServerFailure('Unexpected response format'));
      }

      final models = rawList
          .whereType<Map>()
          .map((item) => ${className}Model.fromJson(Map<String, dynamic>.from(item)))
          .toList();
      await _local.cacheItems(models);
      return Success(models.map((model) => model.toEntity()).toList());
    } catch (e, stack) {
      final cached = _local.getCachedItems();
      if (cached.isNotEmpty) {
        return Success(cached.map((model) => model.toEntity()).toList());
      }
      return Failure(AppFailure.fromException(e, stack));
    }
  }

  List<dynamic>? _extractRawList(dynamic data) {
    if (data is List) return data;
    if (data is Map) {
      final nested = data['items'] ?? data['results'] ?? data['data'];
      if (nested is List) return nested;
    }
    return null;
  }
}
''';
  }

  static String _usecase(
    StateManagement state,
    String snake,
    String className,
  ) {
    final injectableImport = state == StateManagement.bloc
        ? "import 'package:injectable/injectable.dart';\n"
        : '';
    final injectableAnno = state == StateManagement.bloc ? '@injectable\n' : '';
    return '''
import '../../../../core/network/result.dart';
import '../entity/${snake}_entity.dart';
import '../repository/${snake}_repository.dart';
$injectableImport

$injectableAnno
class ${className}UseCase {
  ${className}UseCase(this._repo);

  final ${className}Repository _repo;

  Future<Result<List<${className}Entity>>> call() {
    return _repo.get${className}Data();
  }
}
''';
  }

  static String _blocEvent(String snake, String className) =>
      '''
import 'package:equatable/equatable.dart';

abstract class ${className}Event extends Equatable {
  const ${className}Event();

  @override
  List<Object?> get props => [];
}

class Load$className extends ${className}Event {
  const Load$className();
}
''';

  static String _blocState(String snake, String className) =>
      '''
import 'package:equatable/equatable.dart';
import '../../domain/entity/${snake}_entity.dart';

enum ${className}Status { initial, loading, success, failure }

class ${className}State extends Equatable {
  const ${className}State({
    this.status = ${className}Status.initial,
    this.items = const [],
    this.message,
  });

  final ${className}Status status;
  final List<${className}Entity> items;
  final String? message;

  ${className}State copyWith({
    ${className}Status? status,
    List<${className}Entity>? items,
    String? message,
    bool clearMessage = false,
  }) {
    return ${className}State(
      status: status ?? this.status,
      items: items ?? this.items,
      message: clearMessage ? null : (message ?? this.message),
    );
  }

  @override
  List<Object?> get props => [status, items, message];
}
''';

  static String _blocBloc(String snake, String className) =>
      '''
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/usecase/${snake}_usecase.dart';
import '${snake}_event.dart';
import '${snake}_state.dart';

class ${className}Bloc extends Bloc<${className}Event, ${className}State> {
  ${className}Bloc(this._useCase) : super(const ${className}State()) {
    on<Load$className>(_onLoad);
    add(const Load$className());
  }

  final ${className}UseCase _useCase;

  Future<void> _onLoad(
    Load$className event,
    Emitter<${className}State> emit,
  ) async {
    emit(state.copyWith(status: ${className}Status.loading, clearMessage: true));
    final result = await _useCase();
    result.fold(
      (failure) => emit(
        state.copyWith(
          status: ${className}Status.failure,
          message: failure.message,
        ),
      ),
      (data) => emit(
        state.copyWith(
          status: ${className}Status.success,
          items: data,
        ),
      ),
    );
  }
}
''';

  static String _blocScreen(String snake, String className) =>
      '''
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/localization/app_strings.dart';
import '../bloc/${snake}_bloc.dart';
import '../bloc/${snake}_state.dart';
import '../widgets/${snake}_card.dart';

class ${className}Screen extends StatelessWidget {
  const ${className}Screen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('${snake}_title'))),
      body: BlocBuilder<${className}Bloc, ${className}State>(
        builder: (context, state) {
          switch (state.status) {
            case ${className}Status.loading:
              return const Center(child: CircularProgressIndicator());
            case ${className}Status.failure:
              return Center(child: Text(state.message ?? 'Error'));
            case ${className}Status.success:
              return ListView.builder(
                itemCount: state.items.length,
                itemBuilder: (_, index) =>
                    ${className}Card(entity: state.items[index]),
              );
            case ${className}Status.initial:
              return const SizedBox.shrink();
          }
        },
      ),
    );
  }
}
''';

  static String _getxController(String snake, String className) =>
      '''
import 'package:get/get.dart';

import '../../domain/entity/${snake}_entity.dart';
import '../../domain/usecase/${snake}_usecase.dart';

class ${className}Controller extends GetxController {
  ${className}Controller(this._useCase);

  final ${className}UseCase _useCase;

  final items = <${className}Entity>[].obs;
  final loading = false.obs;
  final error = RxnString();

  @override
  void onInit() {
    super.onInit();
    load${className}Data();
  }

  Future<void> load${className}Data() async {
    loading.value = true;
    error.value = null;
    final result = await _useCase();
    result.fold(
      (failure) => error.value = failure.message,
      (data) => items.assignAll(data),
    );
    loading.value = false;
  }
}
''';

  static String _getxBinding(String snake, String className) =>
      '''
import 'package:get/get.dart';

import '../../domain/usecase/${snake}_usecase.dart';
import '../../domain/repository/${snake}_repository.dart';
import '../../data/repository/${snake}_repository_impl.dart';
import '../../data/source/${snake}_local_source.dart';
import '../../data/source/${snake}_remote_source.dart';
import '../../../../core/network/api_service.dart';
import '../../../../core/services/secure_storage_service.dart';
import '../controller/${snake}_controller.dart';

class ${className}Binding extends Bindings {
  @override
  void dependencies() {
    Get.lazyPut(
      () => ${className}RemoteSource(
        Get.find<ApiService>(),
      ),
    );
    Get.lazyPut(
      () => ${className}LocalSource(
        Get.find<SecureStorageService>(),
      ),
    );
    Get.lazyPut<${className}Repository>(
      () => ${className}RepositoryImpl(
        Get.find<${className}RemoteSource>(),
        Get.find<${className}LocalSource>(),
      ),
    );
    Get.lazyPut(() => ${className}UseCase(Get.find<${className}Repository>()));
    Get.lazyPut(() => ${className}Controller(Get.find<${className}UseCase>()));
  }
}
''';

  static String _getxScreen(String snake, String className) =>
      '''
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controller/${snake}_controller.dart';
import '../widgets/${snake}_card.dart';

class ${className}Screen extends StatelessWidget {
  const ${className}Screen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = Get.find<${className}Controller>();
    return Scaffold(
      appBar: AppBar(title: Text('${snake}_title'.tr)),
      body: Obx(() {
        if (controller.loading.value) {
          return const Center(child: CircularProgressIndicator());
        }
        if (controller.error.value != null) {
          return Center(child: Text(controller.error.value ?? 'Error'));
        }
        return ListView.builder(
          itemCount: controller.items.length,
          itemBuilder: (_, index) =>
              ${className}Card(entity: controller.items[index]),
        );
      }),
    );
  }
}
''';

  static String _riverpodState(String snake, String className) =>
      '''
import 'package:flutter/foundation.dart';
import '../../domain/entity/${snake}_entity.dart';

/// State class for $className feature.
/// 
/// Immutable state that holds loading status, data, and error information.
@immutable
class ${className}State {
  const ${className}State({
    this.loading = false,
    this.items = const [],
    this.error,
  });

  /// Whether data is currently being loaded.
  final bool loading;
  
  /// List of $className entities.
  final List<${className}Entity> items;
  
  /// Error message if loading failed.
  final String? error;

  /// Whether there is an error.
  bool get hasError => error != null;
  
  /// Whether the list is empty and not loading.
  bool get isEmpty => items.isEmpty && !loading && !hasError;
  
  /// Whether data has been loaded successfully.
  bool get hasData => items.isNotEmpty;

  /// Creates a copy of this state with the given fields replaced.
  ${className}State copyWith({
    bool? loading,
    List<${className}Entity>? items,
    String? error,
    bool clearError = false,
  }) {
    return ${className}State(
      loading: loading ?? this.loading,
      items: items ?? this.items,
      error: clearError ? null : (error ?? this.error),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ${className}State &&
        other.loading == loading &&
        listEquals(other.items, items) &&
        other.error == error;
  }

  @override
  int get hashCode => Object.hash(loading, Object.hashAll(items), error);

  @override
  String toString() => '${className}State(loading: \$loading, items: \${items.length}, error: \$error)';
}
''';

  static String _riverpodProviders(String snake, String className) =>
      '''
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/repository/${snake}_repository.dart';
import '../../domain/usecase/${snake}_usecase.dart';
import '../../data/repository/${snake}_repository_impl.dart';
import '../../data/source/${snake}_local_source.dart';
import '../../data/source/${snake}_remote_source.dart';
import '../../../../core/di/providers.dart';
import '../state/${snake}_state.dart';

// ============================================================================
// Data Layer Providers
// ============================================================================

/// Remote data source provider for $className feature.
final ${snake}RemoteSourceProvider = Provider<${className}RemoteSource>((ref) {
  return ${className}RemoteSource(ref.watch(apiServiceProvider));
});

/// Local cache data source provider for $className feature.
final ${snake}LocalSourceProvider = Provider<${className}LocalSource>((ref) {
  return ${className}LocalSource(ref.watch(secureStorageProvider));
});

/// Repository provider for $className feature.
final ${snake}RepositoryProvider = Provider<${className}Repository>((ref) {
  return ${className}RepositoryImpl(
    ref.watch(${snake}RemoteSourceProvider),
    ref.watch(${snake}LocalSourceProvider),
  );
});

// ============================================================================
// Domain Layer Providers
// ============================================================================

/// Use case provider for $className feature.
final ${snake}UseCaseProvider = Provider<${className}UseCase>((ref) {
  return ${className}UseCase(ref.watch(${snake}RepositoryProvider));
});

// ============================================================================
// Presentation Layer Providers
// ============================================================================

/// Notifier provider for $className feature (Riverpod 3+).
final ${snake}NotifierProvider =
    NotifierProvider<${className}Notifier, ${className}State>(
  ${className}Notifier.new,
);

/// Notifier for $className feature.
///
/// Handles loading, error states, and data management for the feature.
class ${className}Notifier extends Notifier<${className}State> {
  @override
  ${className}State build() {
    Future.microtask(load);
    return const ${className}State();
  }

  ${className}UseCase get _useCase => ref.read(${snake}UseCaseProvider);

  /// Load data for this feature.
  Future<void> load() async {
    state = state.copyWith(loading: true, clearError: true);
    final result = await _useCase();
    result.fold(
      (failure) =>
          state = state.copyWith(loading: false, error: failure.message),
      (data) => state = state.copyWith(loading: false, items: data),
    );
  }

  /// Refresh data (alias for load with visual feedback).
  Future<void> refresh() async => load();

  /// Clear all data and reset to initial state.
  void clear() {
    state = const ${className}State();
  }
}
''';

  static String _riverpodScreen(String snake, String className) =>
      '''
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/common_widgets/common_retry_widget.dart';
import '../../../../core/localization/app_strings.dart';
import '../providers/${snake}_providers.dart';
import '../state/${snake}_state.dart';
import '../widgets/${snake}_card.dart';

/// Screen widget for $className feature.
///
/// Uses ConsumerWidget to automatically rebuild when state changes.
class ${className}Screen extends ConsumerWidget {
  const ${className}Screen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(${snake}NotifierProvider);
    final notifier = ref.read(${snake}NotifierProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('${snake}_title')),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: state.loading ? null : () => notifier.refresh(),
          ),
        ],
      ),
      body: _${className}Body(
        state: state,
        onLoad: notifier.load,
        onRefresh: notifier.refresh,
      ),
    );
  }
}

class _${className}Body extends StatelessWidget {
  const _${className}Body({
    required this.state,
    required this.onLoad,
    required this.onRefresh,
  });

  final ${className}State state;
  final VoidCallback onLoad;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    if (state.loading && state.items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (state.hasError && state.items.isEmpty) {
      return CommonRetryWidget(
        message: state.error ?? 'An error occurred',
        onRetry: onLoad,
        buttonName: context.tr('retry'),
      );
    }

    if (state.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.inbox_outlined,
              size: 64,
              color: Theme.of(context).colorScheme.outline,
            ),
            const SizedBox(height: 16),
            Text(
              context.tr('no_data'),
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: state.items.length,
        itemBuilder: (_, index) => ${className}Card(entity: state.items[index]),
      ),
    );
  }
}
''';

  static String _cardWidget(String snake, String className) =>
      '''
import 'package:flutter/material.dart';
import '../../domain/entity/${snake}_entity.dart';

class ${className}Card extends StatelessWidget {
  const ${className}Card({super.key, required this.entity});

  final ${className}Entity entity;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      title: Text(entity.title),
      subtitle: Text(entity.id),
    );
  }
}
''';

  static String _modelTest(String snake, String className) =>
      '''
import 'package:flutter_test/flutter_test.dart';

import '../../../../../lib/features/$snake/data/model/${snake}_model.dart';

void main() {
  group('${className}Model', () {
    test('fromJson parses values and maps to entity', () {
      final model = ${className}Model.fromJson({
        'id': 42,
        'title': 'Sample $className',
      });
      expect(model.id, '42');
      expect(model.title, 'Sample $className');

      final entity = model.toEntity();
      expect(entity.id, '42');
      expect(entity.title, 'Sample $className');
    });

    test('fromJson falls back to empty strings when keys are null', () {
      final model = ${className}Model.fromJson(const <String, dynamic>{});
      expect(model.id, isEmpty);
      expect(model.title, isEmpty);
    });
  });
}
''';

  static String _remoteSourceTest(
    String snake,
    String className,
    NetworkClient network,
  ) {
    final networkImport = network.isHttp
        ? "import '../../../../../lib/core/network/http_client.dart';"
        : "import 'package:dio/dio.dart';";
    final stubResponse = network.isHttp
        ? '''
          const ApiResponse(
            statusCode: 200,
            data: <String, dynamic>{
              'success': true,
              'message': 'OK',
              'data': <Map<String, dynamic>>[
                {'id': '1', 'title': '$className 1'},
              ],
            },
          )'''
        : '''
          Response<dynamic>(
            requestOptions: RequestOptions(path: ApiEndpoints.${StringHelpers.camelCase(snake)}List),
            statusCode: 200,
            data: <String, dynamic>{
              'success': true,
              'message': 'OK',
              'data': <Map<String, dynamic>>[
                {'id': '1', 'title': '$className 1'},
              ],
            },
          )''';
    final camelName = StringHelpers.camelCase(snake);
    return '''
$networkImport
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../../lib/core/network/api_service.dart';
import '../../../../../lib/core/utils/endpoints.dart';
import '../../../../../lib/features/$snake/data/source/${snake}_remote_source.dart';

class _MockApiService extends Mock implements ApiService {}

void main() {
  group('${className}RemoteSource', () {
    test('fetchData parses response via BaseResponse', () async {
      final api = _MockApiService();
      when(() => api.get(ApiEndpoints.${camelName}List)).thenAnswer(
        (_) async => $stubResponse,
      );

      final source = ${className}RemoteSource(api);
      final result = await source.fetchData();

      expect(result.success, isTrue);
      expect(result.data, isA<List<dynamic>>());
      verify(() => api.get(ApiEndpoints.${camelName}List)).called(1);
    });
  });
}
''';
  }

  static String _localSourceTest(String snake, String className) =>
      '''
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../lib/core/services/secure_storage_service.dart';
import '../../../../../lib/features/$snake/data/model/${snake}_model.dart';
import '../../../../../lib/features/$snake/data/source/${snake}_local_source.dart';

void main() {
  group('${className}LocalSource', () {
    test('persists and reads cached items securely', () async {
      FlutterSecureStorage.setMockInitialValues({});
      final storage = SecureStorageService();
      await storage.init();

      final local = ${className}LocalSource(storage);
      await local.cacheItems([
        ${className}Model(id: '1', title: 'Cached $className'),
      ]);

      final cached = local.getCachedItems();
      expect(cached, hasLength(1));
      expect(cached.first.id, '1');
      expect(cached.first.title, 'Cached $className');

      await local.clearCache();
      expect(local.getCachedItems(), isEmpty);
    });
  });
}
''';

  static String _repositoryImplTest(String snake, String className) =>
      '''
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../../lib/core/network/api_failure.dart';
import '../../../../../lib/core/network/base_response.dart';
import '../../../../../lib/features/$snake/data/model/${snake}_model.dart';
import '../../../../../lib/features/$snake/data/repository/${snake}_repository_impl.dart';
import '../../../../../lib/features/$snake/data/source/${snake}_local_source.dart';
import '../../../../../lib/features/$snake/data/source/${snake}_remote_source.dart';

class _Mock${className}RemoteSource extends Mock
    implements ${className}RemoteSource {}

class _Mock${className}LocalSource extends Mock
    implements ${className}LocalSource {}

void main() {
  setUpAll(() {
    registerFallbackValue(<${className}Model>[]);
  });

  group('${className}RepositoryImpl', () {
    test('returns entities on success response and updates cache', () async {
      final remote = _Mock${className}RemoteSource();
      final local = _Mock${className}LocalSource();
      when(remote.fetchData).thenAnswer(
        (_) async => BaseResponse<dynamic>.success([
          {'id': '1', 'title': 'First $className'},
        ]),
      );
      when(() => local.cacheItems(any())).thenAnswer((_) async {});

      final repo = ${className}RepositoryImpl(remote, local);
      final result = await repo.get${className}Data();

      result.fold(
        (failure) => fail('Expected success, got \${failure.message}'),
        (items) {
          expect(items, hasLength(1));
          expect(items.first.id, '1');
          expect(items.first.title, 'First $className');
        },
      );
      verify(() => local.cacheItems(any())).called(1);
    });

    test('returns cached items when remote fails and cache is populated', () async {
      final remote = _Mock${className}RemoteSource();
      final local = _Mock${className}LocalSource();
      when(remote.fetchData).thenAnswer(
        (_) async => const BaseResponse<dynamic>(
          success: false,
          message: 'Backend unavailable',
        ),
      );
      when(local.getCachedItems).thenReturn([
        ${className}Model(id: 'cached-1', title: 'Cached $className'),
      ]);

      final repo = ${className}RepositoryImpl(remote, local);
      final result = await repo.get${className}Data();

      result.fold(
        (failure) => fail('Expected cached fallback, got \${failure.message}'),
        (items) {
          expect(items, hasLength(1));
          expect(items.first.id, 'cached-1');
        },
      );
    });

    test('returns ServerFailure when BaseResponse fails and cache is empty', () async {
      final remote = _Mock${className}RemoteSource();
      final local = _Mock${className}LocalSource();
      when(remote.fetchData).thenAnswer(
        (_) async => const BaseResponse<dynamic>(
          success: false,
          message: 'Backend unavailable',
        ),
      );
      when(local.getCachedItems).thenReturn(const []);

      final repo = ${className}RepositoryImpl(remote, local);
      final result = await repo.get${className}Data();

      result.fold(
        (failure) {
          expect(failure, isA<ServerFailure>());
          expect(failure.message, 'Backend unavailable');
        },
        (_) => fail('Expected failure'),
      );
    });

    test('maps thrown exception to AppFailure when cache is empty', () async {
      final remote = _Mock${className}RemoteSource();
      final local = _Mock${className}LocalSource();
      when(remote.fetchData).thenThrow(Exception('boom'));
      when(local.getCachedItems).thenReturn(const []);

      final repo = ${className}RepositoryImpl(remote, local);
      final result = await repo.get${className}Data();

      expect(result.isFailure, isTrue);
    });
  });
}
''';

  static String _usecaseTest(String snake, String className) =>
      '''
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../../lib/core/network/result.dart';
import '../../../../../lib/features/$snake/domain/entity/${snake}_entity.dart';
import '../../../../../lib/features/$snake/domain/repository/${snake}_repository.dart';
import '../../../../../lib/features/$snake/domain/usecase/${snake}_usecase.dart';

class _Mock${className}Repository extends Mock
    implements ${className}Repository {}

void main() {
  group('${className}UseCase', () {
    test('delegates get${className}Data to repository', () async {
      final repo = _Mock${className}Repository();
      final items = [${className}Entity(id: '1', title: 'Item 1')];
      when(repo.get${className}Data).thenAnswer((_) async => Success(items));

      final useCase = ${className}UseCase(repo);
      final result = await useCase();

      expect(result.getOrElse((_) => []), hasLength(1));
      verify(repo.get${className}Data).called(1);
    });
  });
}
''';

  static String _cardWidgetTest(String snake, String className) =>
      '''
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../lib/features/$snake/domain/entity/${snake}_entity.dart';
import '../../../../../lib/features/$snake/presentation/widgets/${snake}_card.dart';

void main() {
  testWidgets('${className}Card displays title and id', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ${className}Card(
            entity: ${className}Entity(id: 'id-1', title: '$className Row'),
          ),
        ),
      ),
    );
    expect(find.text('$className Row'), findsOneWidget);
    expect(find.text('id-1'), findsOneWidget);
  });
}
''';

  static String _blocBlocTest(String snake, String className) =>
      '''
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../../lib/core/network/api_failure.dart';
import '../../../../../lib/core/network/result.dart';
import '../../../../../lib/features/$snake/domain/entity/${snake}_entity.dart';
import '../../../../../lib/features/$snake/domain/usecase/${snake}_usecase.dart';
import '../../../../../lib/features/$snake/presentation/bloc/${snake}_bloc.dart';
import '../../../../../lib/features/$snake/presentation/bloc/${snake}_state.dart';

class _Mock${className}UseCase extends Mock implements ${className}UseCase {}

void main() {
  group('${className}Bloc', () {
    test('loads items and emits success state', () async {
      final useCase = _Mock${className}UseCase();
      when(useCase.call).thenAnswer(
        (_) async => Success([${className}Entity(id: '1', title: 'Item')]),
      );

      final bloc = ${className}Bloc(useCase);
      addTearDown(bloc.close);
      await Future<void>.delayed(Duration.zero);

      expect(bloc.state.status, ${className}Status.success);
      expect(bloc.state.items, hasLength(1));
    });

    test('emits failure state when usecase returns failure', () async {
      final useCase = _Mock${className}UseCase();
      when(useCase.call).thenAnswer(
        (_) async => const Failure(ServerFailure('Request failed')),
      );

      final bloc = ${className}Bloc(useCase);
      addTearDown(bloc.close);
      await Future<void>.delayed(Duration.zero);

      expect(bloc.state.status, ${className}Status.failure);
      expect(bloc.state.message, 'Request failed');
    });
  });
}
''';

  static String _blocScreenTest(String snake, String className) =>
      '''
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../../lib/core/localization/app_strings.dart';
import '../../../../../lib/core/network/result.dart';
import '../../../../../lib/features/$snake/domain/entity/${snake}_entity.dart';
import '../../../../../lib/features/$snake/domain/usecase/${snake}_usecase.dart';
import '../../../../../lib/features/$snake/presentation/bloc/${snake}_bloc.dart';
import '../../../../../lib/features/$snake/presentation/pages/${snake}_screen.dart';
import '../../../../../lib/features/$snake/presentation/widgets/${snake}_card.dart';

class _Mock${className}UseCase extends Mock implements ${className}UseCase {}

void main() {
  testWidgets('${className}Screen renders loaded items', (tester) async {
    final useCase = _Mock${className}UseCase();
    when(useCase.call).thenAnswer(
      (_) async => Success([${className}Entity(id: '1', title: '$className 1')]),
    );
    final bloc = ${className}Bloc(useCase);
    addTearDown(bloc.close);

    await tester.pumpWidget(
      BlocProvider<${className}Bloc>.value(
        value: bloc,
        child: const MaterialApp(
          home: ${className}Screen(),
          locale: Locale('en', 'US'),
          supportedLocales: AppStrings.supportedLocales,
          localizationsDelegates: [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(${className}Card), findsOneWidget);
    expect(find.text('$className 1'), findsOneWidget);
  });
}
''';

  static String _getxControllerTest(String snake, String className) =>
      '''
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../../lib/core/network/api_failure.dart';
import '../../../../../lib/core/network/result.dart';
import '../../../../../lib/features/$snake/domain/entity/${snake}_entity.dart';
import '../../../../../lib/features/$snake/domain/usecase/${snake}_usecase.dart';
import '../../../../../lib/features/$snake/presentation/controller/${snake}_controller.dart';

class _Mock${className}UseCase extends Mock implements ${className}UseCase {}

void main() {
  setUp(() {
    Get.testMode = true;
  });

  tearDown(Get.reset);

  test('${className}Controller populates items on success', () async {
    final useCase = _Mock${className}UseCase();
    when(useCase.call).thenAnswer(
      (_) async => Success([${className}Entity(id: '1', title: 'Item')]),
    );

    final controller = ${className}Controller(useCase);
    await controller.load${className}Data();

    expect(controller.items, hasLength(1));
    expect(controller.error.value, isNull);
    expect(controller.loading.value, isFalse);
  });

  test('${className}Controller sets error on failure', () async {
    final useCase = _Mock${className}UseCase();
    when(useCase.call).thenAnswer(
      (_) async => const Failure(ServerFailure('Server error')),
    );

    final controller = ${className}Controller(useCase);
    await controller.load${className}Data();

    expect(controller.error.value, 'Server error');
    expect(controller.loading.value, isFalse);
  });
}
''';

  static String _getxScreenTest(String snake, String className) =>
      '''
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../../lib/core/localization/getx_localization.dart';
import '../../../../../lib/core/network/result.dart';
import '../../../../../lib/features/$snake/domain/entity/${snake}_entity.dart';
import '../../../../../lib/features/$snake/domain/usecase/${snake}_usecase.dart';
import '../../../../../lib/features/$snake/presentation/controller/${snake}_controller.dart';
import '../../../../../lib/features/$snake/presentation/pages/${snake}_screen.dart';
import '../../../../../lib/features/$snake/presentation/widgets/${snake}_card.dart';

class _Mock${className}UseCase extends Mock implements ${className}UseCase {}

void main() {
  setUp(() {
    Get.testMode = true;
  });

  tearDown(Get.reset);

  testWidgets('${className}Screen renders loaded items', (tester) async {
    final useCase = _Mock${className}UseCase();
    when(useCase.call).thenAnswer(
      (_) async => Success([${className}Entity(id: '1', title: '$className 1')]),
    );
    Get.put<${className}Controller>(${className}Controller(useCase));

    await tester.pumpWidget(
      GetMaterialApp(
        translations: Language(),
        locale: const Locale('en', 'US'),
        home: const ${className}Screen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(${className}Card), findsOneWidget);
    expect(find.text('$className 1'), findsOneWidget);
  });
}
''';

  static String _riverpodProvidersTest(String snake, String className) =>
      '''
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../../lib/core/network/api_failure.dart';
import '../../../../../lib/core/network/result.dart';
import '../../../../../lib/features/$snake/domain/entity/${snake}_entity.dart';
import '../../../../../lib/features/$snake/domain/usecase/${snake}_usecase.dart';
import '../../../../../lib/features/$snake/presentation/providers/${snake}_providers.dart';

class _Mock${className}UseCase extends Mock implements ${className}UseCase {}

void main() {
  test('${className}Notifier loads items on success', () async {
    final useCase = _Mock${className}UseCase();
    when(useCase.call).thenAnswer(
      (_) async => Success([${className}Entity(id: '1', title: 'Item')]),
    );

    final container = ProviderContainer(
      overrides: [${snake}UseCaseProvider.overrideWithValue(useCase)],
    );
    addTearDown(container.dispose);

    container.read(${snake}NotifierProvider);
    await Future<void>.delayed(Duration.zero);

    final state = container.read(${snake}NotifierProvider);
    expect(state.items, hasLength(1));
    expect(state.hasError, isFalse);
  });

  test('${className}Notifier captures error on failure', () async {
    final useCase = _Mock${className}UseCase();
    when(useCase.call).thenAnswer(
      (_) async => const Failure(ServerFailure('Riverpod error')),
    );

    final container = ProviderContainer(
      overrides: [${snake}UseCaseProvider.overrideWithValue(useCase)],
    );
    addTearDown(container.dispose);

    await container.read(${snake}NotifierProvider.notifier).load();

    final state = container.read(${snake}NotifierProvider);
    expect(state.hasError, isTrue);
    expect(state.error, 'Riverpod error');
  });
}
''';

  static String _riverpodScreenTest(String snake, String className) =>
      '''
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../../lib/core/localization/app_strings.dart';
import '../../../../../lib/core/network/result.dart';
import '../../../../../lib/features/$snake/domain/entity/${snake}_entity.dart';
import '../../../../../lib/features/$snake/domain/usecase/${snake}_usecase.dart';
import '../../../../../lib/features/$snake/presentation/pages/${snake}_screen.dart';
import '../../../../../lib/features/$snake/presentation/providers/${snake}_providers.dart';
import '../../../../../lib/features/$snake/presentation/widgets/${snake}_card.dart';

class _Mock${className}UseCase extends Mock implements ${className}UseCase {}

void main() {
  testWidgets('${className}Screen renders loaded items', (tester) async {
    final useCase = _Mock${className}UseCase();
    when(useCase.call).thenAnswer(
      (_) async => Success([${className}Entity(id: '1', title: '$className 1')]),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [${snake}UseCaseProvider.overrideWithValue(useCase)],
        child: const MaterialApp(
          home: ${className}Screen(),
          locale: Locale('en', 'US'),
          supportedLocales: AppStrings.supportedLocales,
          localizationsDelegates: [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(${className}Card), findsOneWidget);
    expect(find.text('$className 1'), findsOneWidget);
  });
}
''';
}
