// Reminder settings, persisted per account.
//
// The shop can choose which days before delivery get a reminder (1, 5,
// and 7 days are the defaults), the time of day, and whether reminders
// are on at all. Settings are stored per account id, so two accounts on
// one device do not overwrite each other. The account id is the Supabase
// user id when signed in, otherwise the local fallback id.
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The days before delivery a reminder fires. The three defaults match
/// the pills the user sees on the order screen: 1d, 5d, 7d.
class ReminderSettings {
  const ReminderSettings({
    this.enabled = true,
    this.daysBeforeDelivery = const <int>{1, 5, 7},
    this.timeOfDay = const TimeOfDay(hour: 14, minute: 0),
  });

  factory ReminderSettings.fromJson(Map<String, dynamic> json) {
    final days = <int>{};
    final rawDays = json['daysBeforeDelivery'];
    if (rawDays is List) {
      for (final value in rawDays) {
        final day = value is int ? value : int.tryParse(value.toString());
        if (day != null && day >= 0 && day <= 30) days.add(day);
      }
    }
    if (days.isEmpty) days.addAll(<int>{1, 5, 7});
    final hour = json['hour'] is int ? json['hour'] as int : 14;
    final minute = json['minute'] is int ? json['minute'] as int : 0;
    return ReminderSettings(
      enabled: json['enabled'] as bool? ?? true,
      daysBeforeDelivery: days,
      timeOfDay: TimeOfDay(
        hour: hour.clamp(0, 23),
        minute: minute.clamp(0, 59),
      ),
    );
  }

  final bool enabled;
  final Set<int> daysBeforeDelivery;
  final TimeOfDay timeOfDay;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'enabled': enabled,
    'daysBeforeDelivery': daysBeforeDelivery.toList()..sort(),
    'hour': timeOfDay.hour,
    'minute': timeOfDay.minute,
  };

  ReminderSettings copyWith({
    bool? enabled,
    Set<int>? daysBeforeDelivery,
    TimeOfDay? timeOfDay,
  }) => ReminderSettings(
    enabled: enabled ?? this.enabled,
    daysBeforeDelivery: daysBeforeDelivery ?? this.daysBeforeDelivery,
    timeOfDay: timeOfDay ?? this.timeOfDay,
  );

  /// Short labels for the pills, sorted, for example ["1d", "5d", "7d"].
  List<String> get dayLabels =>
      (daysBeforeDelivery.toList()..sort()).map((d) => '${d}d').toList();

  @override
  bool operator ==(Object other) =>
      other is ReminderSettings &&
      other.enabled == enabled &&
      other.daysBeforeDelivery.length == daysBeforeDelivery.length &&
      other.daysBeforeDelivery.containsAll(daysBeforeDelivery) &&
      other.timeOfDay == timeOfDay;

  @override
  int get hashCode => Object.hash(
    enabled,
    Object.hashAll(daysBeforeDelivery.toList()..sort()),
    timeOfDay,
  );
}

class ReminderSettingsStore {
  ReminderSettingsStore._(this._prefs);

  factory ReminderSettingsStore.withPrefs(SharedPreferences prefs) =>
      ReminderSettingsStore._(prefs);

  factory ReminderSettingsStore.test() => ReminderSettingsStore._(null);

  static const String _keyPrefix = 'reminder_settings_v1_';

  final SharedPreferences? _prefs;
  final Map<String, ReminderSettings> _memory = <String, ReminderSettings>{};

  static Future<ReminderSettingsStore> load() async {
    final prefs = await SharedPreferences.getInstance();
    return ReminderSettingsStore._(prefs);
  }

  String _keyFor(String accountId) => '$_keyPrefix$accountId';

  ReminderSettings settingsFor(String accountId) {
    final cached = _memory[accountId];
    if (cached != null) return cached;
    final raw = _prefs?.getString(_keyFor(accountId));
    if (raw == null) return const ReminderSettings();
    try {
      final settings = ReminderSettings.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
      _memory[accountId] = settings;
      return settings;
    } catch (_) {
      return const ReminderSettings();
    }
  }

  Future<void> save(String accountId, ReminderSettings settings) async {
    _memory[accountId] = settings;
    await _prefs?.setString(_keyFor(accountId), jsonEncode(settings.toJson()));
  }
}
