import 'package:flutter_riverpod/flutter_riverpod.dart';

class CorruptionIncident {

  CorruptionIncident({
    required this.orderId,
    required this.orderNumber,
    required this.issueDescription,
    required this.resolution,
    required this.detectedAt,
    this.wasAutoHealed = false,
  });
  final String orderId;
  final String orderNumber;
  final String issueDescription;
  final String resolution;
  final DateTime detectedAt;
  final bool wasAutoHealed;
}

class CorruptionNotifier extends StateNotifier<List<CorruptionIncident>> {
  CorruptionNotifier() : super([]);

  void addIncident(CorruptionIncident incident) {
    state = [incident, ...state];
    if (state.length > 10) {
      state = state.sublist(0, 10);
    }
  }

  void clearIncident(String orderId) {
    state = state.where((i) => i.orderId != orderId).toList();
  }

  void clearAll() {
    state = [];
  }

  bool get hasIncidents => state.isNotEmpty;

  int get incidentCount => state.length;

  List<CorruptionIncident> get recentIncidents => state;
}

final corruptionNotifierProvider =
    StateNotifierProvider<CorruptionNotifier, List<CorruptionIncident>>(
      (ref) => CorruptionNotifier(),
    );

