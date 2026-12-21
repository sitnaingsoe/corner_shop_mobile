import '../entities/backup_entities.dart';

/// Encrypted local backup/restore for POS sales and stock data.
abstract class BackupRepository {
  Future<BackupCreateResult> createEncryptedBackup({required String password});

  Future<List<BackupFileInfo>> listBackupFiles();

  Future<String> readBackupText(String filePath);

  /// [confirmLegacyOwner] must be true to restore an old backup that has no
  /// tenant id after its shop name matched the current account's shop name.
  Future<BackupRestoreResult> restoreFromText({
    required String password,
    required String backupText,
    bool confirmLegacyOwner = false,
  });
}
