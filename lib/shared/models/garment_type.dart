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

  // Simplified: Only use built-in types, no runtime/custom types

  // Removed: Custom garment type creation not supported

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

  static GarmentType fromId(String id) {
    if (id.isEmpty) {
      return other;
    }
    
    try {
      // Search across built-ins and any runtime-provided types by ID
      final all = values;
      final result = all.firstWhere((type) => type.id == id, orElse: () => other);
      
      // If we got 'other' back and the ID wasn't 'other', try fallback strategies
      if (result.id == 'other' && id != 'other') {
        // Try to find by name as fallback (for legacy data)
        final byName = all.firstWhere((type) => type.name == id, orElse: () => other);
        if (byName.id != 'other') {
          return byName;
        }
        
        // Try to find by display name as another fallback
        final byDisplayName = all.firstWhere(
          (type) => type.displayName.toLowerCase() == id.toLowerCase(), 
          orElse: () => other,
        );
        if (byDisplayName.id != 'other') {
          return byDisplayName;
        }
      }
      
      return result;
    } catch (e) {
      // If any error occurs during type resolution, return 'other' as safe fallback
      return other;
    }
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

  // Simplified: Only return built-in values
  static List<GarmentType> get values {
    final list = List<GarmentType>.from(builtInValues)
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return list;
  }
}
