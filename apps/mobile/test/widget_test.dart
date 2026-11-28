import 'package:flutter/material.dart' hide Page;
import 'package:flutter_test/flutter_test.dart';
import 'package:ups4me_mobile/core/network/api_error.dart';
import 'package:ups4me_mobile/core/util/hex_color.dart';
import 'package:ups4me_mobile/data/models/page.dart';
import 'package:ups4me_mobile/data/models/role.dart';
import 'package:ups4me_mobile/data/models/token_pair.dart';

void main() {
  group('ApiError.fromResponse', () {
    test('parses the app error envelope', () {
      final e = ApiError.fromResponse(403, {
        'error': {'code': 'forbidden', 'message': 'Not allowed'},
      });
      expect(e.code, 'forbidden');
      expect(e.message, 'Not allowed');
      expect(e.status, 403);
    });

    test('parses FastAPI validation detail list', () {
      final e = ApiError.fromResponse(422, {
        'detail': [
          {'msg': 'value is not a valid email address', 'loc': ['body', 'email']},
        ],
      });
      expect(e.code, 'validation_error');
      expect(e.message, contains('valid email'));
    });

    test('falls back for unknown shapes', () {
      final e = ApiError.fromResponse(500, 'oops');
      expect(e.status, 500);
      expect(e.message, isNotEmpty);
    });
  });

  group('hex color', () {
    test('round-trips #RRGGBB', () {
      expect(hexToColor('#7A5AF8'), const Color(0xFF7A5AF8));
      expect(colorToHex(const Color(0xFF7A5AF8)), '#7A5AF8');
    });

    test('returns null on malformed input', () {
      expect(hexToColor('nope'), isNull);
      expect(hexToColor(null), isNull);
    });
  });

  group('models', () {
    test('Role.fromWire maps snake_case and defaults safely', () {
      expect(Role.fromWire('ho_executive'), Role.hoExecutive);
      expect(Role.fromWire('technician').isHeadOffice, isFalse);
      expect(Role.fromWire('admin').isHeadOffice, isTrue);
      expect(Role.fromWire('garbage'), Role.technician);
    });

    test('TokenPair.fromJson reads tokens', () {
      final p = TokenPair.fromJson({
        'access_token': 'a',
        'refresh_token': 'r',
        'token_type': 'bearer',
        'expires_in': 900,
      });
      expect(p.accessToken, 'a');
      expect(p.refreshToken, 'r');
      expect(p.expiresIn, 900);
    });

    test('Page.fromJson parses items and meta', () {
      final page = Page.fromJson(
        {
          'items': [
            {'id': '1', 'name': 'Alpha', 'code': 'A'},
          ],
          'total': 1,
          'page': 1,
          'page_size': 20,
        },
        (j) => j['name'] as String,
      );
      expect(page.items, ['Alpha']);
      expect(page.total, 1);
    });
  });
}
