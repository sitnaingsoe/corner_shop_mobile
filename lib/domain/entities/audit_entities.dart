import 'pos_enums.dart';

/// Immutable audit trail record for staff PIN switches, discounts, voids, and refunds.
class AuditLogEntry {
  const AuditLogEntry({
    required this.id,
    required this.action,
    required this.actorUserId,
    required this.actorName,
    required this.actorRole,
    required this.details,
    required this.createdAt,
    this.approvedByUserId,
    this.approvedByName,
    this.approvedByRole,
    this.targetId,
    this.amountMmk,
    this.reason,
  });

  final String id;
  final AuditActionType action;
  final String actorUserId;
  final String actorName;
  final UserRole actorRole;
  final String? approvedByUserId;
  final String? approvedByName;
  final UserRole? approvedByRole;
  final String? targetId;
  final int? amountMmk;
  final String? reason;
  final String details;
  final DateTime createdAt;
}
