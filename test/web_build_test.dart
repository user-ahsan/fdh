import 'dart:io';

import 'package:fdh/shared/widgets/logo_file_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Web build, logo file helper', () {
    test('a missing logo file does not exist', () {
      expect(localLogoFileExists('/definitely/not/a/logo.svg'), isFalse);
    });

    testWidgets('a missing logo file renders the placeholder', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => buildLocalLogoImage(
              logoPath: '/definitely/not/a/logo.svg',
              isSvg: true,
              width: 96,
              height: 96,
              fit: BoxFit.contain,
              placeholderBuilder: (_) => const Text('default logo'),
            ),
          ),
        ),
      );
      expect(find.text('default logo'), findsOneWidget);
    });
  });

  group('Web build, self hosted CanvasKit', () {
    test('custom bootstrap uses the local canvaskit folder, not a CDN', () {
      final bootstrap = File('web/flutter_bootstrap.js').readAsStringSync();
      expect(bootstrap, contains('canvasKitBaseUrl'));
      expect(bootstrap, contains('canvaskit/'));
      expect(bootstrap, isNot(contains('gstatic')));
    });

    test('the logo widget never imports dart:io, so it compiles for web', () {
      final source = File(
        'lib/shared/widgets/app_logo_widget.dart',
      ).readAsStringSync();
      expect(source, isNot(contains("import 'dart:io'")));
      expect(source, contains('logo_file_image.dart'));
    });

    test('the database connection is behind a conditional import', () {
      final source = File(
        'lib/features/orders/data/db/open_connection.dart',
      ).readAsStringSync();
      expect(source, contains('open_connection_web.dart'));
      expect(
        File(
          'lib/features/orders/data/db/open_connection_web.dart',
        ).readAsStringSync(),
        contains('WebDatabase'),
      );
    });

    test('web index.html loads local sql-wasm.js and sql-wasm.wasm exists', () {
      final indexHtml = File('web/index.html').readAsStringSync();
      expect(indexHtml, contains('sql-wasm.js'));
      expect(File('web/sql-wasm.js').existsSync(), isTrue);
      expect(File('web/sql-wasm.wasm').existsSync(), isTrue);
    });
  });
}
