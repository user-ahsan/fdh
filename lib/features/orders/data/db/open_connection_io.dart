import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

QueryExecutor openConnectionImpl() {
  return LazyDatabase(() async {
    try {
      final dbFolder = await getApplicationDocumentsDirectory();
      final file = File(p.join(dbFolder.path, 'fdh_database.db'));

      if (!await dbFolder.exists()) {
        await dbFolder.create(recursive: true);
      }

      return NativeDatabase.createInBackground(
        file,
        setup: (database) {
          // Configure SQLite for better concurrency
          // WAL mode allows multiple readers and one writer simultaneously
          database.execute('PRAGMA journal_mode=WAL;');

          // Wait up to 5 seconds if database is locked
          database.execute('PRAGMA busy_timeout=5000;');

          // 64MB cache for better performance
          database.execute('PRAGMA cache_size=-64000;');

          // Optimize for concurrent access
          database.execute('PRAGMA synchronous=NORMAL;');

          // Enable foreign keys
          database.execute('PRAGMA foreign_keys=ON;');

          // Increase page size for better performance (must be set before any tables)
          database.execute('PRAGMA page_size=4096;');

          // Enable memory-mapped I/O for faster reads
          database.execute('PRAGMA mmap_size=268435456;'); // 256MB
        },
      );
    } catch (_) {
      return NativeDatabase.memory();
    }
  });
}
