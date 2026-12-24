import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../domain/entities/backup_entities.dart';
import '../../domain/entities/shop_entities.dart';
import '../../domain/errors/pos_failure.dart';
import '../../domain/repositories/backup_repository.dart';
import '../local/app_database.dart';
import '../local/backup_cipher.dart';

/// Creates and restores encrypted local backups of POS tables
/// (sales, stock, products, shifts, credit, purchases, audit logs).
/// Restore replaces POS data only; auth/license settings are not touched.
class BackupRepositoryImpl implements BackupRepository {
  BackupRepositoryImpl({
    required AppDatabase database,
    String? tenantId,
    String? shopName,
  }) : _db = database,
       _tenantId = (tenantId == null || tenantId.trim().isEmpty)
           ? null
           : tenantId.trim(),
       _shopName = (shopName == null || shopName.trim().isEmpty)
           ? null
           : shopName.trim();

  final AppDatabase _db;

  /// Shop account that owns the current local database.
  final String? _tenantId;

  /// Shop name of the signed-in account. Used to verify old backups that have
  /// no tenant id before they are restored.
  final String? _shopName;

  static const _backupFormat = 'corner-shop-backup';
  static const _backupVersion = 1;
  static const _fileExtension = '.csbackup';
  static const _requiredTables = ['sales', 'products', 'stock_movements'];

  Future<List<String>> _userTables() async {
    final rows = await _db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type = 'table' "
          "AND name NOT LIKE 'sqlite_%' ORDER BY name",
        )
        .get();
    return rows.map((r) => r.read<String>('name')).toList();
  }

  Future<Directory> _backupsDir() async {
    final dir = await getApplicationDocumentsDirectory();
    return Directory(p.join(dir.path, 'backups'));
  }

  @override
  Future<BackupCreateResult> createEncryptedBackup({
    required String password,
  }) async {
    final tables = <String, List<Map<String, dynamic>>>{};
    for (final table in await _userTables()) {
      final rows = await _db.customSelect('SELECT * FROM "$table"').get();
      tables[table] = rows
          .map((r) => Map<String, dynamic>.from(r.data))
          .toList();
    }

    final now = DateTime.now();
    final payload = jsonEncode({
      'format': _backupFormat,
      'version': _backupVersion,
      'createdAt': now.toIso8601String(),
      if (_tenantId != null) 'tenantId': _tenantId,
      'tables': tables,
    });
    final backupText = BackupCipher.encrypt(payload, password);

    final backupsDir = await _backupsDir();
    if (!await backupsDir.exists()) {
      await backupsDir.create(recursive: true);
    }
    final stamp = now
        .toUtc()
        .toIso8601String()
        .replaceAll(RegExp(r'[^0-9T]'), '')
        .replaceFirst('T', '_');
    final tenantPart = _tenantId == null
        ? ''
        : '${_fileTenantPart(_tenantId)}_';
    final file = File(
      p.join(
        backupsDir.path,
        'corner_shop_backup_$tenantPart$stamp$_fileExtension',
      ),
    );
    await file.writeAsString(backupText, flush: true);

    return BackupCreateResult(
      filePath: file.path,
      backupText: backupText,
      createdAt: now,
      saleCount: tables['sales']?.length ?? 0,
      productCount: tables['products']?.length ?? 0,
      stockMovementCount: tables['stock_movements']?.length ?? 0,
    );
  }

  @override
  Future<List<BackupFileInfo>> listBackupFiles() async {
    try {
      final dir = await _backupsDir();
      if (!await dir.exists()) return const [];
      final result = <BackupFileInfo>[];
      final tenantPrefix = _tenantId == null
          ? null
          : 'corner_shop_backup_${_fileTenantPart(_tenantId)}_';
      await for (final entity in dir.list()) {
        if (entity is! File || !entity.path.endsWith(_fileExtension)) continue;
        final name = p.basename(entity.path);
        if (tenantPrefix != null) {
          final belongsToTenant = name.startsWith(tenantPrefix);
          // Older backups have no tenant part in the file name.
          final isLegacy = name.startsWith('corner_shop_backup_20');
          if (!belongsToTenant && !isLegacy) continue;
        }
        final stat = await entity.stat();
        result.add(
          BackupFileInfo(
            path: entity.path,
            fileName: p.basename(entity.path),
            sizeBytes: stat.size,
            createdAt: stat.modified,
          ),
        );
      }
      result.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return result;
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<String> readBackupText(String filePath) {
    return File(filePath).readAsString();
  }

  @override
  Future<BackupRestoreResult> restoreFromText({
    required String password,
    required String backupText,
    required StaffMember approver,
    bool confirmLegacyOwner = false,
  }) async {
    if (!approver.role.isManagerOrOwner) {
      throw const PosException(
        'Backup ပြန်ထည့်ခြင်းအတွက် Manager သို့မဟုတ် Owner ခွင့်ပြုချက် လိုအပ်ပါသည်။',
        code: 'RESTORE_APPROVAL_REQUIRED',
      );
    }
    final plainJson = BackupCipher.decrypt(backupText.trim(), password);
    final dynamic decoded;
    try {
      decoded = jsonDecode(plainJson);
    } catch (_) {
      throw const PosException('Backup ဖိုင်ပုံစံ မမှန်ပါ။');
    }
    if (decoded is! Map<String, dynamic> ||
        decoded['format'] != _backupFormat) {
      throw const PosException('Backup ဖိုင်ပုံစံ မမှန်ပါ။');
    }
    final rawTables = decoded['tables'];
    if (rawTables is! Map<String, dynamic>) {
      throw const PosException('Backup ဖိုင်တွင် ဒေတာမပါပါ။');
    }
    for (final required in _requiredTables) {
      if (!rawTables.containsKey(required)) {
        throw PosException('Backup ဖိုင်တွင် $required ဒေတာ မပါပါ။');
      }
    }
    final backupTenantId = (decoded['tenantId'] as String?)?.trim();
    final hasTenantId = backupTenantId != null && backupTenantId.isNotEmpty;
    if (hasTenantId) {
      if (_tenantId == null || backupTenantId != _tenantId) {
        throw const PosException(
          'ဤ Backup သည် အခြားအကောင့်၏ ဒေတာဖြစ်သဖြင့် ဤအကောင့်တွင် ပြန်၍မထည့်နိုင်ပါ။',
        );
      }
    } else {
      // Old backup without tenant id: verify shop name saved in its rows.
      if (!_matchesCurrentShop(_shopNamesFromTables(rawTables))) {
        throw const PosException(
          'ဤ Backup သည် မည်သည့်အကောင့်ပိုင်ဖြစ်ကြောင်း အတည်ပြုနိုင်ခြင်း မရှိသဖြင့် ပြန်၍မထည့်နိုင်ပါ။',
          code: 'LEGACY_BACKUP_UNVERIFIED',
        );
      }
      if (!confirmLegacyOwner) {
        throw const PosException(
          'ဤ Backup တွင် အကောင့်အမှတ်အသား မပါပါ။ ဤအကောင့်ပိုင်ဒေတာဖြစ်ကြောင်း အတည်ပြုပြီးမှ Restore လုပ်ပါ။',
          code: 'LEGACY_BACKUP_CONFIRM_REQUIRED',
        );
      }
    }

    final existingTables = (await _userTables()).toSet();
    await _db.transaction(() async {
      for (final entry in rawTables.entries) {
        final table = entry.key;
        if (!existingTables.contains(table)) continue;
        final rows = entry.value;
        if (rows is! List) continue;
        await _db.customStatement('DELETE FROM "$table"');
        for (final rawRow in rows) {
          if (rawRow is! Map<String, dynamic>) continue;
          final columns = rawRow.keys.toList();
          if (columns.isEmpty) continue;
          final columnSql = columns
              .map((c) => '"${c.replaceAll('"', '""')}"')
              .join(', ');
          final placeholders = List.filled(columns.length, '?').join(', ');
          await _db.customStatement(
            'INSERT OR REPLACE INTO "$table" ($columnSql) VALUES ($placeholders)',
            columns.map((c) => rawRow[c]).toList(),
          );
        }
      }
    });

    Future<int> count(String table) async {
      final rows = await _db
          .customSelect('SELECT COUNT(*) AS cnt FROM "$table"')
          .get();
      return rows.first.read<int>('cnt');
    }

    return BackupRestoreResult(
      saleCount: await count('sales'),
      productCount: await count('products'),
      stockMovementCount: await count('stock_movements'),
    );
  }

  Set<String> _shopNamesFromTables(Map<String, dynamic> tables) {
    final names = <String>{};
    for (final table in const ['sales', 'shifts']) {
      final rows = tables[table];
      if (rows is! List) continue;
      for (final row in rows) {
        if (row is! Map) continue;
        final raw = row['shop_name'];
        if (raw is String && raw.trim().isNotEmpty) names.add(raw.trim());
      }
    }
    return names;
  }

  bool _matchesCurrentShop(Set<String> names) {
    final target = _normalizeShopName(_shopName ?? '');
    if (target.isEmpty || names.isEmpty) return false;
    return names.every((name) => _normalizeShopName(name) == target);
  }

  static String _normalizeShopName(String value) =>
      value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  /// Safe file-name part for a tenant id (matches AppDatabase naming).
  static String _fileTenantPart(String tenantId) {
    var hash = 0x811c9dc5;
    for (final unit in tenantId.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    final safe = tenantId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    final clipped = safe.length > 32 ? safe.substring(0, 32) : safe;
    return '${clipped}_${hash.toRadixString(16).padLeft(8, '0')}';
  }
}
