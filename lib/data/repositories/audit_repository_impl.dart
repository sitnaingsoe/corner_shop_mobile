import '../../domain/entities/audit_entities.dart';
import '../../domain/repositories/audit_repository.dart';
import '../local/pos_local_datasource.dart';

class AuditRepositoryImpl implements AuditRepository {
  AuditRepositoryImpl({required PosLocalDataSource localDataSource})
    : _local = localDataSource;

  final PosLocalDataSource _local;

  @override
  Future<void> recordAuditLog(AuditLogEntry entry) {
    return _local.insertAuditLog(entry);
  }

  @override
  Future<List<AuditLogEntry>> fetchAuditLogs({int limit = 100}) {
    return _local.getAuditLogs(limit: limit);
  }
}
