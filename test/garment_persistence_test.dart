import 'package:flutter_test/flutter_test.dart';
import 'package:fdh/shared/models/order.dart';
import 'package:fdh/shared/models/garment_type.dart';

void main() {
  group('Garment Persistence Tests', () {
    test('Garment with typeId should serialize and deserialize correctly', () {
      // Create a garment with typeId
      final originalGarment = Garment(
        id: 'test_garment_1',
        orderId: 'test_order_1', 
        typeId: 'sherwani', // Use hardcoded garment type ID
        quantity: 3,
        rate: 1500.0,
        notes: 'Test notes',
      );

      // Test serialization
      final json = originalGarment.toJson();
      expect(json['type_id'], equals('sherwani'));
      expect(json['quantity'], equals(3));
      expect(json['rate'], equals(1500.0));
      expect(json['notes'], equals('Test notes'));

      // Test deserialization  
      final deserializedGarment = Garment.fromJson(json);
      expect(deserializedGarment.id, equals('test_garment_1'));
      expect(deserializedGarment.orderId, equals('test_order_1'));
      expect(deserializedGarment.typeId, equals('sherwani'));
      expect(deserializedGarment.quantity, equals(3));
      expect(deserializedGarment.rate, equals(1500.0));
      expect(deserializedGarment.notes, equals('Test notes'));

      // Test type resolution
      expect(deserializedGarment.type.id, equals('sherwani'));
      expect(deserializedGarment.type.name, equals('sherwani'));
      expect(deserializedGarment.type.displayName, equals('Sherwani'));
    });

    test('Garment should handle legacy type formats during deserialization', () {
      // Test legacy format with type name as string
      final legacyJson = {
        'id': 'test_garment_2',
        'order_id': 'test_order_2',
        'type': 'waistcoat', // Old format: type name as string
        'quantity': 2,
        'rate': 800.0,
        'notes': null,
      };

      final garment = Garment.fromJson(legacyJson);
      expect(garment.typeId, equals('waistcoat')); // Should convert to ID
      expect(garment.type.displayName, equals('Waistcoat'));
      expect(garment.quantity, equals(2));
    });

    test('Garment should handle legacy full type object format', () {
      // Test legacy format with full type object
      final legacyJsonWithObject = {
        'id': 'test_garment_3',
        'order_id': 'test_order_3', 
        'type': {
          'id': 'pant_coat',
          'name': 'pant_coat',
          'displayName': 'Pant Coat',
          'measurementFields': <String>[],
          'measurementLabels': <String, String>{},
          'isBuiltIn': true,
          'isActive': true,
          'sortOrder': 4,
        },
        'quantity': 1,
        'rate': 2000.0,
      };

      final garment = Garment.fromJson(legacyJsonWithObject);
      expect(garment.typeId, equals('pant_coat'));
      expect(garment.type.displayName, equals('Pant Coat'));
      expect(garment.quantity, equals(1));
      expect(garment.rate, equals(2000.0));
    });

    test('Garment should fallback gracefully for invalid type data', () {
      // Test with invalid type data
      final invalidJson = {
        'id': 'test_garment_4',
        'order_id': 'test_order_4',
        'type': 'invalid_type_that_does_not_exist',
        'quantity': 1,
        'rate': 0.0,
      };

      final garment = Garment.fromJson(invalidJson);
      expect(garment.typeId, equals('other')); // Should fallback to 'other'
      expect(garment.type.displayName, equals('Other'));
      expect(garment.quantity, equals(1));
    });

    test('Order with garments should serialize and deserialize correctly', () {
      final garments = [
        Garment(
          id: 'garment_1',
          orderId: 'order_1',
          typeId: 'sherwani',
          quantity: 2,
          rate: 1500.0,
        ),
        Garment(
          id: 'garment_2', 
          orderId: 'order_1',
          typeId: 'waistcoat',
          quantity: 1,
          rate: 800.0,
        ),
      ];

      final order = Order(
        id: 'order_1',
        orderNumber: 'ORD-001',
        customerName: 'Test Customer',
        phone: '1234567890',
        orderReceivedAt: DateTime.now(),
        deliveryDate: DateTime.now().add(Duration(days: 7)),
        garments: garments,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      // Test serialization
      final orderJson = order.toJson();
      expect(orderJson['garments'], hasLength(2));
      expect(orderJson['garments'][0]['type_id'], equals('sherwani'));
      expect(orderJson['garments'][1]['type_id'], equals('waistcoat'));

      // Test deserialization
      final deserializedOrder = Order.fromJson(orderJson);
      expect(deserializedOrder.garments, hasLength(2));
      expect(deserializedOrder.garments[0].typeId, equals('sherwani'));
      expect(deserializedOrder.garments[1].typeId, equals('waistcoat'));
      expect(deserializedOrder.garments[0].type.displayName, equals('Sherwani'));
      expect(deserializedOrder.garments[1].type.displayName, equals('Waistcoat'));
    });

    test('GarmentType.fromId should work correctly for all built-in types', () {
      final builtInTypes = ['sherwani', 'waistcoat', 'pant_coat', 'casual_coat', 
                           'prince_coat', 'gown_coat', 'long_gown', 'kurta_trouser'];
      
      for (final typeId in builtInTypes) {
        final type = GarmentType.fromId(typeId);
        expect(type.id, equals(typeId));
        expect(type.isBuiltIn, isTrue);
        expect(type.isActive, isTrue);
      }
    });

    test('GarmentType.fromId should fallback to other for invalid IDs', () {
      final invalidType = GarmentType.fromId('invalid_type_id');
      expect(invalidType.id, equals('other'));
      expect(invalidType.name, equals('other'));
      expect(invalidType.displayName, equals('Other'));
    });
  });
}