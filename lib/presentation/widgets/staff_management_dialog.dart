import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/remote/dio_auth_api_client.dart';
import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/shop_entities.dart';
import '../../domain/errors/pos_failure.dart';
import '../l10n/app_language.dart';
import '../l10n/ui.dart';
import '../providers/auth_provider.dart';
import '../providers/di_providers.dart';
import '../theme/pos_theme.dart';

/// Opens the in-app Staff Management dialog (Owner / Branch Manager).
Future<void> showStaffManagementDialog(BuildContext context) async {
  await showDialog<void>(
    context: context,
    builder: (_) => const StaffManagementDialog(),
  );
}

enum _StaffStatusFilter { all, active, suspended }

class StaffManagementDialog extends ConsumerStatefulWidget {
  const StaffManagementDialog({super.key});

  @override
  ConsumerState<StaffManagementDialog> createState() =>
      _StaffManagementDialogState();
}

class _StaffManagementDialogState extends ConsumerState<StaffManagementDialog> {
  final _searchCtrl = TextEditingController();
  List<TenantStaffAccount> _members = const [];
  _StaffStatusFilter _statusFilter = _StaffStatusFilter.all;
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadMembers());
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  bool get _isLiveMode {
    final auth = ref.read(authNotifierProvider);
    final session = auth.session;
    return auth.useLiveServer &&
        !auth.isDemoMode &&
        session != null &&
        session.token.isNotEmpty;
  }

  List<TenantStaffAccount> _buildDemoMembers(UserSession? session) {
    return [
      TenantStaffAccount(
        membershipId: 'demo-mem-owner',
        userId: session?.userId ?? 'demo-owner',
        fullName: session?.fullName ?? 'ဆိုင်ပိုင်ရှင် (Demo)',
        email: session?.email ?? 'owner@demo.local',
        role: UserRole.owner,
        status: 'ACTIVE',
      ),
      const TenantStaffAccount(
        membershipId: 'demo-mem-manager',
        userId: 'demo-manager',
        fullName: 'မန်နေဂျာ (Demo)',
        email: 'manager@demo.local',
        role: UserRole.branchManager,
        status: 'ACTIVE',
      ),
      const TenantStaffAccount(
        membershipId: 'demo-mem-cashier',
        userId: 'demo-cashier',
        fullName: 'ငွေကိုင်ဝန်ထမ်း (Demo)',
        email: 'cashier@demo.local',
        role: UserRole.cashier,
        status: 'ACTIVE',
      ),
    ];
  }

  Future<void> _loadMembers() async {
    final auth = ref.read(authNotifierProvider);
    final session = auth.session;
    if (!_isLiveMode || session == null) {
      if (!mounted) return;
      setState(() {
        _members = _buildDemoMembers(session);
        _loading = false;
        _error = null;
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await ref
          .read(dioAuthApiClientProvider)
          .fetchTenantMemberships(
            token: session.token,
            tenantId: session.shop.id,
          );
      if (!mounted) return;
      setState(() {
        _members = list.reversed.toList();
        _loading = false;
      });
    } on PosException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'ဝန်ထမ်းစာရင်း ရယူ၍ မရပါ။ အင်တာနက်ချိတ်ဆက်မှုကို စစ်ဆေးပါ။';
      });
    }
  }

  Future<void> _openAddStaffDialog() async {
    final session = ref.read(authNotifierProvider).session;
    if (session == null || !_isLiveMode) return;

    final created = await showDialog<TenantStaffAccount>(
      context: context,
      builder: (_) => _AddStaffDialog(session: session),
    );
    if (created == null || !mounted) return;

    setState(() {
      _members = [created, ..._members];
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${created.fullName} ကို ဝန်ထမ်းအဖြစ် ထည့်သွင်းပြီးပါပြီ။'),
      ),
    );
  }

  Future<void> _openEditStaffDialog(
    TenantStaffAccount member, {
    required bool canChangeRole,
  }) async {
    final session = ref.read(authNotifierProvider).session;
    if (session == null || !_isLiveMode) return;

    final updated = await showDialog<TenantStaffAccount>(
      context: context,
      builder: (_) => _EditStaffDialog(
        session: session,
        member: member,
        canChangeRole: canChangeRole,
      ),
    );
    if (updated == null || !mounted) return;

    setState(() {
      _members = _members
          .map((m) => m.membershipId == updated.membershipId ? updated : m)
          .toList();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${updated.fullName} အချက်အလက်ကို ပြင်ဆင်ပြီးပါပြီ။'),
      ),
    );
  }

  Future<void> _confirmDeleteMember(TenantStaffAccount member) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => _StaffConfirmDialog(
        title: 'ဝန်ထမ်း ဖျက်မည်လား?',
        message:
            '${member.fullName} (${member.email}) ကို ဤဆိုင်ဝန်ထမ်းစာရင်းမှ အပြီးအပိုင် ဖယ်ရှားမည်ဖြစ်ပြီး ပြန်ယူ၍မရပါ။',
        confirmLabel: 'ဖျက်မည်',
        isDestructive: true,
        icon: Icons.delete_outline_rounded,
      ),
    );
    if (confirmed != true || !mounted) return;

    final session = ref.read(authNotifierProvider).session;
    if (session == null || !_isLiveMode) return;

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(dioAuthApiClientProvider)
          .deleteStaffMembership(
            token: session.token,
            tenantId: session.shop.id,
            membershipId: member.membershipId,
          );
      if (!mounted) return;
      setState(() {
        _members = _members
            .where((m) => m.membershipId != member.membershipId)
            .toList();
        _busy = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${member.fullName} ကို ဝန်ထမ်းစာရင်းမှ ဖျက်ပြီးပါပြီ။'),
        ),
      );
    } on PosException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'ဝန်ထမ်းဖျက်၍ မရပါ။ ထပ်မံကြိုးစားပါ။';
      });
    }
  }

  Future<void> _confirmToggleSuspend(TenantStaffAccount member) async {
    final suspending = !member.isSuspended;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => _StaffConfirmDialog(
        title: suspending ? 'အကောင့် ယာယီပိတ်မည်လား?' : 'အကောင့် ပြန်ဖွင့်မည်လား?',
        message: suspending
            ? '${member.fullName} သည် POS စနစ်သို့ ဝင်ရောက်အသုံးပြုနိုင်တော့မည် မဟုတ်ပါ။'
            : '${member.fullName} သည် POS စနစ်သို့ ပြန်လည်ဝင်ရောက်အသုံးပြုနိုင်မည် ဖြစ်ပါသည်။',
        confirmLabel: suspending ? 'ယာယီပိတ်မည်' : 'ပြန်ဖွင့်မည်',
        isDestructive: suspending,
      ),
    );
    if (confirmed != true || !mounted) return;
    await _updateMember(
      member,
      status: suspending ? 'SUSPENDED' : 'ACTIVE',
    );
  }

  Future<void> _updateMember(
    TenantStaffAccount member, {
    UserRole? role,
    String? status,
  }) async {
    final session = ref.read(authNotifierProvider).session;
    if (session == null || !_isLiveMode) return;

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final updated = await ref
          .read(dioAuthApiClientProvider)
          .updateStaffMembership(
            token: session.token,
            tenantId: session.shop.id,
            membershipId: member.membershipId,
            role: role,
            status: status,
          );
      if (!mounted) return;
      setState(() {
        _members = _members
            .map((m) => m.membershipId == updated.membershipId ? updated : m)
            .toList();
        _busy = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${updated.fullName} အချက်အလက်ကို ပြင်ဆင်ပြီးပါပြီ။'),
        ),
      );
    } on PosException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'ဝန်ထမ်းအချက်အလက် ပြင်ဆင်၍ မရပါ။ ထပ်မံကြိုးစားပါ။';
      });
    }
  }

  List<TenantStaffAccount> get _filteredMembers {
    final query = _searchCtrl.text.trim().toLowerCase();
    return _members.where((m) {
      switch (_statusFilter) {
        case _StaffStatusFilter.all:
          break;
        case _StaffStatusFilter.active:
          if (m.isSuspended) return false;
        case _StaffStatusFilter.suspended:
          if (!m.isSuspended) return false;
      }
      if (query.isEmpty) return true;
      return m.fullName.toLowerCase().contains(query) ||
          m.email.toLowerCase().contains(query) ||
          (m.phone?.toLowerCase().contains(query) ?? false) ||
          m.role.label.toLowerCase().contains(query);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authNotifierProvider);
    final session = auth.session;
    final isOwner = session?.role == UserRole.owner;
    final isLive = _isLiveMode;
    final maxStaff = auth.license?.maxStaff;
    final activeCount = _members.where((m) => !m.isSuspended).length;
    final suspendedCount = _members.length - activeCount;
    final quotaReached = maxStaff != null && activeCount >= maxStaff;
    final quotaRatio = (maxStaff != null && maxStaff > 0)
        ? (activeCount / maxStaff).clamp(0.0, 1.0)
        : null;
    final filtered = _filteredMembers;

    return Dialog(
      backgroundColor: PosColors.card,
      surfaceTintColor: Colors.transparent,
      elevation: 12,
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 580, maxHeight: 720),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 16, 14),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: PosColors.primarySoft,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: PosColors.primaryLight,
                        width: 1.2,
                      ),
                    ),
                    child: const Icon(
                      Icons.groups_rounded,
                      color: PosColors.primary,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'ဝန်ထမ်းစီမံခန့်ခွဲမှု',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: PosColors.textPrimary,
                            letterSpacing: -0.25,
                          ),
                        ),
                        if (session != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            session.shop.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: PosColors.textMuted,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (isLive)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: IconButton(
                        tooltip: 'ပြန်လည်စစ်ဆေးမည်',
                        onPressed: _loading || _busy ? null : _loadMembers,
                        style: IconButton.styleFrom(
                          backgroundColor: PosColors.surface,
                          minimumSize: const Size(38, 38),
                        ),
                        icon: const Icon(
                          Icons.refresh_rounded,
                          size: 20,
                          color: PosColors.textSecondary,
                        ),
                      ),
                    ),
                  IconButton(
                    tooltip: 'ပိတ်မည်',
                    onPressed: () => Navigator.of(context).pop(),
                    style: IconButton.styleFrom(
                      backgroundColor: PosColors.surface,
                      minimumSize: const Size(38, 38),
                    ),
                    icon: const Icon(
                      Icons.close_rounded,
                      size: 20,
                      color: PosColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: PosColors.border),

            // Body
            Flexible(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Quota & Add Staff summary card
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: PosColors.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: PosColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            alignment: WrapAlignment.spaceBetween,
                            children: [
                              Container(
                                key: const Key('staff_quota_badge'),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: quotaReached
                                      ? PosColors.danger.withValues(alpha: 0.1)
                                      : PosColors.primary.withValues(
                                          alpha: 0.1,
                                        ),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: quotaReached
                                        ? PosColors.danger.withValues(
                                            alpha: 0.3,
                                          )
                                        : PosColors.primary.withValues(
                                            alpha: 0.25,
                                          ),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      quotaReached
                                          ? Icons.warning_amber_rounded
                                          : Icons.people_alt_outlined,
                                      size: 15,
                                      color: quotaReached
                                          ? PosColors.danger
                                          : PosColors.primary,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      maxStaff != null
                                          ? 'ဝန်ထမ်း: $activeCount / $maxStaff ဦး'
                                          : 'ဝန်ထမ်း: $activeCount ဦး',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: quotaReached
                                            ? PosColors.danger
                                            : PosColors.primary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (isOwner)
                                FilledButton.icon(
                                  key: const Key('add_staff_button'),
                                  onPressed: (!isLive || _busy || quotaReached)
                                      ? null
                                      : _openAddStaffDialog,
                                  style: FilledButton.styleFrom(
                                    backgroundColor: PosColors.primary,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 10,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                  icon: const Icon(
                                    Icons.person_add_alt_1_rounded,
                                    size: 18,
                                  ),
                                  label: const Text('ဝန်ထမ်းအသစ်'),
                                ),
                            ],
                          ),
                          if (quotaRatio != null) ...[
                            const SizedBox(height: 10),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(999),
                              child: LinearProgressIndicator(
                                value: quotaRatio,
                                minHeight: 6,
                                backgroundColor: PosColors.border,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  quotaReached
                                      ? PosColors.danger
                                      : PosColors.primary,
                                ),
                              ),
                            ),
                          ],
                          if (quotaReached && isLive) ...[
                            const SizedBox(height: 8),
                            const Text(
                              'Plan သတ်မှတ်ထားသော ဝန်ထမ်းအရေအတွက် ပြည့်နေပါပြီ။ ထပ်တိုးရန် Platform Admin သို့ ဆက်သွယ်ပါ။',
                              style: TextStyle(
                                fontSize: 12,
                                color: PosColors.danger,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),

                    if (!isLive) ...[
                      const SizedBox(height: 10),
                      Container(
                        key: const Key('staff_demo_banner'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: PosColors.warning.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: PosColors.warning.withValues(alpha: 0.25),
                          ),
                        ),
                        child: const Row(
                          children: [
                            Icon(
                              Icons.info_outline_rounded,
                              size: 18,
                              color: PosColors.warning,
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Demo စမ်းသုံးမုဒ်တွင် နမူနာဝန်ထမ်းများကိုသာ ပြသထားပါသည်။ ဝန်ထမ်းအသစ်ထည့်ရန် Live Server အကောင့်ဖြင့် ဝင်ရောက်ပါ။',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: PosColors.textSecondary,
                                  height: 1.35,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    if (_error != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: PosColors.danger.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: PosColors.danger.withValues(alpha: 0.25),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.error_outline_rounded,
                              size: 18,
                              color: PosColors.danger,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _error!,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: PosColors.danger,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    // Search & Filter bar (shown when team is larger or has suspended accounts)
                    if (!_loading &&
                        (_members.length >= 5 ||
                            suspendedCount > 0 ||
                            _searchCtrl.text.isNotEmpty)) ...[
                      const SizedBox(height: 12),
                      TextField(
                        controller: _searchCtrl,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          hintText: 'အမည်၊ အီးမေးလ် သို့မဟုတ် ရာထူး ရှာရန်...',
                          isDense: true,
                          filled: true,
                          fillColor: PosColors.surface,
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            size: 20,
                            color: PosColors.textMuted,
                          ),
                          suffixIcon: _searchCtrl.text.isNotEmpty
                              ? IconButton(
                                  onPressed: () {
                                    _searchCtrl.clear();
                                    setState(() {});
                                  },
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    size: 18,
                                    color: PosColors.textMuted,
                                  ),
                                )
                              : null,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(
                              color: PosColors.border,
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(
                              color: PosColors.border,
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(
                              color: PosColors.primary,
                              width: 1.4,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _FilterPill(
                              label: 'အားလုံး (${_members.length})',
                              selected:
                                  _statusFilter == _StaffStatusFilter.all,
                              onTap: () => setState(
                                () => _statusFilter = _StaffStatusFilter.all,
                              ),
                            ),
                            const SizedBox(width: 6),
                            _FilterPill(
                              label: 'အသုံးပြုနိုင် ($activeCount)',
                              selected:
                                  _statusFilter == _StaffStatusFilter.active,
                              activeColor: PosColors.success,
                              onTap: () => setState(
                                () => _statusFilter = _StaffStatusFilter.active,
                              ),
                            ),
                            if (suspendedCount > 0) ...[
                              const SizedBox(width: 6),
                              _FilterPill(
                                label: 'ယာယီပိတ်ထား ($suspendedCount)',
                                selected:
                                    _statusFilter ==
                                    _StaffStatusFilter.suspended,
                                activeColor: PosColors.danger,
                                onTap: () => setState(
                                  () => _statusFilter =
                                      _StaffStatusFilter.suspended,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],

                    const SizedBox(height: 12),

                    // Staff list
                    Flexible(
                      child: _loading
                          ? const Center(
                              child: Padding(
                                padding: EdgeInsets.all(36),
                                child: CircularProgressIndicator(),
                              ),
                            )
                          : filtered.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(28),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 52,
                                      height: 52,
                                      decoration: const BoxDecoration(
                                        color: PosColors.surface,
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.person_search_outlined,
                                        color: PosColors.textMuted,
                                        size: 26,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      _members.isEmpty
                                          ? 'ဝန်ထမ်းစာရင်း မရှိသေးပါ။'
                                          : 'ရှာဖွေမှုနှင့် ကိုက်ညီသော ဝန်ထမ်း မတွေ့ပါ။',
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        color: PosColors.textSecondary,
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : Stack(
                              children: [
                                ListView.separated(
                                  shrinkWrap: true,
                                  itemCount: filtered.length,
                                  separatorBuilder: (_, _) =>
                                      const SizedBox(height: 10),
                                  itemBuilder: (context, index) {
                                    final member = filtered[index];
                                    final isSelf =
                                        member.userId == session?.userId;
                                    final canManageRow =
                                        isLive &&
                                        isOwner &&
                                        !isSelf &&
                                        member.role != UserRole.owner;
                                    final canEditRow =
                                        isLive &&
                                        isOwner &&
                                        (isSelf ||
                                            member.role != UserRole.owner);
                                    return _StaffRowCard(
                                      member: member,
                                      isSelf: isSelf,
                                      canEdit: canEditRow && !_busy,
                                      canManage: canManageRow && !_busy,
                                      onEdit: () => _openEditStaffDialog(
                                        member,
                                        canChangeRole:
                                            !isSelf &&
                                            member.role != UserRole.owner,
                                      ),
                                      onChangeRole: (newRole) =>
                                          _updateMember(member, role: newRole),
                                      onToggleSuspend: () =>
                                          _confirmToggleSuspend(member),
                                      onDelete: () =>
                                          _confirmDeleteMember(member),
                                    );
                                  },
                                ),
                                if (_busy)
                                  Positioned.fill(
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: PosColors.card.withValues(
                                          alpha: 0.6,
                                        ),
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      child: const Center(
                                        child: CircularProgressIndicator(),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Color _roleColor(UserRole role) {
  return switch (role) {
    UserRole.owner => const Color(0xFFD97706),
    UserRole.branchManager => const Color(0xFF2563EB),
    UserRole.cashier => PosColors.primary,
    UserRole.inventoryStaff => const Color(0xFF7C3AED),
  };
}

IconData _roleIcon(UserRole role) {
  return switch (role) {
    UserRole.owner => Icons.workspace_premium_outlined,
    UserRole.branchManager => Icons.manage_accounts_outlined,
    UserRole.cashier => Icons.point_of_sale_outlined,
    UserRole.inventoryStaff => Icons.inventory_2_outlined,
  };
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
    this.activeColor = PosColors.primary,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color activeColor;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected
          ? activeColor.withValues(alpha: 0.12)
          : PosColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(999),
        side: BorderSide(
          color: selected
              ? activeColor.withValues(alpha: 0.45)
              : PosColors.border,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
              color: selected ? activeColor : PosColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _StaffRowCard extends StatelessWidget {
  const _StaffRowCard({
    required this.member,
    required this.isSelf,
    required this.canEdit,
    required this.canManage,
    required this.onEdit,
    required this.onChangeRole,
    required this.onToggleSuspend,
    required this.onDelete,
  });

  final TenantStaffAccount member;
  final bool isSelf;
  final bool canEdit;
  final bool canManage;
  final VoidCallback onEdit;
  final ValueChanged<UserRole> onChangeRole;
  final VoidCallback onToggleSuspend;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final initial = member.fullName.trim().isNotEmpty
        ? member.fullName.trim().substring(0, 1).toUpperCase()
        : '?';
    final roleAccent = member.isSuspended
        ? PosColors.danger
        : _roleColor(member.role);

    return Container(
      decoration: BoxDecoration(
        color: member.isSuspended
            ? PosColors.surfaceMuted.withValues(alpha: 0.7)
            : PosColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isSelf
              ? PosColors.primary.withValues(alpha: 0.35)
              : PosColors.border,
        ),
        boxShadow: member.isSuspended ? null : PosShadows.subtle,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
        child: Row(
          children: [
            // Avatar with status dot
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: roleAccent.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: roleAccent.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Center(
                    child: Text(
                      initial,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: roleAccent,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: -1,
                  bottom: -1,
                  child: Container(
                    width: 13,
                    height: 13,
                    decoration: BoxDecoration(
                      color: member.isSuspended
                          ? PosColors.danger
                          : PosColors.success,
                      shape: BoxShape.circle,
                      border: Border.all(color: PosColors.card, width: 2),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          member.fullName,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: member.isSuspended
                                ? PosColors.textSecondary
                                : PosColors.textPrimary,
                          ),
                        ),
                      ),
                      if (isSelf) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: PosColors.primarySoft,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: PosColors.primaryLight),
                          ),
                          child: const Text(
                            'လက်ရှိ',
                            style: TextStyle(
                              fontSize: 10.5,
                              color: PosColors.primaryDark,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    member.phone != null && member.phone!.isNotEmpty
                        ? '${member.email} · ${member.phone}'
                        : member.email,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: PosColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      _StatusChip(
                        label: member.role.label,
                        color: roleAccent,
                        icon: _roleIcon(member.role),
                      ),
                      _StatusChip(
                        label: member.isSuspended
                            ? 'ယာယီပိတ်ထား'
                            : 'အသုံးပြုနိုင်',
                        color: member.isSuspended
                            ? PosColors.danger
                            : PosColors.success,
                      ),
                      if (member.hasPin)
                        const _StatusChip(
                          label: 'PIN',
                          color: PosColors.textSecondary,
                          icon: Icons.pin_outlined,
                        ),
                    ],
                  ),
                ],
              ),
            ),
            if (canEdit)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: IconButton(
                  tooltip: 'အချက်အလက် / PIN ပြင်ဆင်ရန်',
                  onPressed: onEdit,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 34,
                    minHeight: 34,
                  ),
                  icon: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: PosColors.primarySoft,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: PosColors.primaryLight),
                    ),
                    child: const Icon(
                      Icons.edit_outlined,
                      size: 17,
                      color: PosColors.primary,
                    ),
                  ),
                ),
              ),
            if (canManage)
              PopupMenuButton<String>(
                tooltip: 'ဝန်ထမ်းစီမံရန်',
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                icon: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: PosColors.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: PosColors.border),
                  ),
                  child: const Icon(
                    Icons.more_horiz_rounded,
                    size: 19,
                    color: PosColors.textSecondary,
                  ),
                ),
                onSelected: (action) {
                  switch (action) {
                    case 'edit':
                      onEdit();
                    case 'role_manager':
                      onChangeRole(UserRole.branchManager);
                    case 'role_cashier':
                      onChangeRole(UserRole.cashier);
                    case 'role_inventory':
                      onChangeRole(UserRole.inventoryStaff);
                    case 'toggle_status':
                      onToggleSuspend();
                    case 'delete':
                      onDelete();
                  }
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: 'edit',
                    child: Row(
                      children: [
                        Icon(
                          Icons.edit_outlined,
                          size: 18,
                          color: PosColors.primary,
                        ),
                        SizedBox(width: 10),
                        Text('အချက်အလက် / PIN ပြင်ဆင်မည်'),
                      ],
                    ),
                  ),
                  const PopupMenuDivider(),
                  if (member.role != UserRole.branchManager)
                    PopupMenuItem(
                      value: 'role_manager',
                      child: Row(
                        children: [
                          Icon(
                            _roleIcon(UserRole.branchManager),
                            size: 18,
                            color: _roleColor(UserRole.branchManager),
                          ),
                          const SizedBox(width: 10),
                          const Text('ဆိုင်မန်နေဂျာ ပြောင်းမည်'),
                        ],
                      ),
                    ),
                  if (member.role != UserRole.cashier)
                    PopupMenuItem(
                      value: 'role_cashier',
                      child: Row(
                        children: [
                          Icon(
                            _roleIcon(UserRole.cashier),
                            size: 18,
                            color: _roleColor(UserRole.cashier),
                          ),
                          const SizedBox(width: 10),
                          const Text('ငွေကိုင် ပြောင်းမည်'),
                        ],
                      ),
                    ),
                  if (member.role != UserRole.inventoryStaff)
                    PopupMenuItem(
                      value: 'role_inventory',
                      child: Row(
                        children: [
                          Icon(
                            _roleIcon(UserRole.inventoryStaff),
                            size: 18,
                            color: _roleColor(UserRole.inventoryStaff),
                          ),
                          const SizedBox(width: 10),
                          const Text('ကုန်ပစ္စည်းဝန်ထမ်း ပြောင်းမည်'),
                        ],
                      ),
                    ),
                  const PopupMenuDivider(),
                  PopupMenuItem(
                    value: 'toggle_status',
                    child: Row(
                      children: [
                        Icon(
                          member.isSuspended
                              ? Icons.check_circle_outline_rounded
                              : Icons.block_rounded,
                          size: 18,
                          color: member.isSuspended
                              ? PosColors.success
                              : PosColors.danger,
                        ),
                        const SizedBox(width: 10),
                        Text(
                          member.isSuspended
                              ? 'အကောင့် ပြန်ဖွင့်မည်'
                              : 'အကောင့် ယာယီပိတ်မည်',
                          style: TextStyle(
                            color: member.isSuspended
                                ? PosColors.success
                                : PosColors.danger,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'delete',
                    child: Row(
                      children: [
                        Icon(
                          Icons.delete_outline_rounded,
                          size: 18,
                          color: PosColors.danger,
                        ),
                        SizedBox(width: 10),
                        Text(
                          'ဝန်ထမ်း ဖျက်မည်',
                          style: TextStyle(
                            color: PosColors.danger,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.label, required this.color, this.icon});

  final String label;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _StaffConfirmDialog extends StatelessWidget {
  const _StaffConfirmDialog({
    required this.title,
    required this.message,
    required this.confirmLabel,
    required this.isDestructive,
    this.icon,
  });

  final String title;
  final String message;
  final String confirmLabel;
  final bool isDestructive;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final accent = isDestructive ? PosColors.danger : PosColors.success;
    return Dialog(
      backgroundColor: PosColors.card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    icon ??
                        (isDestructive
                            ? Icons.block_rounded
                            : Icons.check_circle_outline_rounded),
                    color: accent,
                    size: 24,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: PosColors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  color: PosColors.textSecondary,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(false),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text('မလုပ်တော့ပါ'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => Navigator.of(context).pop(true),
                      style: FilledButton.styleFrom(
                        backgroundColor: accent,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(confirmLabel),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddStaffDialog extends ConsumerStatefulWidget {
  const _AddStaffDialog({required this.session});

  final UserSession session;

  @override
  ConsumerState<_AddStaffDialog> createState() => _AddStaffDialogState();
}

class _AddStaffDialogState extends ConsumerState<_AddStaffDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _pinCtrl = TextEditingController();
  UserRole _role = UserRole.cashier;
  bool _obscurePassword = true;
  bool _obscurePin = true;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _passwordCtrl.dispose();
    _pinCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final created = await ref
          .read(dioAuthApiClientProvider)
          .createStaffMember(
            token: widget.session.token,
            tenantId: widget.session.shop.id,
            fullName: _nameCtrl.text,
            email: _emailCtrl.text,
            phone: _phoneCtrl.text,
            password: _passwordCtrl.text,
            pin: _pinCtrl.text.trim().isEmpty ? null : _pinCtrl.text.trim(),
            role: _role,
            branchIds: [widget.session.counter.id],
          );
      if (!mounted) return;
      Navigator.of(context).pop(created);
    } on PosException catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = 'ဝန်ထမ်းအသစ် ထည့်သွင်း၍ မရပါ။ အင်တာနက်ချိတ်ဆက်မှုကို စစ်ဆေးပါ။';
      });
    }
  }

  InputDecoration _fieldDecoration({
    required BuildContext context,
    required String label,
    required IconData icon,
    String? hint,
    Widget? suffixIcon,
  }) {
    final borderColor = PosColors.borderOf(context);
    return InputDecoration(
      labelText: label,
      hintText: hint,
      filled: true,
      fillColor: PosColors.surfaceMutedOf(context),
      isDense: true,
      prefixIcon: Icon(icon, size: 20, color: PosColors.textMuted),
      suffixIcon: suffixIcon,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: borderColor),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: borderColor),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: PosColors.primary, width: 1.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final english = ref.watch(appLanguageProvider) == AppLanguage.en;
    return Dialog(
      backgroundColor: PosColors.cardOf(context),
      surfaceTintColor: Colors.transparent,
      elevation: 12,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Modal header
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 14, 12),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: PosColors.primarySoftOf(context),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: PosColors.primaryLightOf(context),
                        width: 1.2,
                      ),
                    ),
                    child: const Icon(
                      Icons.person_add_alt_1_rounded,
                      color: PosColors.primary,
                      size: 21,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          english ? 'New Staff' : 'ဝန်ထမ်းအသစ်',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: PosColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          widget.session.counter.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: PosColors.textMuted,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: english ? 'Close' : 'ပိတ်မည်',
                    onPressed: _submitting
                        ? null
                        : () => Navigator.of(context).pop(),
                    style: IconButton.styleFrom(
                      backgroundColor: PosColors.surfaceMutedOf(context),
                      minimumSize: const Size(36, 36),
                    ),
                    icon: const Icon(
                      Icons.close_rounded,
                      size: 19,
                      color: PosColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: PosColors.borderOf(context)),

            // Form content
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
                child: Form(
                  key: _formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextFormField(
                        controller: _nameCtrl,
                        textInputAction: TextInputAction.next,
                        decoration: _fieldDecoration(
                          context: context,
                          label: english ? 'Name *' : 'အမည် *',
                          icon: Icons.person_outline_rounded,
                        ),
                        validator: (v) {
                          if (v == null || v.trim().length < 2) {
                            return english
                                ? 'Enter at least 2 characters.'
                                : 'ဝန်ထမ်းအမည် အနည်းဆုံး ၂ လုံး ထည့်ပါ။';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: _emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        decoration: _fieldDecoration(
                          context: context,
                          label: english ? 'Email *' : 'အီးမေးလ် *',
                          icon: Icons.email_outlined,
                        ),
                        validator: (v) {
                          final text = (v ?? '').trim();
                          if (text.isEmpty || !text.contains('@')) {
                            return english
                                ? 'Enter a valid email address.'
                                : 'မှန်ကန်သော အီးမေးလ် ထည့်ပါ။';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: _phoneCtrl,
                        keyboardType: TextInputType.phone,
                        textInputAction: TextInputAction.next,
                        decoration: _fieldDecoration(
                          context: context,
                          label: english ? 'Phone' : 'ဖုန်းနံပါတ်',
                          icon: Icons.phone_outlined,
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: _passwordCtrl,
                        obscureText: _obscurePassword,
                        decoration: _fieldDecoration(
                          context: context,
                          label: english
                              ? 'Password (8+ chars) *'
                              : 'စကားဝှက် (၈ လုံး+) *',
                          icon: Icons.lock_outline_rounded,
                          suffixIcon: IconButton(
                            onPressed: () => setState(
                              () => _obscurePassword = !_obscurePassword,
                            ),
                            icon: Icon(
                              _obscurePassword
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                              size: 20,
                              color: PosColors.textMuted,
                            ),
                          ),
                        ),
                        validator: (v) {
                          if (v == null || v.length < 8) {
                            return english
                                ? 'Password must be at least 8 characters.'
                                : 'စကားဝှက် အနည်းဆုံး ၈ လုံး ထည့်ပါ။';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: _pinCtrl,
                        obscureText: _obscurePin,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(6),
                        ],
                        decoration: _fieldDecoration(
                          context: context,
                          label: english
                              ? 'Staff PIN (4–6 digits)'
                              : 'ဝန်ထမ်း PIN (၄–၆ လုံး)',
                          icon: Icons.pin_outlined,
                          hint: english ? 'e.g. 1234' : 'ဥပမာ - 1234',
                          suffixIcon: IconButton(
                            onPressed: () =>
                                setState(() => _obscurePin = !_obscurePin),
                            icon: Icon(
                              _obscurePin
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                              size: 20,
                              color: PosColors.textMuted,
                            ),
                          ),
                        ),
                        validator: (v) {
                          final text = (v ?? '').trim();
                          if (text.isEmpty) return null;
                          if (text.length < 4 || text.length > 6) {
                            return english
                                ? 'PIN must be 4 to 6 digits.'
                                : 'PIN နံပါတ် ၄ လုံးမှ ၆ လုံးအတွင်း ထည့်ပါ။';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 14),
                      Text(
                        english ? 'Role' : 'ရာထူး',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: PosColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _RoleOptionCard(
                        role: UserRole.cashier,
                        title: english ? 'Cashier' : 'ငွေကိုင်',
                        subtitle: english
                            ? 'POS sales & checkout'
                            : 'အရောင်းနှင့် ငွေရှင်းကောင်တာ',
                        selected: _role == UserRole.cashier,
                        onTap: _submitting
                            ? null
                            : () => setState(() => _role = UserRole.cashier),
                      ),
                      const SizedBox(height: 8),
                      _RoleOptionCard(
                        role: UserRole.inventoryStaff,
                        title: english
                            ? 'Inventory Staff'
                            : 'ကုန်ပစ္စည်းဝန်ထမ်း',
                        subtitle: english
                            ? 'Products & stock management'
                            : 'ပစ္စည်းစာရင်းနှင့် လက်ကျန်စီမံရန်',
                        selected: _role == UserRole.inventoryStaff,
                        onTap: _submitting
                            ? null
                            : () => setState(
                                () => _role = UserRole.inventoryStaff,
                              ),
                      ),
                      const SizedBox(height: 8),
                      _RoleOptionCard(
                        role: UserRole.branchManager,
                        title: english ? 'Branch Manager' : 'ဆိုင်မန်နေဂျာ',
                        subtitle: english
                            ? 'Discounts, Void/Refund & reports'
                            : 'လျှော့ဈေး၊ Void/Refund နှင့် အစီရင်ခံစာ',
                        selected: _role == UserRole.branchManager,
                        onTap: _submitting
                            ? null
                            : () => setState(
                                () => _role = UserRole.branchManager,
                              ),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: PosColors.danger.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: PosColors.danger.withValues(alpha: 0.25),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.error_outline_rounded,
                                size: 18,
                                color: PosColors.danger,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _error!,
                                  style: const TextStyle(
                                    color: PosColors.danger,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),

            Divider(height: 1, color: PosColors.borderOf(context)),
            // Modal footer
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _submitting
                          ? null
                          : () => Navigator.of(context).pop(),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        side: BorderSide(color: PosColors.borderOf(context)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                      ),
                      child: Text(english ? 'Cancel' : 'မလုပ်တော့ပါ'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      onPressed: _submitting ? null : _submit,
                      style: FilledButton.styleFrom(
                        backgroundColor: PosColors.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                      ),
                      child: _submitting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              english ? 'Add Staff' : 'ထည့်သွင်းမည်',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EditStaffDialog extends ConsumerStatefulWidget {
  const _EditStaffDialog({
    required this.session,
    required this.member,
    required this.canChangeRole,
  });

  final UserSession session;
  final TenantStaffAccount member;
  final bool canChangeRole;

  @override
  ConsumerState<_EditStaffDialog> createState() => _EditStaffDialogState();
}

class _EditStaffDialogState extends ConsumerState<_EditStaffDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _phoneCtrl;
  final _pinCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  late UserRole _role;
  bool _obscurePin = true;
  bool _obscurePassword = true;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.member.fullName);
    _phoneCtrl = TextEditingController(text: widget.member.phone ?? '');
    _role = widget.member.role;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _pinCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final updated = await ref
          .read(dioAuthApiClientProvider)
          .updateStaffMembership(
            token: widget.session.token,
            tenantId: widget.session.shop.id,
            membershipId: widget.member.membershipId,
            fullName: _nameCtrl.text,
            phone: _phoneCtrl.text,
            pin: _pinCtrl.text.trim().isEmpty ? null : _pinCtrl.text.trim(),
            password: _passwordCtrl.text.trim().isEmpty
                ? null
                : _passwordCtrl.text.trim(),
            role: widget.canChangeRole ? _role : null,
          );
      if (!mounted) return;
      Navigator.of(context).pop(updated);
    } on PosException catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = 'ဝန်ထမ်းအချက်အလက် ပြင်ဆင်၍ မရပါ။ ထပ်မံကြိုးစားပါ။';
      });
    }
  }

  InputDecoration _fieldDecoration({
    required String label,
    required IconData icon,
    String? hint,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      filled: true,
      fillColor: PosColors.surface,
      prefixIcon: Icon(icon, size: 20, color: PosColors.textMuted),
      suffixIcon: suffixIcon,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: PosColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: PosColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: PosColors.primary, width: 1.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: PosColors.card,
      surfaceTintColor: Colors.transparent,
      elevation: 12,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Modal header
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 16, 14),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: PosColors.primarySoft,
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(
                        color: PosColors.primaryLight,
                        width: 1.2,
                      ),
                    ),
                    child: const Icon(
                      Icons.manage_accounts_rounded,
                      color: PosColors.primary,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'ဝန်ထမ်းအချက်အလက် ပြင်ဆင်ရန်',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: PosColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          widget.member.email,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: PosColors.textMuted,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'ပိတ်မည်',
                    onPressed: _submitting
                        ? null
                        : () => Navigator.of(context).pop(),
                    style: IconButton.styleFrom(
                      backgroundColor: PosColors.surface,
                      minimumSize: const Size(36, 36),
                    ),
                    icon: const Icon(
                      Icons.close_rounded,
                      size: 19,
                      color: PosColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: PosColors.border),

            // Form content
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                child: Form(
                  key: _formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextFormField(
                        controller: _nameCtrl,
                        textInputAction: TextInputAction.next,
                        decoration: _fieldDecoration(
                          label: 'အမည် *',
                          icon: Icons.person_outline_rounded,
                        ),
                        validator: (v) {
                          if (v == null || v.trim().length < 2) {
                            return 'ဝန်ထမ်းအမည် အနည်းဆုံး ၂ လုံး ထည့်ပါ။';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _phoneCtrl,
                        keyboardType: TextInputType.phone,
                        textInputAction: TextInputAction.next,
                        decoration: _fieldDecoration(
                          label: 'ဖုန်းနံပါတ်',
                          icon: Icons.phone_outlined,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _pinCtrl,
                        obscureText: _obscurePin,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(6),
                        ],
                        decoration: _fieldDecoration(
                          label: 'ဝန်ထမ်း PIN အသစ် (၄–၆ လုံး)',
                          icon: Icons.pin_outlined,
                          hint: 'မပြောင်းလိုပါက ဗလာထားပါ',
                          suffixIcon: IconButton(
                            onPressed: () =>
                                setState(() => _obscurePin = !_obscurePin),
                            icon: Icon(
                              _obscurePin
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                              size: 20,
                              color: PosColors.textMuted,
                            ),
                          ),
                        ),
                        validator: (v) {
                          final text = (v ?? '').trim();
                          if (text.isEmpty) return null;
                          if (text.length < 4 || text.length > 6) {
                            return 'PIN နံပါတ် ၄ လုံးမှ ၆ လုံးအတွင်း ထည့်ပါ။';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _passwordCtrl,
                        obscureText: _obscurePassword,
                        decoration: _fieldDecoration(
                          label: 'စကားဝှက် အသစ် (အနည်းဆုံး ၈ လုံး)',
                          icon: Icons.lock_outline_rounded,
                          hint: 'မပြောင်းလိုပါက ဗလာထားပါ',
                          suffixIcon: IconButton(
                            onPressed: () => setState(
                              () => _obscurePassword = !_obscurePassword,
                            ),
                            icon: Icon(
                              _obscurePassword
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                              size: 20,
                              color: PosColors.textMuted,
                            ),
                          ),
                        ),
                        validator: (v) {
                          final text = (v ?? '').trim();
                          if (text.isEmpty) return null;
                          if (text.length < 8) {
                            return 'စကားဝှက် အနည်းဆုံး ၈ လုံး ထည့်ပါ။';
                          }
                          return null;
                        },
                      ),
                      if (widget.canChangeRole) ...[
                        const SizedBox(height: 16),
                        const Text(
                          'ရာထူး (Role)',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: PosColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _RoleOptionCard(
                          role: UserRole.cashier,
                          title: 'ငွေကိုင် (Cashier)',
                          subtitle: 'အရောင်းနှင့် ငွေရှင်းကောင်တာ အသုံးပြုရန်',
                          selected: _role == UserRole.cashier,
                          onTap: _submitting
                              ? null
                              : () => setState(() => _role = UserRole.cashier),
                        ),
                        const SizedBox(height: 8),
                        _RoleOptionCard(
                          role: UserRole.inventoryStaff,
                          title: 'ကုန်ပစ္စည်းဝန်ထမ်း (Inventory)',
                          subtitle: 'ပစ္စည်းစာရင်းနှင့် လက်ကျန်စီမံရန်',
                          selected: _role == UserRole.inventoryStaff,
                          onTap: _submitting
                              ? null
                              : () => setState(
                                  () => _role = UserRole.inventoryStaff,
                                ),
                        ),
                        const SizedBox(height: 8),
                        _RoleOptionCard(
                          role: UserRole.branchManager,
                          title: 'ဆိုင်မန်နေဂျာ (Branch Manager)',
                          subtitle:
                              'လျှော့ဈေး၊ Void/Refund နှင့် အစီရင်ခံစာများ စီမံရန်',
                          selected: _role == UserRole.branchManager,
                          onTap: _submitting
                              ? null
                              : () => setState(
                                  () => _role = UserRole.branchManager,
                                ),
                        ),
                      ],
                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: PosColors.danger.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: PosColors.danger.withValues(alpha: 0.25),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.error_outline_rounded,
                                size: 18,
                                color: PosColors.danger,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _error!,
                                  style: const TextStyle(
                                    color: PosColors.danger,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),

            const Divider(height: 1, color: PosColors.border),
            // Modal footer
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _submitting
                          ? null
                          : () => Navigator.of(context).pop(),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                      ),
                      child: const Text('မလုပ်တော့ပါ'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      onPressed: _submitting ? null : _submit,
                      style: FilledButton.styleFrom(
                        backgroundColor: PosColors.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                      ),
                      child: _submitting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: Colors.white,
                              ),
                            )
                          : const Text(
                              'သိမ်းဆည်းမည်',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RoleOptionCard extends StatelessWidget {
  const _RoleOptionCard({
    required this.role,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final UserRole role;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final accent = _roleColor(role);
    return Material(
      color: selected
          ? accent.withValues(alpha: 0.12)
          : PosColors.surfaceMutedOf(context),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: selected ? accent : PosColors.borderOf(context),
          width: selected ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: selected ? 0.16 : 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(_roleIcon(role), size: 19, color: accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: selected ? accent : PosColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: PosColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                selected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_off_rounded,
                size: 20,
                color: selected ? accent : PosColors.borderStrong,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
