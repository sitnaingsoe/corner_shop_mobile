import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/remote/dio_auth_api_client.dart';
import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/shop_entities.dart';
import '../../domain/errors/pos_failure.dart';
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

class StaffManagementDialog extends ConsumerStatefulWidget {
  const StaffManagementDialog({super.key});

  @override
  ConsumerState<StaffManagementDialog> createState() =>
      _StaffManagementDialogState();
}

class _StaffManagementDialogState extends ConsumerState<StaffManagementDialog> {
  List<TenantStaffAccount> _members = const [];
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadMembers());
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

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authNotifierProvider);
    final session = auth.session;
    final isOwner = session?.role == UserRole.owner;
    final isLive = _isLiveMode;
    final maxStaff = auth.license?.maxStaff;
    final activeCount = _members.where((m) => !m.isSuspended).length;
    final quotaReached = maxStaff != null && activeCount >= maxStaff;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 680),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.groups_outlined, color: PosColors.primary),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'ဝန်ထမ်းစီမံခန့်ခွဲမှု',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (isLive)
                    IconButton(
                      tooltip: 'ပြန်လည်စစ်ဆေးမည်',
                      onPressed: _loading || _busy ? null : _loadMembers,
                      icon: const Icon(Icons.refresh),
                    ),
                  IconButton(
                    tooltip: 'ပိတ်မည်',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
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
                          : PosColors.primary.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: quotaReached
                            ? PosColors.danger.withValues(alpha: 0.35)
                            : PosColors.primary.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Text(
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
                  ),
                  if (isOwner)
                    FilledButton.icon(
                      key: const Key('add_staff_button'),
                      onPressed: (!isLive || _busy || quotaReached)
                          ? null
                          : _openAddStaffDialog,
                      icon: const Icon(Icons.person_add_alt_1, size: 18),
                      label: const Text('ဝန်ထမ်းအသစ်'),
                    ),
                ],
              ),
              if (!isLive) ...[
                const SizedBox(height: 10),
                Container(
                  key: const Key('staff_demo_banner'),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: PosColors.surfaceMuted,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: PosColors.border),
                  ),
                  child: const Row(
                    children: [
                      Icon(
                        Icons.info_outline,
                        size: 18,
                        color: PosColors.textSecondary,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Demo စမ်းသုံးမုဒ်တွင် နမူနာဝန်ထမ်းများကိုသာ ပြသထားပါသည်။ ဝန်ထမ်းအသစ်ထည့်ရန် Live Server အကောင့်ဖြင့် ဝင်ရောက်ပါ။',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: PosColors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (quotaReached && isLive) ...[
                const SizedBox(height: 8),
                const Text(
                  'Plan သတ်မှတ်ထားသော ဝန်ထမ်းအရေအတွက် ပြည့်နေပါပြီ။ ထပ်တိုးရန် Platform Admin သို့ ဆက်သွယ်ပါ။',
                  style: TextStyle(fontSize: 12, color: PosColors.danger),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: PosColors.danger.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    _error!,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: PosColors.danger,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Flexible(
                child: _loading
                    ? const Center(
                        child: Padding(
                          padding: EdgeInsets.all(32),
                          child: CircularProgressIndicator(),
                        ),
                      )
                    : _members.isEmpty
                    ? const Center(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: Text(
                            'ဝန်ထမ်းစာရင်း မရှိသေးပါ။',
                            style: TextStyle(color: PosColors.textSecondary),
                          ),
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        itemCount: _members.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final member = _members[index];
                          final isSelf = member.userId == session?.userId;
                          final canManageRow =
                              isLive &&
                              isOwner &&
                              !isSelf &&
                              member.role != UserRole.owner;
                          return _StaffRowCard(
                            member: member,
                            isSelf: isSelf,
                            canManage: canManageRow && !_busy,
                            onChangeRole: (newRole) =>
                                _updateMember(member, role: newRole),
                            onToggleSuspend: () => _updateMember(
                              member,
                              status: member.isSuspended
                                  ? 'ACTIVE'
                                  : 'SUSPENDED',
                            ),
                          );
                        },
                      ),
              ),
            ],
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
    required this.canManage,
    required this.onChangeRole,
    required this.onToggleSuspend,
  });

  final TenantStaffAccount member;
  final bool isSelf;
  final bool canManage;
  final ValueChanged<UserRole> onChangeRole;
  final VoidCallback onToggleSuspend;

  @override
  Widget build(BuildContext context) {
    final initial = member.fullName.trim().isNotEmpty
        ? member.fullName.trim().substring(0, 1).toUpperCase()
        : '?';

    return Material(
      color: PosColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: PosColors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: member.isSuspended
                  ? PosColors.danger.withValues(alpha: 0.12)
                  : PosColors.primary.withValues(alpha: 0.12),
              child: Text(
                initial,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: member.isSuspended
                      ? PosColors.danger
                      : PosColors.primary,
                ),
              ),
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
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (isSelf) ...[
                        const SizedBox(width: 6),
                        const Text(
                          '(လက်ရှိ)',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: PosColors.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    member.phone != null && member.phone!.isNotEmpty
                        ? '${member.email} · ${member.phone}'
                        : member.email,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: PosColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      _StatusChip(
                        label: member.role.label,
                        color: PosColors.primary,
                      ),
                      _StatusChip(
                        label: member.isSuspended
                            ? 'ယာယီပိတ်ထား'
                            : 'အသုံးပြုနိုင်',
                        color: member.isSuspended
                            ? PosColors.danger
                            : PosColors.success,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (canManage)
              PopupMenuButton<String>(
                tooltip: 'ဝန်ထမ်းစီမံရန်',
                onSelected: (action) {
                  switch (action) {
                    case 'role_manager':
                      onChangeRole(UserRole.branchManager);
                    case 'role_cashier':
                      onChangeRole(UserRole.cashier);
                    case 'role_inventory':
                      onChangeRole(UserRole.inventoryStaff);
                    case 'toggle_status':
                      onToggleSuspend();
                  }
                },
                itemBuilder: (_) => [
                  if (member.role != UserRole.branchManager)
                    const PopupMenuItem(
                      value: 'role_manager',
                      child: Text('ဆိုင်မန်နေဂျာ ပြောင်းမည်'),
                    ),
                  if (member.role != UserRole.cashier)
                    const PopupMenuItem(
                      value: 'role_cashier',
                      child: Text('ငွေကိုင် ပြောင်းမည်'),
                    ),
                  if (member.role != UserRole.inventoryStaff)
                    const PopupMenuItem(
                      value: 'role_inventory',
                      child: Text('ကုန်ပစ္စည်းဝန်ထမ်း ပြောင်းမည်'),
                    ),
                  const PopupMenuDivider(),
                  PopupMenuItem(
                    value: 'toggle_status',
                    child: Text(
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
  const _StatusChip({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color,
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
  UserRole _role = UserRole.cashier;
  bool _obscurePassword = true;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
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
      final created = await ref
          .read(dioAuthApiClientProvider)
          .createStaffMember(
            token: widget.session.token,
            tenantId: widget.session.shop.id,
            fullName: _nameCtrl.text,
            email: _emailCtrl.text,
            phone: _phoneCtrl.text,
            password: _passwordCtrl.text,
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

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('ဝန်ထမ်းအသစ် ထည့်သွင်းရန်'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _nameCtrl,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'အမည် *',
                    prefixIcon: Icon(Icons.person_outline),
                  ),
                  validator: (v) {
                    if (v == null || v.trim().length < 2) {
                      return 'ဝန်ထမ်းအမည် အနည်းဆုံး ၂ လုံး ထည့်ပါ။';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'အီးမေးလ် *',
                    prefixIcon: Icon(Icons.email_outlined),
                  ),
                  validator: (v) {
                    final text = (v ?? '').trim();
                    if (text.isEmpty || !text.contains('@')) {
                      return 'မှန်ကန်သော အီးမေးလ် ထည့်ပါ။';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _phoneCtrl,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'ဖုန်းနံပါတ် (မဖြစ်မနေမဟုတ်)',
                    prefixIcon: Icon(Icons.phone_outlined),
                  ),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _passwordCtrl,
                  obscureText: _obscurePassword,
                  decoration: InputDecoration(
                    labelText: 'စကားဝှက် (အနည်းဆုံး ၈ လုံး) *',
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      onPressed: () => setState(
                        () => _obscurePassword = !_obscurePassword,
                      ),
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                  ),
                  validator: (v) {
                    if (v == null || v.length < 8) {
                      return 'စကားဝှက် အနည်းဆုံး ၈ လုံး ထည့်ပါ။';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<UserRole>(
                  initialValue: _role,
                  decoration: const InputDecoration(
                    labelText: 'ရာထူး (Role)',
                    prefixIcon: Icon(Icons.badge_outlined),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: UserRole.cashier,
                      child: Text('ငွေကိုင် (Cashier)'),
                    ),
                    DropdownMenuItem(
                      value: UserRole.inventoryStaff,
                      child: Text('ကုန်ပစ္စည်းဝန်ထမ်း (Inventory)'),
                    ),
                    DropdownMenuItem(
                      value: UserRole.branchManager,
                      child: Text('ဆိုင်မန်နေဂျာ (Branch Manager)'),
                    ),
                  ],
                  onChanged: _submitting
                      ? null
                      : (v) {
                          if (v != null) setState(() => _role = v);
                        },
                ),
                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _error!,
                    style: const TextStyle(
                      color: PosColors.danger,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: const Text('မလုပ်တော့ပါ'),
        ),
        FilledButton(
          onPressed: _submitting ? null : _submit,
          child: _submitting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('ထည့်သွင်းမည်'),
        ),
      ],
    );
  }
}
