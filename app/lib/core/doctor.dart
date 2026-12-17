import 'models.dart';
import 'relay_test.dart';

/// The result of GET /api/doctor: read-only checks of the internet, DNS,
/// and relay. It changes no setting and saves nothing.
class DoctorReport {
  DoctorReport.fromJson(Map<String, Object?> j)
    : checkedAt = DateTime.tryParse(j['checked_at'] as String? ?? ''),
      internet = DoctorInternet.fromJson(_map(j['internet'])),
      dns = DoctorDns.fromJson(_map(j['dns'])),
      relay = switch (j['relay']) {
        final Map<String, Object?> relay => RelayTestResult.fromJson(relay),
        _ => null,
      };

  final DateTime? checkedAt;
  final DoctorInternet internet;
  final DoctorDns dns;
  final RelayTestResult? relay;
}

class DoctorInternet {
  DoctorInternet.fromJson(Map<String, Object?> j)
    : result = j['result'] as String? ?? 'unknown',
      insideVpn = j['inside_vpn'] == true;

  /// "online", "offline", or "unknown".
  final String result;

  /// The traffic outside the tunnel already leaves through a VPN that
  /// Mozilla cuts.
  final bool insideVpn;
}

class DoctorDns {
  DoctorDns.fromJson(Map<String, Object?> j)
    : servers = [
        for (final s in (j['servers'] as List<Object?>? ?? const [])) '$s',
      ],
      results = [
        for (final r in (j['results'] as List<Object?>? ?? const []))
          if (r is Map<String, Object?>) DnsTestHost.fromJson(r),
      ],
      error = j['error'] as String? ?? '';

  final List<String> servers;
  final List<DnsTestHost> results;
  final String error;
}

/// One doctor run. [cancel] closes its connection and makes [result] fail
/// with [DoctorCancelled]; it leaves status polling and the VPN alone.
class DoctorRun {
  DoctorRun(this.result, {required this.cancel});

  final Future<DoctorReport> result;

  /// Aborts the request and makes [result] fail with [DoctorCancelled].
  final void Function() cancel;
}

/// The user cancelled the doctor before it answered.
class DoctorCancelled implements Exception {
  const DoctorCancelled();
}

/// The doctor did not answer within its time limit.
class DoctorTimeout implements Exception {
  const DoctorTimeout();
}

Map<String, Object?> _map(Object? value) =>
    value is Map<String, Object?> ? value : const {};
