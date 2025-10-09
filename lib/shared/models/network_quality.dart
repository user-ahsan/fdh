enum NetworkQuality {
  excellent,
  good,
  fair,
  poor,
  offline;

  bool get isGoodEnough => this == excellent || this == good;
  bool get isSlow => this == fair || this == poor;
  bool get isOffline => this == offline;

  String get displayName {
    switch (this) {
      case NetworkQuality.excellent:
        return 'Excellent';
      case NetworkQuality.good:
        return 'Good';
      case NetworkQuality.fair:
        return 'Fair';
      case NetworkQuality.poor:
        return 'Poor';
      case NetworkQuality.offline:
        return 'Offline';
    }
  }
}

enum NetworkType {
  wifi,
  mobile,
  ethernet,
  vpn,
  unknown;

  String get displayName {
    switch (this) {
      case NetworkType.wifi:
        return 'WiFi';
      case NetworkType.mobile:
        return 'Mobile Data';
      case NetworkType.ethernet:
        return 'Ethernet';
      case NetworkType.vpn:
        return 'VPN';
      case NetworkType.unknown:
        return 'Unknown';
    }
  }
}

class BandwidthEstimate {
  final double mbps;
  final NetworkQuality quality;
  final DateTime measuredAt;

  const BandwidthEstimate({
    required this.mbps,
    required this.quality,
    required this.measuredAt,
  });

  bool get isFast => mbps > 5.0;
  bool get isSlow => mbps < 1.0;

  NetworkQuality estimateQuality() {
    if (mbps > 10.0) return NetworkQuality.excellent;
    if (mbps > 5.0) return NetworkQuality.good;
    if (mbps > 1.0) return NetworkQuality.fair;
    return NetworkQuality.poor;
  }
}

class NetworkTypeChange {
  final NetworkType from;
  final NetworkType to;
  final DateTime timestamp;

  const NetworkTypeChange({
    required this.from,
    required this.to,
    required this.timestamp,
  });

  bool get isSignificant {
    return (from == NetworkType.wifi && to == NetworkType.mobile) ||
        (from == NetworkType.mobile && to == NetworkType.wifi) ||
        (from != NetworkType.unknown && to == NetworkType.unknown);
  }
}

class NetworkQualityMetrics {
  final int latencyMs;
  final double packetLoss;
  final DateTime measuredAt;

  const NetworkQualityMetrics({
    required this.latencyMs,
    required this.packetLoss,
    required this.measuredAt,
  });

  NetworkQuality toQuality() {
    if (latencyMs < 50 && packetLoss < 0.01) return NetworkQuality.excellent;
    if (latencyMs < 100 && packetLoss < 0.05) return NetworkQuality.good;
    if (latencyMs < 300 && packetLoss < 0.1) return NetworkQuality.fair;
    return NetworkQuality.poor;
  }
}
