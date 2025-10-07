import 'dart:typed_data';
import '../../../../shared/models/order_detail.dart';

/// Abstract interface for printing functionality
/// Provides a clean abstraction for PDF generation and printing
abstract class PrinterInterface {
  /// Generate a customer receipt PDF for the given order
  /// Returns PDF bytes that can be printed or saved
  Future<Uint8List> generateCustomerPdf(OrderDetail order);

  /// Generate a tailor job sheet PDF for the given order
  /// Returns PDF bytes that can be printed or saved
  Future<Uint8List> generateTailorPdf(OrderDetail order);

  /// Open the native print dialog with the provided PDF bytes
  /// This will show the system print dialog for the user to select printer and options
  Future<void> printPdf(Uint8List pdfBytes);

  /// Save PDF bytes to a local file
  /// Returns the local file path where the PDF was saved
  Future<String> savePdfToFile(Uint8List pdfBytes, String filename);
}
