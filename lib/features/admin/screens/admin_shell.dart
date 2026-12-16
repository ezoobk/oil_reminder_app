import 'package:flutter/material.dart';
import '../models/admin_models.dart';
import '../repositories/admin_repository.dart';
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

  static final List<_AdminNavItem> _allItems = [
    _AdminNavItem(
      id: 'overview',
      label: 'النظرة العامة',
      icon: Icons.dashboard_outlined,
      requiredPermission: AdminPermission.viewOverview,
      builder: (repo, actor) =>
          AdminOverviewScreen(repository: repo, actor: actor),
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

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final items = _allowedItems;
    final safeIndex =
        items.isEmpty ? 0 : _selectedIndex.clamp(0, items.length - 1);
    final activeItem = items.isEmpty ? null : items[safeIndex];
    final isWide = MediaQuery.sizeOf(context).width >= 880;

    return Scaffold(
      appBar: AppBar(
        title: Text(activeItem?.label ?? 'لوحة التحكم'),
        actions: [
          Container(
            margin: const EdgeInsets.symmetric(vertical: 10),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: colorScheme.secondaryContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.storage_outlined,
                  size: 16,
                  color: colorScheme.onSecondaryContainer,
                ),
                const SizedBox(width: 6),
                Text(
                  'الوضع المحلي',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onSecondaryContainer,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Chip(
            avatar: const Icon(Icons.verified_user_outlined, size: 16),
            label: Text(
              '${widget.account.displayName} (${widget.account.role.arabicLabel})',
            ),
          ),
          const SizedBox(width: 6),
          IconButton(
            tooltip: 'تسجيل الخروج',
            onPressed: () async {
              await widget.repository.logout();
              widget.onLoggedOut();
            },
            icon: const Icon(Icons.logout),
          ),
          const SizedBox(width: 8),
        ],
      ),
      drawer: isWide
          ? null
          : Drawer(
              child: SafeArea(
                child: ListView(
                  children: [
                    DrawerHeader(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Text(
                            widget.account.displayName,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          Text(widget.account.role.arabicLabel),
                        ],
                      ),
                    ),
                    for (int i = 0; i < items.length; i++)
                      ListTile(
                        leading: Icon(items[i].icon),
                        title: Text(items[i].label),
                        selected: i == safeIndex,
                        onTap: () {
                          setState(() => _selectedIndex = i);
                          Navigator.of(context).pop();
                        },
                      ),
                  ],
                ),
              ),
            ),
      body: Row(
        children: [
          if (isWide)
            NavigationRail(
              extended: MediaQuery.sizeOf(context).width >= 1120,
              selectedIndex: safeIndex,
              onDestinationSelected: (i) => setState(() => _selectedIndex = i),
              destinations: items
                  .map(
                    (item) => NavigationRailDestination(
                      icon: Icon(item.icon),
                      label: Text(item.label),
                    ),
                  )
                  .toList(),
            ),
          if (isWide) const VerticalDivider(width: 1),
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
