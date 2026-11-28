import 'package:dio/dio.dart';

import '../core/network/api_error.dart';
import 'models/page.dart';
import 'models/user.dart';

/// Users (`/users`). Read access powers dashboard counts; `create` backs the
/// delegated user management a service manager has over their technician bench
/// (the backend enforces which roles each manager may provision).
class UsersRepository {
  UsersRepository(this.dio);

  final Dio dio;

  Future<Page<User>> list({
    int page = 1,
    int pageSize = 20,
    String? role,
    String? search,
  }) =>
      guardApi(() async {
        final resp = await dio.get<dynamic>(
          '/users',
          queryParameters: {
            'page': page,
            'page_size': pageSize,
            'role': ?role,
            if (search != null && search.isNotEmpty) 'search': search,
          },
        );
        return Page.fromJson(resp.data as Map<String, dynamic>, User.fromJson);
      });

  /// Every technician the caller administers (the API already scopes + filters
  /// the list to the roles this manager may manage).
  Future<List<User>> listTechnicians({String? search}) async =>
      (await list(pageSize: 100, role: 'technician', search: search)).items; // API max 100

  /// Provision an account. The server is authoritative on franchise (a
  /// franchise-bound manager's accounts always land in their own branch).
  Future<User> create(Map<String, dynamic> body) => guardApi(() async {
        final resp = await dio.post<dynamic>('/users', data: body);
        return User.fromJson(resp.data as Map<String, dynamic>);
      });
}
