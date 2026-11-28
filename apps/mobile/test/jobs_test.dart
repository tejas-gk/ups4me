import 'package:dio/dio.dart';
import 'package:flutter/material.dart' hide Page;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:ups4me_mobile/app/providers.dart';
import 'package:ups4me_mobile/core/theme/app_theme.dart';
import 'package:ups4me_mobile/core/theme/tokens.dart';
import 'package:ups4me_mobile/data/installations_repository.dart';
import 'package:ups4me_mobile/data/models/installation_job.dart';
import 'package:ups4me_mobile/data/models/page.dart';
import 'package:ups4me_mobile/data/models/warranty_extension.dart';
import 'package:ups4me_mobile/data/models/role.dart';
import 'package:ups4me_mobile/data/models/user.dart';
import 'package:ups4me_mobile/features/jobs/job_detail_screen.dart';
import 'package:ups4me_mobile/features/jobs/jobs_screen.dart';

final _tech = User(
  id: 'u1',
  email: 't@example.com',
  fullName: 'Tech One',
  role: Role.technician,
);

InstallationJob _job(String id, String customer, JobStatus status,
        {List<WarrantyBrief> warranties = const []}) =>
    InstallationJob(
      id: id,
      status: status,
      customer: CustomerBrief(id: 'c$id', name: customer, phone: '555-0100', siteAddress: '1 Main St'),
      invoiceNumber: 'INV-$id',
      productName: 'UPS 3kVA',
      slotStart: DateTime(2026, 7, 20, 10, 0),
      warranties: warranties,
    );

class _FakeInstallations extends InstallationsRepository {
  _FakeInstallations(this.jobs) : super(Dio());
  final List<InstallationJob> jobs;

  @override
  Future<Page<InstallationJob>> list({String? status, int page = 1, int pageSize = 100}) async =>
      Page(items: jobs, total: jobs.length, page: 1, pageSize: 100);

  @override
  Future<InstallationJob> get(String id) async => jobs.firstWhere((j) => j.id == id);

  @override
  Future<List<WarrantyExtensionRequest>> listExtensions(String id) async => const [];
}

class _FakeSession extends SessionNotifier {
  _FakeSession(this._user);
  final User _user;
  @override
  Future<User?> build() async => _user;
}

Widget _wrap(Widget home, List<InstallationJob> jobs) => ProviderScope(
      overrides: [
        installationsRepositoryProvider.overrideWithValue(_FakeInstallations(jobs)),
        sessionProvider.overrideWith(() => _FakeSession(_tech)),
      ],
      // A router like the real app's: detail pages use it for back navigation.
      child: MaterialApp.router(
        theme: buildAppTheme(lightPalette, kDefaultAccent),
        routerConfig: GoRouter(
          routes: [GoRoute(path: '/', builder: (_, _) => home)],
        ),
      ),
    );

void main() {
  setUp(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('Jobs list renders assigned jobs with status', (tester) async {
    final jobs = [
      _job('1', 'Acme Corp', JobStatus.assigned),
      _job('2', 'Globex', JobStatus.inProgress),
    ];
    await tester.pumpWidget(_wrap(const Scaffold(body: JobsScreen()), jobs));
    await tester.pumpAndSettle();

    expect(find.text('Acme Corp'), findsOneWidget);
    expect(find.text('Globex'), findsOneWidget);
    expect(find.text('Assigned'), findsOneWidget);
    // In-progress jobs read as the "Installing" stage on the list's stage meter.
    expect(find.text('Installing'), findsOneWidget);
  });

  testWidgets('Job detail shows checklist action + progress steps for an assigned job',
      (tester) async {
    // Tall surface so the whole (lazy) ListView builds its children.
    tester.view.physicalSize = const Size(1200, 3200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final job = _job('1', 'Acme Corp', JobStatus.assigned);
    await tester.pumpWidget(_wrap(const JobDetailScreen(jobId: '1'), [job]));
    await tester.pumpAndSettle();

    expect(find.text('Acme Corp'), findsWidgets);
    expect(find.text('Open site checklist'), findsOneWidget); // stage action
    // Current step: named in the hero progress line and in the step list.
    expect(find.text('Site checklist'), findsWidgets);
    expect(find.text('Warranty & AMC'), findsOneWidget); // final step
  });

  testWidgets('Job detail shows the per-product warranty section for a completed job',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 3200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final job = _job('9', 'Done Co', JobStatus.completed, warranties: [
      WarrantyBrief(
        id: 'w1',
        productName: 'UPS 3kVA',
        months: 24,
        startDate: DateTime(2026, 7, 12),
        endDate: DateTime(2028, 7, 12),
        ups4meSerial: 'U4M-2026-0417',
      ),
    ]);
    await tester.pumpWidget(_wrap(const JobDetailScreen(jobId: '9'), [job]));
    await tester.pumpAndSettle();

    expect(find.text('Warranty'), findsWidgets); // section header
    expect(find.text('24 mo'), findsOneWidget); // per-product coverage
    expect(find.text('Request extended warranty'), findsOneWidget);
    expect(find.text('Sell an AMC'), findsOneWidget);
  });
}
