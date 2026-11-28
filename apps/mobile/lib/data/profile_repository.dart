import 'package:dio/dio.dart';

import '../core/network/api_error.dart';
import 'models/user.dart';

/// Self-service profile endpoints (`/profile`).
class ProfileRepository {
  ProfileRepository(this.dio);

  final Dio dio;

  Future<User> get() => guardApi(() async {
        final resp = await dio.get<dynamic>('/profile');
        return User.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<User> update(Map<String, dynamic> patch) => guardApi(() async {
        final resp = await dio.patch<dynamic>('/profile', data: patch);
        return User.fromJson(resp.data as Map<String, dynamic>);
      });

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) =>
      guardApi(() async {
        await dio.post<dynamic>(
          '/profile/change-password',
          data: {
            'current_password': currentPassword,
            'new_password': newPassword,
          },
        );
      });

  Future<void> changeEmail({
    required String newEmail,
    required String currentPassword,
  }) =>
      guardApi(() async {
        await dio.post<dynamic>(
          '/profile/change-email',
          data: {'new_email': newEmail, 'current_password': currentPassword},
        );
      });

  /// The HO Executive's persisted franchise scope (empty = all franchises).
  Future<List<String>> getFranchiseScope() => guardApi(() async {
        final resp = await dio.get<dynamic>('/profile/franchise-scope');
        return [for (final id in ((resp.data as Map)['franchise_ids'] as List? ?? const [])) '$id'];
      });

  Future<List<String>> setFranchiseScope(List<String> franchiseIds) => guardApi(() async {
        final resp = await dio.put<dynamic>('/profile/franchise-scope',
            data: {'franchise_ids': franchiseIds});
        return [for (final id in ((resp.data as Map)['franchise_ids'] as List? ?? const [])) '$id'];
      });
}
