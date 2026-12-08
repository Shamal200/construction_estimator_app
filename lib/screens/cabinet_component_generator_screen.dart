import '../services/kitchen_pdf_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';


import '../models/material_item.dart';
import '../services/carcass_calculation_service.dart';
import '../services/cut_list_optimizer.dart';
import '../services/material_service.dart';

class CabinetComponentGeneratorScreen extends StatefulWidget {
  const CabinetComponentGeneratorScreen({
    super.key,
    required this.businessId,
    required this.projectId,
  });

  final String businessId;
  final String projectId;

  @override
  State<CabinetComponentGeneratorScreen> createState() =>
      _CabinetComponentGeneratorScreenState();
}

class _CabinetComponentGeneratorScreenState
    extends State<CabinetComponentGeneratorScreen> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final MaterialService _materialService = MaterialService();

  final Map<String, TextEditingController> _shelfControllers = {};
  final TextEditingController _kerfController =
      TextEditingController(text: '2');

  bool _loading = true;
  bool _generating = false;
  String? _error;

  String _projectName = 'Kitchen project';
  double _clearance = 600;
  String? _mainBoardId;
  String? _backBoardId;

  List<Map<String, dynamic>> _walls = [];
  List<_CabinetCut> _allCabinetCuts = [];
  Map<String, List<_CabinetCut>> _wallCuts = {};

  CutOptimizationResult? _mainPlan;
  CutOptimizationResult? _backPlan;

  DocumentReference<Map<String, dynamic>> get _projectRef => _firestore
      .collection('businesses')
      .doc(widget.businessId)
      .collection('projects')
      .doc(widget.projectId);

  @override
  void initState() {
    super.initState();
    _loadProject();
  }

  @override
  void dispose() {
    _kerfController.dispose();
    for (final controller in _shelfControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _loadProject() async {
    try {
      final snapshot = await _projectRef.get();
      final data = snapshot.data();

      if (data == null) {
        throw Exception('Kitchen project not found.');
      }

      final design = Map<String, dynamic>.from(
        data['kitchenDesign'] as Map? ?? const {},
      );

      final settings = Map<String, dynamic>.from(
        design['componentSettings'] as Map? ?? const {},
      );

      _projectName = data['name']?.toString() ?? 'Kitchen project';
      _clearance = (design['clearance'] as num?)?.toDouble() ?? 600;

      _mainBoardId = settings['mainBoardId']?.toString();
      _backBoardId = settings['backBoardId']?.toString();

      _kerfController.text =
          (settings['kerfMm'] ?? 2).toString();

      _walls = (design['walls'] as List? ?? [])
          .whereType<Map>()
          .map((wall) => Map<String, dynamic>.from(wall))
          .toList();

      for (final wall in _walls) {
        for (final raw in (wall['cabinets'] as List? ?? [])
            .whereType<Map>()) {
          final cabinet = Map<String, dynamic>.from(raw);
          final id = cabinet['id']?.toString() ?? '';
          final type = cabinet['type']?.toString() ?? '';

          if (id.isEmpty ||
              CarcassCalculationService.typeFromKitchenDesigner(type) ==
                  null) {
            continue;
          }

          _shelfControllers[id] = TextEditingController(
            text: (cabinet['shelfQty'] ?? 0).toString(),
          );
        }
      }

      if (mounted) {
        setState(() => _loading = false);
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error.toString();
          _loading = false;
        });
      }
    }
  }

  List<MaterialItem> _usableBoards(List<MaterialItem> materials) {
    return materials.where((material) {
      return material.isActive &&
          material.thicknessMm > 0 &&
          material.sheetLengthMm > 0 &&
          material.sheetWidthMm > 0;
    }).toList();
  }

  MaterialItem? _findBoard(
    List<MaterialItem> boards,
    String? id,
  ) {
    if (id == null) return null;

    for (final board in boards) {
      if (board.id == id) return board;
    }

    return null;
  }

  Future<void> _generate({
    required MaterialItem mainBoard,
    required MaterialItem? backBoard,
  }) async {
    final kerf = double.tryParse(_kerfController.text.trim());

    if (kerf == null ||
        !kerf.isFinite ||
        kerf < 0 ||
        kerf > 10) {
      _message('Enter a valid saw kerf between 0 and 10 mm.');
      return;
    }

    setState(() => _generating = true);

    try {
      final updatedWalls = <Map<String, dynamic>>[];
      final allCuts = <_CabinetCut>[];
      final wallCuts = <String, List<_CabinetCut>>{};

      for (final wall in _walls) {
        final wallName = wall['name']?.toString() ?? 'Wall';
        final wallCabinetCuts = <_CabinetCut>[];
        final updatedCabinets = <Map<String, dynamic>>[];

        for (final raw in (wall['cabinets'] as List? ?? [])
            .whereType<Map>()) {
          final cabinet = Map<String, dynamic>.from(raw);
          final typeName = cabinet['type']?.toString() ?? 'Base';

          if (typeName.toLowerCase() == 'spacer') {
            updatedCabinets.add(cabinet);
            continue;
          }

          final carcassType =
              CarcassCalculationService.typeFromKitchenDesigner(typeName);

          if (carcassType == null) {
            updatedCabinets.add(cabinet);
            continue;
          }

          final id = cabinet['id']?.toString() ?? '';

          if (id.isEmpty) {
            throw Exception(
              'A cabinet is missing its ID. Re-save it in Kitchen Designer.',
            );
          }

          final shelfText =
              _shelfControllers[id]?.text.trim() ?? '0';
          final shelfQty = int.tryParse(shelfText);

          if (shelfQty == null || shelfQty < 0 || shelfQty > 50) {
            throw Exception(
              'Enter 0–50 shelves for ${cabinet['name'] ?? 'a cabinet'}.',
            );
          }

          final pantryNailers =
              cabinet['pantryNailers'] as bool? ?? true;

          cabinet['shelfQty'] = shelfQty;
          cabinet['pantryNailers'] = pantryNailers;
          updatedCabinets.add(cabinet);

          final length =
              (cabinet['width'] as num?)?.toDouble() ?? 0;
          final height =
              (cabinet['height'] as num?)?.toDouble() ?? 0;
          final depth =
              (cabinet['depth'] as num?)?.toDouble() ?? 0;

          final cabinetName =
              cabinet['name']?.toString().trim().isNotEmpty == true
                  ? cabinet['name'].toString()
                  : typeName;

          final entry = CarcassEntry(
            id: id,
            name: cabinetName,
            type: carcassType,
            length: length,
            height: height,
            depth: depth,
            quantity: 1,
            shelves: shelfQty,
            pantryNailers:
                carcassType == CarcassType.pantry
                    ? pantryNailers
                    : false,
          );

          final result = CarcassCalculationService.calculate(
            entries: [entry],
            boardThickness: mainBoard.thicknessMm,
            backboardThickness: backBoard?.thicknessMm,
          );

          if (!result.valid) {
            throw Exception(result.error);
          }

          final cabinetCuts = _CabinetCut(
            cabinetId: id,
            cabinetName: cabinetName,
            typeName: _sectionName(carcassType),
            wallName: wallName,
            parts: result.parts,
          );

          wallCabinetCuts.add(cabinetCuts);
          allCuts.add(cabinetCuts);
        }

        updatedWalls.add({
          ...wall,
          'cabinets': updatedCabinets,
        });

        wallCuts[wallName] = wallCabinetCuts;
      }

      if (allCuts.isEmpty) {
        throw Exception('No valid cabinets were found in Kitchen Designer.');
      }

      final mainParts = _aggregateParts(
        allCuts.expand((cut) => cut.parts)
            .where((part) => !part.isBack)
            .toList(),
      );

      final backParts = _aggregateParts(
        allCuts.expand((cut) => cut.parts)
            .where((part) => part.isBack)
            .toList(),
      );

      final mainPlan = _optimise(
        material: mainBoard,
        parts: mainParts,
        kerf: kerf,
      );

      final backPlan = backBoard != null && backParts.isNotEmpty
          ? _optimise(
              material: backBoard,
              parts: backParts,
              kerf: kerf,
            )
          : null;

      final snapshot = await _projectRef.get();

      final currentDesign = Map<String, dynamic>.from(
        snapshot.data()?['kitchenDesign'] as Map? ?? const {},
      );

      final currentSettings = Map<String, dynamic>.from(
        currentDesign['componentSettings'] as Map? ?? const {},
      );

      await _projectRef.update({
        'kitchenDesign': {
          ...currentDesign,
          'walls': updatedWalls,
          'componentSettings': {
            ...currentSettings,
            'mainBoardId': mainBoard.id,
            'backBoardId': backBoard?.id,
            'kerfMm': kerf,
          },
        },
        'updatedAt': DateTime.now().toIso8601String(),
      });

      if (!mounted) return;

      setState(() {
        _walls = updatedWalls;
        _allCabinetCuts = allCuts;
        _wallCuts = wallCuts;
        _mainPlan = mainPlan;
        _backPlan = backPlan;
        _generating = false;
      });

      _message('Carcass cutting list generated and saved.');
    } catch (error) {
      if (mounted) {
        setState(() => _generating = false);
        _message(error.toString());
      }
    }
  }

  String _sectionName(CarcassType type) {
    switch (type) {
      case CarcassType.base:
        return 'BASE CABINETS';
      case CarcassType.overhead:
        return 'OVERHEAD CABINETS';
      case CarcassType.pantry:
        return 'PANTRY CABINETS';
    }
  }

  CutOptimizationResult _optimise({
    required MaterialItem material,
    required List<CarcassPart> parts,
    required double kerf,
  }) {
    return CutListOptimizer.optimize(
      materialName: material.name,
      sheetLength: material.sheetLengthMm,
      sheetWidth: material.sheetWidthMm,
      sheetCost: material.cost,
      kerf: kerf,
      panels: parts.map((part) {
        return CutPanelInput(
          name: part.name,
          length: part.length,
          width: part.width,
          quantity: part.quantity,
        );
      }).toList(),
    );
  }

  List<CarcassPart> _aggregateParts(List<CarcassPart> parts) {
    final grouped = <String, CarcassPart>{};

    for (final part in parts) {
      final key = [
        part.length.toStringAsFixed(2),
        part.width.toStringAsFixed(2),
        part.thickness.toStringAsFixed(2),
        part.isBack.toString(),
      ].join('|');

      final existing = grouped[key];

      if (existing == null) {
        grouped[key] = part;
      } else {
        grouped[key] = existing.copyWith(
          name: '${existing.name} / ${part.name}',
          quantity: existing.quantity + part.quantity,
        );
      }
    }

    return grouped.values.toList()
      ..sort((a, b) {
        final areaA = a.length * a.width;
        final areaB = b.length * b.width;
        return areaB.compareTo(areaA);
      });
  }

  String _mm(double value) {
    return value == value.roundToDouble()
        ? value.toStringAsFixed(0)
        : value.toStringAsFixed(1);
  }

  String _money(double? value) {
    if (value == null) return 'Not available';
    return 'FJD ${value.toStringAsFixed(2)}';
  }

  Future<void> _exportKitchenPdf() async {
    if (_mainPlan == null || _allCabinetCuts.isEmpty) {
      _message('Generate the cutting list first.');
      return;
    }

    try {
      await KitchenPdfService.generate(
        projectName: _projectName,
        walls: _walls,
        clearance: _clearance,
        cabinetCuts: _allCabinetCuts,
        wallCuts: _wallCuts,
        mainPlan: _mainPlan!,
        backPlan: _backPlan,
      );
    } catch (error) {
      _message('PDF generation failed: $error');
    }
  }

  void _message(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 4),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Carcass component generator'),
        actions: [
          IconButton(
            tooltip: 'Generate Kitchen PDF',
            icon: const Icon(Icons.picture_as_pdf),
            onPressed: _mainPlan == null ? null : _exportKitchenPdf,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!))
              : _buildMaterialStream(),
    );
  }

  Widget _buildMaterialStream() {
    return StreamBuilder<List<MaterialItem>>(
      stream: _materialService.watchMaterials(widget.businessId),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Text('Could not load Board Materials: ${snapshot.error}'),
          );
        }

        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final boards = _usableBoards(snapshot.data!);

        if (boards.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'No active board materials with valid thickness and sheet '
                'dimensions were found. Add them in Board Materials first.',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }

        final mainBoard = _findBoard(boards, _mainBoardId) ?? boards.first;

        final backBoards = boards.where(
          (board) => (board.thicknessMm - 4).abs() < 0.01,
        ).toList();

        final backBoard = _findBoard(backBoards, _backBoardId) ??
            (backBoards.isNotEmpty ? backBoards.first : null);

        return _buildBody(
          boards: boards,
          backBoards: backBoards,
          mainBoard: mainBoard,
          backBoard: backBoard,
        );
      },
    );
  }

  Widget _buildBody({
    required List<MaterialItem> boards,
    required List<MaterialItem> backBoards,
    required MaterialItem mainBoard,
    required MaterialItem? backBoard,
  }) {
    final cabinets = <Map<String, dynamic>>[];

    for (final wall in _walls) {
      for (final raw in (wall['cabinets'] as List? ?? [])
          .whereType<Map>()) {
        final cabinet = Map<String, dynamic>.from(raw);
        final type = cabinet['type']?.toString() ?? '';

        if (CarcassCalculationService.typeFromKitchenDesigner(type) != null) {
          cabinets.add({
            ...cabinet,
            '_wallName': wall['name']?.toString() ?? 'Wall',
          });
        }
      }
    }

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          _projectName,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 6),
        const Text(
          'Generate manufacturing components from your Kitchen Designer '
          'layout. Measurements are in millimetres.',
        ),
        const SizedBox(height: 18),

        _materialSettingsCard(
          boards: boards,
          backBoards: backBoards,
          mainBoard: mainBoard,
          backBoard: backBoard,
        ),

        const SizedBox(height: 18),

        Text(
          'Cabinet shelf and nailer settings',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 5),
        const Text(
          'Shelf quantities and pantry nailer selections are saved with '
          'each cabinet.',
        ),
        const SizedBox(height: 10),

        if (cabinets.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'No cabinets available. Add cabinets in Kitchen Designer first.',
              ),
            ),
          )
        else
          ...cabinets.map(_cabinetSettingsTile),

        const SizedBox(height: 16),

        FilledButton.icon(
          onPressed: _generating
              ? null
              : () => _generate(
                    mainBoard: mainBoard,
                    backBoard: backBoard,
                  ),
          icon: _generating
              ? const SizedBox(
                  height: 18,
                  width: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.content_cut),
          label: Text(
            _generating ? 'Generating...' : 'Generate cutting list',
          ),
        ),

        if (_allCabinetCuts.isNotEmpty) ...[
          const SizedBox(height: 24),
          _projectSummaryCard(),
          const SizedBox(height: 20),
          _cabinetCuttingSections(_allCabinetCuts),
          const SizedBox(height: 20),
          _combinedCuttingCard(),
          const SizedBox(height: 20),
          _wallCuttingSections(),
          const SizedBox(height: 20),
          _optimisationCard('Main carcass board', _mainPlan),
          if (_backPlan != null) ...[
            const SizedBox(height: 16),
            _optimisationCard('Backboard', _backPlan),
          ],
          const SizedBox(height: 20),
          const Text(
            'This stage covers carcass components only. Doors, hinges, '
            'handles, edge banding and labour are not included.',
            style: TextStyle(fontSize: 12),
          ),
        ],
      ],
    );
  }

  Widget _materialSettingsCard({
    required List<MaterialItem> boards,
    required List<MaterialItem> backBoards,
    required MaterialItem mainBoard,
    required MaterialItem? backBoard,
  }) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Board material settings',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),

            DropdownButtonFormField<String>(
              initialValue: mainBoard.id,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Main carcass board',
                border: OutlineInputBorder(),
              ),
              items: boards.map((board) {
                return DropdownMenuItem(
                  value: board.id,
                  child: Text(
                    '${board.name} • ${_mm(board.thicknessMm)} mm',
                    overflow: TextOverflow.ellipsis,
                  ),
                );
              }).toList(),
              onChanged: (value) {
                setState(() {
                  _mainBoardId = value;
                  _allCabinetCuts = [];
                  _mainPlan = null;
                  _backPlan = null;
                });
              },
            ),

            const SizedBox(height: 12),

            DropdownButtonFormField<String?>(
              initialValue: backBoard?.id,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Backboard material (optional)',
                border: OutlineInputBorder(),
              ),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('No backboard'),
                ),
                ...backBoards.map((board) {
                  return DropdownMenuItem<String?>(
                    value: board.id,
                    child: Text(
                      '${board.name} • ${_mm(board.thicknessMm)} mm',
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                }),
              ],
              onChanged: (value) {
                setState(() {
                  _backBoardId = value;
                  _allCabinetCuts = [];
                  _mainPlan = null;
                  _backPlan = null;
                });
              },
            ),

            if (backBoards.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  'No active 4 mm backboard material was found. Add a 4 mm '
                  'board in Board Materials if you want back panels.',
                  style: TextStyle(fontSize: 12),
                ),
              ),

            const SizedBox(height: 12),

            Text(
              'Main board: ${mainBoard.sheetLengthMm.toStringAsFixed(0)} × '
              '${mainBoard.sheetWidthMm.toStringAsFixed(0)} mm • '
              '${_money(mainBoard.cost)} per sheet',
              style: const TextStyle(fontSize: 12),
            ),

            if (backBoard != null)
              Text(
                'Backboard: ${backBoard.sheetLengthMm.toStringAsFixed(0)} × '
                '${backBoard.sheetWidthMm.toStringAsFixed(0)} mm • '
                '${_money(backBoard.cost)} per sheet',
                style: const TextStyle(fontSize: 12),
              ),

            const SizedBox(height: 12),

            TextField(
              controller: _kerfController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Saw kerf (mm)',
                border: OutlineInputBorder(),
                helperText: 'Default is 2 mm. Allowed range: 0–10 mm.',
              ),
              onChanged: (_) {
                setState(() {
                  _mainPlan = null;
                  _backPlan = null;
                  _allCabinetCuts = [];
                });
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _cabinetSettingsTile(Map<String, dynamic> cabinet) {
    final id = cabinet['id']?.toString() ?? '';
    final type = cabinet['type']?.toString() ?? '';
    final carcassType =
        CarcassCalculationService.typeFromKitchenDesigner(type);

    final controller = _shelfControllers[id];

    if (controller == null || carcassType == null) {
      return const SizedBox.shrink();
    }

    final isPantry = carcassType == CarcassType.pantry;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              cabinet['name']?.toString() ?? type,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 3),
            Text(
              '${cabinet['_wallName']} • $type • '
              '${cabinet['width']} × ${cabinet['height']} × '
              '${cabinet['depth']} mm',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                const Expanded(child: Text('Number of shelves')),
                SizedBox(
                  width: 90,
                  child: TextField(
                    controller: controller,
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    decoration: const InputDecoration(
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) {
                      setState(() {
                        _allCabinetCuts = [];
                        _mainPlan = null;
                        _backPlan = null;
                      });
                    },
                  ),
                ),
              ],
            ),
            if (isPantry)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text('Include two 100 mm pantry nailers'),
                value: cabinet['pantryNailers'] as bool? ?? true,
                controlAffinity: ListTileControlAffinity.leading,
                onChanged: (value) async {
                  final updated = value ?? true;
                  final updatedWalls = _walls.map((wall) {
                    final cabinets = <Map<String, dynamic>>[];

                    for (final raw in (wall['cabinets'] as List? ?? [])
                        .whereType<Map>()) {
                      final item = Map<String, dynamic>.from(raw);

                      if (item['id']?.toString() == id) {
                        item['pantryNailers'] = updated;
                      }

                      cabinets.add(item);
                    }

                    return {...wall, 'cabinets': cabinets};
                  }).toList();

                  setState(() {
                    _walls = updatedWalls;
                    _allCabinetCuts = [];
                    _mainPlan = null;
                    _backPlan = null;
                  });

                  try {
                    final snapshot = await _projectRef.get();
                    final design = Map<String, dynamic>.from(
                      snapshot.data()?['kitchenDesign'] as Map? ?? const {},
                    );

                    await _projectRef.update({
                      'kitchenDesign': {
                        ...design,
                        'walls': updatedWalls,
                      },
                    });
                  } catch (error) {
                    _message('Could not save pantry setting: $error');
                  }
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _projectSummaryCard() {
    final mainPlan = _mainPlan;
    final backPlan = _backPlan;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Project cutting summary',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            _summaryRow('Cabinets', _allCabinetCuts.length.toString()),
            _summaryRow(
              'Main board sheets',
              (mainPlan?.sheetCount ?? 0).toString(),
            ),
            _summaryRow(
              'Backboard sheets',
              (backPlan?.sheetCount ?? 0).toString(),
            ),
            _summaryRow(
              'Estimated material cost',
              _money(
                (mainPlan?.totalMaterialCost ?? 0) +
                    (backPlan?.totalMaterialCost ?? 0),
              ),
            ),
            if (mainPlan != null)
              _summaryRow(
                'Main board waste',
                '${mainPlan.wastePercentage.toStringAsFixed(1)}%',
              ),
            if (backPlan != null)
              _summaryRow(
                'Backboard waste',
                '${backPlan.wastePercentage.toStringAsFixed(1)}%',
              ),
          ],
        ),
      ),
    );
  }

  Widget _summaryRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(child: Text(label)),
          Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  Widget _cabinetCuttingSections(List<_CabinetCut> cuts) {
    final sections = <String, List<_CabinetCut>>{
      'BASE CABINETS': [],
      'OVERHEAD CABINETS': [],
      'PANTRY CABINETS': [],
    };

    for (final cut in cuts) {
      sections[cut.typeName]?.add(cut);
    }

    var cabinetNumber = 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Individual cabinet components',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 10),
        for (final section in sections.entries)
          if (section.value.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(
                section.key,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  decoration: TextDecoration.underline,
                ),
              ),
            ),
            for (final cabinet in section.value) ...[
              Builder(
                builder: (context) {
                  cabinetNumber++;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${_cabinetLabel(section.key, cabinetNumber)} – '
                        '${cabinet.cabinetName}',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        'Wall: ${cabinet.wallName}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 6),
                      _partsTable(cabinet.parts),
                      const SizedBox(height: 12),
                    ],
                  );
                },
              ),
            ],
          ],
      ],
    );
  }

  String _cabinetLabel(String section, int number) {
    if (section == 'BASE CABINETS') return 'Base Cabinet $number';
    if (section == 'OVERHEAD CABINETS') return 'Overhead Cabinet $number';
    return 'Pantry Cabinet $number';
  }

  Widget _combinedCuttingCard() {
    final parts = _aggregateParts(
      _allCabinetCuts.expand((cut) => cut.parts).toList(),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Combined cutting list – all walls',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        _partsTable(parts),
      ],
    );
  }

  Widget _wallCuttingSections() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Wall-by-wall cutting lists',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        for (final entry in _wallCuts.entries) ...[
          Text(
            entry.key,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 6),
          _partsTable(
            _aggregateParts(
              entry.value.expand((cut) => cut.parts).toList(),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ],
    );
  }

  Widget _partsTable(List<CarcassPart> parts) {
    if (parts.isEmpty) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(14),
          child: Text('No components in this section.'),
        ),
      );
    }

    return Card(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          columns: const [
            DataColumn(label: Text('Component')),
            DataColumn(label: Text('Length (mm)')),
            DataColumn(label: Text('Width (mm)')),
            DataColumn(label: Text('Thickness (mm)')),
            DataColumn(label: Text('Qty')),
          ],
          rows: parts.map((part) {
            return DataRow(
              cells: [
                DataCell(
                  SizedBox(
                    width: 190,
                    child: Text(part.name),
                  ),
                ),
                DataCell(Text(_mm(part.length))),
                DataCell(Text(_mm(part.width))),
                DataCell(Text(_mm(part.thickness))),
                DataCell(Text(part.quantity.toString())),
              ],
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _optimisationCard(
    String title,
    CutOptimizationResult? plan,
  ) {
    if (plan == null) return const SizedBox.shrink();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text('Material: ${plan.materialName}'),
            Text(
              'Sheet size: ${_mm(plan.sheetLength)} × '
              '${_mm(plan.sheetWidth)} mm',
            ),
            Text('Sheets required: ${plan.sheetCount}'),
            Text('Saw kerf: ${_mm(plan.kerf)} mm'),
            Text('Estimated cost: ${_money(plan.totalMaterialCost)}'),
            Text(
              'Waste: ${plan.wastePercentage.toStringAsFixed(1)}%',
            ),
            if (plan.unfittedPanels.isNotEmpty) ...[
              const SizedBox(height: 10),
              const Text(
                'WARNING: Some panels do not fit the selected sheet size.',
                style: TextStyle(
                  color: Colors.red,
                  fontWeight: FontWeight.bold,
                ),
              ),
              for (final panel in plan.unfittedPanels)
                Text(
                  '${panel.name}: ${_mm(panel.length)} × '
                  '${_mm(panel.width)} mm',
                ),
            ],
            if (plan.sheets.isNotEmpty) ...[
              const Divider(height: 24),
              for (final sheet in plan.sheets) ...[
                Text(
                  'Sheet ${sheet.sheetNumber} – '
                  '${sheet.placements.length} panels',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                _cuttingMethodInfo(sheet),
                const SizedBox(height: 10),
                _sheetLayout(sheet),
                const SizedBox(height: 10),
                for (final placement in sheet.placements)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Text(
                      '#${placement.cutNumber} ${placement.panelName}: '
                      '${_mm(placement.length)} × '
                      '${_mm(placement.width)} mm'
                      '${placement.rotated ? ' (rotated)' : ''}',
                    ),
                  ),
                if (sheet.offcuts.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  const Text(
                    'Reusable offcuts:',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  for (final offcut in sheet.offcuts)
                    Text(
                      '${_mm(offcut.length)} × '
                      '${_mm(offcut.width)} mm',
                    ),
                ],
                const Divider(height: 20),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _sheetLayout(OptimizedSheet sheet) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Board layout',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Center(
            child: AspectRatio(
              aspectRatio: sheet.sheetLength / sheet.sheetWidth,
              child: CustomPaint(
                painter: _SheetLayoutPainter(sheet: sheet),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Board: ${_mm(sheet.sheetLength)} × ${_mm(sheet.sheetWidth)} mm  '
          ' |  Panels: ${sheet.placements.length}  '
          ' |  Used: ${_mm(sheet.usedArea / 1000000)} m²',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }

  Widget _cuttingMethodInfo(dynamic sheet) {
    String method = 'Not specified';
    String? description;

    // Dynamic access keeps this screen compatible with optimiser versions
    // that expose the cutting-method metadata.
    try {
      final rawMethod = sheet.cuttingMethod;
      final value = rawMethod.toString().split('.').last;
      if (value == 'crossCutFirst') {
        method = 'Cross-cut first';
      } else if (value == 'ripCutFirst') {
        method = 'Rip-cut first';
      } else {
        method = value;
      }
    } catch (_) {
      // Older optimiser versions do not expose a cutting method.
    }

    try {
      final rawDescription = sheet.firstStageDescription;
      if (rawDescription != null && rawDescription.toString().trim().isNotEmpty) {
        description = rawDescription.toString();
      }
    } catch (_) {
      // Description is optional.
    }

    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Cutting method: $method',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
          if (description != null)
            Text(description, style: const TextStyle(fontSize: 12)),
        ],
      ),
    );
  }

}

class _SheetLayoutPainter extends CustomPainter {
  _SheetLayoutPainter({required this.sheet});

  final OptimizedSheet sheet;

  static const List<Color> _panelColors = [
    Color(0xFFB3DDF2),
    Color(0xFFFFD59E),
    Color(0xFFC8E6C9),
    Color(0xFFE1BEE7),
    Color(0xFFFFCDD2),
    Color(0xFFD7CCC8),
    Color(0xFFFFF0A6),
    Color(0xFFB2DFDB),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final scaleX = size.width / sheet.sheetLength;
    final scaleY = size.height / sheet.sheetWidth;

    final boardPaint = Paint()..color = const Color(0xFFF4F1E8);
    canvas.drawRect(Offset.zero & size, boardPaint);

    // Draw reusable offcuts first so placed panels remain visible above them.
    final offcutFill = Paint()..color = const Color(0x332E7D32);
    final offcutBorder = Paint()
      ..color = const Color(0xFF2E7D32)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final offcut in sheet.offcuts) {
      final rect = Rect.fromLTWH(
        offcut.x * scaleX,
        offcut.y * scaleY,
        offcut.length * scaleX,
        offcut.width * scaleY,
      );
      canvas.drawRect(rect, offcutFill);
      canvas.drawRect(rect, offcutBorder);
    }

    for (final placement in sheet.placements) {
      final rect = Rect.fromLTWH(
        placement.x * scaleX,
        placement.y * scaleY,
        placement.length * scaleX,
        placement.width * scaleY,
      );
      final color = _panelColors[
        (placement.cutNumber - 1) % _panelColors.length
      ];
      canvas.drawRect(rect, Paint()..color = color);
      canvas.drawRect(
        rect,
        Paint()
          ..color = const Color(0xFF37474F)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );

      if (rect.width >= 34 && rect.height >= 20) {
        final label = '${placement.cutNumber}. ${placement.panelName}';
        final dimension =
            '${placement.length.round()} × ${placement.width.round()}';
        final textPainter = TextPainter(
          text: TextSpan(
            text: '$label\n$dimension',
            style: TextStyle(
              color: const Color(0xFF263238),
              fontSize: (rect.height * 0.16).clamp(7.0, 11.0),
              fontWeight: FontWeight.w600,
            ),
          ),
          textDirection: TextDirection.ltr,
          maxLines: 2,
          ellipsis: '…',
        )..layout(maxWidth: (rect.width - 4).clamp(0.0, size.width));
        textPainter.paint(
          canvas,
          Offset(
            rect.left + 2,
            rect.top + ((rect.height - textPainter.height) / 2)
                .clamp(0.0, rect.height),
          ),
        );
      }
    }

    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..color = const Color(0xFF263238)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(covariant _SheetLayoutPainter oldDelegate) =>
      oldDelegate.sheet != sheet;
}

class _CabinetCut {
  const _CabinetCut({
    required this.cabinetId,
    required this.cabinetName,
    required this.typeName,
    required this.wallName,
    required this.parts,
  });

  final String cabinetId;
  final String cabinetName;
  final String typeName;
  final String wallName;
  final List<CarcassPart> parts;
}
