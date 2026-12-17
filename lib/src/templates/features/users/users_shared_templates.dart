import '../../../state_management.dart';

class UsersSharedTemplates {
  static String readme() => '''
# Users Feature

Sample users directory module built with Clean Architecture.
You can keep this as a reference or remove it cleanly anytime with:

```bash
arcle delete feature users
```
''';

  static String userCard() => '''
import 'package:flutter/material.dart';

import '../../domain/entities/user_entity.dart';

/// A reusable card widget for displaying user information.
class UserCard extends StatelessWidget {
  const UserCard({super.key, required this.user});

  final UserEntity user;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: Theme.of(context).colorScheme.primaryContainer,
          child: Text(
            user.name.isNotEmpty ? user.name[0].toUpperCase() : '?',
            style: TextStyle(
              color: Theme.of(context).colorScheme.onPrimaryContainer,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        title: Text(user.name),
        subtitle: Text(user.email),
      ),
    );
  }
}
''';

  static String userEntity() => '''
class UserEntity {
  const UserEntity({
    required this.id,
    required this.name,
    required this.email,
  });

  final int id;
  final String name;
  final String email;
}
''';

  static String usersRepository() => '''
import '../../../../core/network/result.dart';
import '../entities/user_entity.dart';

abstract class UsersRepository {
  Future<Result<List<UserEntity>>> getUsers();
}
''';

  static String getUsersUsecase(StateManagement state) {
    final injectableImport = state == StateManagement.bloc
        ? "import 'package:injectable/injectable.dart';\n"
        : '';
    final injectableAnno = state == StateManagement.bloc ? '@injectable\n' : '';
    return '''
$injectableImport
import '../../../../core/network/result.dart';
import '../entities/user_entity.dart';
import '../repositories/users_repository.dart';

${injectableAnno}class GetUsersUseCase {
  GetUsersUseCase(this._repo);

  final UsersRepository _repo;

  Future<Result<List<UserEntity>>> call() {
    return _repo.getUsers();
  }
}
''';
  }

  static String userModel() => '''
import '../../domain/entities/user_entity.dart';

class UserModel extends UserEntity {
  const UserModel({
    required super.id,
    required super.name,
    required super.email,
  });

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      id: _asInt(json['id']),
      name: _asString(json['name']),
      email: _asString(json['email']),
    );
  }

  static int _asInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
  }

  static String _asString(dynamic value) {
    if (value is String) return value;
    if (value is num || value is bool) return value.toString();
    return '';
  }
}
''';

  static String remoteDataSource(StateManagement state, NetworkClient network) {
    final injectableImport = state == StateManagement.bloc
        ? "import 'package:injectable/injectable.dart';\n"
        : '';
    final injectableAnno = state == StateManagement.bloc ? '@injectable\n' : '';
    final clientImport = network.isHttp
        ? "import '../../../../core/network/http_client.dart';\n"
        : "import 'package:dio/dio.dart';\n";
    final responseType = network.isHttp ? 'ApiResponse' : 'Response<dynamic>';

    return '''
import 'dart:async';
$clientImport$injectableImport
import '../../../../core/network/api_service.dart';

$injectableAnno
class UsersRemoteDataSource {
  UsersRemoteDataSource(this._apiService);

  final ApiService _apiService;

  /// Fetch users from API.
  Future<$responseType> fetchUsers() async {
    return _apiService.get('/users');
  }
}
''';
  }

  static String usersRepositoryImpl(StateManagement state) {
    final injectableImport = state == StateManagement.bloc
        ? "import 'package:injectable/injectable.dart';\n"
        : '';
    final injectableAnno = state == StateManagement.bloc
        ? '@LazySingleton(as: UsersRepository)\n'
        : '';
    return '''
$injectableImport
import '../../../../core/network/base_response.dart';
import '../../../../core/network/result.dart';
import '../../domain/entities/user_entity.dart';
import '../../domain/repositories/users_repository.dart';
import '../models/user_model.dart';
import '../sources/users_remote_data_source.dart';

$injectableAnno
class UsersRepositoryImpl implements UsersRepository {
  UsersRepositoryImpl(this._remote);

  final UsersRemoteDataSource _remote;

  @override
  Future<Result<List<UserEntity>>> getUsers() async {
    return ResponseHandler.handleList(
      request: () => _remote.fetchUsers(),
      fromJson: (json) => UserModel.fromJson(json),
    );
  }
}
''';
  }
}
