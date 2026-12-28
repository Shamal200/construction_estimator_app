import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/app_navigation_provider.dart';
import '../providers/auth_provider.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final business = context.watch<AuthProvider>().activeBusiness;

    final widgets = [
      _DashboardItem(
        title: 'Active Projects',
        subtitle: 'View and manage ongoing jobs',
        icon: Icons.folder_open_outlined,
        destination: null,
        comingSoon: true,
      ),
      _DashboardItem(
        title: 'Materials',
        subtitle: 'Manage board materials',
        icon: Icons.inventory_2_outlined,
        destination: 5,
      ),
      _DashboardItem(
        title: 'Work Schedule',
        subtitle: 'Manage upcoming work',
        icon: Icons.calendar_month_outlined,
        destination: null,
        comingSoon: true,
      ),
      _DashboardItem(
        title: 'Quick Tools',
        subtitle: 'Calculators and design tools',
        icon: Icons.dashboard_customize_outlined,
        destination: null,
        showTools: true,
      ),
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 8),
              Text(
                'Welcome back!',
                style: Theme.of(context).textTheme.headlineMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                business == null
                    ? 'Manage your work from one place.'
                    : 'Welcome to ${business.name}. Manage your work from one place.',
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 30),
              LayoutBuilder(
                builder: (context, constraints) {
                  final columns = constraints.maxWidth >= 850
                      ? 4
                      : constraints.maxWidth >= 520
                      ? 2
                      : 1;

                  return GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: widgets.length,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      crossAxisSpacing: 16,
                      mainAxisSpacing: 16,
                      childAspectRatio: columns == 1 ? 3.0 : 1.35,
                    ),
                    itemBuilder: (context, index) {
                      return _DashboardCard(item: widgets[index]);
                    },
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DashboardItem {
  const _DashboardItem({
    required this.title,
    required this.subtitle,
    required this.icon,
    this.destination,
    this.comingSoon = false,
    this.showTools = false,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final int? destination;
  final bool comingSoon;
  final bool showTools;
}

class _DashboardCard extends StatelessWidget {
  const _DashboardCard({required this.item});

  final _DashboardItem item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          if (item.showTools) {
            _showQuickTools(context);
          } else if (item.destination != null) {
            context.read<AppNavigationProvider>().setIndex(item.destination!);
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('${item.title} is not available yet.')),
            );
          }
        },
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: theme.colorScheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  item.icon,
                  color: theme.colorScheme.onSecondaryContainer,
                  size: 25,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item.subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                item.comingSoon ? Icons.more_horiz : Icons.chevron_right,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

void _showQuickTools(BuildContext context) {
  const tools = [
    (label: 'Customers', icon: Icons.people_outline, index: 1),
    (label: 'Quotations', icon: Icons.receipt_long_outlined, index: 2),
    (label: 'Invoices', icon: Icons.request_quote_outlined, index: 3),
    (label: 'Board Calculator', icon: Icons.view_quilt_outlined, index: 7),
    (label: 'Kitchen Designer', icon: Icons.kitchen_outlined, index: 8),
  ];

  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Quick Tools',
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              ...tools.map(
                (tool) => ListTile(
                  leading: Icon(tool.icon),
                  title: Text(tool.label),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    context.read<AppNavigationProvider>().setIndex(tool.index);
                  },
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
