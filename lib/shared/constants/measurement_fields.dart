/// Measurement field constants for order-level measurements
/// 
/// These fields are used consistently across the app for order measurements.
/// Fields are grouped into Shirt and Pant/Trouser categories for UI organization.
library;

/// Shirt measurement fields (upper body garments)
const List<String> shirtMeasurementFields = [
  'Sherwani Length',
  'Coat Length', 
  'Waistcoat Length',
  'Kurta Length',
  'Shoulder',
  'Arm',
  'Chest',
  'Belly',
  'Hip',
  'Crossback',
  'Neck',
];

/// Pant/Trouser measurement fields (lower body garments)
const List<String> pantMeasurementFields = [
  'Length',
  'Waist',
  'Thigh',
  'Knee',
  'Lower leg',
  'Bottom',
  'Turban',
  'Shoe',
];

/// All measurement fields combined
const List<String> allMeasurementFields = [
  ...shirtMeasurementFields,
  ...pantMeasurementFields,
];

/// Measurement field labels for display
const Map<String, String> measurementLabels = {
  // Shirt fields
  'Sherwani Length': 'Sherwani Length',
  'Coat Length': 'Coat Length',
  'Waistcoat Length': 'Waistcoat Length', 
  'Kurta Length': 'Kurta Length',
  'Shoulder': 'Shoulder',
  'Arm': 'Arm',
  'Chest': 'Chest',
  'Belly': 'Belly',
  'Hip': 'Hip',
  'Crossback': 'Crossback',
  'Neck': 'Neck',
  
  // Pant fields
  'Length': 'Length',
  'Waist': 'Waist',
  'Thigh': 'Thigh',
  'Knee': 'Knee',
  'Lower leg': 'Lower leg',
  'Bottom': 'Bottom',
  'Turban': 'Turban',
  'Shoe': 'Shoe',
};
