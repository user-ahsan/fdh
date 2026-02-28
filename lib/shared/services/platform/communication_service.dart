import 'package:url_launcher/url_launcher.dart';
import '../../validation/validation_service.dart';

class CommunicationService {
  static Future<bool> makePhoneCall(String phone) async {
    final formattedPhone = ValidationService.formatPhoneNumberForDisplay(phone);
    final Uri phoneUri = Uri(scheme: 'tel', path: formattedPhone);
    
    if (await canLaunchUrl(phoneUri)) {
      return await launchUrl(phoneUri);
    }
    return false;
  }

  static Future<bool> openWhatsApp(String phone) async {
    final phoneNumber = phone.replaceAll(RegExp(r'\D'), '');

    final whatsappUri = Uri.parse('whatsapp://send?phone=$phoneNumber');
    final whatsappBusinessUri = Uri.parse(
      'whatsapp://send?phone=$phoneNumber&type=phone_number&app_absent=0',
    );
    final webWhatsappUri = Uri.parse('https://wa.me/$phoneNumber');

    if (await canLaunchUrl(whatsappUri)) {
      return await launchUrl(whatsappUri, mode: LaunchMode.externalApplication);
    }

    if (await canLaunchUrl(whatsappBusinessUri)) {
      return await launchUrl(
        whatsappBusinessUri,
        mode: LaunchMode.externalApplication,
      );
    }

    return await launchUrl(webWhatsappUri, mode: LaunchMode.platformDefault);
  }
}
