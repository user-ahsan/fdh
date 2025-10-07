import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/header_template.dart';
import '../services/header/header_service.dart';

final headerServiceProvider = Provider<HeaderService>((ref) {
  return HeaderService();
});

final headerTemplatesProvider = StreamProvider<List<HeaderTemplate>>((ref) {
  final service = ref.watch(headerServiceProvider);
  return service.watchAllTemplates();
});

final defaultHeaderTemplateProvider = FutureProvider<HeaderTemplate?>((
  ref,
) async {
  final service = ref.watch(headerServiceProvider);
  return service.getDefaultTemplate();
});

final headerTemplateByIdProvider =
    FutureProvider.family<HeaderTemplate?, String>((ref, id) async {
      final service = ref.watch(headerServiceProvider);
      return service.getTemplateById(id);
    });
