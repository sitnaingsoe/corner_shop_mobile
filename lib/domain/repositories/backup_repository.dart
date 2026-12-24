import '../entities/backup_entities.dart';
import '../entities/shop_entities.dart';

/// Encrypted local backup/restore for POS sales and stock data.
abstract class BackupRepository {
  Future<BackupCreateResult> createEncryptedBackup({required String password});

  Future<List<BackupFileInfo>> listBackupFiles();

  Future<String> readBackupText(String filePath);

  /// [approver] must be a Manager or Owner. Cashiers cannot restore without
  /// that approval.
  ///
  /// [confirmLegacyOwner] must be true to restore an old backup that has no
  /// tenant id after its shop name matched the current account's shop name.
  Future<BackupRestoreResult> restoreFromText({
    required String password,
    required String backupText,
    required StaffMember approver,
    bool confirmLegacyOwner = false,
  });
}
