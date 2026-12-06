
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../providers/auth_provider.dart';

class KitchenDesignerScreen extends StatefulWidget {
  const KitchenDesignerScreen({super.key});

  @override
  State<KitchenDesignerScreen> createState() =>
      _KitchenDesignerScreenState();
}

class _KitchenDesignerScreenState
    extends State<KitchenDesignerScreen> {
  final FirebaseFirestore _firestore =
      FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> _projects(
    String businessId,
  ) {
    return _firestore
        .collection('businesses')
        .doc(businessId)
        .collection('projects');
  }

  @override
  Widget build(BuildContext context) {
    final businessId = context
        .watch<AuthProvider>()
        .profile
        ?.activeBusinessId;

    if (businessId == null || businessId.isEmpty) {
      return const Center(
        child: Text('Please select an active business.'),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment:
                      CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Kitchen Designer',
                      style: Theme.of(context)
                          .textTheme
                          .headlineSmall,
                    ),
                    const SizedBox(height: 5),
                    const Text(
                      'Create kitchen layouts and arrange cabinets '
                      'using millimetre measurements.',
                    ),
                  ],
                ),
              ),
              FilledButton.icon(
                onPressed: () => _createProject(businessId),
                icon: const Icon(Icons.add),
                label: const Text('New kitchen'),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Expanded(
            child: StreamBuilder<
                QuerySnapshot<Map<String, dynamic>>>(
              stream: _projects(businessId).snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: Text(
                      'Unable to load projects: '
                      '${snapshot.error}',
                    ),
                  );
                }

                if (!snapshot.hasData) {
                  return const Center(
                    child: CircularProgressIndicator(),
                  );
                }

                final documents =
                    snapshot.data!.docs.where((doc) {
                  return doc.data()['kitchenDesign'] is Map;
                }).toList();

                if (documents.isEmpty) {
                  return _EmptyKitchenState(
                    onCreate: () =>
                        _createProject(businessId),
                  );
                }

                return ListView.separated(
                  itemCount: documents.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final document = documents[index];
                    final data = document.data();

                    final design =
                        Map<String, dynamic>.from(
                      data['kitchenDesign'] as Map,
                    );

                    final walls =
                        (design['walls'] as List? ?? [])
                            .whereType<Map>()
                            .toList();

                    final cabinetCount =
                        walls.fold<int>(0, (total, wall) {
                      return total +
                          ((wall['cabinets'] as List? ?? [])
                              .length);
                    });

                    return Card(
                      child: ListTile(
                        leading: const CircleAvatar(
                          child: Icon(Icons.kitchen),
                        ),
                        title: Text(
                          data['name'] as String? ??
                              'Kitchen project',
                        ),
                        subtitle: Text(
                          '${walls.length} walls • '
                          '$cabinetCount cabinets',
                        ),
                        trailing:
                            const Icon(Icons.chevron_right),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  KitchenProjectEditorScreen(
                                businessId: businessId,
                                projectId: document.id,
                              ),
                            ),
                          );
                        },
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _createProject(String businessId) async {
    final controller = TextEditingController();

    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Create kitchen project'),
          content: TextField(
            controller: controller,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Kitchen / project name',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () =>
                  Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(
                dialogContext,
                controller.text.trim(),
              ),
              child: const Text('Create'),
            ),
          ],
        );
      },
    );

    controller.dispose();

    if (name == null || name.trim().isEmpty || !mounted) {
      return;
    }

    final id = const Uuid().v4();
    final now = DateTime.now().toIso8601String();

    await _projects(businessId).doc(id).set({
      'id': id,
      'name': name.trim(),
      'customerId': '',
      'address': '',
      'startDate': now,
      'expectedCompletionDate': now,
      'status': 'Planning',
      'description': 'Kitchen design project',
      'quotationId': '',
      'invoiceId': '',
      'notes': '',
      'kitchenDesign': {
        'version': 1,
        'units': 'mm',
        'clearance': 600,
        'walls': <Map<String, dynamic>>[],
      },
      'updatedAt': now,
    });

    if (!mounted) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => KitchenProjectEditorScreen(
          businessId: businessId,
          projectId: id,
        ),
      ),
    );
  }
}

class _EmptyKitchenState extends StatelessWidget {
  const _EmptyKitchenState({
    required this.onCreate,
  });

  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.kitchen_outlined,
            size: 65,
          ),
          const SizedBox(height: 15),
          Text(
            'No kitchen designs yet',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          const Text(
            'Create your first kitchen project.',
          ),
          const SizedBox(height: 15),
          FilledButton.icon(
            onPressed: onCreate,
            icon: const Icon(Icons.add),
            label: const Text('Create kitchen'),
          ),
        ],
      ),
    );
  }
}

class KitchenProjectEditorScreen extends StatefulWidget {
  const KitchenProjectEditorScreen({
    super.key,
    required this.businessId,
    required this.projectId,
  });

  final String businessId;
  final String projectId;

  @override
  State<KitchenProjectEditorScreen> createState() =>
      _KitchenProjectEditorScreenState();
}

class _KitchenProjectEditorScreenState
    extends State<KitchenProjectEditorScreen> {
  final FirebaseFirestore _firestore =
      FirebaseFirestore.instance;

  DocumentReference<Map<String, dynamic>> get _projectRef {
    return _firestore
        .collection('businesses')
        .doc(widget.businessId)
        .collection('projects')
        .doc(widget.projectId);
  }

  String? _selectedWallId;

  Future<List<Map<String, dynamic>>> _readWalls() async {
    final document = await _projectRef.get();

    final design = Map<String, dynamic>.from(
      document.data()?['kitchenDesign'] as Map? ??
          const {},
    );

    return (design['walls'] as List? ?? [])
        .whereType<Map>()
        .map((wall) => Map<String, dynamic>.from(wall))
        .toList();
  }

  Future<void> _saveWalls(
    List<Map<String, dynamic>> walls,
  ) async {
    final document = await _projectRef.get();
    final existing = Map<String, dynamic>.from(
      document.data()?['kitchenDesign'] as Map? ?? const {},
    );
    await _projectRef.update({
      'kitchenDesign': {
        ...existing,
        'version': 1,
        'units': 'mm',
        'clearance': (existing['clearance'] as num?)?.toDouble() ?? 600,
        'walls': walls,
      },
      'updatedAt': DateTime.now().toIso8601String(),
    });
  }

  Future<void> _saveClearance(double clearance) async {
    final document = await _projectRef.get();
    final existing = Map<String, dynamic>.from(
      document.data()?['kitchenDesign'] as Map? ?? const {},
    );
    await _projectRef.update({
      'kitchenDesign': {
        ...existing,
        'version': 1,
        'units': 'mm',
        'clearance': clearance,
      },
      'updatedAt': DateTime.now().toIso8601String(),
    });
  }

  Future<void> _saveOverheadAlignment(
    Map<String, dynamic> wall,
    String alignment,
  ) async {
    final walls = await _readWalls();
    final index = walls.indexWhere((item) => item['id'] == wall['id']);
    if (index == -1) return;

    walls[index] = {
      ...walls[index],
      'overheadAlignment': alignment,
    };
    await _saveWalls(walls);
  }

  Future<void> _editClearance(double current) async {
    final controller = TextEditingController(
      text: current.toStringAsFixed(0),
    );
    final value = await showDialog<double>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Working clearance'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Gap between base and overhead (mm)',
            helperText: 'Company default: 600 mm',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final parsed = double.tryParse(controller.text.trim());
              if (parsed == null || parsed < 0) return;
              Navigator.pop(dialogContext, parsed);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value != null) await _saveClearance(value);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Kitchen layout'),
      ),
      body: StreamBuilder<
          DocumentSnapshot<Map<String, dynamic>>>(
        stream: _projectRef.snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Text('Error: ${snapshot.error}'),
            );
          }

          if (!snapshot.hasData) {
            return const Center(
              child: CircularProgressIndicator(),
            );
          }

          final data = snapshot.data!.data();

          if (data == null) {
            return const Center(
              child: Text('Project not found.'),
            );
          }

          final design = Map<String, dynamic>.from(
            data['kitchenDesign'] as Map? ?? const {},
          );

          final walls =
              (design['walls'] as List? ?? [])
                  .whereType<Map>()
                  .map((wall) =>
                      Map<String, dynamic>.from(wall))
                  .toList();

          Map<String, dynamic>? selectedWall;

          for (final wall in walls) {
            if (wall['id'] == _selectedWallId) {
              selectedWall = wall;
              break;
            }
          }

          selectedWall ??=
              walls.isEmpty ? null : walls.first;

          return LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 850;

              final wallPanel = _WallsPanel(
                walls: walls,
                selectedWallId:
                    selectedWall?['id'] as String?,
                onSelect: (id) {
                  setState(() => _selectedWallId = id);
                },
                onAdd: _addWall,
                onEdit: _editWall,
                onDelete: _deleteWall,
              );

              final clearance =
                  (design['clearance'] as num?)?.toDouble() ?? 600;

              final elevation = _WallElevation(
                wall: selectedWall,
                clearance: clearance,
                onEditClearance: () => _editClearance(clearance),
                onAlignmentChanged: selectedWall == null
                    ? null
                    : (value) {
                        if (value != null) {
                          _saveOverheadAlignment(selectedWall!, value);
                        }
                      },
                onAddCabinet: selectedWall == null
                    ? null
                    : () => _addCabinet(selectedWall!),
                onDeleteCabinet: selectedWall == null
                    ? null
                    : (cabinet) => _deleteCabinet(
                          selectedWall!,
                          cabinet,
                        ),
              );

              if (wide) {
                return Row(
                  children: [
                    SizedBox(
                      width: 300,
                      child: wallPanel,
                    ),
                    const VerticalDivider(width: 1),
                    Expanded(child: elevation),
                  ],
                );
              }

              return Column(
                children: [
                  SizedBox(
                    height: 230,
                    child: wallPanel,
                  ),
                  const Divider(height: 1),
                  Expanded(child: elevation),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _addWall() async {
    final result = await _wallDialog();

    if (result == null) return;

    final walls = await _readWalls();

    walls.add({
      'id': const Uuid().v4(),
      'name': result.name,
      'length': result.length,
      'height': result.height,
      'cabinets': <Map<String, dynamic>>[],
    });

    await _saveWalls(walls);
  }

  Future<void> _editWall(
    Map<String, dynamic> wall,
  ) async {
    final result = await _wallDialog(wall: wall);

    if (result == null) return;

    final walls = await _readWalls();
    final index = walls.indexWhere(
      (item) => item['id'] == wall['id'],
    );

    if (index == -1) return;

    walls[index] = {
      ...walls[index],
      'name': result.name,
      'length': result.length,
      'height': result.height,
    };

    await _saveWalls(walls);
  }

  Future<void> _deleteWall(
    Map<String, dynamic> wall,
  ) async {
    final confirmed = await _confirmDelete(
      'Delete ${wall['name']} and all its cabinets?',
    );

    if (!confirmed) return;

    final walls = await _readWalls();

    walls.removeWhere(
      (item) => item['id'] == wall['id'],
    );

    if (_selectedWallId == wall['id']) {
      setState(() => _selectedWallId = null);
    }

    await _saveWalls(walls);
  }

  Future<void> _addCabinet(
    Map<String, dynamic> wall,
  ) async {
    final result = await _cabinetDialog();

    if (result == null) return;

    final walls = await _readWalls();
    final index = walls.indexWhere(
      (item) => item['id'] == wall['id'],
    );

    if (index == -1) return;

    final cabinets =
        (walls[index]['cabinets'] as List? ?? [])
            .whereType<Map>()
            .map((item) =>
                Map<String, dynamic>.from(item))
            .toList();

    final addingOverhead = result.type == 'Overhead';

    final hasFloorUnits = cabinets.any((cabinet) {
      final existingType = cabinet['type'] as String? ?? 'Base';
      return existingType != 'Overhead' && existingType != 'Wall';
    });

    if (addingOverhead && !hasFloorUnits) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Add the base cabinets, pantry or spacers first, then add overhead cabinets.',
            ),
          ),
        );
      }
      return;
    }

    double nextPosition = 0;

    for (final cabinet in cabinets) {
      final existingType = cabinet['type'] as String? ?? 'Base';
      final existingIsOverhead =
          existingType == 'Overhead' || existingType == 'Wall';
      if (existingIsOverhead != addingOverhead) continue;
      final end = (cabinet['x'] as num).toDouble() +
          (cabinet['width'] as num).toDouble();
      if (end > nextPosition) nextPosition = end;
    }

    cabinets.add({
      'id': const Uuid().v4(),
      'name': result.name,
      'type': result.type,
      'width': result.width,
      'height': result.height,
      'depth': result.depth,
      'x': nextPosition,
      'sizeMode': result.custom ? 'custom' : 'standard',
    });

    walls[index] = {
      ...walls[index],
      'cabinets': cabinets,
    };

    await _saveWalls(walls);
  }

  Future<void> _deleteCabinet(
    Map<String, dynamic> wall,
    Map<String, dynamic> cabinet,
  ) async {
    final walls = await _readWalls();

    final index = walls.indexWhere(
      (item) => item['id'] == wall['id'],
    );

    if (index == -1) return;

    final cabinets =
        (walls[index]['cabinets'] as List? ?? [])
            .whereType<Map>()
            .where((item) => item['id'] != cabinet['id'])
            .map((item) =>
                Map<String, dynamic>.from(item))
            .toList();

    walls[index] = {
      ...walls[index],
      'cabinets': cabinets,
    };

    await _saveWalls(walls);
  }

  Future<bool> _confirmDelete(String message) async {
    return await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            content: Text(message),
            actions: [
              TextButton(
                onPressed: () =>
                    Navigator.pop(dialogContext, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () =>
                    Navigator.pop(dialogContext, true),
                child: const Text('Delete'),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<_WallInput?> _wallDialog({
    Map<String, dynamic>? wall,
  }) async {
    final nameController = TextEditingController(
      text: wall?['name'] as String? ?? 'Wall A',
    );

    final lengthController = TextEditingController(
      text: wall?['length']?.toString() ?? '3000',
    );

    final heightController = TextEditingController(
      text: wall?['height']?.toString() ?? '2400',
    );

    final result = await showDialog<_WallInput>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          wall == null ? 'Add wall' : 'Edit wall',
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              decoration: const InputDecoration(
                labelText: 'Wall name',
              ),
            ),
            TextField(
              controller: lengthController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Wall length (mm)',
              ),
            ),
            TextField(
              controller: heightController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Wall height (mm)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final length =
                  double.tryParse(lengthController.text);
              final height =
                  double.tryParse(heightController.text);

              if (nameController.text.trim().isEmpty ||
                  length == null ||
                  height == null ||
                  length <= 0 ||
                  height <= 0) {
                return;
              }

              Navigator.pop(
                dialogContext,
                _WallInput(
                  nameController.text.trim(),
                  length,
                  height,
                ),
              );
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );

    nameController.dispose();
    lengthController.dispose();
    heightController.dispose();

    return result;
  }

  Future<_CabinetInput?> _cabinetDialog() async {
    final nameController =
        TextEditingController(text: 'Base cabinet');
    final widthController =
        TextEditingController(text: '600');
    final heightController =
        TextEditingController(text: '720');
    final depthController =
        TextEditingController(text: '560');

    String type = 'Base';
    bool custom = false;

    final result = await showDialog<_CabinetInput>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Add cabinet'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: nameController,
                      decoration: const InputDecoration(
                        labelText: 'Cabinet name',
                      ),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: type,
                      decoration: const InputDecoration(
                        labelText: 'Cabinet type',
                      ),
                      items: const [
                        'Base',
                        'Overhead',
                        'Tall pantry',
                        'Corner',
                        'Spacer',
                      ].map((value) {
                        return DropdownMenuItem(
                          value: value,
                          child: Text(value),
                        );
                      }).toList(),
                      onChanged: (value) {
                        setDialogState(() {
                          type = value ?? 'Base';
                          switch (type) {
                            case 'Overhead':
                              nameController.text = 'Overhead cabinet';
                              widthController.text = '600';
                              heightController.text = '720';
                              depthController.text = '350';
                              break;
                            case 'Tall pantry':
                              nameController.text = 'Tall pantry';
                              widthController.text = '600';
                              heightController.text = '2100';
                              depthController.text = '600';
                              break;
                            case 'Spacer':
                              nameController.text = 'Dishwasher';
                              widthController.text = '600';
                              heightController.text = '0';
                              depthController.text = '0';
                              custom = true;
                              break;
                            case 'Corner':
                              nameController.text = 'Corner cabinet';
                              widthController.text = '900';
                              heightController.text = '720';
                              depthController.text = '560';
                              break;
                            default:
                              nameController.text = 'Base cabinet';
                              widthController.text = '600';
                              heightController.text = '720';
                              depthController.text = '560';
                          }
                        });
                      },
                    ),
                    if (type != 'Spacer')
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Custom dimensions'),
                        value: custom,
                        onChanged: (value) {
                          setDialogState(() {
                            custom = value;
                          });
                        },
                      ),
                    TextField(
                      controller: widthController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: type == 'Spacer'
                            ? 'Allocated space width (mm)'
                            : 'Width (mm)',
                      ),
                    ),
                    if (type != 'Spacer') ...[
                      TextField(
                        controller: heightController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Height (mm)',
                        ),
                      ),
                      TextField(
                        controller: depthController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Depth (mm)',
                        ),
                      ),
                    ] else
                      const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'Spacer reserves this width only. No carcass or board components will be created.',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () =>
                      Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () {
                    final width =
                        double.tryParse(widthController.text);
                    final height =
                        double.tryParse(heightController.text);
                    final depth =
                        double.tryParse(depthController.text);

                    if (nameController.text.trim().isEmpty ||
                        width == null ||
                        width <= 0 ||
                        (type != 'Spacer' &&
                            (height == null ||
                                depth == null ||
                                height <= 0 ||
                                depth <= 0))) {
                      return;
                    }

                    Navigator.pop(
                      dialogContext,
                      _CabinetInput(
                        nameController.text.trim(),
                        type,
                        width,
                        type == 'Spacer' ? 0 : height!,
                        type == 'Spacer' ? 0 : depth!,
                        type == 'Spacer' || custom,
                      ),
                    );
                  },
                  child: const Text('Add cabinet'),
                ),
              ],
            );
          },
        );
      },
    );

    nameController.dispose();
    widthController.dispose();
    heightController.dispose();
    depthController.dispose();

    return result;
  }
}

class _WallInput {
  const _WallInput(
    this.name,
    this.length,
    this.height,
  );

  final String name;
  final double length;
  final double height;
}

class _CabinetInput {
  const _CabinetInput(
    this.name,
    this.type,
    this.width,
    this.height,
    this.depth,
    this.custom,
  );

  final String name;
  final String type;
  final double width;
  final double height;
  final double depth;
  final bool custom;
}

class _WallsPanel extends StatelessWidget {
  const _WallsPanel({
    required this.walls,
    required this.selectedWallId,
    required this.onSelect,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
  });

  final List<Map<String, dynamic>> walls;
  final String? selectedWallId;
  final ValueChanged<String> onSelect;
  final VoidCallback onAdd;
  final ValueChanged<Map<String, dynamic>> onEdit;
  final ValueChanged<Map<String, dynamic>> onDelete;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Kitchen walls',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              IconButton(
                onPressed: onAdd,
                icon: const Icon(Icons.add_circle_outline),
                tooltip: 'Add wall',
              ),
            ],
          ),
        ),
        Expanded(
          child: walls.isEmpty
              ? const Center(
                  child: Text('Add your first wall.'),
                )
              : ListView.builder(
                  itemCount: walls.length,
                  itemBuilder: (context, index) {
                    final wall = walls[index];
                    final id = wall['id'] as String;

                    return ListTile(
                      selected: id == selectedWallId,
                      title: Text(
                        wall['name'] as String? ?? 'Wall',
                      ),
                      subtitle: Text(
                        '${wall['length']} × '
                        '${wall['height']} mm',
                      ),
                      onTap: () => onSelect(id),
                      trailing: PopupMenuButton<String>(
                        onSelected: (value) {
                          if (value == 'edit') {
                            onEdit(wall);
                          } else {
                            onDelete(wall);
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: 'edit',
                            child: Text('Edit dimensions'),
                          ),
                          PopupMenuItem(
                            value: 'delete',
                            child: Text('Delete wall'),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _WallElevation extends StatelessWidget {
  const _WallElevation({
    required this.wall,
    required this.clearance,
    required this.onEditClearance,
    required this.onAlignmentChanged,
    required this.onAddCabinet,
    required this.onDeleteCabinet,
  });

  final Map<String, dynamic>? wall;
  final double clearance;
  final VoidCallback onEditClearance;
  final ValueChanged<String?>? onAlignmentChanged;
  final VoidCallback? onAddCabinet;
  final ValueChanged<Map<String, dynamic>>? onDeleteCabinet;

  @override
  Widget build(BuildContext context) {
    if (wall == null) {
      return const Center(
        child: Text('Select or add a wall.'),
      );
    }

    final cabinets =
        (wall!['cabinets'] as List? ?? [])
            .whereType<Map>()
            .map((item) =>
                Map<String, dynamic>.from(item))
            .toList();

    final wallLength =
        (wall!['length'] as num).toDouble();

    final wallHeight =
        (wall!['height'] as num).toDouble();

    final overrun = cabinets.any((cabinet) {
      final end = (cabinet['x'] as num).toDouble() +
          (cabinet['width'] as num).toDouble();

      return end > wallLength;
    });

    final floorCabinets = cabinets.where((cabinet) {
      final type = cabinet['type'] as String? ?? 'Base';
      return type != 'Overhead' && type != 'Wall';
    }).toList();
    final totalWidth = floorCabinets.fold<double>(
      0,
      (total, cabinet) =>
          total + (cabinet['width'] as num).toDouble(),
    );
    final selectedAlignment =
        wall!['overheadAlignment'] as String? ??
            (cabinets.any((item) => item['type'] == 'Tall pantry')
                ? 'pantry'
                : 'wall');

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment:
                      CrossAxisAlignment.start,
                  children: [
                    Text(
                      wall!['name'] as String? ?? 'Wall',
                      style: Theme.of(context)
                          .textTheme
                          .titleLarge,
                    ),
                    Text(
                      'Wall: ${wallLength.toStringAsFixed(0)} '
                      'W × ${wallHeight.toStringAsFixed(0)} H mm',
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: 210,
                child: DropdownButtonFormField<String>(
                  initialValue: selectedAlignment,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Overhead top aligns with',
                    isDense: true,
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'pantry',
                      child: Text('Pantry top'),
                    ),
                    DropdownMenuItem(
                      value: 'wall',
                      child: Text('Maximum wall height'),
                    ),
                  ],
                  onChanged: onAlignmentChanged,
                ),
              ),
              const SizedBox(width: 8),
              TextButton.icon(
                onPressed: onEditClearance,
                icon: const Icon(Icons.straighten),
                label: Text('Clearance: ${clearance.toStringAsFixed(0)} mm'),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: onAddCabinet,
                icon: const Icon(Icons.add),
                label: const Text('Add cabinet'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (overrun)
            const MaterialBanner(
              content: Text(
                'Warning: a cabinet extends beyond the wall.',
              ),
              leading: Icon(Icons.warning_amber),
              actions: [SizedBox.shrink()],
            ),
          Expanded(
            child: Container(
              width: double.infinity,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Theme.of(context)
                    .colorScheme
                    .surfaceContainerLow,
                borderRadius: BorderRadius.circular(12),
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final scale = (constraints.maxWidth - 48) /
                      wallLength;

                  final drawingHeight =
                      (wallHeight * scale)
                          .clamp(120.0, constraints.maxHeight - 50);

                  final actualScale =
                      drawingHeight / wallHeight;

                  return SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(
                      width: wallLength * actualScale + 40,
                      height: constraints.maxHeight,
                      child: Center(
                        child: SizedBox(
                          width: wallLength * actualScale,
                          height: drawingHeight,
                          child: Stack(
                            children: [
                              Positioned.fill(
                                child: CustomPaint(
                                  painter: _WallPainter(),
                                ),
                              ),
                              ...cabinets.map((cabinet) {
                                final cabinetType =
                                    (cabinet['type'] as String? ?? 'Base');
                                // Older projects saved this cabinet type as "Wall".
                                final isOverhead =
                                    cabinetType == 'Overhead' ||
                                    cabinetType == 'Wall';
                                final pantryEnd = cabinets
                                    .where((item) => item['type'] == 'Tall pantry')
                                    .fold<double>(0, (rightEdge, item) {
                                      final end =
                                          (item['x'] as num).toDouble() +
                                          (item['width'] as num).toDouble();
                                      return end > rightEdge ? end : rightEdge;
                                    });
                                // Overhead x positions are stored relative to the
                                // overhead run, which begins beside the pantry.
                                final cabinetX =
                                    (cabinet['x'] as num).toDouble() +
                                    (isOverhead ? pantryEnd : 0);
                                final x = cabinetX * actualScale;

                                final width =
                                    (cabinet['width'] as num)
                                            .toDouble() *
                                        actualScale;

                                final baseTop = floorCabinets
                                    .where((item) {
                                      final type = item['type'] as String? ?? 'Base';
                                      return type == 'Base' || type == 'Corner';
                                    })
                                    .fold<double>(0, (value, item) {
                                      final h = (item['height'] as num).toDouble();
                                      return h > value ? h : value;
                                    });
                                final effectiveBaseTop = baseTop > 0 ? baseTop : 720.0;
                                final pantryTop = cabinets
                                    .where((item) => item['type'] == 'Tall pantry')
                                    .fold<double>(0, (value, item) {
                                      final h = (item['height'] as num).toDouble();
                                      return h > value ? h : value;
                                    });
                                final overheadTop = selectedAlignment == 'pantry' &&
                                        pantryTop > 0
                                    ? pantryTop
                                    : wallHeight;
                                final overheadBottom = effectiveBaseTop + clearance;
                                final cabinetHeight = isOverhead
                                    ? (overheadTop - overheadBottom).clamp(1.0, wallHeight)
                                    : (cabinet['height'] as num).toDouble();
                                final isSpacer = cabinetType == 'Spacer';
                                final height = (cabinetHeight * actualScale)
                                    .clamp(1.0, drawingHeight);
                                final displayedHeight = isSpacer
                                    ? (effectiveBaseTop * actualScale)
                                    : height;

                                return Positioned(
                                  left: x,
                                  top: isOverhead
                                      ? (drawingHeight - (overheadTop * actualScale))
                                      : null,
                                  bottom: isOverhead ? null : 0,
                                  width: width.clamp(
                                    0.0,
                                    wallLength * actualScale,
                                  ),
                                  height: displayedHeight,
                                  child: InkWell(
                                    onLongPress: () {
                                      onDeleteCabinet?.call(
                                        cabinet,
                                      );
                                    },
                                    child: Container(
                                      // Keep adjacent cabinet edges touching.
                                      decoration: BoxDecoration(
                                        color: isSpacer
                                            ? Theme.of(context).colorScheme.tertiaryContainer
                                            : Theme.of(context).colorScheme.primaryContainer,
                                        border: Border.all(
                                          color: isSpacer
                                              ? Theme.of(context).colorScheme.tertiary
                                              : Theme.of(context).colorScheme.primary,
                                        ),
                                      ),
                                      child: Center(
                                        child: Text(
                                          '${cabinet['name']}\n'
                                          '${cabinet['width']} mm\n'
                                          '${isSpacer ? 'Allocated space' : (isOverhead ? 'Overhead' : cabinetType)}',
                                          textAlign:
                                              TextAlign.center,
                                          style: const TextStyle(
                                            fontSize: 10,
                                          ),
                                          overflow:
                                              TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Cabinets: ${cabinets.length} • '
            'Total cabinet width: '
            '${totalWidth.toStringAsFixed(0)} mm • '
            'Wall length: '
            '${wallLength.toStringAsFixed(0)} mm',
          ),
          const Text(
            'Add base cabinets, pantry and spacers first. Then add overhead cabinets. '
            'Overhead height is calculated automatically using the selected top alignment and working clearance.',
            style: TextStyle(fontSize: 12, color: Colors.grey),
          ),
          const SizedBox(height: 4),
          const Text(
            'Long-press a cabinet in the drawing to remove it.',
            style: TextStyle(
              fontSize: 12,
              color: Colors.grey,
            ),
          ),
        ],
      ),
    );
  }
}

class _WallPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final border = Paint()
      ..color = Colors.blueGrey
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    canvas.drawRect(Offset.zero & size, border);

    final guide = Paint()
      ..color = Colors.black12
      ..strokeWidth = 1;

    for (var i = 1; i < 4; i++) {
      final y = size.height * i / 4;

      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        guide,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) {
    return false;
  }
}
