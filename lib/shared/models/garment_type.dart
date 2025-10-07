class GarmentType {
  final String id;
  final String name;
  final String displayName;
  final List<String> measurementFields;
  final Map<String, String> measurementLabels;
  final bool isBuiltIn;
  final bool isActive;
  final int sortOrder;

  const GarmentType({
    required this.id,
    required this.name,
    required this.displayName,
    required this.measurementFields,
    required this.measurementLabels,
    this.isBuiltIn = false,
    this.isActive = true,
    this.sortOrder = 0,
  });

  // Built-in garment types
  static const GarmentType sherwani = GarmentType(
    id: 'sherwani',
    name: 'sherwani',
    displayName: 'Sherwani',
    measurementFields: [],
    measurementLabels: <String, String>{},
    isBuiltIn: true,
    sortOrder: 1,
  );

  static const GarmentType waistcoat = GarmentType(
    id: 'waistcoat',
    name: 'waistcoat',
    displayName: 'Waistcoat',
    measurementFields: [],
    measurementLabels: <String, String>{},
    isBuiltIn: true,
    sortOrder: 2,
  );

  // Removed: Shirt (custom garments disabled)

  static const GarmentType pantCoat = GarmentType(
    id: 'pant_coat',
    name: 'pant_coat',
    displayName: 'Pant Coat',
    measurementFields: [],
    measurementLabels: <String, String>{},
    isBuiltIn: true,
    sortOrder: 4,
  );

  static const GarmentType casualCoat = GarmentType(
    id: 'casual_coat',
    name: 'casual_coat',
    displayName: 'Casual Coat',
    measurementFields: [],
    measurementLabels: <String, String>{},
    isBuiltIn: true,
    sortOrder: 5,
  );

  // New built-in: Prince Coat (same fields as coat)
  static const GarmentType princeCoat = GarmentType(
    id: 'prince_coat',
    name: 'prince_coat',
    displayName: 'Prince Coat',
    measurementFields: [],
    measurementLabels: <String, String>{},
    isBuiltIn: true,
    sortOrder: 6,
  );

  // New built-in: Shawl
  // Removed standalone Shawl type; will be accessory under Sherwani

  // New built-in: Goun (as per request)
  static const GarmentType gownCoat = GarmentType(
    id: 'gown_coat',
    name: 'gown_coat',
    displayName: 'Gown Coat',
    measurementFields: [],
    measurementLabels: <String, String>{},
    isBuiltIn: true,
    sortOrder: 8,
  );

  // New built-in: Long Gown
  static const GarmentType longGown = GarmentType(
    id: 'long_gown',
    name: 'long_gown',
    displayName: 'Long Gown',
    measurementFields: [],
    measurementLabels: <String, String>{},
    isBuiltIn: true,
    sortOrder: 9,
  );

  static const GarmentType kurtaTrouser = GarmentType(
    id: 'kurta_trouser',
    name: 'kurta_trouser',
    displayName: 'Kurta Trouser',
    measurementFields: [],
    measurementLabels: <String, String>{},
    isBuiltIn: true,
    sortOrder: 3,
  );

  // Fallback built-in type for unknowns
  static const GarmentType other = GarmentType(
    id: 'other',
    name: 'other',
    displayName: 'Other',
    measurementFields: [],
    measurementLabels: <String, String>{},
    isBuiltIn: true,
    sortOrder: 999,
  );

  // Built-in values list
  static const List<GarmentType> builtInValues = [
    // Keep only specified garment types
    sherwani,
    pantCoat,
    casualCoat,
    princeCoat,
    gownCoat,
    longGown,
    waistcoat,
    kurtaTrouser,
  ];

  // Runtime-provided types (promoted from custom) to be treated as built-in
  static List<GarmentType> _runtimeTypes = <GarmentType>[];

  // Allow services to set runtime types once settings are loaded
  static void setRuntimeTypes(List<GarmentType> types) {
    // Ensure copies are marked as built-in
    final promoted = types
        .map((t) => t.isBuiltIn ? t : t.copyWith(isBuiltIn: true))
        .toList();
    _runtimeTypes = promoted;
  }

  factory GarmentType.create({
    required String name,
    required String displayName,
    required List<String> measurementFields,
    required Map<String, String> measurementLabels,
    int sortOrder = 0,
  }) {
    return GarmentType(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      name: name.toLowerCase().replaceAll(' ', '_'),
      displayName: displayName,
      measurementFields: measurementFields,
      measurementLabels: measurementLabels,
      isBuiltIn: false,
      sortOrder: sortOrder,
    );
  }

  GarmentType copyWith({
    String? id,
    String? name,
    String? displayName,
    List<String>? measurementFields,
    Map<String, String>? measurementLabels,
    bool? isBuiltIn,
    bool? isActive,
    int? sortOrder,
  }) {
    return GarmentType(
      id: id ?? this.id,
      name: name ?? this.name,
      displayName: displayName ?? this.displayName,
      measurementFields: measurementFields ?? this.measurementFields,
      measurementLabels: measurementLabels ?? this.measurementLabels,
      isBuiltIn: isBuiltIn ?? this.isBuiltIn,
      isActive: isActive ?? this.isActive,
      sortOrder: sortOrder ?? this.sortOrder,
    );
  }

  static GarmentType fromString(String value) {
    final name = value.toLowerCase();
    // Search across built-ins and any runtime-provided types
    final all = values;
    return all.firstWhere((type) => type.name == name, orElse: () => other);
  }

  static GarmentType fromJson(Map<String, dynamic> json) {
    return GarmentType(
      id: json['id'] as String,
      name: json['name'] as String,
      displayName: json['displayName'] as String,
      measurementFields: List<String>.from(json['measurementFields'] as List),
      measurementLabels: Map<String, String>.from(
        json['measurementLabels'] as Map,
      ),
      isBuiltIn: json['isBuiltIn'] as bool? ?? false,
      isActive: json['isActive'] as bool? ?? true,
      sortOrder: json['sortOrder'] as int? ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'displayName': displayName,
      'measurementFields': measurementFields,
      'measurementLabels': measurementLabels,
      'isBuiltIn': isBuiltIn,
      'isActive': isActive,
      'sortOrder': sortOrder,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is GarmentType && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() {
    return 'GarmentType(id: $id, name: $name, displayName: $displayName, isBuiltIn: $isBuiltIn)';
  }

  // Static list of all garment types considered built-in at runtime
  static List<GarmentType> get values {
    // Merge built-ins with runtime-provided, de-dupe by name (runtime wins)
    final Map<String, GarmentType> byName = {
      for (final t in builtInValues) t.name: t,
    };
    for (final t in _runtimeTypes) {
      byName[t.name] = t;
    }
    final list = byName.values.toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return list;
  }
}
