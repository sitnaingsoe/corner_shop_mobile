/// Information about a backup file stored on this device.
class BackupFileInfo {
  const BackupFileInfo({
    required this.path,
    required this.fileName,
    required this.sizeBytes,
    required this.createdAt,
  });

  final String path;
  final String fileName;
  final int sizeBytes;
  final DateTime createdAt;
}

/// Result of creating an encrypted backup.
class BackupCreateResult {
  const BackupCreateResult({
    required this.filePath,
    required this.backupText,
    required this.createdAt,
    required this.saleCount,
    required this.productCount,
    required this.stockMovementCount,
  });

  final String filePath;
  final String backupText;
  final DateTime createdAt;
  final int saleCount;
  final int productCount;
  final int stockMovementCount;
}

/// Result of restoring an encrypted backup.
class BackupRestoreResult {
  const BackupRestoreResult({
    required this.saleCount,
    required this.productCount,
    required this.stockMovementCount,
  });

  final int saleCount;
  final int productCount;
  final int stockMovementCount;
}
