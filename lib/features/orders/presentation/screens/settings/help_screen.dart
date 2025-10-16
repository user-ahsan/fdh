import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class HelpScreen extends StatelessWidget {
  const HelpScreen({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Help & Support')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Quick Help Section
          _buildSectionHeader('Quick Help'),
          Card(
            child: Column(
              children: [
                _buildHelpTile(
                  'Getting Started',
                  'Learn how to create your first order',
                  Icons.play_circle_outline,
                  () => _showGettingStartedDialog(context),
                ),
                _buildHelpTile(
                  'Adding Garments',
                  'How to add and manage garment types',
                  Icons.checkroom,
                  () => _showGarmentsHelpDialog(context),
                ),
                _buildHelpTile(
                  'Syncing Data',
                  'Understanding data synchronization',
                  Icons.sync,
                  () => _showSyncHelpDialog(context),
                ),
                _buildHelpTile(
                  'Taking Photos',
                  'How to attach photos to orders',
                  Icons.camera_alt,
                  () => _showPhotosHelpDialog(context),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // FAQ Section
          _buildSectionHeader('Frequently Asked Questions'),
          Card(
            child: Column(
              children: [
                _buildFAQItem(
                  'How do I create a new order?',
                  'Tap the + button on the home screen, fill in customer details, add garments, and save.',
                ),
                _buildFAQItem(
                  'Can I edit an order after saving?',
                  'Yes, tap on any order to view details and make changes.',
                ),
                _buildFAQItem(
                  'How does data syncing work?',
                  'Your data automatically syncs with the cloud when connected to the internet.',
                ),
                _buildFAQItem(
                  'Can I use the app offline?',
                  'Yes, you can create and edit orders offline. Changes will sync when you\'re back online.',
                ),
                _buildFAQItem(
                  'How do I backup my data?',
                  'Go to Settings > Export/Import Data to backup your orders.',
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // Contact Support Section
          _buildSectionHeader('Contact Support'),
          Card(
            child: Column(
              children: [
                _buildContactTile(
                  'Email Support',
                  'support@dulhahouse.com',
                  Icons.email,
                  () => _launchEmail('support@dulhahouse.com'),
                ),
                _buildContactTile(
                  'Phone Support',
                  '+1 (555) 123-4567',
                  Icons.phone,
                  () => _launchPhone('+15551234567'),
                ),
                _buildContactTile(
                  'Live Chat',
                  'Available 9 AM - 6 PM EST',
                  Icons.chat,
                  () => _showLiveChatDialog(context),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // App Information
          _buildSectionHeader('App Information'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.info),
                  title: const Text('Version'),
                  subtitle: const Text('1.0.0'),
                ),
                ListTile(
                  leading: const Icon(Icons.update),
                  title: const Text('Last Updated'),
                  subtitle: const Text('January 2024'),
                ),
                ListTile(
                  leading: const Icon(Icons.privacy_tip),
                  title: const Text('Privacy Policy'),
                  subtitle: const Text('View our privacy policy'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _showPrivacyPolicyDialog(context),
                ),
                ListTile(
                  leading: const Icon(Icons.description),
                  title: const Text('Terms of Service'),
                  subtitle: const Text('View terms and conditions'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _showTermsOfServiceDialog(context),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 16, 0, 8),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.bold,
          color: Colors.blue,
        ),
      ),
    );
  }

  Widget _buildHelpTile(
    String title,
    String subtitle,
    IconData icon,
    VoidCallback onTap,
  ) {
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }

  Widget _buildFAQItem(String question, String answer) {
    return ExpansionTile(
      title: Text(question),
      children: [
        Padding(padding: const EdgeInsets.all(16), child: Text(answer)),
      ],
    );
  }

  Widget _buildContactTile(
    String title,
    String subtitle,
    IconData icon,
    VoidCallback onTap,
  ) {
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }

  Future<void> _showGettingStartedDialog(BuildContext context) async {
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Getting Started'),
        content: const SingleChildScrollView(
          child: Text(
            '1. Tap the + button to create a new order\n'
            '2. Fill in customer details (name, phone, address)\n'
            '3. Set delivery date\n'
            '4. Add garments and order measurements\n'
            '5. Take photos if needed\n'
            '6. Save the order\n\n'
            'Your order will automatically sync to the cloud when connected to the internet.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  Future<void> _showGarmentsHelpDialog(BuildContext context) async {
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Adding Garments'),
        content: const SingleChildScrollView(
          child: Text(
            '1. In the order form, tap "Add Garment"\n'
            '2. Select a garment type (Sherwani, Shirt, etc.)\n'
            '3. Enter measurements for each field\n'
            '4. Add quantity if more than 1\n'
            '5. Add notes if needed\n'
            '6. Tap "Add" to include the garment\n\n'
            'You can add multiple garments to each order.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  Future<void> _showSyncHelpDialog(BuildContext context) async {
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Data Synchronization'),
        content: const SingleChildScrollView(
          child: Text(
            'Your data automatically syncs with the cloud:\n\n'
            '• When you create or edit orders\n'
            '• When you open the app\n'
            '• Every 15 minutes in the background\n\n'
            'You can also manually sync by going to Settings > Manual Sync.\n\n'
            'All your data is safely stored in the cloud and accessible from any device.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  Future<void> _showPhotosHelpDialog(BuildContext context) async {
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Taking Photos'),
        content: const SingleChildScrollView(
          child: Text(
            'You can attach photos to orders:\n\n'
            '1. In the order form, scroll to Attachments\n'
            '2. Tap the camera icon to take a new photo\n'
            '3. Or tap the gallery icon to select existing photos\n'
            '4. Photos are automatically attached to the order\n\n'
            'Photos help you remember details and provide references for your work.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  Future<void> _showLiveChatDialog(BuildContext context) async {
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Live Chat'),
        content: const Text(
          'Live chat is available Monday-Friday, 9 AM - 6 PM EST.\n\n'
          'Our support team will respond within 1 hour during business hours.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              // In a real app, this would open a chat interface
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Live chat feature coming soon')),
              );
            },
            child: const Text('Start Chat'),
          ),
        ],
      ),
    );
  }

  Future<void> _showPrivacyPolicyDialog(BuildContext context) async {
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Privacy Policy'),
        content: const SingleChildScrollView(
          child: Text(
            'DulhaHouse Order Management respects your privacy.\n\n'
            'We collect and store:\n'
            '• Order information you create\n'
            '• Customer contact details\n'
            '• Photos you attach to orders\n\n'
            'We do not share your data with third parties.\n'
            'All data is encrypted and securely stored.\n\n'
            'For the complete privacy policy, visit our website.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _showTermsOfServiceDialog(BuildContext context) async {
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Terms of Service'),
        content: const SingleChildScrollView(
          child: Text(
            'By using DulhaHouse Order Management, you agree to:\n\n'
            '• Use the app for legitimate business purposes\n'
            '• Keep your account information accurate\n'
            '• Not share your account with others\n'
            '• Respect customer privacy\n\n'
            'We reserve the right to suspend accounts that violate these terms.\n\n'
            'For the complete terms of service, visit our website.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _launchEmail(String email) async {
    final Uri emailUri = Uri(
      scheme: 'mailto',
      path: email,
      query: 'subject=DulhaHouse Support Request',
    );

    if (await canLaunchUrl(emailUri)) {
      await launchUrl(emailUri);
    }
  }

  Future<void> _launchPhone(String phone) async {
    final Uri phoneUri = Uri(scheme: 'tel', path: phone);

    if (await canLaunchUrl(phoneUri)) {
      await launchUrl(phoneUri);
    }
  }
}
