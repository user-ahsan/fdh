import 'package:shared_preferences/shared_preferences.dart';
import '../core/connectivity_service.dart';

enum DataPlanMode { unlimited, metered, wifiOnly }

enum SyncStrategy { fullSync, normalSync, criticalOnly, skipSync }

class NetworkCostManager {
  static const String _dataPlanKey = 'data_plan_mode';
  static const String _dataUsageKey = 'data_usage_bytes';
  static const String _lastResetKey = 'data_usage_reset';

  Future<DataPlanMode> getDataPlanMode() async {
    final prefs = await SharedPreferences.getInstance();
    final modeStr = prefs.getString(_dataPlanKey) ?? 'unlimited';
    return DataPlanMode.values.firstWhere(
      (e) => e.toString() == 'DataPlanMode.$modeStr',
      orElse: () => DataPlanMode.unlimited,
    );
  }

  Future<void> setDataPlanMode(DataPlanMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_dataPlanKey, mode.toString().split('.').last);
  }

  Future<bool> shouldAllowSync() async {
    final mode = await getDataPlanMode();

    switch (mode) {
      case DataPlanMode.unlimited:
        return true;

      case DataPlanMode.wifiOnly:
        return await ConnectivityService.isWiFiConnected();

      case DataPlanMode.metered:
        if (await ConnectivityService.isWiFiConnected()) {
          return true;
        }

        final usage = await getDailyDataUsage();
        return usage < 50 * 1024 * 1024;
    }
  }

  Future<int> getDailyDataUsage() async {
    final prefs = await SharedPreferences.getInstance();
    final lastReset = prefs.getInt(_lastResetKey);
    final now = DateTime.now();

    if (lastReset != null) {
      final lastResetDate = DateTime.fromMillisecondsSinceEpoch(lastReset);
      if (now.day != lastResetDate.day) {
        await prefs.setInt(_dataUsageKey, 0);
        await prefs.setInt(_lastResetKey, now.millisecondsSinceEpoch);
        return 0;
      }
    } else {
      await prefs.setInt(_lastResetKey, now.millisecondsSinceEpoch);
    }

    return prefs.getInt(_dataUsageKey) ?? 0;
  }

  Future<void> recordDataUsage(int bytes) async {
    final prefs = await SharedPreferences.getInstance();
    final current = await getDailyDataUsage();
    await prefs.setInt(_dataUsageKey, current + bytes);
  }

  Future<SyncStrategy> getRecommendedSyncStrategy() async {
    if (!await shouldAllowSync()) {
      return SyncStrategy.skipSync;
    }

    final mode = await getDataPlanMode();
    final isWiFi = await ConnectivityService.isWiFiConnected();

    if (mode == DataPlanMode.unlimited && isWiFi) {
      return SyncStrategy.fullSync;
    }

    if (mode == DataPlanMode.metered && !isWiFi) {
      return SyncStrategy.criticalOnly;
    }

    return SyncStrategy.normalSync;
  }
}
