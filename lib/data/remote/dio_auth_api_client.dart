import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/shop_entities.dart';
import '../../domain/errors/pos_failure.dart';
import 'dio_api_base.dart';

/// Auth API client (login / session restore only).
class DioAuthApiClient extends DioApiBase {
  DioAuthApiClient({required super.baseUrl, super.dio});

  UserSession _parseUserSession(
    Map<String, dynamic> data,
    String token, {
    String? preferredTenantId,
    String? preferredCounterId,
  }) {
    final user = data['user'] as Map<String, dynamic>;
    final memberships = (data['memberships'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>();

    if (memberships.isEmpty) {
      throw const PosException('ဤအကောင့်တွင် ဆိုင်အသင်းဝင်ခွင့် မရှိပါ။');
    }

    final chosen = preferredTenantId != null
        ? memberships.firstWhere(
            (m) => m['tenantId'] == preferredTenantId,
            orElse: () => memberships.first,
          )
        : memberships.first;

    final rawBranches = (chosen['branches'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>();
    if (rawBranches.isEmpty) {
      throw const PosException('ဤအကောင့်အတွက် ကောင်တာ သတ်မှတ်ထားခြင်း မရှိပါ။');
    }

    final counterMap = preferredCounterId != null
        ? rawBranches.firstWhere(
            (b) => b['id'] == preferredCounterId,
            orElse: () => rawBranches.first,
          )
        : rawBranches.first;

    return UserSession(
      userId: user['id'] as String,
      email: user['email'] as String,
      fullName: user['fullName'] as String,
      role: UserRole.fromApi(chosen['role'] as String? ?? 'CASHIER'),
      token: token,
      shop: ShopInfo(
        id: chosen['tenantId'] as String,
        name: chosen['tenantName'] as String,
        slug: chosen['tenantSlug'] as String,
        currencyCode: chosen['currencyCode'] as String? ?? 'MMK',
      ),
      counter: CounterInfo(
        id: counterMap['id'] as String,
        code: counterMap['code'] as String,
        name: counterMap['name'] as String,
        allowNegativeStock: counterMap['allowNegativeStock'] as bool? ?? false,
      ),
    );
  }

  Future<UserSession> login({
    required String email,
    required String password,
  }) async {
    final data = await request(
      'POST',
      '/api/v1/auth/login',
      body: {'email': email.trim(), 'password': password, 'actorType': 'USER'},
    );
    final token = data['token'] as String;
    return _parseUserSession(data, token);
  }

  Future<UserSession> restoreSession({
    required String token,
    String? preferredTenantId,
    String? preferredCounterId,
  }) async {
    final data = await request('GET', '/api/v1/auth/me', token: token);
    return _parseUserSession(
      data,
      token,
      preferredTenantId: preferredTenantId,
      preferredCounterId: preferredCounterId,
    );
  }

  /// Live staff PIN login / staff switch. The server verifies the PIN against
  /// real staff accounts and returns the staff session.
  Future<UserSession> loginWithPin({
    required String pin,
    String? token,
    String? tenantId,
    String? counterId,
  }) async {
    final data = await request(
      'POST',
      '/api/v1/auth/pin-login',
      token: token,
      tenantId: tenantId,
      counterId: counterId,
      body: {'pin': pin},
    );
    final resolvedToken = data['token'] as String? ?? token ?? '';
    return _parseUserSession(
      data,
      resolvedToken,
      preferredTenantId: tenantId,
      preferredCounterId: counterId,
    );
  }

  /// Live manager/owner PIN verification for approvals (discount, void/refund).
  Future<StaffMember> verifyManagerPin({
    required String pin,
    required String token,
    String? tenantId,
  }) async {
    final data = await request(
      'POST',
      '/api/v1/auth/verify-manager-pin',
      token: token,
      tenantId: tenantId,
      body: {'pin': pin},
    );
    final row =
        (data['staff'] as Map<String, dynamic>?) ??
        (data['user'] as Map<String, dynamic>?) ??
        data;
    return StaffMember(
      userId: ((row['id'] ?? row['userId']) as String?) ?? '',
      email: row['email'] as String? ?? '',
      fullName: row['fullName'] as String? ?? '',
      role: UserRole.fromApi(row['role'] as String? ?? 'CASHIER'),
      pin: '',
    );
  }

  /// Live staff directory from the server (real staff accounts only).
  Future<List<StaffMember>> fetchStaffDirectory({
    required String token,
    required String tenantId,
  }) async {
    final data = await request(
      'GET',
      '/api/v1/staff',
      token: token,
      tenantId: tenantId,
    );
    final rows = (data['staff'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>();
    return rows
        .map(
          (row) => StaffMember(
            userId: ((row['id'] ?? row['userId']) as String?) ?? '',
            email: row['email'] as String? ?? '',
            fullName: row['fullName'] as String? ?? '',
            role: UserRole.fromApi(row['role'] as String? ?? 'CASHIER'),
            pin: row['pin'] as String? ?? '',
            pinHash:
                (row['pinHash'] ?? row['pin_hash']) as String? ?? '',
            pinVersion: _pinVersionOf(row),
          ),
        )
        .toList();
  }

  /// Server value that changes when a staff PIN changes. Accepts a version
  /// counter or a PIN update timestamp from the staff directory row.
  String _pinVersionOf(Map<String, dynamic> row) {
    final raw =
        row['pinVersion'] ??
        row['pin_version'] ??
        row['pinUpdatedAt'] ??
        row['pin_updated_at'] ??
        row['updatedAt'] ??
        row['updated_at'];
    if (raw == null) return '';
    return raw.toString().trim();
  }

  /// Lists tenant staff memberships (`GET /api/v1/memberships`).
  Future<List<TenantStaffAccount>> fetchTenantMemberships({
    required String token,
    required String tenantId,
  }) async {
    final data = await request(
      'GET',
      '/api/v1/memberships',
      token: token,
      tenantId: tenantId,
    );
    final rows = (data['memberships'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>();
    return rows.map(_parseTenantStaffAccount).toList();
  }

  /// Creates a new staff member in the tenant (`POST /api/v1/memberships`).
  Future<TenantStaffAccount> createStaffMember({
    required String token,
    required String tenantId,
    required String fullName,
    required String email,
    String? phone,
    required String password,
    String? pin,
    required UserRole role,
    required List<String> branchIds,
  }) async {
    final trimmedPhone = phone?.trim();
    final trimmedPin = pin?.trim();
    final data = await request(
      'POST',
      '/api/v1/memberships',
      token: token,
      tenantId: tenantId,
      body: {
        'fullName': fullName.trim(),
        'email': email.trim().toLowerCase(),
        if (trimmedPhone != null && trimmedPhone.isNotEmpty)
          'phone': trimmedPhone,
        'password': password,
        if (trimmedPin != null && trimmedPin.isNotEmpty) 'pin': trimmedPin,
        'role': role.apiValue,
        'branchIds': branchIds,
      },
    );
    final membership = data['membership'] as Map<String, dynamic>;
    return _parseTenantStaffAccount(membership);
  }

  /// Updates an existing staff membership details, PIN, password, role, or status
  /// (`PATCH /api/v1/memberships/:id`).
  Future<TenantStaffAccount> updateStaffMembership({
    required String token,
    required String tenantId,
    required String membershipId,
    String? fullName,
    String? phone,
    String? password,
    String? pin,
    UserRole? role,
    String? status,
  }) async {
    final trimmedName = fullName?.trim();
    final trimmedPhone = phone?.trim();
    final trimmedPassword = password?.trim();
    final trimmedPin = pin?.trim();
    final data = await request(
      'PATCH',
      '/api/v1/memberships/$membershipId',
      token: token,
      tenantId: tenantId,
      body: {
        if (trimmedName != null && trimmedName.isNotEmpty)
          'fullName': trimmedName,
        'phone': ?trimmedPhone,
        if (trimmedPassword != null && trimmedPassword.isNotEmpty)
          'password': trimmedPassword,
        if (trimmedPin != null && trimmedPin.isNotEmpty) 'pin': trimmedPin,
        if (role != null) 'role': role.apiValue,
        'status': ?status,
      },
    );
    final membership = data['membership'] as Map<String, dynamic>;
    return _parseTenantStaffAccount(membership);
  }

  /// Removes a staff membership from the tenant (`DELETE /api/v1/memberships/:id`).
  Future<void> deleteStaffMembership({
    required String token,
    required String tenantId,
    required String membershipId,
  }) async {
    await request(
      'DELETE',
      '/api/v1/memberships/$membershipId',
      token: token,
      tenantId: tenantId,
    );
  }

  TenantStaffAccount _parseTenantStaffAccount(Map<String, dynamic> row) {
    final user = row['user'] as Map<String, dynamic>? ?? const {};
    final rawHasPin = user['hasPin'] ?? row['hasPin'];
    final hasPin = rawHasPin is bool
        ? rawHasPin
        : ((user['pin'] ??
                      row['pin'] ??
                      user['pinHash'] ??
                      row['pinHash'] ??
                      user['pin_hash'])
                  ?.toString()
                  .trim()
                  .isNotEmpty ??
              false);
    return TenantStaffAccount(
      membershipId: row['id'] as String? ?? '',
      userId: (row['userId'] ?? user['id']) as String? ?? '',
      fullName: user['fullName'] as String? ?? '',
      email: user['email'] as String? ?? '',
      phone: user['phone'] as String?,
      role: UserRole.fromApi(row['role'] as String? ?? 'CASHIER'),
      status: (row['status'] as String? ?? 'ACTIVE').toUpperCase(),
      isActive: user['isActive'] as bool? ?? true,
      hasPin: hasPin,
    );
  }
}

/// Staff membership account returned by `/api/v1/memberships`.
class TenantStaffAccount {
  const TenantStaffAccount({
    required this.membershipId,
    required this.userId,
    required this.fullName,
    required this.email,
    this.phone,
    required this.role,
    required this.status,
    this.isActive = true,
    this.hasPin = false,
  });

  final String membershipId;
  final String userId;
  final String fullName;
  final String email;
  final String? phone;
  final UserRole role;
  final String status;
  final bool isActive;
  final bool hasPin;

  bool get isSuspended => status == 'SUSPENDED' || !isActive;

  TenantStaffAccount copyWith({
    String? fullName,
    String? phone,
    UserRole? role,
    String? status,
    bool? isActive,
    bool? hasPin,
  }) {
    return TenantStaffAccount(
      membershipId: membershipId,
      userId: userId,
      fullName: fullName ?? this.fullName,
      email: email,
      phone: phone ?? this.phone,
      role: role ?? this.role,
      status: status ?? this.status,
      isActive: isActive ?? this.isActive,
      hasPin: hasPin ?? this.hasPin,
    );
  }
}
