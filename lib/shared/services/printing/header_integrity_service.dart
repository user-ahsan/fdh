import 'dart:io';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import '../core/error_handling_service.dart';
import '../core/performance_logger.dart';

class HeaderIntegrityService {
  static const String _backupSubdir = 'pdf_header_backup';
  static const String _hashSuffix = '.sha256';

  static Future<bool> validateHeaderIntegrity(String headerPath) async {
    print('[HeaderIntegrity] Validating header: $headerPath');
    PerformanceLogger.startTiming('HeaderIntegrity.validate');

    try {
      final file = File(headerPath);

      if (!await file.exists()) {
        print('[HeaderIntegrity] FAILED: File does not exist');
        PerformanceLogger.endTiming(
          'HeaderIntegrity.validate',
          context: 'not_found',
        );
        return false;
      }

      final stat = await file.stat();
      if (stat.size == 0) {
        print('[HeaderIntegrity] FAILED: File is empty');
        PerformanceLogger.endTiming(
          'HeaderIntegrity.validate',
          context: 'empty',
        );
        return false;
      }

      print(
        '[HeaderIntegrity] File exists, size: ${(stat.size / 1024).toStringAsFixed(2)} KB',
      );

      final hashFilePath = '$headerPath$_hashSuffix';
      final hashFile = File(hashFilePath);

      if (await hashFile.exists()) {
        print('[HeaderIntegrity] Hash file found, verifying integrity');

        final storedHash = await hashFile.readAsString();
        final currentHash = await _calculateFileHash(headerPath);

        if (storedHash != currentHash) {
          print('[HeaderIntegrity] FAILED: Hash mismatch');
          print('[HeaderIntegrity] Stored: $storedHash');
          print('[HeaderIntegrity] Current: $currentHash');

          PerformanceLogger.endTiming(
            'HeaderIntegrity.validate',
            context: 'corrupted',
          );

          ErrorHandlingService.handleError(
            'Header file corrupted (hash mismatch)',
            type: ErrorType.validation,
            context: 'HeaderIntegrityService.validateHeaderIntegrity',
          );

          return false;
        }

        print('[HeaderIntegrity] Hash verification PASSED');
      } else {
        print(
          '[HeaderIntegrity] No hash file, creating one for future validation',
        );
        await _createHashFile(headerPath);
      }

      PerformanceLogger.endTiming(
        'HeaderIntegrity.validate',
        context: 'success',
      );
      return true;
    } catch (e, stackTrace) {
      print('[HeaderIntegrity] Validation error: $e');

      PerformanceLogger.endTiming('HeaderIntegrity.validate', context: 'error');

      ErrorHandlingService.handleError(
        'Header integrity validation failed: $e',
        exception: e is Exception ? e : Exception(e.toString()),
        stackTrace: stackTrace,
        type: ErrorType.validation,
        context: 'HeaderIntegrityService.validateHeaderIntegrity',
      );

      return false;
    }
  }

  static Future<void> createBackup(String headerPath) async {
    print('[HeaderIntegrity] Creating backup for: $headerPath');
    PerformanceLogger.startTiming('HeaderIntegrity.backup');

    try {
      final sourceFile = File(headerPath);

      if (!await sourceFile.exists()) {
        print('[HeaderIntegrity] Backup skipped: Source file does not exist');
        return;
      }

      final backupDir = await _getBackupDirectory();
      if (!await backupDir.exists()) {
        await backupDir.create(recursive: true);
        print('[HeaderIntegrity] Created backup directory: ${backupDir.path}');
      }

      final fileName = path.basename(headerPath);
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final backupPath = path.join(backupDir.path, '${timestamp}_$fileName');

      await sourceFile.copy(backupPath);
      print('[HeaderIntegrity] Backup created: $backupPath');

      await _createHashFile(backupPath);
      print('[HeaderIntegrity] Backup hash created');

      await _cleanOldBackups(backupDir, fileName);

      PerformanceLogger.endTiming('HeaderIntegrity.backup', context: 'success');

      ErrorHandlingService.logUserAction(
        'Header backup created',
        context: 'HeaderIntegrityService',
        metadata: {'backup_path': backupPath},
      );
    } catch (e, stackTrace) {
      print('[HeaderIntegrity] Backup failed: $e');

      PerformanceLogger.endTiming('HeaderIntegrity.backup', context: 'error');

      ErrorHandlingService.handleError(
        'Failed to create header backup: $e',
        exception: e is Exception ? e : Exception(e.toString()),
        stackTrace: stackTrace,
        type: ErrorType.file,
        context: 'HeaderIntegrityService.createBackup',
      );
    }
  }

  static Future<String?> restoreFromBackup() async {
    print('[HeaderIntegrity] Attempting to restore from backup');
    PerformanceLogger.startTiming('HeaderIntegrity.restore');

    try {
      final backupDir = await _getBackupDirectory();

      if (!await backupDir.exists()) {
        print('[HeaderIntegrity] No backup directory found');
        PerformanceLogger.endTiming(
          'HeaderIntegrity.restore',
          context: 'no_backups',
        );
        return null;
      }

      final files = await backupDir
          .list()
          .where(
            (entity) => entity is File && !entity.path.endsWith(_hashSuffix),
          )
          .cast<File>()
          .toList();

      if (files.isEmpty) {
        print('[HeaderIntegrity] No backup files found');
        PerformanceLogger.endTiming(
          'HeaderIntegrity.restore',
          context: 'no_backups',
        );
        return null;
      }

      files.sort((a, b) {
        final aStat = a.statSync();
        final bStat = b.statSync();
        return bStat.modified.compareTo(aStat.modified);
      });

      print(
        '[HeaderIntegrity] Found ${files.length} backup(s), trying most recent',
      );

      for (final backupFile in files) {
        print(
          '[HeaderIntegrity] Checking backup: ${path.basename(backupFile.path)}',
        );

        if (await validateHeaderIntegrity(backupFile.path)) {
          print('[HeaderIntegrity] Valid backup found, restoring');

          final appDir = await getApplicationDocumentsDirectory();
          final originalName = path
              .basename(backupFile.path)
              .replaceFirst(RegExp(r'^\d+_'), '');
          final restorePath = path.join(appDir.path, originalName);

          await backupFile.copy(restorePath);
          await _createHashFile(restorePath);

          print('[HeaderIntegrity] Restored to: $restorePath');

          PerformanceLogger.endTiming(
            'HeaderIntegrity.restore',
            context: 'success',
          );

          ErrorHandlingService.logUserAction(
            'Header restored from backup',
            context: 'HeaderIntegrityService',
            metadata: {'restored_path': restorePath},
          );

          return restorePath;
        }
      }

      print('[HeaderIntegrity] No valid backups found');
      PerformanceLogger.endTiming(
        'HeaderIntegrity.restore',
        context: 'no_valid_backups',
      );
      return null;
    } catch (e, stackTrace) {
      print('[HeaderIntegrity] Restore failed: $e');

      PerformanceLogger.endTiming('HeaderIntegrity.restore', context: 'error');

      ErrorHandlingService.handleError(
        'Failed to restore from backup: $e',
        exception: e is Exception ? e : Exception(e.toString()),
        stackTrace: stackTrace,
        type: ErrorType.file,
        context: 'HeaderIntegrityService.restoreFromBackup',
      );

      return null;
    }
  }

  static Future<void> scheduledIntegrityCheck() async {
    print('[HeaderIntegrity] Running scheduled integrity check');
    PerformanceLogger.startTiming('HeaderIntegrity.scheduledCheck');

    try {
      final appDir = await getApplicationDocumentsDirectory();
      final headerFiles = await appDir
          .list()
          .where(
            (entity) =>
                entity is File &&
                path.basename(entity.path).startsWith('header_') &&
                (entity.path.endsWith('.pdf') ||
                    entity.path.endsWith('.png') ||
                    entity.path.endsWith('.jpg') ||
                    entity.path.endsWith('.jpeg') ||
                    entity.path.endsWith('.svg')),
          )
          .cast<File>()
          .toList();

      print(
        '[HeaderIntegrity] Found ${headerFiles.length} header file(s) to check',
      );

      int corruptedCount = 0;
      int validCount = 0;

      for (final headerFile in headerFiles) {
        final isValid = await validateHeaderIntegrity(headerFile.path);
        if (isValid) {
          validCount++;
        } else {
          corruptedCount++;
          print(
            '[HeaderIntegrity] Corrupted file detected: ${path.basename(headerFile.path)}',
          );

          final restored = await restoreFromBackup();
          if (restored != null) {
            print('[HeaderIntegrity] Successfully restored corrupted file');
          }
        }
      }

      print(
        '[HeaderIntegrity] Check completed: $validCount valid, $corruptedCount corrupted',
      );

      PerformanceLogger.endTiming(
        'HeaderIntegrity.scheduledCheck',
        context: 'completed',
      );

      ErrorHandlingService.logUserAction(
        'Scheduled header integrity check',
        context: 'HeaderIntegrityService',
        metadata: {
          'valid_count': validCount,
          'corrupted_count': corruptedCount,
        },
      );
    } catch (e, stackTrace) {
      print('[HeaderIntegrity] Scheduled check failed: $e');

      PerformanceLogger.endTiming(
        'HeaderIntegrity.scheduledCheck',
        context: 'error',
      );

      ErrorHandlingService.handleError(
        'Scheduled integrity check failed: $e',
        exception: e is Exception ? e : Exception(e.toString()),
        stackTrace: stackTrace,
        type: ErrorType.validation,
        context: 'HeaderIntegrityService.scheduledIntegrityCheck',
      );
    }
  }

  static Future<String> _calculateFileHash(String filePath) async {
    final bytes = await File(filePath).readAsBytes();
    final digest = sha256.convert(bytes);
    return digest.toString();
  }

  static Future<void> _createHashFile(String filePath) async {
    final hash = await _calculateFileHash(filePath);
    final hashFilePath = '$filePath$_hashSuffix';
    await File(hashFilePath).writeAsString(hash);
  }

  static Future<Directory> _getBackupDirectory() async {
    final appDir = await getApplicationDocumentsDirectory();
    return Directory(path.join(appDir.path, _backupSubdir));
  }

  static Future<void> _cleanOldBackups(
    Directory backupDir,
    String baseName,
  ) async {
    try {
      final backupFiles = await backupDir
          .list()
          .where(
            (entity) =>
                entity is File &&
                path.basename(entity.path).contains(baseName) &&
                !entity.path.endsWith(_hashSuffix),
          )
          .cast<File>()
          .toList();

      if (backupFiles.length <= 3) {
        return;
      }

      backupFiles.sort((a, b) {
        final aStat = a.statSync();
        final bStat = b.statSync();
        return bStat.modified.compareTo(aStat.modified);
      });

      final toDelete = backupFiles.sublist(3);

      for (final file in toDelete) {
        print(
          '[HeaderIntegrity] Removing old backup: ${path.basename(file.path)}',
        );
        await file.delete();

        final hashFile = File('${file.path}$_hashSuffix');
        if (await hashFile.exists()) {
          await hashFile.delete();
        }
      }

      print('[HeaderIntegrity] Cleaned ${toDelete.length} old backup(s)');
    } catch (e) {
      print('[HeaderIntegrity] Backup cleanup warning: $e');
    }
  }
}
