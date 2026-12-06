// English / Urdu switch button for app bars.
//
// Tapping it toggles between English and Urdu. It changes text only,
// never the order of elements on the screen. Urdu text renders in the
// bundled Noto Nastaliq Urdu font.
library;

import 'package:flutter/material.dart';

import '../services/core/app_language.dart';

class LanguageSwitchButton extends StatelessWidget {
  const LanguageSwitchButton({super.key});

  @override
  Widget build(BuildContext context) {
    final service = LanguageService.instance;
    return ValueListenableBuilder<AppLanguage>(
      valueListenable: service.languageNotifier,
      builder: (context, language, _) => IconButton(
        key: const ValueKey<String>('language_switch_button'),
        icon: const Icon(Icons.language, size: 28),
        tooltip: language == AppLanguage.urdu ? 'English' : 'اردو',
        onPressed: () {
          service.setLanguage(
            language == AppLanguage.urdu
                ? AppLanguage.english
                : AppLanguage.urdu,
          );
        },
      ),
    );
  }
}
