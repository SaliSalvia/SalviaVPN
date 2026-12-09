import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salvia_vpn/app_info.dart';
import 'package:salvia_vpn/app_settings.dart';
import 'package:salvia_vpn/core/core_api.dart';
import 'package:salvia_vpn/core/core_controller.dart';
import 'package:salvia_vpn/ui/overview_page.dart' show debugContourPaints;
import 'package:salvia_vpn/core/models.dart';
import 'package:salvia_vpn/core/relay_test.dart';
import 'package:salvia_vpn/core/tun_service.dart';
import 'package:salvia_vpn/core/updates.dart';
import 'package:salvia_vpn/core/announcements.dart';
import 'package:salvia_vpn/core/android_core.dart';
import 'package:salvia_vpn/desktop/close_dialog.dart';
import 'package:salvia_vpn/l10n/app_localizations.dart';
import 'package:salvia_vpn/ui/app.dart';
import 'package:salvia_vpn/ui/format.dart' show ltr;
import 'package:salvia_vpn/ui/settings_page.dart'
    show SettingsGroup, pickProgramFile;
import 'package:salvia_vpn/ui/signin_dialog.dart';
import 'package:salvia_vpn/ui/widgets.dart';

Map<String, Object?> _account(
  String id,
  String status, {
  bool active = false,
}) => {
  'id': id,
  'name': '$id@example.com',
  'email': '$id@example.com',
  'enabled': true,
  'active': active,
  'status': status,
  'usage': {'limit_bytes': 50 << 30, 'remaining_bytes': 30 << 30},
  'used_percent': 40,
};

/// An in-memory core; it never opens a socket.
class FakeApi implements CoreApi {
  String mode = 'set';

  /// False for a phone: no system proxy; the proxy is turned on or off.
  bool systemProxySupported = true;
  bool on = true;

  /// Mozilla's recommended location, as its server list names it.
  bool recommended = false;

  /// Whether connection tests pass (false: no internet).
  bool online = true;

  /// False: no account added yet.
  bool hasAccounts = true;

  /// The phone reported no network (no Wi-Fi, no mobile data).
  bool noNetwork = f
alse;

  /// The failure code of a failed connection test.
  String testErrorCode = '';

  bool connectPending = false;

  /// Why the last connect was given up (`connect_failure`).
  String connectFailure = '';

  /// The status's `upstream_proxy`: its address while it is on.
  String upstreamProxy = '';

  /// The status's `exit_mismatch`, as the core would send it.
  Map<String, Object?>? exitMismatch;

  /// Another program's system proxy in place of the core's (`by`).
  String? systemProxyTakenBy;

  /// Times the app asked for set while set.
  int retakes = 0;

  /// The TUN mode is offered (Windows), and the status's `tun`.
  bool tunSupported = false;
  Map<String, Object?>? tun;

  Map<String, Object?> get _lastTest => {
    'at': DateTime.now().toUtc().toIso8601String(),
    'ok': online,
    if (!online && testErrorCode.isNotEmpty) 'error_code': testErrorCode,
    'http_status': online ? 204 : 0,
    'tunnel_ms': 120,
    'tls_ms': 90,
    'response_ms': 70,
    'total_ms': 280,
  };

  int tests = 0;

  @override
  Future<ConnectionTest> test() async {
    tests++;
    return ConnectionTest.fromJson(_lastTest);
  }

  bool portTaken = false;
  String location = '';
  Map<String, Object?> config = {
    'routing': {'enabled': false, 'region': ''},
  };
  final accountsJson = [
    _account('alice', 'ready', active: true),
    _account('bob', 'reauth_required'),
  ];

  @override
  CoreEndpoint get endpoint =>
      CoreEndpoint(Uri.parse('http://127.0.0.1:9'), 'test');

  @override
  void close() {}

  @override
  Future<CoreStatus> status() async => CoreStatus.fromJson({
    'state': portTaken
        ? {
            'phase': 'error',
            'message': 'listen tcp 127.0.0.1:10810: bind: address in use',
            'code': 'proxy_port_in_use',
            'address': '127.0.0.1:10810',
          }
        : on
        ? {'phase': 'running', 'message': ''}
        : {'phase': 'off', 'message': 'Proxy off'},
    'system_proxy': systemProxySupported || 
tunSupported ? mode : 'clear',
    'system_proxy_supported': systemProxySupported,
    'selection': location,
    if (connectPending) 'connect_pending': true,
    if (connectFailure.isNotEmpty) 'connect_failure': connectFailure,
    if (exitMismatch != null) 'exit_mismatch': exitMismatch,
    if (systemProxyTakenBy != null)
      'system_proxy_taken': {'by': systemProxyTakenBy},
    if (tunSupported) 'tun_supported': true,
    if (tunSupported && tun != null) 'tun': tun,
    if (update != null) 'update': update,
    if (noNetwork) 'no_network': true,
    if (upstreamProxy.isNotEmpty) 'upstream_proxy': upstreamProxy,
    'proxy': recommended
        ? {
            'listen': '127.0.0.1:10810',
            'country_code': 'REC',
            'country_name': 'Recomended Location',
            'city_name': 'Recomended Location',
            'selection_source': 'recommended_location',
          }
        : {
            'listen': '127.0.0.1:10810',
            'country_code': 'NL',
            'country_name': 'Netherlands',
            'city_name': 'Amsterdam',
            'transport': 'HTTP/3',
          },
    if (recommended)
      'exit': {'ipv4': '192.0.2.7', 'country_code': 'BE', 'city': 'Brussels'},
    'active_account': accountsJson.first,
    'last_test': _lastTest,
    if (!systemProxySupported)
      'notices': [
        {
          'kind': 'port',
          'detail': '5228',
          'count': 2,
          'hosts': ['mtalk.test'],
        },
      ],
    'accounts': hasAccounts
        ? {'total': 2, 'ready': 1, 'reauth_required': 1}
        : {'total': 0},
    'switch_threshold_percent': 90,
    'version': '9.9',
  });

  @override
  Future<AccountList> accounts() async => AccountList.fromJson({
    'accounts': hasAccounts ? accountsJson : const [],
    'switch_threshold_percent': 90,
  });

  @override
  Future<void> setSystemProxy(String mode) async {
    if (mode == 'set' && this.mode == 'set') {
      retakes++;
      systemProxyTakenBy = null;
    }
    
this.mode = mode;
  }

  @override
  Future<void> setPower(bool on) async => this.on = on;

  /// The status's `update` (the Windows app's own update), and what the app
  /// asked of it.
  Map<String, Object?>? update;
  final downloads = <String>[];
  final downloadSources = <Map<String, Object?>?>[];
  final installs = <(String, List<String>)>[];

  @override
  Future<void> downloadUpdate(
    String version, {
    Map<String, Object?>? source,
  }) async {
    downloads.add(version);
    downloadSources.add(source);
    update = {
      'state': 'downloading',
      'version': version,
      'done': 30,
      'total': 100,
    };
  }

  @override
  Future<void> installUpdate(String version, int pid, List<String> args) async {
    installs.add((version, args));
    update = {'state': 'installing', 'version': version};
  }

  @override
  Future<RoutingInfo> routing() async => RoutingInfo.fromJson({
    'enabled':
        config['routing'] is Map &&
        (config['routing'] as Map)['enabled'] == true,
    'region_rules': ['geosite:ir', 'geoip:ir', 'geoip:private'],
  });

  @override
  Future<LocationList> locations() async => LocationList.fromJson({
    'locations': [
      {
        'code': 'NL',
        'name': 'Netherlands',
        'city': 'Amsterdam',
        'recommended': true,
        'ping_ms': 180,
      },
      {'code': 'DE', 'name': 'Germany', 'city': 'Frankfurt', 'ping_ms': 650},
      // Marked locked in Mozilla's list; listed like any other.
      {'code': 'JP', 'name': 'Japan', 'locked': true, 'ping_error': 'timeout'},
    ],
  });

  @override
  Future<void> setLocation(String country) async => location = country;

  /// The data usage was reset.
  bool usageReset = false;

  @override
  Future<DataUsage> resetUsage() async {
    usageReset = true;
    return usage();
  }

  @override
  Future<DataUsage> usage() async {
    if (usageReset) return DataUsage.fromJson({'days': []});
    String day(int ago) => DateTime.now()
        .subtract(Durat
ion(days: ago))
        .toIso8601String()
        .substring(0, 10);
    return DataUsage.fromJson({
      'days': [
        {
          'date': day(0),
          'vpn': {'up': 2 * 1024 * 1024, 'down': 300 * 1024 * 1024},
          'direct': {'up': 1024, 'down': 5 * 1024 * 1024},
        },
        {
          'date': day(3),
          'vpn': {'up': 0, 'down': 1024 * 1024 * 1024},
          'direct': {'up': 0, 'down': 0},
        },
        // Twelve days in all: two pages.
        for (var ago = 4; ago < 14; ago++)
          {
            'date': day(ago),
            'vpn': {'up': 0, 'down': 7 * 1024},
            'direct': {'up': 0, 'down': 0},
          },
      ],
    });
  }

  /// Delay measurements asked for.
  int pings = 0;

  /// When set, a delay test sends what this sends, as it sends it.
  StreamController<PingEvent>? liveEvents;

  @override
  Stream<PingEvent> pingLocationsLive(
    List<String> codes, {
    bool fresh = false,
  }) async* {
    pings++;
    if (liveEvents case final live?) {
      yield* live.stream;
      return;
    }
    final list = await locations();
    yield PingEvent.fromJson({
      'type': 'start',
      'codes': [for (final l in list.locations) l.code],
    });
    for (final l in list.locations) {
      yield PingEvent.fromJson({
        'type': 'location',
        'location': {
          'code': l.code,
          'name': l.name,
          'ping_ms': l.pingMs,
          'error': l.pingError,
        },
      });
    }
    yield PingEvent.fromJson({
      'type': 'result',
      'result': {
        'locations': [
          for (final l in list.locations)
            {
              'code': l.code,
              'name': l.name,
              'city': l.city,
              'recommended': l.recommended,
              'ping_ms': l.pingMs,
              'error': l.pingError,
            },
        ],
        'pinged_at': '2026-11-25T12:00:00Z',
      },
    });
  }

  /// The proxy's connections, in the order they started; cle
aring keeps
  /// the open ones, as the core does.
  List<Map<String, Object?>> conns = [
    {
      'id': 1,
      'start': '2026-10-26T10:00:01Z',
      'end': '2026-10-26T10:00:01Z',
      'inbound': 'http',
      'target': 'mail.example.com:993',
      'network': 'tcp',
      'route': 'port',
    },
    {
      'id': 2,
      'start': '2026-10-26T10:00:03Z',
      'end': '2026-10-26T10:00:04Z',
      'inbound': 'socks5',
      'target': 'example.ir:443',
      'network': 'tcp',
      'route': 'direct',
    },
    {
      'id': 3,
      'start': '2026-10-26T10:00:05Z',
      'inbound': 'tun',
      'target': 'web.telegram.org:443',
      'network': 'tcp',
      'route': 'vpn',
      'transport': 'h2',
      'up': 2048,
      'down': 1048576,
    },
  ];

  @override
  Future<List<ProxyConnection>> connections() async => [
    for (final c in conns) ProxyConnection.fromJson(c),
  ];

  @override
  Future<List<ProxyConnection>> clearConnections() async {
    conns = [
      for (final c in conns)
        if (c['end'] == null) c,
    ];
    return connections();
  }

  @override
  Future<List<LogEntry>> logs(int after) async => after > 0
      ? const []
      : [
          LogEntry.fromJson({
            'id': 1,
            'level': 'INFO',
            'message': 'proxy started',
          }),
          LogEntry.fromJson({
            'id': 2,
            'level': 'WARN',
            'message': 'renewal slow',
          }),
        ];

  @override
  Future<Map<String, Object?>> settings() async =>
      jsonDecode(jsonEncode(config)) as Map<String, Object?>;

  @override
  Future<void> saveSettings(Map<String, Object?> config) async =>
      this.config = config;

  String? relayTestAddress;
  Stream<RelayTestEvent> relayEvents = const Stream.empty();

  @override
  Stream<RelayTestEvent> testRelay(String url) {
    relayTestAddress = url;
    return relayEvents;
  }

  /// The programs running on the computer (GET /api/tun/programs).
  List<Map<String, Object?>>
 running = [];

  @override
  Future<List<RunningProgram>> runningPrograms() async => [
    for (final p in running) RunningProgram.fromJson(p),
  ];

  /// The email of the last sign-in started.
  String signInEmail = '';

  /// What a started sign-in answers; otherwise it is working, as the
  /// core's is, and the next read finds the password accepted and an email
  /// code asked for.
  Map<String, Object?>? signInOutcome;

  /// Overrides the usual email-code step when the sign-in is polled.
  Map<String, Object?>? signInProgress;

  @override
  Future<SignInState> startSignIn(String email, String password) async {
    signInEmail = email;
    return SignInState.fromJson({
      'id': 's1',
      'email': email,
      'step': SignInStep.working,
      ...?signInOutcome,
    });
  }

  @override
  Future<SignInState> signInState(String id) async => SignInState.fromJson({
    'id': id,
    'email': signInEmail,
    'step': SignInStep.needEmailCode,
    'password_accepted': true,
    ...?signInProgress,
  });

  @override
  Future<void> cancelSignIn(String id) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// No endless animations (the connected button breathes), as with
/// Windows' animation effects off.
void stillMotion(WidgetTester tester) {
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
}

/// A button, of any kind, showing [text]; not the same words elsewhere.
Finder button(String text) => find.ancestor(
  of: find.text(text),
  matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
);

void main() {
  _connectingRingTests();
  testWidgets('shows the state, turns the VPN off, lists accounts', (
    tester,
  ) async {
    stillMotion(tester);
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
   
 addTearDown(tester.view.reset);

    final api = FakeApi();
    final core = CoreController(
      () async => api,
      pollInterval: const Duration(hours: 1),
    );
    await tester.pumpWidget(VpnApp(core: core, settings: AppSettings()));
    core.start();
    await tester.pumpAndSettle();

    expect(find.text('Connected'), findsOneWidget);
    // Where the traffic goes: the country, under how it was chosen.
    expect(find.text('Netherlands'), findsOneWidget);
    expect(find.text('Recommended location'), findsOneWidget);
    expect(find.textContaining('Amsterdam'), findsNothing);
    // The data used rather than the email.
    expect(find.text('Data used'), findsOneWidget);
    expect(find.textContaining('@example.com'), findsNothing);
    // The two modes, picked by name; System proxy is on.
    expect(find.text('Proxy'), findsOneWidget);
    expect(find.text('System proxy'), findsOneWidget);
    expect(find.textContaining('Windows and most apps'), findsOneWidget);

    // Proxy mode: Windows is left alone, and nothing disconnects.
    await tester.tap(find.text('Proxy'));
    await tester.pumpAndSettle();
    expect(api.mode, 'clear');
    expect(find.text('Connected'), findsOneWidget);
    expect(find.text('Netherlands'), findsOneWidget);
    // The proxy's address shows when the mouse is over Proxy.
    expect(
      find.byTooltip('Proxy service active · 127.0.0.1:10810'),
      findsOneWidget,
    );
    expect(find.textContaining('Only apps set up'), findsOneWidget);

    await tester.tap(find.text('System proxy'));
    await tester.pumpAndSettle();
    expect(api.mode, 'set');
    expect(find.text('Connected'), findsOneWidget);

    // The button turns the proxy off, and on again.
    await tester.tap(find.byTooltip('Click to disconnect'));
    await tester.pumpAndSettle();
    expect(api.on, isFalse);
    expect(find.text('Disconnected'), findsOneWidget);
    await tester.tap(find.byTooltip('Click to connect'));
    await tester.pumpAndSettle();
   
 expect(api.on, isTrue);
    expect(find.text('Connected'), findsOneWidget);

    await tester.tap(find.text('Accounts').first);
    await tester.pumpAndSettle();
    expect(find.text('alice@example.com'), findsOneWidget);
    expect(find.text('Needs sign-in'), findsOneWidget);
    expect(find.text('Sign in again'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    core.dispose();
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('explains a missing core', (tester) async {
    stillMotion(tester);
    final core = CoreController(
      () async => throw const CoreUnavailable(
        CoreProblem.noCore,
        'C:/x/salvia-vpn-core.exe',
      ),
      pollInterval: const Duration(hours: 1),
    );
    await tester.pumpWidget(VpnApp(core: core, settings: AppSettings()));
    core.start();
    await tester.pumpAndSettle();

    expect(find.text("Can't reach the core"), findsOneWidget);
    expect(
      find.text(
        'The core program was not found next to the app (C:/x/salvia-vpn-core.exe).',
      ),
      findsOneWidget,
    );

    await tester.pumpWidget(const SizedBox());
    core.dispose();
  });

  testWidgets('speaks Persian right to left', (tester) async {
    stillMotion(tester);
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final core = CoreController(
      () async => FakeApi(),
      pollInterval: const Duration(hours: 1),
    );
    final settings = AppSettings()..language = 'fa';
    await tester.pumpWidget(VpnApp(core: core, settings: settings));
    core.start();
    await tester.pumpAndSettle();

    expect(find.text('متصل'), findsOneWidget);
    expect(
      Directionality.of(tester.element(find.text('متصل'))),
      TextDirection.rtl,
    );

    await tester.pumpWidget(const SizedBox());
    core.dispose();
  });

  testWidgets('a system language the app lacks gives English, not Arabic', (
    tester,
  
) async {
    stillMotion(tester);
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.localesTestValue = const [
      Locale('de', 'DE'),
      Locale('it'),
    ];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);

    final core = CoreController(
      () async => FakeApi(),
      pollInterval: const Duration(hours: 1),
    );
    // No language chosen: first run, or "System default".
    await tester.pumpWidget(VpnApp(core: core, settings: AppSettings()));
    core.start();
    await tester.pumpAndSettle();

    final context = tester.element(find.text('Connected'));
    expect(Localizations.localeOf(context), const Locale('en'));
    expect(Directionality.of(context), TextDirection.ltr);

    await tester.pumpWidget(const SizedBox());
    core.dispose();
  });

  testWidgets('the sign-in form is one a password manager fills and saves', (
    tester,
  ) async {
    stillMotion(tester);
    final api = FakeApi();
    final core = CoreController(
      () async => api,
      pollInterval: const Duration(hours: 1),
    );
    core.start();
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: VpnApp.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showSignInDialog(context, core),
            child: const Text('add'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final calls = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.textInput,
      (call) async {
        calls.add(call);
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.textInput,
        null,
      ),
    );
    await tester.tap(find.text('
add'));
    await tester.pumpAndSettle();

    final fields = tester
        .widgetList<TextField>(find.byType(TextField))
        .toList();
    expect(fields[0].autofillHints, contains(AutofillHints.email));
    expect(fields[1].autofillHints, [AutofillHints.password]);
    expect(find.byType(AutofillGroup), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(0), 'me@example.com');
    await tester.enterText(find.byType(TextField).at(1), 'secret-pass');
    calls.clear();
    List<MethodCall> finish() => calls
        .where((c) => c.method == 'TextInput.finishAutofillContext')
        .toList();
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pump();
    await tester.pump();
    // Until Mozilla accepts the password, the form stays (the button busy)
    // and nothing is offered for saving.
    expect(api.signInEmail, 'me@example.com');
    expect(find.byType(AutofillGroup), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(finish(), isEmpty);

    // The next read finds it accepted: the save is asked for, then the
    // form's cancel when it closes follows (the engine ignores it then: no
    // field is connected any more).
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    await tester.pump();
    expect(finish(), isNotEmpty);
    expect(finish().first.arguments, true);

    // The code step's field is offered one-time codes.
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)).autofillHints, [
      AutofillHints.oneTimeCode,
    ]);
    // The emailed code takes digits only, from the number keyboard; a
    // Persian keyboard's digits become 0-9.
    final code = tester.widget<TextField>(find.byType(TextField));
    expect(code.keyboardType, TextInputType.number);
    await tester.enterText(find.byType(TextField), '۱۲a3 4-۵٦');
    expect(code.controller!.text, '123456');

    await teste
r.pumpWidget(const SizedBox());
    core.dispose();
  });

  testWidgets('direct sign-in shows a 406 only after the final failure', (
    tester,
  ) async {
    stillMotion(tester);
    final api = FakeApi()
      ..signInOutcome = {
        'password_accepted': true,
        'error': 'Token request returned HTTP 406.',
        'error_code': SignInError.tokenBlocked,
      };
    final core = CoreController(
      () async => api,
      pollInterval: const Duration(hours: 1),
    );
    core.start();
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: VpnApp.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showSignInDialog(context, core),
            child: const Text('add'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('add'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'me@example.com');
    await tester.enterText(find.byType(TextField).at(1), 'pw');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pump();
    await tester.pump();

    final l = lookupAppLocalizations(const Locale('en'));
    expect(find.text(l.signingIn), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.textContaining('406'), findsNothing);

    api.signInProgress = {...api.signInOutcome!, 'step': SignInStep.failed};
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text(l.browserSignInBlocked), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    await tester.pumpWidget(const SizedBox());
    core.dispose();
  });

  testWidgets('a blocked browser sign-in retries in the browser', (
    tester,
  ) async {
    stillMotion(test
er);
    final core = CoreController(() async => FakeApi());
    addTearDown(core.dispose);
    const rawError =
        "Mozilla's security check refused this sign-in from here. "
        'Sign in with the browser in the SalviaVPN app instead.';
    final state = SignInState.fromJson({
      'email': 'me@example.com',
      'step': SignInStep.failed,
      'error': rawError,
      'error_code': 'blocked',
    });
    var retries = 0;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: VpnApp.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showSignInDialog(
              context,
              core,
              started: state,
              onBrowserRetry: () => retries++,
            ),
            child: const Text('add'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('add'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Mozilla did not complete the final step of adding the account '
        '(HTTP 406).',
      ),
      findsOneWidget,
    );
    expect(find.text(rawError), findsNothing);
    expect(retries, 0);

    await tester.tap(find.widgetWithText(FilledButton, 'Try again'));
    await tester.pumpAndSettle();

    expect(retries, 1);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('an email without an account says so and how to make one', (
    tester,
  ) async {
    stillMotion(tester);
    final api = FakeApi()
      ..signInOutcome = {
        'step': SignInStep.failed,
        'message': 'The account was not added.',
        'error': 'No Firefox Account exists for this email.',
        'error_code': SignInError.noAccount,
      };
    final core = CoreController(
      () async => api,
      pollInterval: const Duration(hours: 1),

    );
    core.start();
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('fa'),
        localizationsDelegates: VpnApp.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showSignInDialog(context, core),
            child: const Text('add'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('add'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'nobody@example.com');
    await tester.enterText(find.byType(TextField).at(1), 'pw');
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();

    final l = lookupAppLocalizations(const Locale('fa'));
    // The form is back with the email as typed, to correct it.
    expect(find.text(l.signInFailed), findsNothing);
    expect(find.text('nobody@example.com'), findsOneWidget);
    expect(find.text(l.signInNoAccount), findsOneWidget);
    expect(find.text(l.signInNoAccountHint), findsOneWidget);
    expect(find.text(l.createAccountButton), findsOneWidget);
    expect(find.textContaining('No Firefox Account'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    core.dispose();
  });

  testWidgets('an account without a password offers to set one', (
    tester,
  ) async {
    stillMotion(tester);
    final api = FakeApi()
      ..signInOutcome = {
        'step': SignInStep.failed,
        'message': 'The account was not added.',
        'error': 'This account has no password.',
        'error_code': SignInError.noPassword,
      };
    final core = CoreController(
      () async => api,
      pollInterval: const Duration(hours: 1),
    );
    core.start();
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('fa'),
        localizationsDelegates: VpnApp.localizationsDelegates,
        supportedLocales: AppLo
calizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showSignInDialog(context, core),
            child: const Text('add'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('add'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'google@example.com');
    await tester.enterText(find.byType(TextField).at(1), 'pw');
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();

    final l = lookupAppLocalizations(const Locale('fa'));
    // Its own text, and the button to set a password instead of Try again.
    expect(find.text(l.signInNoPassword), findsOneWidget);
    expect(find.text(l.setPasswordButton), findsOneWidget);
    expect(find.text(l.tryAgain), findsNothing);

    await tester.pumpWidget(const SizedBox());
    core.dispose();
  });

  testWidgets('a wrong password keeps the form and what was typed', (
    tester,
  ) async {
    stillMotion(tester);
    final api = FakeApi()
      ..signInOutcome = {
        'step': SignInStep.failed,
        'error': 'Incorrect password.',
        'error_code': SignInError.wrongPassword,
      };
    final core = CoreController(
      () async => api,
      pollInterval: const Duration(hours: 1),
    );
    core.start();
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: VpnApp.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showSignInDialog(context, core),
            child: const Text('add'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final calls = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.textInput,
      (call) async {
        calls.add(call);
        return null;
     
 },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.textInput,
        null,
      ),
    );
    bool saveAsked() => calls.any(
      (c) =>
          c.method == 'TextInput.finishAutofillContext' && c.arguments == true,
    );
    await tester.tap(find.text('add'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'me@example.com');
    await tester.enterText(find.byType(TextField).at(1), 'almost-righ');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();

    final l = lookupAppLocalizations(const Locale('en'));
    expect(find.text(l.signInWrongPassword), findsOneWidget);
    // A refused password is not offered for saving.
    expect(saveAsked(), isFalse);
    final fields = tester
        .widgetList<TextField>(find.byType(TextField))
        .toList();
    expect(fields, hasLength(2));
    expect(fields[0].controller!.text, 'me@example.com');
    expect(fields[1].controller!.text, 'almost-righ');
    expect(fields[1].focusNode!.hasFocus, isTrue);
    expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);

    // Sending the corrected password starts a new sign-in.
    api.signInOutcome = null;
    await tester.enterText(find.byType(TextField).at(1), 'almost-right');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    await tester.pumpAndSettle();
    // Accepted: now it is offered.
    expect(saveAsked(), isTrue);
    expect(find.text(l.signInWrongPassword), findsNothing);
    expect(find.text(l.stepEmailCode('me@example.com')), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    core.dispose();
  });

  testWidgets('the close dialog returns the choice and remember flag', (
    tester,
  ) async {
    stillMotion(tester);
    CloseChoice? choice;

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: VpnApp.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => choice = await showCloseDialog(context),
            child: const Text('close'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('close'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remember my choice'));
    await tester.tap(find.text('Minimize to tray'));
    await tester.pumpAndSettle();
    expect(choice, (action: CloseAction.tray, remember: true));
  });

  testWidgets('the welcome page sets the language and the routing',

... [Content truncated]