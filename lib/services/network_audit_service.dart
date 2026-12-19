import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Active device discovered on the local Wi-Fi subnet.
class NetworkDevice {
  final String ip;
  final String mac;
  final String vendor;
  final String hostname;
  final List<int> openPorts;
  final bool isCameraStream;
  final bool isGateway;

  NetworkDevice({
    required this.ip,
    required this.mac,
    required this.vendor,
    required this.hostname,
    required this.openPorts,
    this.isCameraStream = false,
    this.isGateway = false,
  });
}

/// Structured network security posture audit.
class NetworkAuditReport {
  final String localIp;
  final String subnetPrefix;
  final int totalDevicesFound;
  final List<NetworkDevice> devices;
  final int securityScore; // 0 to 100; -1 when no trustworthy result exists
  final List<String> vulnerabilities;
  /// Total duration of the scan in milliseconds; this is not ICMP ping latency.
  final int scanDurationMs;
  /// False when the scan could not produce a trustworthy result.
  final bool isSuccessful;
  final String? errorMessage;
  final DateTime auditedAt;

  NetworkAuditReport({
    required this.localIp,
    required this.subnetPrefix,
    required this.totalDevicesFound,
    required this.devices,
    required this.securityScore,
    required this.vulnerabilities,
    required this.scanDurationMs,
    this.isSuccessful = true,
    this.errorMessage,
    required this.auditedAt,
  });
}

/// 🛡️ Preliminary local-network port exposure check.
///
/// Inspects a limited set of hosts observed on the current Wi-Fi network and
/// probes a short list of common ports. This is not a full subnet inventory,
/// ICMP latency test, or comprehensive security certification.
class NetworkAuditService extends ChangeNotifier {
  NetworkAuditService._();
  static final NetworkAuditService instance = NetworkAuditService._();

  static const MethodChannel _channel = MethodChannel('com.privateagent/accessibility');

  bool _isAuditing = false;
  NetworkAuditReport? _lastReport;

  bool get isAuditing => _isAuditing;
  NetworkAuditReport? get lastReport => _lastReport;

  /// Audits the local Wi-Fi network and active subnet.
  Future<NetworkAuditReport> auditNetwork() async {
    _isAuditing = true;
    notifyListeners();

    final scanStart = DateTime.now();
    var localIpForFailure = 'Unavailable';
    var subnetForFailure = 'Subnet unavailable';

    try {
      // 1. Find the active IPv4 interface. Never substitute sample addresses.
      String? detectedLocalIp;
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      for (final iface in interfaces) {
        for (final addr in iface.addresses) {
          if (!addr.isLoopback && !addr.address.startsWith('10.0.2.')) {
            detectedLocalIp = addr.address;
            break;
          }
        }
        if (detectedLocalIp != null) break;
      }
      if (detectedLocalIp == null) {
        throw StateError('No active IPv4 network interface was found.');
      }

      final localIp = detectedLocalIp;
      final subnetParts = localIp.split('.');
      if (subnetParts.length != 4) {
        throw StateError('The active network interface did not provide an IPv4 address.');
      }
      final prefix = '${subnetParts[0]}.${subnetParts[1]}.${subnetParts[2]}';
      localIpForFailure = localIp;
      subnetForFailure = '${prefix}.0/24';

      // 2. Fetch native ARP table from /proc/net/arp.
      final arpList = await _fetchNativeArpTable();

      // 3. Probe only the gateway, this device, ARP entries and common LAN hosts.
      final discoveredDevices = <NetworkDevice>[];
      final ipsToScan = <String>{
        '$prefix.1',
        localIp,
      };
      for (final item in arpList) {
        if (item['ip'] != null) ipsToScan.add(item['ip']!);
      }
      for (int i = 2; i <= 20; i++) {
        ipsToScan.add('$prefix.$i');
      }

      final scanFutures = ipsToScan.map((ip) async {
        final openPorts = await _scanPorts(ip);
        final isSelf = ip == localIp;
        final isGw = ip == '$prefix.1';

        if (openPorts.isNotEmpty ||
            isSelf ||
            isGw ||
            arpList.any((a) => a['ip'] == ip)) {
          final arpMatch = arpList.firstWhere(
            (a) => a['ip'] == ip,
            orElse: () => {'mac': 'Unknown', 'device': 'wlan0'},
          );
          final mac = isSelf ? 'Local-Device' : (arpMatch['mac'] ?? 'Unknown');
          final vendor = _resolveVendor(mac, isSelf: isSelf, isGw: isGw);
          final hasCamera = openPorts.contains(554);

          discoveredDevices.add(
            NetworkDevice(
              ip: ip,
              mac: mac,
              vendor: vendor,
              hostname: isSelf
                  ? 'J.A.R.V.I.S. Host Phone'
                  : (isGw ? 'Wi-Fi Gateway Router' : 'LAN Client ($ip)'),
              openPorts: openPorts,
              isCameraStream: hasCamera,
              isGateway: isGw,
            ),
          );
        }
      });

      await Future.wait(scanFutures);
      final scanDuration = DateTime.now().difference(scanStart).inMilliseconds;

      // 4. Calculate a preliminary port-exposure indicator, not a certificate.
      final vulnerabilities = <String>[];
      var score = 100;

      for (final device in discoveredDevices) {
        if (device.openPorts.contains(23)) {
          vulnerabilities.add('Unencrypted Telnet (port 23) active on ${device.ip}');
          score -= 20;
        }
        if (device.openPorts.contains(21)) {
          vulnerabilities.add('Plaintext FTP (port 21) active on ${device.ip}');
          score -= 10;
        }
        if (device.isCameraStream) {
          vulnerabilities.add('Unencrypted RTSP Video Surveillance feed on ${device.ip}:554');
          score -= 15;
        }
      }

      if (vulnerabilities.isEmpty) {
        vulnerabilities.add('No critical unencrypted management ports were detected among the scanned hosts.');
      }

      _lastReport = NetworkAuditReport(
        localIp: localIp,
        subnetPrefix: subnetForFailure,
        totalDevicesFound: discoveredDevices.length,
        devices: discoveredDevices,
        securityScore: score.clamp(0, 100),
        vulnerabilities: vulnerabilities,
        scanDurationMs: scanDuration,
        isSuccessful: true,
        auditedAt: DateTime.now(),
      );

      return _lastReport!;
    } catch (error) {
      // Never replace a failed scan with invented devices or a fabricated score.
      final elapsed = DateTime.now().difference(scanStart).inMilliseconds;
      _lastReport = NetworkAuditReport(
        localIp: localIpForFailure,
        subnetPrefix: subnetForFailure,
        totalDevicesFound: 0,
        devices: const [],
        securityScore: -1,
        vulnerabilities: const [
          'Network scan failed; no security assessment is available.',
        ],
        scanDurationMs: elapsed,
        isSuccessful: false,
        errorMessage: error.toString(),
        auditedAt: DateTime.now(),
      );
      return _lastReport!;
    } finally {
      _isAuditing = false;
      notifyListeners();
    }
  }

  Future<List<Map<String, String>>> _fetchNativeArpTable() async {
    try {
      final res = await _channel.invokeListMethod<Map>('getNetworkArpTable');
      if (res != null) {
        return res.map((m) => m.map((k, v) => MapEntry(k.toString(), v.toString()))).toList();
      }
    } catch (_) {}
    return [];
  }

  Future<List<int>> _scanPorts(String ip) async {
    const portsToProbe = [21, 22, 23, 80, 443, 554, 8080];
    final open = <int>[];

    final probes = portsToProbe.map((port) async {
      try {
        final socket = await Socket.connect(ip, port, timeout: const Duration(milliseconds: 250));
        socket.destroy();
        open.add(port);
      } catch (_) {}
    });

    await Future.wait(probes);
    return open;
  }

  String _resolveVendor(String mac, {bool isSelf = false, bool isGw = false}) {
    if (isSelf) return 'Motorola / Android Client';
    if (isGw) return 'Broadband Gateway / Router';

    final cleanMac = mac.toUpperCase().replaceAll(':', '').replaceAll('-', '');
    if (cleanMac.startsWith('001A2B') || cleanMac.startsWith('E4C722')) return 'Cisco Systems';
    if (cleanMac.startsWith('B827EB') || cleanMac.startsWith('DCA632')) return 'Raspberry Pi Foundation';
    if (cleanMac.startsWith('240AC4') || cleanMac.startsWith('30AEA4')) return 'Espressif Systems (IoT)';
    if (cleanMac.startsWith('F01898') || cleanMac.startsWith('ACDE48')) return 'Apple Inc.';
    if (cleanMac.startsWith('A47733') || cleanMac.startsWith('DCF505')) return 'Google LLC';
    if (cleanMac.startsWith('90324B') || cleanMac.startsWith('508569')) return 'Samsung Electronics';
    if (cleanMac.startsWith('50EC50') || cleanMac.startsWith('708BCD')) return 'TP-Link Technologies';

    return 'Network Node';
  }

  /// Spoken Stark telemetry report of the network audit.
  Future<String> getSpokenAuditReport() async {
    final report = await auditNetwork();
    final count = report.totalDevicesFound;
    final score = report.securityScore;
    if (!report.isSuccessful) {
      return 'Network audit failed. No trustworthy device list or security score is available. '
          'Reason: ${report.errorMessage ?? "unknown error"}.';
    }

    final cameras = report.devices.where((d) => d.isCameraStream).length;
    final cameraStr = cameras > 0 ? ' Discovered $cameras active IP camera streams.' : '';

    return 'Network scan complete, sir. $count responding or previously observed devices detected on local subnet ${report.subnetPrefix}. Scan duration was ${report.scanDurationMs} milliseconds. The preliminary port-exposure indicator is $score out of 100; it is not a full security certification.$cameraStr';
  }
}

