import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salvia_vpn/core/core_api.dart';
import 'package:salvia_vpn/core/core_controller.dart';
import 'package:salvia_vpn/core/doctor.dart';
import 'package:salvia_vpn/core/models.dart';
import 'package:salvia_vpn/l10n/app_localizations.dart';
import 'package:salvia_vpn/ui/about_page.dart';
import 'package:salvia_vpn/ui/connection_doctor_page.dart';

const _report = {
  'checked_at': '2026-12-17T10:00:00Z',
  'internet': {'result': 'online', 'inside_vpn': false},
  'dns': {
    'servers': ['1.1.1.1'],
    'results': [
      {
        'host': 'accounts.firefox.com',
        'role': 'signin',
        'addrs': ['1.2.3.4'],
        'source': '1.1.1.1',
        'ms': 12,
      },
    ],
  },
  'relay': {
    'ok': true,
    'host': 'relay.example',
    'total_ms': 20,
    'steps': [
      {
        'stage': 'tcp',
        'status': 'ok',
        'detail': 'Connected',
        'elapsed_ms': 12,
      },
    ],
  },
};

/// Loopback is allowed inside a widget-test binding, which fakes HTTP.
class _RealHttpOverrides extends HttpOverrides {}

/// A core whose doctor result the test controls; any write throws.
class _DoctorApi implements CoreApi {
  DoctorRun Function(Duration timeout)? onDoctor;
  int doctorCalls = 0;

  @override
  DoctorRun startDoctor({Duration timeout = const Duration(seconds: 45)}) {
    doctorCalls++;
    return onDoctor!(timeout);
  }

  @override
  Future<CoreStatus> status() async => CoreStatus.fromJson({
    'state': {'phase': 'running', 'message': 'ok'},
  });

  @override
  Future<AccountList> accounts() async => AccountList.fromJson({});

  @override
  void close() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<CoreController> _controller(_DoctorApi api) async {
  final core = CoreController(() async => api);
  await core.refresh();
  return core;
}

Widget _app(CoreController core) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: ConnectionDoctorPage(core: core),
);

void main() {
  test('the doctor entry is off unless built with CONNECTION_DOCTOR', () {
    expect(connectionDoctorEnabled, isFalse);
  });

  group('startDoctor', () {
    late HttpServer server;
    late CoreApi api;
    var requests = 0;
    var token = '';
    var status = 200;
    Completer<void>? hold;

    setUp(() async {
      requests = 0;
      token = '';
      status = 200;
      hold = null;
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((req) async {
        if (req.method == 'GET' && req.uri.path == '/api/doctor') {
          requests++;
          token = req.headers.value('X-Local-Token') ?? '';
          if (hold != null) await hold!.future;
          if (status != 200) {
            req.response
              ..statusCode = status
              ..write('{"error":"doctor fixture failed"}');
          } else {
            req.response
              ..headers.contentType = ContentType.json
              ..write(jsonEncode(_report));
          }
          await req.response.close();
          return;
        }
        req.response.statusCode = 404;
        await req.response.close();
      });
      api = CoreApi(
        CoreEndpoint(Uri.parse('http://127.0.0.1:${server.port}'), 'local'),
      );
    });

    tearDown(() async {
      if (hold != null && !hold!.isCompleted) hold!.complete();
      api.close();
      await server.close(force: true);
    });

    test('reads the report with the token', () {
      return HttpOverrides.runWithHttpOverrides(() async {
        final report = await api.startDoctor().result;
        expect(requests, 1);
        expect(token, 'local');
        expect(report.internet.result, 'online');
        expect(report.internet.insideVpn, isFalse);
        expect(report.dns.servers, ['1.1.1.1']);
        expect(report.dns.results.single.host, 'accounts.firefox.com');
        expect(report.relay?.ok, isTrue);
        expect(report.relay?.host, 'relay.example');
      }, _RealHttpOverrides());
    });

    test('reports an error answer as CoreApiException', () {
      return HttpOverrides.runWithHttpOverrides(() async {
        status = 500;
        await expectLater(
          api.startDoctor().result,
          throwsA(
            isA<CoreApiException>().having(
              (e) => e.message,
              'message',
              'doctor fixture failed',
            ),
          ),
        );
      }, _RealHttpOverrides());
    });

    test('times out without waiting on a silent core', () {
      return HttpOverrides.runWithHttpOverrides(() async {
        hold = Completer<void>();
        await expectLater(
          api.startDoctor(timeout: const Duration(milliseconds: 80)).result,
          throwsA(isA<DoctorTimeout>()),
        );
      }, _RealHttpOverrides());
    });

    test('cancel aborts only this check', () {
      return HttpOverrides.runWithHttpOverrides(() async {
        hold = Completer<void>();
        final run = api.startDoctor();
        await Future<void>.delayed(const Duration(milliseconds: 20));
        run.cancel();
        await expectLater(run.result, throwsA(isA<DoctorCancelled>()));
        expect(requests, 1);
        // The next run opens its own connection and still works.
        hold!.complete();
        hold = null;
        final again = await api.startDoctor().result;
        expect(again.internet.result, 'online');
        expect(requests, 2);
      }, _RealHttpOverrides());
    });
  });

  group('ConnectionDoctorPage', () {
    testWidgets('keeps the doctor entry off by default', (tester) async {
      final api = _DoctorApi();
      final core = await _controller(api);
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: AboutPage(core: core),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Connection doctor'), findsNothing);
    });

    testWidgets('shows an unconfigured relay as not configured', (
      tester,
    ) async {
      final api = _DoctorApi();
      final report = Map<String, Object?>.from(_report)..remove('relay');
      api.onDoctor = (_) => DoctorRun(
        Future.value(DoctorReport.fromJson(report)),
        cancel: () {},
      );
      final core = await _controller(api);
      await tester.pumpWidget(_app(core));
      await tester.pumpAndSettle();

      expect(find.text('not configured'), findsOneWidget);
      expect(find.textContaining('ok: false'), findsNothing);
    });

    testWidgets('shows the report and only reads', (tester) async {
      final api = _DoctorApi();
      api.onDoctor = (_) => DoctorRun(
        Future.value(DoctorReport.fromJson(_report)),
        cancel: () {},
      );
      final core = await _controller(api);
      await tester.pumpWidget(_app(core));
      await tester.pumpAndSettle();

      expect(api.doctorCalls, 1);
      expect(find.text('Connection doctor'), findsOneWidget);
      expect(find.text('result: online'), findsOneWidget);
      expect(find.textContaining('accounts.firefox.com'), findsOneWidget);
      expect(find.textContaining('relay.example'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    });

    testWidgets('cancel stops the running check', (tester) async {
      final api = _DoctorApi();
      final pending = Completer<DoctorReport>();
      var cancelled = false;
      api.onDoctor = (_) => DoctorRun(
        pending.future,
        cancel: () {
          cancelled = true;
          pending.completeError(const DoctorCancelled());
        },
      );
      final core = await _controller(api);
      await tester.pumpWidget(_app(core));
      await tester.pump();
      await tester.pump();

      expect(find.text('Testing…'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pump();

      expect(cancelled, isTrue);
      expect(find.text('Check cancelled.'), findsOneWidget);
      expect(find.textContaining('result:'), findsNothing);
      expect(find.text('Retry'), findsOneWidget);
    });

    testWidgets('shows a timeout and retries', (tester) async {
      final api = _DoctorApi();
      api.onDoctor = (_) =>
          DoctorRun(Future.error(const DoctorTimeout()), cancel: () {});
      final core = await _controller(api);
      await tester.pumpWidget(_app(core));
      await tester.pumpAndSettle();

      expect(find.text('The check timed out. Try again.'), findsOneWidget);
      expect(find.textContaining('result:'), findsNothing);

      api.onDoctor = (_) => DoctorRun(
        Future.value(DoctorReport.fromJson(_report)),
        cancel: () {},
      );
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(api.doctorCalls, 2);
      expect(find.text('result: online'), findsOneWidget);
    });
  });
}
