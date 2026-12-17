import 'package:material_ui/material_ui.dart';

import '../core/core_api.dart';
import '../core/core_controller.dart';
import '../core/doctor.dart';
import '../core/models.dart';
import '../core/relay_test.dart';
import '../l10n/app_localizations.dart';
import 'widgets.dart';

/// Opt-in: the Connection doctor entry on the About page. Off unless built
/// with `--dart-define=CONNECTION_DOCTOR=true`.
const connectionDoctorEnabled = bool.fromEnvironment('CONNECTION_DOCTOR');

/// The connection doctor: read-only checks of the internet, the configured
/// DNS, and the relay. It changes no setting and runs only when opened.
class ConnectionDoctorPage extends StatefulWidget {
  const ConnectionDoctorPage({
    super.key,
    required this.core,
    this.timeout = const Duration(seconds: 45),
  });

  final CoreController core;

  /// The longest the page waits for the core; the core stops its own checks
  /// at 40 seconds.
  final Duration timeout;

  @override
  State<ConnectionDoctorPage> createState() => _ConnectionDoctorPageState();
}

class _ConnectionDoctorPageState extends State<ConnectionDoctorPage> {
  DoctorRun? _run;
  DoctorReport? _report;
  String? _error;
  bool _cancelled = false;
  bool _running = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _start();
    });
  }

  @override
  void dispose() {
    _run?.cancel();
    super.dispose();
  }

  void _start() {
    final l = AppLocalizations.of(context);
    _run?.cancel();
    final api = widget.core.api;
    if (api == null) {
      setState(() {
        _running = false;
        _report = null;
        _error = describeProblem(
          l,
          widget.core.unavailable ?? const CoreUnavailable(CoreProblem.starting),
        );
      });
      return;
    }
    final run = api.startDoctor(timeout: widget.timeout);
    _run = run;
    setState(() {
      _running = true;
      _report = null;
      _error = null;
      _cancelled = false;
    });
    run.result.then(
      (report) {
        if (!mounted || !identical(run, _run)) return;
        setState(() {
          _running = false;
          _report = report;
        });
      },
      onError: (Object error) {
        if (!mounted || !identical(run, _run)) return;
        setState(() {
          _running = false;
          if (error is DoctorTimeout) {
            _error = l.connectionDoctorTimeout;
          } else if (error is CoreUnavailable) {
            _error = describeProblem(l, error);
          } else if (error is CoreApiException) {
            _error = error.message;
          } else if (error is DoctorCancelled) {
            _cancelled = true;
          } else {
            _error = '$error';
          }
        });
      },
    );
  }

  void _cancel() {
    final run = _run;
    if (run == null) return;
    _run = null;
    run.cancel();
    if (!mounted) return;
    setState(() {
      _running = false;
      _cancelled = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final report = _report;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Scaffold(
      appBar: AppBar(title: Text(l.connectionDoctor)),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: pagePadding(context),
          children: [
            Text(l.connectionDoctorHint, style: muted),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (_running) ...[
                  const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  Text(l.testing),
                  OutlinedButton.icon(
                    onPressed: _cancel,
                    icon: const Icon(Icons.close_rounded, size: 18),
                    label: Text(l.cancel),
                  ),
                ] else
                  FilledButton.tonalIcon(
                    onPressed: _start,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: Text(l.retry),
                  ),
              ],
            ),
            if (_cancelled && !_running) ...[
              const SizedBox(height: 12),
              Text(l.connectionDoctorCancelled, style: muted),
            ],
            if (_error case final error?) ...[
              const SizedBox(height: 12),
              Text(error, style: TextStyle(color: theme.colorScheme.error)),
            ],
            if (report != null) ...[
              const SizedBox(height: 20),
              Panel(
                title: l.connectionDoctorInternet,
                icon: Icons.public_rounded,
                child: _Lines([
                  'result: ${report.internet.result}',
                  'inside_vpn: ${report.internet.insideVpn}',
                ]),
              ),
              const SizedBox(height: 16),
              Panel(
                title: l.sectionDns,
                icon: Icons.dns_outlined,
                child: _Lines(_dnsLines(report.dns)),
              ),
              const SizedBox(height: 16),
              Panel(
                title: l.connectionDoctorRelay,
                icon: Icons.alt_route_rounded,
                child: _Lines(_relayLines(report.relay)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

const _mono = TextStyle(
  fontFamily: 'Consolas',
  fontFamilyFallback: ['Menlo', 'DejaVu Sans Mono', 'monospace'],
  fontSize: 12.5,
  height: 1.45,
);

/// Diagnostic lines in English, left to right in every language, like the
/// logs and the relay test.
class _Lines extends StatelessWidget {
  const _Lines(this.lines);

  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: SelectionArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (lines.isEmpty) Text('—', style: _mono.copyWith(color: muted)),
            for (final line in lines)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(line, style: _mono.copyWith(color: color)),
              ),
          ],
        ),
      ),
    );
  }
}

List<String> _dnsLines(DoctorDns dns) => [
  if (dns.servers.isEmpty)
    'servers: system'
  else
    'servers: ${dns.servers.join(', ')}',
  if (dns.error.isNotEmpty) 'error: ${dns.error}',
  for (final r in dns.results) _dnsLine(r),
];

String _dnsLine(DnsTestHost r) {
  final answer = r.error.isNotEmpty ? 'error: ${r.error}' : r.addrs.join(', ');
  final flags = [if (r.filtered) 'filtered', if (r.differs) 'differs'];
  return '${r.host}: $answer (${r.ms} ms)'
      '${r.source.isEmpty ? '' : ' via ${r.source}'}'
      '${flags.isEmpty ? '' : ' [${flags.join(', ')}]'}';
}

List<String> _relayLines(RelayTestResult? relay) {
  if (relay == null) return const ['not configured'];
  return [
    'ok: ${relay.ok}'
        '${relay.host.isEmpty ? '' : '  host: ${relay.host}'}'
        '  ${relay.totalMs} ms',
    for (final step in relay.steps) step.logLine,
  ];
}
