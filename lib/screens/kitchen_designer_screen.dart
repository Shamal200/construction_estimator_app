import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../providers/auth_provider.dart';
import 'cabinet_component_generator_screen.dart';
import '../widgets/kitchen_floor_plan_widget.dart';

class KitchenDesignerScreen extends StatefulWidget {
  const KitchenDesignerScreen({super.key});

  @override
  State<KitchenDesignerScreen> createState() => _KitchenDesignerScreenState();
}

class _KitchenDesignerScreenState extends State<KitchenDesignerScreen> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> _projects(String businessId) {
    return _firestore
        .collection('businesses')
        .doc(businessId)
        .collection('projects');
  }

  @override
  Widget build(BuildContext context) {
    final businessId = context.watch<AuthProvider>().profile?.activeBusinessId;

    if (businessId == null || businessId.isEmpty) {
      return const Center(child: Text('Please select an active business.'));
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
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Kitchen Designer',
                      style: Theme.of(context).textTheme.headlineSmall,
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
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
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
                  return const Center(child: CircularProgressIndicator());
                }

                final documents = snapshot.data!.docs.where((doc) {
                  return doc.data()['kitchenDesign'] is Map;
                }).toList();

                if (documents.isEmpty) {
                  return _EmptyKitchenState(
                    onCreate: () => _createProject(businessId),
                  );
                }

                return ListView.separated(
                  itemCount: documents.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final document = documents[index];
                    final data = document.data();

                    final design = Map<String, dynamic>.from(
                      data['kitchenDesign'] as Map,
                    );

                    final walls = (design['walls'] as List? ?? [])
                        .whereType<Map>()
                        .toList();

                    final cabinetCount = walls.fold<int>(0, (total, wall) {
                      return total + ((wall['cabinets'] as List? ?? []).length);
                    });

                    return Card(
                      child: ListTile(
                        leading: const CircleAvatar(child: Icon(Icons.kitchen)),
                        title: Text(
                          data['name'] as String? ?? 'Kitchen project',
                        ),
                        subtitle: Text(
                          '${walls.length} walls • '
                          '$cabinetCount cabinets',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => KitchenProjectEditorScreen(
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
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, controller.text.trim()),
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
        builder: (_) =>
            KitchenProjectEditorScreen(businessId: businessId, projectId: id),
      ),
    );
  }
}

class _EmptyKitchenState extends StatelessWidget {
  const _EmptyKitchenState({required this.onCreate});

  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.kitchen_outlined, size: 65),
          const SizedBox(height: 15),
          Text(
            'No kitchen designs yet',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          const Text('Create your first kitchen project.'),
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
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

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
      document.data()?['kitchenDesign'] as Map? ?? const {},
    );

    return (design['walls'] as List? ?? [])
        .whereType<Map>()
        .map((wall) => Map<String, dynamic>.from(wall))
        .toList();
  }

  Future<void> _saveWalls(List<Map<String, dynamic>> walls) async {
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

  Future<void> _saveFloorPlan(Map<String, dynamic> floorPlan) async {
    final document = await _projectRef.get();
    final existing = Map<String, dynamic>.from(
      document.data()?['kitchenDesign'] as Map? ?? const {},
    );

    await _projectRef.update({
      'kitchenDesign': {
        ...existing,
        'version': 1,
        'units': 'mm',
        'floorPlan': floorPlan,
      },
      'updatedAt': DateTime.now().toIso8601String(),
    });
  }

  Future<void> _assignWallToSide(
    Map<String, dynamic> wall,
    String? side,
  ) async {
    final walls = await _readWalls();
    final index = walls.indexWhere((item) => item['id'] == wall['id']);
    if (index == -1) return;

    if (side != null) {
      final alreadyUsed = walls.any(
        (item) => item['id'] != wall['id'] && item['side'] == side,
      );
      if (alreadyUsed) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Side $side is already assigned to another wall.'),
            ),
          );
        }
        return;
      }
    }

    walls[index] = {...walls[index], 'side': side};
    await _saveWalls(walls);
    if (side != null && mounted) {
      setState(() => _selectedWallId = walls[index]['id'] as String?);
    }
  }

  String? _sideForWall(List<Map<String, dynamic>> walls, String side) {
    for (final wall in walls) {
      if (wall['side'] == side) return wall['id'] as String?;
    }
    return null;
  }

  Future<void> _saveOverheadAlignment(
    Map<String, dynamic> wall,
    String alignment,
  ) async {
    final walls = await _readWalls();
    final index = walls.indexWhere((item) => item['id'] == wall['id']);
    if (index == -1) return;

    walls[index] = {...walls[index], 'overheadAlignment': alignment};
    await _saveWalls(walls);
  }

  Future<void> _editClearance(double current) async {
    final controller = TextEditingController(text: current.toStringAsFixed(0));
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
        actions: [
          IconButton(
            tooltip: 'Generate carcass cutting list',
            icon: const Icon(Icons.content_cut),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => CabinetComponentGeneratorScreen(
                    businessId: widget.businessId,
                    projectId: widget.projectId,
                  ),
                ),
              );
            },
          ),
        ],
      ),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: _projectRef.snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }

          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final data = snapshot.data!.data();

          if (data == null) {
            return const Center(child: Text('Project not found.'));
          }

          final design = Map<String, dynamic>.from(
            data['kitchenDesign'] as Map? ?? const {},
          );

          final walls = (design['walls'] as List? ?? [])
              .whereType<Map>()
              .map((wall) => Map<String, dynamic>.from(wall))
              .toList();

          Map<String, dynamic>? selectedWall;

          for (final wall in walls) {
            if (wall['id'] == _selectedWallId) {
              selectedWall = wall;
              break;
            }
          }

          selectedWall ??= walls.isEmpty ? null : walls.first;

          return LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 850;

              final wallPanel = _WallsPanel(
                walls: walls,
                selectedWallId: selectedWall?['id'] as String?,
                onSelect: (id) {
                  setState(() => _selectedWallId = id);
                },
                onAdd: _addWall,
                onEdit: _editWall,
                onDelete: _deleteWall,
                onAssignSide: _assignWallToSide,
              );

              final clearance =
                  (selectedWall?['overheadClearance'] as num?)?.toDouble() ??
                  (design['clearance'] as num?)?.toDouble() ??
                  600;

              final cornerOffsets = _cornerOffsetsForWalls(walls);
              final overheadCornerOffsets = _cornerOffsetsForWalls(
                walls,
                overheadOnly: true,
              );
              final cornerIssues = _checkCornerConflicts(walls: walls);
              final selectedOffsets =
                  cornerOffsets[selectedWall?['side'] as String?] ?? (0.0, 0.0);
              final selectedOverheadOffsets =
                  overheadCornerOffsets[selectedWall?['side'] as String?] ??
                  (0.0, 0.0);

              final elevation = _WallElevation(
                projectIssues: cornerIssues,
                cornerStartOffset: selectedOffsets.$1,
                cornerEndOffset: selectedOffsets.$2,
                overheadCornerStartOffset: selectedOverheadOffsets.$1,
                overheadCornerEndOffset: selectedOverheadOffsets.$2,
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
                    : (cabinet) => _deleteCabinet(selectedWall!, cabinet),
              );

              final floorPlan = Map<String, dynamic>.from(
                design['floorPlan'] as Map? ?? const {},
              );
              final activeSides = <String>{
                ...((floorPlan['activeSides'] as List?)?.whereType<String>() ??
                    const <String>[]),
              };
              final sideLengths = Map<String, dynamic>.from(
                floorPlan['sideLengths'] as Map? ?? const {},
              );
              for (final wall in walls) {
                final side = wall['side'] as String?;
                if (side != null && const ['A', 'B', 'C', 'D'].contains(side)) {
                  activeSides.add(side);
                  final length = wall['length'];
                  if (length is num) sideLengths[side] = length;
                }
              }
              floorPlan['activeSides'] = activeSides.toList();
              floorPlan['sideLengths'] = sideLengths;
              final selectedSide = selectedWall?['side'] as String?;

              // Desktop uses a bounded side-by-side layout.
              // On mobile, let the editor grow naturally so the page-level
              // SingleChildScrollView can reveal the complete layout checker.
              final wallEditor = wide
                  ? SizedBox(
                      height: 720,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(width: 300, child: wallPanel),
                          const VerticalDivider(width: 1),
                          Expanded(child: elevation),
                        ],
                      ),
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(height: 230, child: wallPanel),
                        const Divider(height: 1),
                        elevation,
                      ],
                    );

              return SingleChildScrollView(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Align(
                      alignment: Alignment.topLeft,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 560),
                        child: KitchenFloorPlanWidget(
                          initialLayout: floorPlan,
                          walls: walls,
                          selectedSide: selectedSide,
                          onSideSelected: (side) {
                            final wallId = _sideForWall(walls, side);
                            if (wallId != null) {
                              setState(() => _selectedWallId = wallId);
                            } else if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'No wall is assigned to side $side yet. Assign it in the Kitchen walls list.',
                                  ),
                                ),
                              );
                            }
                          },
                          onLayoutChanged: _saveFloorPlan,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.topLeft,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 560),
                        child: KitchenFloorPlanWidget(
                          cabinetLevel: 'overhead',
                          initialLayout: floorPlan,
                          walls: walls,
                          selectedSide: selectedSide,
                          onSideSelected: (side) {
                            final wallId = _sideForWall(walls, side);
                            if (wallId != null) {
                              setState(() => _selectedWallId = wallId);
                            }
                          },
                          onLayoutChanged: _saveFloorPlan,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    wallEditor,
                  ],
                ),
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
    const sides = ['A', 'B', 'C', 'D'];
    final usedSides = walls
        .map((wall) => wall['side'])
        .whereType<String>()
        .toSet();
    final availableSides = sides
        .where((side) => !usedSides.contains(side))
        .toList();

    if (availableSides.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'All four floor-plan sides are already assigned. Remove or unassign a wall before adding another.',
            ),
          ),
        );
      }
      return;
    }

    final newWallId = const Uuid().v4();
    walls.add({
      'id': newWallId,
      'name': result.name,
      'side': availableSides.first,
      'length': result.length,
      'height': result.height,
      'cabinets': <Map<String, dynamic>>[],
    });

    await _saveWalls(walls);
    if (mounted) setState(() => _selectedWallId = newWallId);
  }

  Future<void> _editWall(Map<String, dynamic> wall) async {
    final result = await _wallDialog(wall: wall);

    if (result == null) return;

    final walls = await _readWalls();
    final index = walls.indexWhere((item) => item['id'] == wall['id']);

    if (index == -1) return;

    walls[index] = {
      ...walls[index],
      'name': result.name,
      'length': result.length,
      'height': result.height,
    };

    await _saveWalls(walls);
  }

  Future<void> _deleteWall(Map<String, dynamic> wall) async {
    final confirmed = await _confirmDelete(
      'Delete ${wall['name']} and all its cabinets?',
    );

    if (!confirmed) return;

    final walls = await _readWalls();

    walls.removeWhere((item) => item['id'] == wall['id']);

    if (_selectedWallId == wall['id']) {
      setState(() => _selectedWallId = null);
    }

    await _saveWalls(walls);
  }

  Future<void> _addCabinet(Map<String, dynamic> wall) async {
    final result = await _cabinetDialog();

    if (result == null) return;

    final walls = await _readWalls();
    final index = walls.indexWhere((item) => item['id'] == wall['id']);

    if (index == -1) return;

    // Backfill a stable project-wide order for existing cabinets. For older
    // projects without this field, preserve their current wall/cabinet order.
    final allExistingCabinets = walls
        .expand((item) => (item['cabinets'] as List? ?? []).whereType<Map>())
        .toList();
    final hasSavedPlacementOrder = allExistingCabinets.any(
      (item) => item['placementOrder'] is num,
    );
    var nextPlacementOrder = hasSavedPlacementOrder
        ? allExistingCabinets
                  .map(
                    (item) => (item['placementOrder'] as num?)?.toInt() ?? -1,
                  )
                  .fold<int>(
                    -1,
                    (maximum, value) => value > maximum ? value : maximum,
                  ) +
              1
        : 0;

    for (var wallIndex = 0; wallIndex < walls.length; wallIndex++) {
      final existingItems = (walls[wallIndex]['cabinets'] as List? ?? [])
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
      var changed = false;
      for (
        var cabinetIndex = 0;
        cabinetIndex < existingItems.length;
        cabinetIndex++
      ) {
        final existingCabinet = existingItems[cabinetIndex];
        if (existingCabinet['placementOrder'] is num) continue;
        existingItems[cabinetIndex] = {
          ...existingCabinet,
          'placementOrder': nextPlacementOrder++,
        };
        changed = true;
      }
      if (changed) {
        walls[wallIndex] = {...walls[wallIndex], 'cabinets': existingItems};
      }
    }

    final cabinets = (walls[index]['cabinets'] as List? ?? [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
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
      final end =
          (cabinet['x'] as num).toDouble() +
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
      'placementOrder': nextPlacementOrder,
      'sizeMode': result.custom ? 'custom' : 'standard',
    });

    walls[index] = {...walls[index], 'cabinets': cabinets};

    await _saveWalls(walls);
  }

  Future<void> _deleteCabinet(
    Map<String, dynamic> wall,
    Map<String, dynamic> cabinet,
  ) async {
    final walls = await _readWalls();

    final index = walls.indexWhere((item) => item['id'] == wall['id']);

    if (index == -1) return;

    final cabinets = (walls[index]['cabinets'] as List? ?? [])
        .whereType<Map>()
        .where((item) => item['id'] != cabinet['id'])
        .map((item) => Map<String, dynamic>.from(item))
        .toList();

    walls[index] = {...walls[index], 'cabinets': cabinets};

    await _saveWalls(walls);
  }

  Future<bool> _confirmDelete(String message) async {
    return await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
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

  Future<_WallInput?> _wallDialog({Map<String, dynamic>? wall}) async {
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
        title: Text(wall == null ? 'Add wall' : 'Edit wall'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              decoration: const InputDecoration(labelText: 'Wall name'),
            ),
            TextField(
              controller: lengthController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Wall length (mm)'),
            ),
            TextField(
              controller: heightController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Wall height (mm)'),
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
              final length = double.tryParse(lengthController.text);
              final height = double.tryParse(heightController.text);

              if (nameController.text.trim().isEmpty ||
                  length == null ||
                  height == null ||
                  length <= 0 ||
                  height <= 0) {
                return;
              }

              Navigator.pop(
                dialogContext,
                _WallInput(nameController.text.trim(), length, height),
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
    final nameController = TextEditingController(text: 'Base cabinet');
    final widthController = TextEditingController(text: '600');
    final heightController = TextEditingController(text: '720');
    final depthController = TextEditingController(text: '560');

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
                      items:
                          const [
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
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () {
                    final width = double.tryParse(widthController.text);
                    final height = double.tryParse(heightController.text);
                    final depth = double.tryParse(depthController.text);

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
  const _WallInput(this.name, this.length, this.height);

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
    required this.onAssignSide,
  });

  final List<Map<String, dynamic>> walls;
  final String? selectedWallId;
  final ValueChanged<String> onSelect;
  final VoidCallback onAdd;
  final ValueChanged<Map<String, dynamic>> onEdit;
  final ValueChanged<Map<String, dynamic>> onDelete;
  final void Function(Map<String, dynamic> wall, String? side) onAssignSide;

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
              ? const Center(child: Text('Add your first wall.'))
              : ListView.builder(
                  itemCount: walls.length,
                  itemBuilder: (context, index) {
                    final wall = walls[index];
                    final id = wall['id'] as String;

                    return ListTile(
                      selected: id == selectedWallId,
                      title: Text(wall['name'] as String? ?? 'Wall'),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('${wall['length']} × ${wall['height']} mm'),
                          const SizedBox(height: 4),
                          DropdownButton<String?>(
                            isDense: true,
                            value: (wall['side'] as String?) ?? '',
                            hint: const Text('Assign floor-plan side'),
                            items: [
                              const DropdownMenuItem<String?>(
                                value: '',
                                child: Text('Unassigned'),
                              ),
                              ...['A', 'B', 'C', 'D']
                                  .where(
                                    (side) =>
                                        (side == wall['side'] ||
                                        !walls.any(
                                          (other) =>
                                              other['id'] != wall['id'] &&
                                              other['side'] == side,
                                        )),
                                  )
                                  .map(
                                    (side) => DropdownMenuItem<String?>(
                                      value: side,
                                      child: Text('Side $side'),
                                    ),
                                  ),
                            ],
                            onChanged: (side) => onAssignSide(
                              wall,
                              side == null || side.isEmpty ? null : side,
                            ),
                          ),
                        ],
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

List<String> _checkKitchenLayout({
  required List<Map<String, dynamic>> cabinets,
  required double wallLength,
  required double wallHeight,
  required double clearance,
  required String alignment,
  required double cornerStartOffset,
  required double cornerEndOffset,
}) {
  final issues = <String>[];
  final pantryEnd = _pantryEnd(cabinets);
  final baseTop = _baseTop(cabinets);
  final pantryTop = _pantryTop(cabinets);

  final floor = <Map<String, dynamic>>[];
  final overhead = <Map<String, dynamic>>[];

  for (final cabinet in cabinets) {
    final name = cabinet['name'] as String? ?? 'Cabinet';
    final type = cabinet['type'] as String? ?? 'Base';
    final x = (cabinet['x'] as num?)?.toDouble() ?? 0;
    final width = (cabinet['width'] as num?)?.toDouble() ?? 0;
    final height = (cabinet['height'] as num?)?.toDouble() ?? 0;
    final depth = (cabinet['depth'] as num?)?.toDouble() ?? 0;
    final isOverhead = _isOverhead(cabinet);
    final isPantry = type == 'Tall pantry';

    if (width <= 0) {
      issues.add('$name has an invalid width.');
    }
    if (type != 'Spacer' && (height <= 0 || depth <= 0)) {
      issues.add('$name has an invalid height or depth.');
    }

    final wallPosition = x + (isOverhead ? pantryEnd : cornerStartOffset);
    if (wallPosition < 0) {
      issues.add('$name starts before the wall boundary.');
    }
    final permittedEnd = wallLength - (isOverhead ? 0 : cornerEndOffset);
    if (wallPosition + width > permittedEnd + 0.5) {
      issues.add('$name extends beyond the wall width.');
    }
    if (height > wallHeight + 0.5) {
      issues.add('$name is taller than the wall.');
    }

    if (isOverhead) {
      overhead.add(cabinet);
    } else if (!isPantry) {
      floor.add(cabinet);
    }
  }

  void checkOverlaps(List<Map<String, dynamic>> group, String groupName) {
    final sorted = [...group]
      ..sort(
        (a, b) => ((a['x'] as num?)?.toDouble() ?? 0).compareTo(
          (b['x'] as num?)?.toDouble() ?? 0,
        ),
      );
    for (var i = 1; i < sorted.length; i++) {
      final previous = sorted[i - 1];
      final current = sorted[i];
      final previousEnd =
          ((previous['x'] as num?)?.toDouble() ?? 0) +
          ((previous['width'] as num?)?.toDouble() ?? 0);
      final currentStart = (current['x'] as num?)?.toDouble() ?? 0;
      if (currentStart < previousEnd - 0.5) {
        final previousName = previous['name'] as String? ?? 'Cabinet';
        final currentName = current['name'] as String? ?? 'Cabinet';
        issues.add(
          '$previousName overlaps $currentName in the $groupName run.',
        );
      }
    }
  }

  checkOverlaps(floor, 'floor');
  checkOverlaps(overhead, 'overhead');

  if (overhead.isNotEmpty) {
    final overheadBottom = alignment == 'pantry'
        ? pantryTop -
              overhead.fold<double>(0, (maxHeight, item) {
                final h = (item['height'] as num?)?.toDouble() ?? 0;
                return h > maxHeight ? h : maxHeight;
              })
        : wallHeight -
              overhead.fold<double>(0, (maxHeight, item) {
                final h = (item['height'] as num?)?.toDouble() ?? 0;
                return h > maxHeight ? h : maxHeight;
              });

    final actualClearance = overheadBottom - baseTop;
    if (actualClearance < 0) {
      issues.add('Overhead cabinets overlap the base-cabinet height zone.');
    } else if ((actualClearance - clearance).abs() > 1) {
      issues.add(
        'Input measurements differ due to the fixed working clearance. '
        'Calculated clearance: ${actualClearance.toStringAsFixed(0)} mm; '
        'required setting: ${clearance.toStringAsFixed(0)} mm.',
      );
    }
  }

  if (issues.isEmpty && cabinets.isEmpty) {
    return ['Add cabinets to run the layout checks.'];
  }
  return issues;
}

Map<String, (double, double)> _cornerOffsetsForWalls(
  List<Map<String, dynamic>> walls, {
  bool overheadOnly = false,
}) {
  Map<String, dynamic>? wallFor(String side) {
    for (final wall in walls) {
      if (wall['side'] == side) return wall;
    }
    return null;
  }

  bool usesCornerDepth(Map<String, dynamic> cabinet) {
    final type = cabinet['type'] as String? ?? 'Base';
    final overhead = type == 'Overhead' || type == 'Wall';
    return overheadOnly
        ? overhead
        : (!overhead &&
              (type == 'Base' || type == 'Corner' || type == 'Tall pantry'));
  }

  // Resolve each physical corner independently. The cabinet run placed first
  // owns that corner; only the later wall run receives the adjacent depth offset.
  final endpointCandidates = <String, ({double depth, int order})?>{};
  var sequence = 0;
  var maxSavedOrder = -1;
  for (final wall in walls) {
    for (final item in (wall['cabinets'] as List? ?? []).whereType<Map>()) {
      final saved = (item['placementOrder'] as num?)?.toInt();
      if (saved != null && saved > maxSavedOrder) maxSavedOrder = saved;
    }
  }
  for (final side in const ['A', 'B', 'C', 'D']) {
    final wall = wallFor(side);
    final cabinets = (wall?['cabinets'] as List? ?? [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .where(
          (item) =>
              usesCornerDepth(item) &&
              ((item['width'] as num?)?.toDouble() ?? 0) > 0,
        )
        .toList();
    for (final atStart in [true, false]) {
      if (cabinets.isEmpty) {
        endpointCandidates['$side-${atStart ? 'start' : 'end'}'] = null;
        continue;
      }
      cabinets.sort((a, b) {
        final ax = (a['x'] as num?)?.toDouble() ?? 0;
        final bx = (b['x'] as num?)?.toDouble() ?? 0;
        if (atStart) return ax.compareTo(bx);
        final ae = ax + ((a['width'] as num?)?.toDouble() ?? 0);
        final be = bx + ((b['width'] as num?)?.toDouble() ?? 0);
        return be.compareTo(ae);
      });
      final cabinet = cabinets.first;
      final saved = (cabinet['placementOrder'] as num?)?.toInt();
      final order =
          saved ??
          (maxSavedOrder >= 0 ? maxSavedOrder + 1 + sequence : sequence);
      sequence++;
      endpointCandidates['$side-${atStart ? 'start' : 'end'}'] = (
        depth: (cabinet['depth'] as num?)?.toDouble() ?? 0,
        order: order,
      );
    }
  }

  double offsetIfLater(
    String side,
    bool atStart,
    String adjacentSide,
    bool adjacentAtStart,
  ) {
    final own = endpointCandidates['$side-${atStart ? 'start' : 'end'}'];
    final adjacent =
        endpointCandidates['$adjacentSide-${adjacentAtStart ? 'start' : 'end'}'];
    if (own == null || adjacent == null || adjacent.depth <= 0) return 0;
    return adjacent.order < own.order ? adjacent.depth : 0;
  }

  final offsets = <String, (double, double)>{
    'A': (
      offsetIfLater('A', true, 'D', false),
      offsetIfLater('A', false, 'B', true),
    ),
    'B': (
      offsetIfLater('B', true, 'A', false),
      offsetIfLater('B', false, 'C', true),
    ),
    'C': (
      offsetIfLater('C', true, 'B', false),
      offsetIfLater('C', false, 'D', true),
    ),
    'D': (
      offsetIfLater('D', true, 'C', false),
      offsetIfLater('D', false, 'A', true),
    ),
  };
  return offsets;
}

List<String> _checkCornerConflicts({
  required List<Map<String, dynamic>> walls,
}) {
  final offsets = _cornerOffsetsForWalls(walls);
  final issues = <String>[];

  Map<String, dynamic>? wallFor(String side) {
    for (final wall in walls) {
      if (wall['side'] == side) return wall;
    }
    return null;
  }

  for (final side in const ['A', 'B', 'C', 'D']) {
    final wall = wallFor(side);
    if (wall == null) continue;

    final wallLength = (wall['length'] as num?)?.toDouble() ?? 0;
    if (wallLength <= 0) continue;

    final sideOffsets = offsets[side] ?? (0.0, 0.0);
    final startOffset = sideOffsets.$1;
    final endOffset = sideOffsets.$2;
    final availableLength = wallLength - startOffset - endOffset;

    if (availableLength < 0) {
      issues.add(
        'Side $side corner offsets total '
        '${(startOffset + endOffset).toStringAsFixed(0)} mm, '
        'which is greater than the wall length.',
      );
      continue;
    }

    final cabinets = (wall['cabinets'] as List? ?? [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .where((cabinet) {
          final type = cabinet['type'] as String? ?? 'Base';
          return type != 'Spacer' && !_isOverhead(cabinet);
        });

    for (final cabinet in cabinets) {
      final x = (cabinet['x'] as num?)?.toDouble() ?? 0;
      final width = (cabinet['width'] as num?)?.toDouble() ?? 0;
      if (width <= 0) continue;

      final positionedEnd = x + startOffset + width;
      final permittedEnd = wallLength - endOffset;
      if (x < -0.5 || positionedEnd > permittedEnd + 0.5) {
        final name = cabinet['name'] as String? ?? 'Cabinet';
        issues.add(
          '$name on Side $side does not fit after the automatic corner '
          'offsets. Available run: ${availableLength.toStringAsFixed(0)} mm. '
          'Move the cabinet or adjust the run layout. Its dimensions have '
          'not been changed.',
        );
      }
    }
  }

  return issues;
}

class _WallElevation extends StatefulWidget {
  const _WallElevation({
    required this.wall,
    required this.clearance,
    required this.onEditClearance,
    required this.onAlignmentChanged,
    required this.onAddCabinet,
    required this.onDeleteCabinet,
    this.projectIssues = const [],
    required this.cornerStartOffset,
    required this.cornerEndOffset,
    required this.overheadCornerStartOffset,
    required this.overheadCornerEndOffset,
  });

  final Map<String, dynamic>? wall;
  final List<String> projectIssues;
  final double cornerStartOffset;
  final double cornerEndOffset;
  final double overheadCornerStartOffset;
  final double overheadCornerEndOffset;
  final double clearance;
  final VoidCallback onEditClearance;
  final ValueChanged<String?>? onAlignmentChanged;
  final VoidCallback? onAddCabinet;
  final ValueChanged<Map<String, dynamic>>? onDeleteCabinet;

  @override
  State<_WallElevation> createState() => _WallElevationState();
}

class _WallElevationState extends State<_WallElevation> {
  bool _technicalDrawing = true;
  bool _checkerExpanded = false;

  void _openWallDrawingFullScreen(
    BuildContext context, {
    required double wallLength,
    required double wallHeight,
    required List<Map<String, dynamic>> cabinets,
    required double clearance,
    required String alignment,
    required double cornerStartOffset,
    required double cornerEndOffset,
    required double overheadCornerStartOffset,
    required double overheadCornerEndOffset,
  }) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        final transform = TransformationController();
        return Dialog.fullscreen(
          child: Scaffold(
            appBar: AppBar(
              title: const Text('Wall elevation'),
              actions: [
                IconButton(
                  tooltip: 'Fit / reset',
                  icon: const Icon(Icons.fit_screen),
                  onPressed: () => transform.value = Matrix4.identity(),
                ),
                IconButton(
                  tooltip: 'Close',
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(dialogContext).pop(),
                ),
              ],
            ),
            body: Center(
              child: GestureDetector(
                onDoubleTap: () {
                  transform.value = transform.value.isIdentity()
                      ? (Matrix4.identity()..scaleByDouble(2.0, 2.0, 1.0, 1.0))
                      : Matrix4.identity();
                },
                child: InteractiveViewer(
                  transformationController: transform,
                  minScale: 0.25,
                  maxScale: 8,
                  boundaryMargin: const EdgeInsets.all(400),
                  child: SizedBox(
                    width: MediaQuery.of(context).size.width,
                    height: MediaQuery.of(context).size.height * 0.75,
                    child: _TechnicalWallDrawing(
                      wallLength: wallLength,
                      wallHeight: wallHeight,
                      cabinets: cabinets,
                      clearance: clearance,
                      alignment: alignment,
                      cornerStartOffset: cornerStartOffset,
                      cornerEndOffset: cornerEndOffset,
                      overheadCornerStartOffset: overheadCornerStartOffset,
                      overheadCornerEndOffset: overheadCornerEndOffset,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final wall = widget.wall;
    if (wall == null) {
      return const Center(child: Text('Select or add a wall.'));
    }

    final cabinets = (wall['cabinets'] as List? ?? [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
    final wallLength = (wall['length'] as num).toDouble();
    final wallHeight = (wall['height'] as num).toDouble();

    final selectedAlignment =
        wall['overheadAlignment'] as String? ??
        (cabinets.any((item) => item['type'] == 'Tall pantry')
            ? 'pantry'
            : 'wall');
    final layoutIssues = <String>[
      ..._checkKitchenLayout(
        cabinets: cabinets,
        wallLength: wallLength,
        wallHeight: wallHeight,
        clearance: widget.clearance,
        alignment: selectedAlignment,
        cornerStartOffset: widget.cornerStartOffset,
        cornerEndOffset: widget.cornerEndOffset,
      ),
      ...widget.projectIssues,
    ];

    final floorCabinets = cabinets.where((cabinet) {
      return !_isOverhead(cabinet);
    }).toList();
    final totalWidth = floorCabinets.fold<double>(
      0,
      (total, cabinet) => total + (cabinet['width'] as num).toDouble(),
    );
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              SizedBox(
                width: 190,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      wall['name'] as String? ?? 'Wall',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    Text(
                      'Wall: ${wallLength.toStringAsFixed(0)} W × '
                      '${wallHeight.toStringAsFixed(0)} H mm',
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: 205,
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
                  onChanged: widget.onAlignmentChanged,
                ),
              ),
              Text(
                'Corner clearance: ${widget.cornerStartOffset.toStringAsFixed(0)} mm / ${widget.cornerEndOffset.toStringAsFixed(0)} mm',
                style: Theme.of(context).textTheme.labelLarge
                    ?.copyWith(color: Theme.of(context).colorScheme.tertiary),
              ),
              TextButton.icon(
                onPressed: widget.onEditClearance,
                icon: const Icon(Icons.straighten),
                label: Text(
                  'Working clearance: ${widget.clearance.toStringAsFixed(0)} mm',
                ),
              ),
              FilledButton.icon(
                onPressed: widget.onAddCabinet,
                icon: const Icon(Icons.add),
                label: const Text('Add cabinet'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Text('View:'),
              const SizedBox(width: 8),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment<bool>(
                    value: true,
                    icon: Icon(Icons.architecture),
                    label: Text('Technical drawing'),
                  ),
                  ButtonSegment<bool>(
                    value: false,
                    icon: Icon(Icons.view_quilt_outlined),
                    label: Text('Layout'),
                  ),
                ],
                selected: {_technicalDrawing},
                onSelectionChanged: (selection) {
                  setState(() => _technicalDrawing = selection.first);
                },
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton.icon(
                onPressed: () => _openWallDrawingFullScreen(
                  context,
                  wallLength: wallLength,
                  wallHeight: wallHeight,
                  cabinets: cabinets,
                  clearance: widget.clearance,
                  alignment: selectedAlignment,
                  cornerStartOffset: widget.cornerStartOffset,
                  cornerEndOffset: widget.cornerEndOffset,
                  overheadCornerStartOffset: widget.overheadCornerStartOffset,
                  overheadCornerEndOffset: widget.overheadCornerEndOffset,
                ),
                icon: const Icon(Icons.fullscreen),
                label: const Text('Full screen'),
              ),
            ],
          ),
          SizedBox(
            height: 380,
            child: Container(
              width: double.infinity,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(12),
              ),
              child: _technicalDrawing
                  ? _TechnicalWallDrawing(
                      wallLength: wallLength,
                      wallHeight: wallHeight,
                      cabinets: cabinets,
                      clearance: widget.clearance,
                      alignment: selectedAlignment,
                      cornerStartOffset: widget.cornerStartOffset,
                      cornerEndOffset: widget.cornerEndOffset,
                      overheadCornerStartOffset:
                          widget.overheadCornerStartOffset,
                      overheadCornerEndOffset: widget.overheadCornerEndOffset,
                    )
                  : _buildLayout(
                      context,
                      wallLength: wallLength,
                      wallHeight: wallHeight,
                      cabinets: cabinets,
                      floorCabinets: floorCabinets,
                      clearance: widget.clearance,
                      alignment: selectedAlignment,
                      cornerStartOffset: widget.cornerStartOffset,
                      cornerEndOffset: widget.cornerEndOffset,
                      overheadCornerStartOffset:
                          widget.overheadCornerStartOffset,
                      overheadCornerEndOffset: widget.overheadCornerEndOffset,
                    ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Cabinets: ${cabinets.length} • '
            'Total floor-run width: ${totalWidth.toStringAsFixed(0)} mm • '
            'Wall length: ${wallLength.toStringAsFixed(0)} mm',
          ),
          // The checker is a normal item in the page column, not an
          // overlay. When expanded, it takes its own space and pushes the
          // drawing down instead of covering any part of the elevation.
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                InkWell(
                  onTap: () {
                    setState(() {
                      _checkerExpanded = !_checkerExpanded;
                    });
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          layoutIssues.isEmpty
                              ? Icons.check_circle_outline
                              : Icons.warning_amber_rounded,
                          color: layoutIssues.isEmpty
                              ? Colors.green
                              : Theme.of(context).colorScheme.error,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                layoutIssues.isEmpty
                                    ? 'Layout check passed'
                                    : 'Layout checker: '
                                          '${layoutIssues.length} item(s) to review',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                layoutIssues.isEmpty
                                    ? 'No layout conflicts detected.'
                                    : 'Expand to see what needs attention.',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          _checkerExpanded
                              ? Icons.expand_less
                              : Icons.expand_more,
                        ),
                      ],
                    ),
                  ),
                ),
                if (_checkerExpanded && layoutIssues.isNotEmpty) ...[
                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: layoutIssues.map((issue) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Padding(
                                padding: EdgeInsets.only(top: 2),
                                child: Icon(Icons.info_outline, size: 18),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  issue,
                                  softWrap: true,
                                  style: const TextStyle(fontSize: 13),
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const Text(
            'Add base cabinets, pantry and spacers first. Then add overhead '
            'cabinets. Overhead height is calculated using the selected top '
            'alignment and working clearance.',
            style: TextStyle(fontSize: 12, color: Colors.grey),
          ),
          const SizedBox(height: 4),
          const Text(
            'In Layout view, long-press a cabinet to remove it.',
            style: TextStyle(fontSize: 12, color: Colors.grey),
          ),
          const SizedBox(height: 10),
        ],
      ),
    );
  }

  Widget _buildLayout(
    BuildContext context, {
    required double wallLength,
    required double wallHeight,
    required List<Map<String, dynamic>> cabinets,
    required List<Map<String, dynamic>> floorCabinets,
    required double clearance,
    required String alignment,
    required double cornerStartOffset,
    required double cornerEndOffset,
    required double overheadCornerStartOffset,
    required double overheadCornerEndOffset,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final availableHeight = (constraints.maxHeight - 40)
            .clamp(120.0, 100000.0)
            .toDouble();
        final scale = (constraints.maxWidth - 48) / wallLength;
        final drawingHeight = (wallHeight * scale)
            .clamp(120.0, availableHeight)
            .toDouble();
        final actualScale = drawingHeight / wallHeight;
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
                      child: CustomPaint(painter: _WallPainter()),
                    ),
                    // Base corner clearance is restricted to base-cabinet height.
                    if (cornerStartOffset > 0)
                      Positioned(
                        left: 0,
                        bottom: 0,
                        width: cornerStartOffset * actualScale,
                        height: _baseTop(floorCabinets) * actualScale,
                        child: Container(
                          color: Colors.amber.withValues(alpha: 0.22),
                          alignment: Alignment.topCenter,
                          child: const Text(
                            'BASE CORNER',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 8, color: Colors.brown),
                          ),
                        ),
                      ),
                    if (cornerEndOffset > 0)
                      Positioned(
                        right: 0,
                        bottom: 0,
                        width: cornerEndOffset * actualScale,
                        height: _baseTop(floorCabinets) * actualScale,
                        child: Container(
                          color: Colors.amber.withValues(alpha: 0.22),
                          alignment: Alignment.topCenter,
                          child: const Text(
                            'BASE CORNER',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 8, color: Colors.brown),
                          ),
                        ),
                      ),
                    if (cabinets.any(_isOverhead)) ...[
                      if (overheadCornerStartOffset > 0)
                        Positioned(
                          left: 0,
                          top:
                              drawingHeight -
                              (alignment == 'pantry' && _pantryTop(cabinets) > 0
                                      ? _pantryTop(cabinets)
                                      : wallHeight) *
                                  actualScale,
                          width: overheadCornerStartOffset * actualScale,
                          height:
                              ((_pantryTop(cabinets) > 0 &&
                                              alignment == 'pantry'
                                          ? _pantryTop(cabinets)
                                          : wallHeight) -
                                      _baseTop(floorCabinets) -
                                      clearance)
                                  .clamp(0.0, wallHeight) *
                              actualScale,
                          child: Container(
                            color: Colors.amber.withValues(alpha: 0.22),
                            alignment: Alignment.topCenter,
                            child: const Text(
                              'OVERHEAD CORNER',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 8,
                                color: Colors.brown,
                              ),
                            ),
                          ),
                        ),
                      if (overheadCornerEndOffset > 0)
                        Positioned(
                          right: 0,
                          top:
                              drawingHeight -
                              (alignment == 'pantry' && _pantryTop(cabinets) > 0
                                      ? _pantryTop(cabinets)
                                      : wallHeight) *
                                  actualScale,
                          width: overheadCornerEndOffset * actualScale,
                          height:
                              ((_pantryTop(cabinets) > 0 &&
                                              alignment == 'pantry'
                                          ? _pantryTop(cabinets)
                                          : wallHeight) -
                                      _baseTop(floorCabinets) -
                                      clearance)
                                  .clamp(0.0, wallHeight) *
                              actualScale,
                          child: Container(
                            color: Colors.amber.withValues(alpha: 0.22),
                            alignment: Alignment.topCenter,
                            child: const Text(
                              'OVERHEAD CORNER',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 8,
                                color: Colors.brown,
                              ),
                            ),
                          ),
                        ),
                    ],
                    ...cabinets.map((cabinet) {
                      final type = cabinet['type'] as String? ?? 'Base';
                      final isOverhead = _isOverhead(cabinet);
                      final x =
                          ((cabinet['x'] as num).toDouble() +
                              (isOverhead
                                  ? overheadCornerStartOffset
                                  : cornerStartOffset)) *
                          actualScale;
                      final storedWidth = (cabinet['width'] as num).toDouble();
                      // Never shrink a cabinet to fit a corner clearance.
                      // Show its full stored width; the checker reports a fit issue.
                      final width = storedWidth * actualScale;
                      final baseTop = _baseTop(floorCabinets);
                      final pantryTop = _pantryTop(cabinets);
                      final overheadTop = alignment == 'pantry' && pantryTop > 0
                          ? pantryTop
                          : wallHeight;
                      final cabinetHeight = isOverhead
                          ? (overheadTop - baseTop - clearance).clamp(
                              1.0,
                              wallHeight,
                            )
                          : (cabinet['height'] as num).toDouble();
                      final isSpacer = type == 'Spacer';
                      final displayHeight = isSpacer
                          ? baseTop * actualScale
                          : cabinetHeight * actualScale;
                      return Positioned(
                        left: x,
                        top: isOverhead
                            ? drawingHeight - overheadTop * actualScale
                            : null,
                        bottom: isOverhead ? null : 0,
                        width: width,
                        height: displayHeight
                            .clamp(1.0, drawingHeight)
                            .toDouble(),
                        child: InkWell(
                          onLongPress: () =>
                              widget.onDeleteCabinet?.call(cabinet),
                          child: Container(
                            decoration: BoxDecoration(
                              color: isSpacer
                                  ? Theme.of(context)
                                        .colorScheme
                                        .tertiaryContainer
                                  : Theme.of(context)
                                        .colorScheme
                                        .primaryContainer,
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
                                '${isSpacer ? 'Allocated space' : (isOverhead ? 'Overhead' : type)}',
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontSize: 10),
                                overflow: TextOverflow.ellipsis,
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
    );
  }
}

bool _isOverhead(Map<String, dynamic> cabinet) {
  final type = cabinet['type'] as String? ?? 'Base';
  return type == 'Overhead' || type == 'Wall';
}

double _pantryEnd(List<Map<String, dynamic>> cabinets) {
  return cabinets.where((item) => item['type'] == 'Tall pantry').fold<double>(
    0,
    (rightEdge, item) {
      final end =
          (item['x'] as num).toDouble() + (item['width'] as num).toDouble();
      return end > rightEdge ? end : rightEdge;
    },
  );
}

double _baseTop(List<Map<String, dynamic>> cabinets) {
  final top = cabinets
      .where((item) {
        final type = item['type'] as String? ?? 'Base';
        return type == 'Base' || type == 'Corner';
      })
      .fold<double>(0, (value, item) {
        final height = (item['height'] as num).toDouble();
        return height > value ? height : value;
      });
  return top > 0 ? top : 720;
}

double _pantryTop(List<Map<String, dynamic>> cabinets) {
  return cabinets.where((item) => item['type'] == 'Tall pantry').fold<double>(
    0,
    (value, item) {
      final height = (item['height'] as num).toDouble();
      return height > value ? height : value;
    },
  );
}

class _TechnicalWallDrawing extends StatelessWidget {
  const _TechnicalWallDrawing({
    required this.wallLength,
    required this.wallHeight,
    required this.cabinets,
    required this.clearance,
    required this.alignment,
    required this.cornerStartOffset,
    required this.cornerEndOffset,
    required this.overheadCornerStartOffset,
    required this.overheadCornerEndOffset,
  });

  final double wallLength;
  final double wallHeight;
  final List<Map<String, dynamic>> cabinets;
  final double clearance;
  final String alignment;
  final double cornerStartOffset;
  final double cornerEndOffset;
  final double overheadCornerStartOffset;
  final double overheadCornerEndOffset;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = ((constraints.maxWidth - 150) / wallLength).clamp(
          0.02,
          1.0,
        );
        final heightScale = ((constraints.maxHeight - 190) / wallHeight).clamp(
          0.02,
          1.0,
        );
        final actualScale = scale < heightScale ? scale : heightScale;
        final drawingWidth = wallLength * actualScale + 120;
        // Extra room below the wall for three clearly separated
        // horizontal dimension levels.
        final drawingHeight = wallHeight * actualScale + 175;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: drawingWidth,
            height: drawingHeight,
            child: CustomPaint(
              painter: _TechnicalWallPainter(
                wallLength: wallLength,
                wallHeight: wallHeight,
                cabinets: cabinets,
                clearance: clearance,
                alignment: alignment,
                cornerStartOffset: cornerStartOffset,
                cornerEndOffset: cornerEndOffset,
                overheadCornerStartOffset: overheadCornerStartOffset,
                overheadCornerEndOffset: overheadCornerEndOffset,
                scale: actualScale,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _TechnicalWallPainter extends CustomPainter {
  _TechnicalWallPainter({
    required this.wallLength,
    required this.wallHeight,
    required this.cabinets,
    required this.clearance,
    required this.alignment,
    required this.cornerStartOffset,
    required this.cornerEndOffset,
    required this.overheadCornerStartOffset,
    required this.overheadCornerEndOffset,
    required this.scale,
  });

  final double wallLength;
  final double wallHeight;
  final List<Map<String, dynamic>> cabinets;
  final double clearance;
  final String alignment;
  final double cornerStartOffset;
  final double cornerEndOffset;
  final double overheadCornerStartOffset;
  final double overheadCornerEndOffset;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    const left = 70.0;
    const top = 35.0;
    final wallWidth = wallLength * scale;
    final wallH = wallHeight * scale;
    final wallRect = Rect.fromLTWH(left, top, wallWidth, wallH);
    final line = Paint()
      ..color = Colors.black
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final thin = Paint()
      ..color = Colors.black
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;
    final fill = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;

    canvas.drawRect(wallRect, line);

    // Corner-clearance zones are reserved empty areas. They are measured
    // from the adjacent wall carcass depth and cabinets begin after them.
    final clearanceFill = Paint()
      ..color = const Color(0x55FFC107)
      ..style = PaintingStyle.fill;
    final clearanceBorder = Paint()
      ..color = const Color(0xFFB77900)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final baseHeight = _baseTop(cabinets);
    final pantryHeight = _pantryTop(cabinets);
    final overheadTop = alignment == 'pantry' && pantryHeight > 0
        ? pantryHeight
        : wallHeight;
    final overheadBottom = baseHeight + clearance;

    // Show corner reservation only over the vertical cabinet ranges it serves:
    // base clearance from floor to base height, overhead clearance from the
    // overhead cabinet bottom to its top. Never shade the unused wall height.
    void drawCornerClearance(double offset, {required bool atStart}) {
      if (offset <= 0) return;
      final x = atStart ? wallRect.left : wallRect.right - offset * scale;
      final width = offset * scale;
      final baseRect = Rect.fromLTWH(
        x,
        wallRect.bottom - baseHeight * scale,
        width,
        baseHeight * scale,
      );
      canvas.drawRect(baseRect, clearanceFill);
      canvas.drawRect(baseRect, clearanceBorder);
    }

    drawCornerClearance(cornerStartOffset, atStart: true);
    drawCornerClearance(cornerEndOffset, atStart: false);
    // Overhead corner clearance uses the adjacent overhead cabinet depth,
    // independently of the base-cabinet depth at the same physical corner.
    void drawOverheadCornerClearance(double offset, {required bool atStart}) {
      if (offset <= 0 || !cabinets.any(_isOverhead)) return;
      final x = atStart ? wallRect.left : wallRect.right - offset * scale;
      final height = (overheadTop - overheadBottom)
          .clamp(0.0, wallHeight)
          .toDouble();
      if (height <= 0) return;
      final rect = Rect.fromLTWH(
        x,
        wallRect.top + (wallHeight - overheadTop) * scale,
        offset * scale,
        height * scale,
      );
      canvas.drawRect(rect, clearanceFill);
      canvas.drawRect(rect, clearanceBorder);
    }

    drawOverheadCornerClearance(overheadCornerStartOffset, atStart: true);
    drawOverheadCornerClearance(overheadCornerEndOffset, atStart: false);

    for (final cabinet in cabinets) {
      final type = cabinet['type'] as String? ?? 'Base';
      final overhead = _isOverhead(cabinet);
      final spacer = type == 'Spacer';
      final xMm =
          (cabinet['x'] as num).toDouble() +
          (overhead ? overheadCornerStartOffset : cornerStartOffset);
      final storedWidthMm = (cabinet['width'] as num).toDouble();
      // Preserve the complete cabinet width even when the run does not fit.
      // The layout checker reports the conflict instead of hiding the carcass.
      final widthMm = storedWidthMm;
      final heightMm = overhead
          ? (overheadTop - overheadBottom).clamp(1.0, wallHeight)
          : (spacer ? baseHeight : (cabinet['height'] as num).toDouble());
      final bottomMm = overhead ? overheadBottom : 0.0;
      final rect = Rect.fromLTWH(
        left + xMm * scale,
        top + (wallHeight - bottomMm - heightMm) * scale,
        widthMm * scale,
        heightMm * scale,
      );
      canvas.drawRect(rect, fill);
      canvas.drawRect(rect, line);

      // Keep cabinet labels strictly inside their own cabinet. Fit the text
      // to both the available width and height, and clip as a final safeguard
      // so it cannot paint over cabinet borders, adjacent cabinets, or
      // dimension lines outside the cabinet.
      final labelTitle = switch (type) {
        'Overhead' || 'Wall' => 'OVERHEAD',
        'Tall pantry' => 'PANTRY',
        'Spacer' => 'SPACE',
        'Corner' => 'CORNER',
        _ => 'BASE',
      };
      final label = '$labelTitle\n${widthMm.toStringAsFixed(0)} mm';
      final labelArea = rect.deflate(4);
      if (labelArea.width >= 34 && labelArea.height >= 22) {
        TextPainter? fittedLabel;
        for (final candidateSize in <double>[9, 8, 7, 6]) {
          final candidate = TextPainter(
            text: TextSpan(
              text: label,
              style: TextStyle(
                color: Colors.black,
                fontSize: candidateSize,
                height: 1.05,
              ),
            ),
            textAlign: TextAlign.center,
            textDirection: TextDirection.ltr,
            maxLines: 2,
            ellipsis: '…',
          )..layout(maxWidth: labelArea.width);

          if (candidate.width <= labelArea.width &&
              candidate.height <= labelArea.height) {
            fittedLabel = candidate;
            break;
          }
        }

        if (fittedLabel != null) {
          canvas.save();
          canvas.clipRect(labelArea);
          fittedLabel.paint(
            canvas,
            Offset(
              labelArea.center.dx - fittedLabel.width / 2,
              labelArea.center.dy - fittedLabel.height / 2,
            ),
          );
          canvas.restore();
        }
      }

      // Individual floor-cabinet and spacer widths share the first
      // dimension row. Overhead widths remain identified inside their
      // cabinet labels so they do not clutter the bottom measurements.
      if (!overhead && type != 'Tall pantry') {
        _drawHorizontalDimension(
          canvas,
          x1: rect.left,
          x2: rect.right,
          y: wallRect.bottom + 25,
          label: widthMm.toStringAsFixed(0),
          paint: thin,
        );
      }

      // Pantry height is represented by the overall wall height. The
      // vertical dimension in the gap is reserved for working clearance.
      if (type != 'Tall pantry') {
        _drawVerticalDimension(
          canvas,
          x: rect.right + 15,
          y1: rect.top,
          y2: rect.bottom,
          label: heightMm.toStringAsFixed(0),
          paint: thin,
        );
      }
    }

    // Second dimension row: show the major floor-level sections
    // separately (pantry width and the complete base run width).
    final floorCabinets = cabinets.where((cabinet) {
      final type = cabinet['type'] as String? ?? 'Base';
      return !_isOverhead(cabinet) && type != 'Tall pantry';
    }).toList();

    final floorRunEndMm = floorCabinets.fold<double>(0, (end, cabinet) {
      final cabinetEnd =
          (cabinet['x'] as num).toDouble() +
          (cabinet['width'] as num).toDouble();
      return cabinetEnd > end ? cabinetEnd : end;
    });

    // Preserve the pantry start/end offset used by the grouped dimensions.
    // When there is no pantry, the base run starts at the wall origin.
    final pantryEnd = cabinets
        .where((cabinet) => cabinet['type'] == 'Tall pantry')
        .fold<double>(0, (end, cabinet) {
          final cabinetEnd =
              (cabinet['x'] as num).toDouble() +
              (cabinet['width'] as num).toDouble();
          return cabinetEnd > end ? cabinetEnd : end;
        });

    if (pantryEnd > 0) {
      _drawHorizontalDimension(
        canvas,
        x1: wallRect.left,
        x2: left + pantryEnd * scale,
        y: wallRect.bottom + 65,
        label: 'PANTRY ${pantryEnd.toStringAsFixed(0)}',
        paint: thin,
      );
    }

    final baseRunWidthMm = (floorRunEndMm - pantryEnd)
        .clamp(0.0, wallLength)
        .toDouble();
    if (baseRunWidthMm > 0) {
      _drawHorizontalDimension(
        canvas,
        x1: left + pantryEnd * scale,
        x2: left + floorRunEndMm * scale,
        y: wallRect.bottom + 65,
        label: 'BASE RUN ${baseRunWidthMm.toStringAsFixed(0)}',
        paint: thin,
      );
    }

    // Third dimension row: overall wall width, kept separate from
    // individual and grouped cabinet measurements.
    _drawHorizontalDimension(
      canvas,
      x1: wallRect.left,
      x2: wallRect.right,
      y: wallRect.bottom + 110,
      label: 'OVERALL ${wallLength.toStringAsFixed(0)} mm',
      paint: line,
    );
    _drawVerticalDimension(
      canvas,
      x: wallRect.left - 35,
      y1: wallRect.top,
      y2: wallRect.bottom,
      label: '${wallHeight.toStringAsFixed(0)} mm',
      paint: line,
    );

    // Show working clearance as a vertical dimension in the open space
    // between the pantry and the cabinet run. Do not draw a horizontal
    // clearance line across the wall, as it visually cuts through the pantry.
    if (cabinets.any(_isOverhead) && clearance > 0) {
      final clearanceTopY = top + (wallHeight - overheadBottom) * scale;
      final clearanceBottomY = top + (wallHeight - baseHeight) * scale;
      final clearanceX = left + pantryEnd * scale + 15;
      _drawVerticalDimension(
        canvas,
        x: clearanceX,
        y1: clearanceTopY,
        y2: clearanceBottomY,
        label: clearance.toStringAsFixed(0),
        paint: thin,
      );
    }

    _drawText(
      canvas,
      'FRONT ELEVATION — ALL DIMENSIONS IN mm',
      Offset(left + wallWidth / 2, 15),
      fontSize: 11,
      align: TextAlign.center,
      maxWidth: wallWidth + 100,
    );
  }

  void _drawHorizontalDimension(
    Canvas canvas, {
    required double x1,
    required double x2,
    required double y,
    required String label,
    required Paint paint,
  }) {
    canvas.drawLine(Offset(x1, y), Offset(x2, y), paint);
    const arrow = 4.0;
    canvas.drawLine(Offset(x1, y), Offset(x1 + arrow, y - arrow), paint);
    canvas.drawLine(Offset(x1, y), Offset(x1 + arrow, y + arrow), paint);
    canvas.drawLine(Offset(x2, y), Offset(x2 - arrow, y - arrow), paint);
    canvas.drawLine(Offset(x2, y), Offset(x2 - arrow, y + arrow), paint);
    _drawText(
      canvas,
      label,
      Offset((x1 + x2) / 2, y - 8),
      fontSize: 9,
      align: TextAlign.center,
      maxWidth: (x2 - x1).abs().clamp(30.0, 250.0).toDouble(),
    );
    canvas.drawLine(Offset(x1, y - 5), Offset(x1, y + 5), paint);
    canvas.drawLine(Offset(x2, y - 5), Offset(x2, y + 5), paint);
  }

  void _drawVerticalDimension(
    Canvas canvas, {
    required double x,
    required double y1,
    required double y2,
    required String label,
    required Paint paint,
  }) {
    canvas.drawLine(Offset(x, y1), Offset(x, y2), paint);
    const arrow = 4.0;
    canvas.drawLine(Offset(x, y1), Offset(x - arrow, y1 + arrow), paint);
    canvas.drawLine(Offset(x, y1), Offset(x + arrow, y1 + arrow), paint);
    canvas.drawLine(Offset(x, y2), Offset(x - arrow, y2 - arrow), paint);
    canvas.drawLine(Offset(x, y2), Offset(x + arrow, y2 - arrow), paint);
    // Vertical dimensions use vertically oriented text, following the
    // direction of the dimension line. Rotate the label around its centre
    // so it remains readable alongside the measured height.
    final labelPainter = TextPainter(
      text: TextSpan(
        text: label,
        style: const TextStyle(color: Colors.black, fontSize: 9, height: 1.15),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: 90);

    final labelCenter = Offset(x + 9, (y1 + y2) / 2);
    canvas.save();
    canvas.translate(labelCenter.dx, labelCenter.dy);
    canvas.rotate(-math.pi / 2);
    labelPainter.paint(
      canvas,
      Offset(-labelPainter.width / 2, -labelPainter.height / 2),
    );
    canvas.restore();
    canvas.drawLine(Offset(x - 5, y1), Offset(x + 5, y1), paint);
    canvas.drawLine(Offset(x - 5, y2), Offset(x + 5, y2), paint);
  }

  void _drawText(
    Canvas canvas,
    String text,
    Offset center, {
    required double fontSize,
    required TextAlign align,
    required double maxWidth,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(color: Colors.black, fontSize: fontSize, height: 1.15),
      ),
      textAlign: align,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: maxWidth);
    painter.paint(
      canvas,
      Offset(center.dx - painter.width / 2, center.dy - painter.height / 2),
    );
  }

  @override
  bool shouldRepaint(covariant _TechnicalWallPainter oldDelegate) {
    return oldDelegate.wallLength != wallLength ||
        oldDelegate.wallHeight != wallHeight ||
        oldDelegate.clearance != clearance ||
        oldDelegate.alignment != alignment ||
        oldDelegate.cornerStartOffset != cornerStartOffset ||
        oldDelegate.cornerEndOffset != cornerEndOffset ||
        oldDelegate.overheadCornerStartOffset != overheadCornerStartOffset ||
        oldDelegate.overheadCornerEndOffset != overheadCornerEndOffset ||
        oldDelegate.scale != scale ||
        oldDelegate.cabinets != cabinets;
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
      canvas.drawLine(Offset(0, y), Offset(size.width, y), guide);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
