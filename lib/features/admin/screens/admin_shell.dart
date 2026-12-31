import 'package:flutter/material.dart';
import '../repositories/supabase_admin_repository.dart';
import '../../../widgets/addad_brand.dart';
import '../../../theme/addad_theme.dart';
import '../models/admin_models.dart';
import '../repositories/admin_repository.dart';
import 'admin_fleets_screen.dart';
import 'admin_news_screen.dart';
import 'admin_operations_reviews_screen.dart';
import 'admin_overview_screen.dart';
import 'admin_subscriptions_screen.dart';
import 'admin_team_audit_screen.dart';
import 'admin_users_screen.dart';
import 'admin_workshops_screen.dart';

class _AdminNavItem {
  const _AdminNavItem({
    required this.id,
    required this.label,
    required this.icon,
    required this.requiredPermission,
    required this.builder,
  });

  final String id;
  final String label;
  final IconData icon;
  final AdminPermission requiredPermission;
  final Widget Function(AdminRepository repo, AdminAccount actor) builder;
}

class AdminShell extends StatefulWidget {
  const AdminShell({
    super.key,
    required this.repository,
    required this.account,
    required this.onLoggedOut,
  });

  final AdminRepository repository;
  final AdminAccount account;
  final VoidCallback onLoggedOut;

  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  int _selectedIndex = 0;

  List<_AdminNavItem> get _allItems => [
        _AdminNavItem(
          id: 'overview',
          label: 'النظرة العامة',
          icon: Icons.dashboard_outlined,
          requiredPermission: AdminPermission.viewOverview,
          builder: (repo, actor) => AdminOverviewScreen(
            repository: repo,
            actor: actor,
            onOpenSection: _openSection,
          ),
        ),
        _AdminNavItem(
          id: 'workshops',
          label: 'الورش والمراكز',
          icon: Icons.store_mall_directory_outlined,
          requiredPermission: AdminPermission.viewWorkshops,
          builder: (repo, actor) =>
              AdminWorkshopsScreen(repository: repo, actor: actor),
        ),
        _AdminNavItem(
          id: 'fleets',
          label: 'الأساطيل',
          icon: Icons.local_shipping_outlined,
          requiredPermission: AdminPermission.viewWorkshops,
          builder: (repo, actor) =>
              AdminFleetsScreen(repository: repo, actor: actor),
        ),
        _AdminNavItem(
          id: 'users',
          label: 'المستخدمون',
          icon: Icons.people_outline,
          requiredPermission: AdminPermission.viewUsers,
          builder: (repo, actor) =>
              AdminUsersScreen(repository: repo, actor: actor),
        ),
        _AdminNavItem(
          id: 'subscriptions',
          label: 'الاشتراكات والباقات',
          icon: Icons.card_membership_outlined,
          requiredPermission: AdminPermission.viewSubscriptions,
          builder: (repo, actor) =>
              AdminSubscriptionsScreen(repository: repo, actor: actor),
        ),
        _AdminNavItem(
          id: 'news',
          label: 'آخر الأخبار',
          icon: Icons.campaign_outlined,
          requiredPermission: AdminPermission.viewNews,
          builder: (repo, actor) =>
              AdminNewsScreen(repository: repo, actor: actor),
        ),
        _AdminNavItem(
          id: 'operations',
          label: 'العمليات والتقييمات',
          icon: Icons.fact_check_outlined,
          requiredPermission: AdminPermission.viewOperations,
          builder: (repo, actor) =>
              AdminOperationsReviewsScreen(repository: repo, actor: actor),
        ),
        _AdminNavItem(
          id: 'team_audit',
          label: 'الإدارة والتدقيق',
          icon: Icons.admin_panel_settings_outlined,
          requiredPermission: AdminPermission.manageTeamAndSettings,
          builder: (repo, actor) =>
              AdminTeamAuditScreen(repository: repo, actor: actor),
        ),
      ];

  List<_AdminNavItem> get _allowedItems => _allItems
      .where((item) => widget.account.hasPermission(item.requiredPermission))
      .toList();

  void _openSection(String id) {
    final i = _allowedItems.indexWhere((item) => item.id == id);
    if (i >= 0) setState(() => _selectedIndex = i);
  }

  @override
  Widget build(BuildContext context) {
    final items = _allowedItems;
    final safeIndex =
        items.isEmpty ? 0 : _selectedIndex.clamp(0, items.length - 1);
    final activeItem = items.isEmpty ? null : items[safeIndex];
    final isWide = MediaQuery.sizeOf(context).width >= 880;
    final onServer = widget.repository is SupabaseAdminRepository;

    Future<void> logout() async {
      await widget.repository.logout();
      widget.onLoggedOut();
    }

    Widget sidebar({required bool inDrawer}) => _AdminSidebar(
          items: items,
          selectedIndex: safeIndex,
          account: widget.account,
          onServer: onServer,
          onSelected: (i) {
            setState(() => _selectedIndex = i);
            if (inDrawer) Navigator.of(context).pop();
          },
          onLogout: logout,
        );

    return Scaffold(
      // Wide: the sidebar is full height, as in the design. Narrow: a bar
      // opens it as a drawer.
      appBar: isWide
          ? null
          : AppBar(title: Text(activeItem?.label ?? 'لوحة الإدارة')),
      drawer: isWide
          ? null
          : Drawer(
              backgroundColor: AddadColors.petrol,
              child: SafeArea(child: sidebar(inDrawer: true)),
            ),
      body: Row(
        children: [
          if (isWide) SizedBox(width: 240, child: sidebar(inDrawer: false)),
          Expanded(
            child: activeItem == null
                ? const Center(
                    child: Text('لا توجد أقسام متاحة لهذا الحساب.'),
                  )
                : KeyedSubtree(
                    key: ValueKey(activeItem.id),
                    child: activeItem.builder(
                      widget.repository,
                      widget.account,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// Petrol sidebar from the design: logo, sections, the signed-in admin.
class _AdminSidebar extends StatelessWidget {
  const _AdminSidebar({
    required this.items,
    required this.selectedIndex,
    required this.account,
    required this.onServer,
    required this.onSelected,
    required this.onLogout,
  });

  final List<_AdminNavItem> items;
  final int selectedIndex;
  final AdminAccount account;
  final bool onServer;
  final ValueChanged<int> onSelected;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    const light = AddadColors.surface;
    const muted = Color(0xFF9FB8B6);
    return ColoredBox(
      color: AddadColors.petrol,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 24, 14, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 6),
              child: Row(
                children: [
                  AddadLogo(
                      size: 34, arcColor: light, dropColor: AddadColors.gold),
                  SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'عدّاد',
                        style: TextStyle(
                          color: light,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'لوحة الإدارة',
                        style: TextStyle(color: muted, fontSize: 11),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (!onServer) ...[
              const SizedBox(height: 14),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: AddadColors.statusSoonBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Text(
                  'الوضع المحلي: بيانات تجريبية على هذا الجهاز',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AddadColors.statusSoonText,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 24),
            Expanded(
              child: ListView(
                children: [
                  for (var i = 0; i < items.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Material(
                        color: i == selectedIndex
                            ? const Color(0x1FF3F6F5)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => onSelected(i),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 11,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  items[i].icon,
                                  size: 20,
                                  color: i == selectedIndex
                                      ? AddadColors.gold
                                      : muted,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    items[i].label,
                                    style: TextStyle(
                                      color: i == selectedIndex ? light : muted,
                                      fontSize: 14,
                                      fontWeight: i == selectedIndex
                                          ? FontWeight.w600
                                          : FontWeight.w400,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0x14F3F6F5),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      color: AddadColors.gold,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      account.displayName.isEmpty
                          ? 'م'
                          : account.displayName.characters.first,
                      style: const TextStyle(
                        color: AddadColors.petrol,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          account.displayName,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: light,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          account.role.arabicLabel,
                          style: const TextStyle(color: muted, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'تسجيل الخروج',
                    onPressed: onLogout,
                    icon: const Icon(Icons.logout, color: muted, size: 20),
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
