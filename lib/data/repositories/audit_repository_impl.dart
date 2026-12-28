import '../../domain/entities/audit_entities.dart';
import '../../domain/repositories/audit_repository.dart';
import '../local/datasources/local_datasource_interfaces.dart';

class AuditRepositoryImpl implements AuditRepository {
  AuditRepositoryImpl({required AuditLocalDataSource localDataSource})
    : _local = localDataSource;

  final AuditLocalDataSource _local;

  @override
  Future<void> recordAuditLog(AuditLogEntry entry) {
    return _local.insertAuditLog(entry);
  }

  @override
  Future<List<AuditLogEntry>> fetchAuditLogs({int limit = 100}) {
    return _local.getAuditLogs(limit: limit);
  }
}
