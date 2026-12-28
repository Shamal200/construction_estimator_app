import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/customer.dart';
import '../models/material_item.dart';
import '../models/project.dart';
import '../models/work_schedule_item.dart';
import '../providers/app_navigation_provider.dart';
import '../providers/auth_provider.dart';
import '../services/customer_service.dart';
import '../services/material_service.dart';
import '../services/project_service.dart';
import '../services/work_schedule_service.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final _projects = ProjectService();
  final _schedule = WorkScheduleService();
  final _materials = MaterialService();
  final _customers = CustomerService();

  void _message(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _editProject(String businessId, {Project? existing}) async {
    final customers = await _customers.watchCustomers(businessId).first;
    if (!mounted) {
      return;
    }
    final result = await showDialog<Project>(
      context: context,
      builder: (_) => _ProjectDialog(customers: customers, existing: existing),
    );
    if (result == null) {
      return;
    }
    try {
      if (existing == null) {
        await _projects.createProject(businessId: businessId, project: result);
      } else {
        await _projects.updateProject(businessId: businessId, project: result);
      }
      _message(existing == null ? 'Project created.' : 'Project updated.');
    } catch (error) {
      _message('Could not save project: $error');
    }
  }

  Future<void> _deleteProject(String businessId, Project project) async {
    final confirm = await _confirm(
      'Delete project?',
      'Delete "${project.name}"? This cannot be undone.',
    );
    if (!confirm) {
      return;
    }
    try {
      await _projects.deleteProject(
        businessId: businessId,
        projectId: project.id,
      );
      _message('Project deleted.');
    } catch (error) {
      _message('Could not delete project: $error');
    }
  }

  Future<void> _editSchedule(
    String businessId, {
    WorkScheduleItem? existing,
  }) async {
    final projects = await _projects.watchProjects(businessId).first;
    if (!mounted) {
      return;
    }
    final result = await showDialog<WorkScheduleItem>(
      context: context,
      builder: (_) => _ScheduleDialog(projects: projects, existing: existing),
    );
    if (result == null) {
      return;
    }
    try {
      if (existing == null) {
        await _schedule.createItem(businessId: businessId, item: result);
      } else {
        await _schedule.updateItem(businessId: businessId, item: result);
      }
      _message(
        existing == null ? 'Schedule item added.' : 'Schedule item updated.',
      );
    } catch (error) {
      _message('Could not save schedule item: $error');
    }
  }

  Future<void> _deleteSchedule(String businessId, WorkScheduleItem item) async {
    final confirm = await _confirm(
      'Delete schedule item?',
      'Delete "${item.title}"?',
    );
    if (!confirm) {
      return;
    }
    try {
      await _schedule.deleteItem(businessId: businessId, itemId: item.id);
      _message('Schedule item deleted.');
    } catch (error) {
      _message('Could not delete schedule item: $error');
    }
  }

  Future<bool> _confirm(String title, String message) async {
    return await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(title),
            content: Text(message),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Delete'),
              ),
            ],
          ),
        ) ??
        false;
  }

  @override
  Widget build(BuildContext context) {
    final business = context.watch<AuthProvider>().activeBusiness;
    if (business == null) {
      return const Center(child: Text('Please select a business.'));
    }
    final businessId = business.id;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1180),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Welcome back!',
                style: Theme.of(context).textTheme.headlineMedium
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 5),
              Text(
                'Manage your work at ${business.name}.',
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 22),
              LayoutBuilder(
                builder: (context, constraints) {
                  final columns = constraints.maxWidth >= 850 ? 2 : 1;
                  return GridView.count(
                    crossAxisCount: columns,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 16,
                    crossAxisSpacing: 16,
                    childAspectRatio: columns == 1 ? 1.75 : 1.55,
                    children: [
                      _ProjectsPanel(
                        stream: _projects.watchProjects(businessId),
                        onAdd: () => _editProject(businessId),
                        onEdit: (project) =>
                            _editProject(businessId, existing: project),
                        onDelete: (project) =>
                            _deleteProject(businessId, project),
                      ),
                      _SchedulePanel(
                        stream: _schedule.watchSchedule(businessId),
                        onAdd: () => _editSchedule(businessId),
                        onEdit: (item) =>
                            _editSchedule(businessId, existing: item),
                        onDelete: (item) => _deleteSchedule(businessId, item),
                      ),
                      _MaterialsPanel(
                        stream: _materials.watchMaterials(businessId),
                        onOpen: () =>
                            context.read<AppNavigationProvider>().setIndex(5),
                      ),
                      _QuickToolsPanel(
                        onSelect: (index) => context
                            .read<AppNavigationProvider>()
                            .setIndex(index),
                      ),
                    ],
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

class _Panel extends StatelessWidget {
  const _Panel({
    required this.title,
    required this.icon,
    required this.action,
    required this.child,
  });
  final String title;
  final IconData icon;
  final Widget action;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                action,
              ],
            ),
            const Divider(height: 20),
            Expanded(child: child),
          ],
        ),
      ),
    );
  }
}

class _ProjectsPanel extends StatelessWidget {
  const _ProjectsPanel({
    required this.stream,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
  });
  final Stream<List<Project>> stream;
  final VoidCallback onAdd;
  final ValueChanged<Project> onEdit;
  final ValueChanged<Project> onDelete;

  @override
  Widget build(BuildContext context) => _Panel(
    title: 'Active Projects',
    icon: Icons.folder_open_outlined,
    action: IconButton(
      tooltip: 'Add project',
      onPressed: onAdd,
      icon: const Icon(Icons.add_circle_outline),
    ),
    child: StreamBuilder<List<Project>>(
      stream: stream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _PanelMessage('Unable to load projects.\n${snapshot.error}');
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final rows = snapshot.data!
            .where(
              (p) =>
                  p.status.toLowerCase() != 'completed' &&
                  p.status.toLowerCase() != 'cancelled',
            )
            .take(5)
            .toList();
        if (rows.isEmpty) {
          return _EmptyPanel(
            message: 'No active projects yet.',
            action: 'Add project',
            onPressed: onAdd,
          );
        }
        return ListView.separated(
          itemCount: rows.length,
          separatorBuilder: (_, _) => const Divider(height: 1),
          itemBuilder: (context, index) {
            final project = rows[index];
            return ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(
                project.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                '${project.status} • Due ${_formatDate(project.expectedCompletionDate)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: PopupMenuButton<String>(
                onSelected: (value) =>
                    value == 'edit' ? onEdit(project) : onDelete(project),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Edit')),
                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            );
          },
        );
      },
    ),
  );
}

class _SchedulePanel extends StatelessWidget {
  const _SchedulePanel({
    required this.stream,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
  });
  final Stream<List<WorkScheduleItem>> stream;
  final VoidCallback onAdd;
  final ValueChanged<WorkScheduleItem> onEdit;
  final ValueChanged<WorkScheduleItem> onDelete;

  @override
  Widget build(BuildContext context) => _Panel(
    title: 'Work Schedule',
    icon: Icons.calendar_month_outlined,
    action: IconButton(
      tooltip: 'Add schedule item',
      onPressed: onAdd,
      icon: const Icon(Icons.add_circle_outline),
    ),
    child: StreamBuilder<List<WorkScheduleItem>>(
      stream: stream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _PanelMessage('Unable to load schedule.\n${snapshot.error}');
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final now = DateTime.now();
        final rows = snapshot.data!
            .where(
              (item) =>
                  item.status.toLowerCase() != 'completed' &&
                  !item.scheduledAt.isBefore(
                    DateTime(now.year, now.month, now.day),
                  ),
            )
            .take(5)
            .toList();
        if (rows.isEmpty) {
          return _EmptyPanel(
            message: 'Nothing scheduled yet.',
            action: 'Add schedule item',
            onPressed: onAdd,
          );
        }
        return ListView.separated(
          itemCount: rows.length,
          separatorBuilder: (_, _) => const Divider(height: 1),
          itemBuilder: (context, index) {
            final item = rows[index];
            return ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                radius: 17,
                child: Icon(_scheduleIcon(item.type), size: 17),
              ),
              title: Text(
                item.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                '${item.type} • ${_formatDateTime(item.scheduledAt)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: PopupMenuButton<String>(
                onSelected: (value) =>
                    value == 'edit' ? onEdit(item) : onDelete(item),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Edit')),
                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            );
          },
        );
      },
    ),
  );
}

class _MaterialsPanel extends StatelessWidget {
  const _MaterialsPanel({required this.stream, required this.onOpen});
  final Stream<List<MaterialItem>> stream;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => _Panel(
    title: 'Board Materials',
    icon: Icons.inventory_2_outlined,
    action: TextButton(onPressed: onOpen, child: const Text('Manage')),
    child: StreamBuilder<List<MaterialItem>>(
      stream: stream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _PanelMessage('Unable to load materials.\n${snapshot.error}');
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final active = snapshot.data!.where((item) => item.isActive).toList();
        if (active.isEmpty) {
          return _EmptyPanel(
            message: 'No active board materials added.',
            action: 'Manage boards',
            onPressed: onOpen,
          );
        }
        final shown = active.take(4).toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${active.length} active board ${active.length == 1 ? 'type' : 'types'}',
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            ...shown.map(
              (item) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        item.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      '${_number(item.thicknessMm)} mm',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
            const Spacer(),
            const Text(
              'Showing saved board specifications and prices, not stock quantities.',
              style: TextStyle(fontSize: 11, color: Colors.grey),
            ),
          ],
        );
      },
    ),
  );
}

class _QuickToolsPanel extends StatelessWidget {
  const _QuickToolsPanel({required this.onSelect});
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) => _Panel(
    title: 'Quick Tools',
    icon: Icons.dashboard_customize_outlined,
    action: const SizedBox.shrink(),
    child: Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _ToolChip(
          label: 'Customers',
          icon: Icons.people_outline,
          onTap: () => onSelect(1),
        ),
        _ToolChip(
          label: 'Quotations',
          icon: Icons.receipt_long_outlined,
          onTap: () => onSelect(2),
        ),
        _ToolChip(
          label: 'Invoices',
          icon: Icons.request_quote_outlined,
          onTap: () => onSelect(3),
        ),
        _ToolChip(
          label: 'Settings',
          icon: Icons.settings_outlined,
          onTap: () => onSelect(6),
        ),
        _ToolChip(
          label: 'Board Calculator',
          icon: Icons.view_quilt_outlined,
          onTap: () => onSelect(7),
        ),
        _ToolChip(
          label: 'Kitchen Designer',
          icon: Icons.kitchen_outlined,
          onTap: () => onSelect(8),
        ),
      ],
    ),
  );
}

class _ToolChip extends StatelessWidget {
  const _ToolChip({
    required this.label,
    required this.icon,
    required this.onTap,
  });
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => ActionChip(
    avatar: Icon(icon, size: 17),
    label: Text(label),
    onPressed: onTap,
  );
}

class _ProjectDialog extends StatefulWidget {
  const _ProjectDialog({required this.customers, this.existing});
  final List<Customer> customers;
  final Project? existing;
  @override
  State<_ProjectDialog> createState() => _ProjectDialogState();
}

class _ProjectDialogState extends State<_ProjectDialog> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _address;
  late final TextEditingController _description;
  late final TextEditingController _notes;
  late String _customerId;
  late String _status;
  late DateTime _start;
  late DateTime _due;
  static const _statuses = [
    'Planning',
    'In Progress',
    'On Hold',
    'Completed',
    'Cancelled',
  ];

  @override
  void initState() {
    super.initState();
    final p = widget.existing;
    _name = TextEditingController(text: p?.name ?? '');
    _address = TextEditingController(text: p?.address ?? '');
    _description = TextEditingController(text: p?.description ?? '');
    _notes = TextEditingController(text: p?.notes ?? '');
    _customerId = widget.customers.any((c) => c.id == p?.customerId)
        ? p!.customerId
        : (widget.customers.isNotEmpty ? widget.customers.first.id : '');
    _status = p?.status ?? 'Planning';
    _start = p?.startDate ?? DateTime.now();
    _due =
        p?.expectedCompletionDate ??
        DateTime.now().add(const Duration(days: 30));
  }

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    _description.dispose();
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.existing == null ? 'Add project' : 'Edit project'),
    content: SizedBox(
      width: 460,
      child: SingleChildScrollView(
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Project name'),
                validator: (v) => v == null || v.trim().isEmpty
                    ? 'Enter a project name'
                    : null,
              ),
              const SizedBox(height: 10),
              if (widget.customers.isEmpty)
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Add a customer before creating a project.'),
                )
              else
                DropdownButtonFormField<String>(
                  initialValue: widget.customers.any((c) => c.id == _customerId)
                      ? _customerId
                      : widget.customers.first.id,
                  decoration: const InputDecoration(labelText: 'Customer'),
                  items: widget.customers
                      .map(
                        (c) => DropdownMenuItem(
                          value: c.id,
                          child: Text(
                            '${c.customerNumber} • ${c.fullName}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      setState(() => _customerId = v);
                    }
                  },
                ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _address,
                decoration: const InputDecoration(labelText: 'Site address'),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _status,
                decoration: const InputDecoration(labelText: 'Status'),
                items: _statuses
                    .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) {
                    setState(() => _status = v);
                  }
                },
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final d = await showDatePicker(
                          context: context,
                          initialDate: _start,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2100),
                        );
                        if (d != null) {
                          setState(() => _start = d);
                        }
                      },
                      icon: const Icon(Icons.event),
                      label: Text('Start ${_formatDate(_start)}'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final d = await showDatePicker(
                          context: context,
                          initialDate: _due.isBefore(_start) ? _start : _due,
                          firstDate: _start,
                          lastDate: DateTime(2100),
                        );
                        if (d != null) {
                          setState(() => _due = d);
                        }
                      },
                      icon: const Icon(Icons.flag_outlined),
                      label: Text('Due ${_formatDate(_due)}'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _description,
                decoration: const InputDecoration(labelText: 'Description'),
                minLines: 2,
                maxLines: 3,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _notes,
                decoration: const InputDecoration(labelText: 'Notes'),
                minLines: 2,
                maxLines: 3,
              ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _save, child: const Text('Save')),
    ],
  );

  void _save() {
    if (!_form.currentState!.validate()) {
      return;
    }
    if (widget.customers.isEmpty) {
      return;
    }
    Navigator.pop(
      context,
      Project(
        id: widget.existing?.id ?? '',
        name: _name.text.trim(),
        customerId: _customerId,
        address: _address.text.trim(),
        startDate: _start,
        expectedCompletionDate: _due,
        status: _status,
        description: _description.text.trim(),
        quotationId: widget.existing?.quotationId ?? '',
        invoiceId: widget.existing?.invoiceId ?? '',
        notes: _notes.text.trim(),
      ),
    );
  }
}

class _ScheduleDialog extends StatefulWidget {
  const _ScheduleDialog({required this.projects, this.existing});
  final List<Project> projects;
  final WorkScheduleItem? existing;
  @override
  State<_ScheduleDialog> createState() => _ScheduleDialogState();
}

class _ScheduleDialogState extends State<_ScheduleDialog> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _notes;
  late String _type;
  late String _status;
  late String _projectId;
  late DateTime _date;
  late TimeOfDay _time;
  static const _types = [
    'Installation',
    'Site Visit',
    'Delivery',
    'Deadline',
    'Other',
  ];
  static const _statuses = [
    'Scheduled',
    'In Progress',
    'Completed',
    'Cancelled',
  ];

  @override
  void initState() {
    super.initState();
    final item = widget.existing;
    _title = TextEditingController(text: item?.title ?? '');
    _notes = TextEditingController(text: item?.notes ?? '');
    _type = item?.type ?? 'Installation';
    _status = item?.status ?? 'Scheduled';
    _projectId = item?.projectId ?? '';
    _date = item?.scheduledAt ?? DateTime.now();
    _time = TimeOfDay.fromDateTime(_date);
  }

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.existing == null ? 'Add work schedule' : 'Edit work schedule',
    ),
    content: SizedBox(
      width: 440,
      child: SingleChildScrollView(
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _title,
                decoration: const InputDecoration(labelText: 'Task / event'),
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'Enter a title' : null,
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _type,
                decoration: const InputDecoration(labelText: 'Type'),
                items: _types
                    .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) {
                    setState(() => _type = v);
                  }
                },
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _status,
                decoration: const InputDecoration(labelText: 'Status'),
                items: _statuses
                    .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) {
                    setState(() => _status = v);
                  }
                },
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: widget.projects.any((p) => p.id == _projectId)
                    ? _projectId
                    : '',
                decoration: const InputDecoration(
                  labelText: 'Linked project (optional)',
                ),
                items: [
                  const DropdownMenuItem(
                    value: '',
                    child: Text('No project selected'),
                  ),
                  ...widget.projects.map(
                    (p) => DropdownMenuItem(
                      value: p.id,
                      child: Text(p.name, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) {
                    setState(() => _projectId = v);
                  }
                },
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final d = await showDatePicker(
                          context: context,
                          initialDate: _date,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2100),
                        );
                        if (d != null) {
                          setState(
                            () => _date = DateTime(
                              d.year,
                              d.month,
                              d.day,
                              _time.hour,
                              _time.minute,
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.event),
                      label: Text(_formatDate(_date)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final t = await showTimePicker(
                          context: context,
                          initialTime: _time,
                        );
                        if (t != null) {
                          setState(() {
                            _time = t;
                            _date = DateTime(
                              _date.year,
                              _date.month,
                              _date.day,
                              t.hour,
                              t.minute,
                            );
                          });
                        }
                      },
                      icon: const Icon(Icons.schedule),
                      label: Text(_time.format(context)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _notes,
                decoration: const InputDecoration(labelText: 'Notes'),
                minLines: 2,
                maxLines: 3,
              ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          if (!_form.currentState!.validate()) {
            return;
          }
          Navigator.pop(
            context,
            WorkScheduleItem(
              id: widget.existing?.id ?? '',
              title: _title.text.trim(),
              type: _type,
              scheduledAt: _date,
              status: _status,
              projectId: _projectId,
              notes: _notes.text.trim(),
            ),
          );
        },
        child: const Text('Save'),
      ),
    ],
  );
}

class _EmptyPanel extends StatelessWidget {
  const _EmptyPanel({
    required this.message,
    required this.action,
    required this.onPressed,
  });
  final String message;
  final String action;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(message, textAlign: TextAlign.center),
        const SizedBox(height: 8),
        TextButton.icon(
          onPressed: onPressed,
          icon: const Icon(Icons.add),
          label: Text(action),
        ),
      ],
    ),
  );
}

class _PanelMessage extends StatelessWidget {
  const _PanelMessage(this.message);
  final String message;
  @override
  Widget build(BuildContext context) =>
      Center(child: Text(message, textAlign: TextAlign.center));
}

String _formatDate(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
String _formatDateTime(DateTime date) =>
    '${_formatDate(date)} ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
String _number(double value) => value.toStringAsFixed(value % 1 == 0 ? 0 : 1);
IconData _scheduleIcon(String type) => switch (type) {
  'Installation' => Icons.handyman_outlined,
  'Site Visit' => Icons.location_on_outlined,
  'Delivery' => Icons.local_shipping_outlined,
  'Deadline' => Icons.flag_outlined,
  _ => Icons.event_outlined,
};
