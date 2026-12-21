import '../entities/audit_entities.dart';

abstract class AuditRepository {
  Future<void> recordAuditLog(AuditLogEntry entry);

  Future<List<AuditLogEntry>> fetchAuditLogs({int limit = 100});
}
