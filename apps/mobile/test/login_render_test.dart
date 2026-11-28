import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:ups4me_mobile/core/theme/app_theme.dart';
import 'package:ups4me_mobile/core/theme/tokens.dart';
import 'package:ups4me_mobile/features/auth/login_screen.dart';

void main() {
  testWidgets('LoginScreen renders the sign-in form', (tester) async {
    // Don't hit the network for fonts during tests.
    GoogleFonts.config.allowRuntimeFetching = false;

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: buildAppTheme(lightPalette, kDefaultAccent),
          home: const LoginScreen(),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('Email'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('Forgot password?'), findsOneWidget);
  });
}
