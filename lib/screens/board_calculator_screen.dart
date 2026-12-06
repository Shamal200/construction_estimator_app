import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/material_item.dart';
import '../providers/auth_provider.dart';
import '../services/material_service.dart';
import '../services/cut_list_optimizer.dart';
import '../services/board_calculator_pdf_service.dart';

enum _CarcassType { groundBase, overheadWall, tallPantry }

class BoardCalculatorScreen extends StatefulWidget {
  const BoardCalculatorScreen({super.key});

  @override
  State<BoardCalculatorScreen> createState() =>
      _BoardCalculatorScreenState();
}

class _BoardCalculatorScreenState extends State<BoardCalculatorScreen> {
  final MaterialService _materialService = MaterialService();

  final _length = TextEditingController(text: '1200');
  final _height = TextEditingController(text: '780');
  final _depth = TextEditingController(text: '560');
  final _shelves = TextEditingController(text: '1');
  final _quantity = TextEditingController(text: '1');
  final _kerf = TextEditingController(text: '2');

  _CarcassType _type = _CarcassType.groundBase;
  String? _mainBoardId;
  String? _backBoardId;
  bool _pantryNailers = false;

  final List<_CarcassEntry> _carcasses = [];

  @override
  void dispose() {
    _length.dispose();
    _height.dispose();
    _depth.dispose();
    _shelves.dispose();
    _quantity.dispose();
    _kerf.dispose();
    super.dispose();
  }

  double _number(TextEditingController controller, double fallback) {
    final value = double.tryParse(controller.text.trim());
    return value != null && value.isFinite ? value : fallback;
  }

  String _fmt(double value) =>
      value.toStringAsFixed(value % 1 == 0 ? 0 : 1);

  String _typeName(_CarcassType type) {
    switch (type) {
      case _CarcassType.groundBase:
        return 'Ground / Base';
      case _CarcassType.overheadWall:
        return 'Overhead / Wall';
      case _CarcassType.tallPantry:
        return 'Tall Pantry';
    }
  }

  void _selectType(_CarcassType? type) {
    if (type == null) return;

    setState(() {
      _type = type;

      switch (type) {
        case _CarcassType.groundBase:
          _length.text = '1200';
          _height.text = '780';
          _depth.text = '560';
          _shelves.text = '1';
          break;

        case _CarcassType.overheadWall:
          _length.text = '800';
          _height.text = '720';
          _depth.text = '350';
          _shelves.text = '1';
          break;

        case _CarcassType.tallPantry:
          _length.text = '600';
          _height.text = '2000';
          _depth.text = '600';
          _shelves.text = '4';
          break;
      }
    });
  }

  void _addCarcass() {
    final length = _number(_length, 0);
    final height = _number(_height, 0);
    final depth = _number(_depth, 0);
    final shelves = _number(_shelves, -1).round();
    final quantity = _number(_quantity, 0).round();

    if ([length, height, depth].any((v) => !v.isFinite || v <= 0) ||
        shelves < 0 ||
        shelves > 50 ||
        quantity < 1 ||
        quantity > 500) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Enter valid dimensions, 0–50 shelves and quantity 1–500.',
          ),
        ),
      );
      return;
    }

    setState(() {
      _carcasses.add(
        _CarcassEntry(
          type: _type,
          length: length,
          height: height,
          depth: depth,
          shelves: shelves,
          quantity: quantity,
          pantryNailers:
              _type == _CarcassType.tallPantry && _pantryNailers,
        ),
      );
    });

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Carcass added to this project.')),
    );
  }

  void _removeCarcass(int index) {
    setState(() => _carcasses.removeAt(index));
  }

  @override
  Widget build(BuildContext context) {
    final businessId =
        context.watch<AuthProvider>().activeBusiness?.id;

    if (businessId == null || businessId.isEmpty) {
      return const Center(
        child: Text(
          'Select an active business to use the board calculator.',
        ),
      );
    }

    return StreamBuilder<List<MaterialItem>>(
      stream: _materialService.watchMaterials(businessId),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Text(
              'Could not load board inventory: ${snapshot.error}',
            ),
          );
        }

        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final boards = snapshot.data!
            .where(
              (board) =>
                  board.isActive &&
                  board.sheetLengthMm > 0 &&
                  board.sheetWidthMm > 0 &&
                  board.thicknessMm > 0,
            )
            .toList();

        if (boards.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Add an active board in Board Materials first. '
                'The calculator needs its thickness and sheet dimensions.',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }

        if (_mainBoardId == null ||
            !boards.any((board) => board.id == _mainBoardId)) {
          _mainBoardId = boards.first.id;
        }

        final mainBoard =
            boards.firstWhere((board) => board.id == _mainBoardId);

        final backBoards = boards
            .where(
              (board) => (board.thicknessMm - 4).abs() < 0.01,
            )
            .toList();

        if (_backBoardId == null ||
            !backBoards.any((board) => board.id == _backBoardId)) {
          _backBoardId =
              backBoards.isEmpty ? null : backBoards.first.id;
        }

        final backBoard = backBoards
            .where((board) => board.id == _backBoardId)
            .firstOrNull;

        final projectResult = _buildProjectCutList(
          _carcasses,
          mainBoard.thicknessMm,
          backBoard?.thicknessMm,
        );

        final kerfMm = _number(_kerf, 2).clamp(0, 10).toDouble();
        final mainParts = projectResult.parts
            .where((part) => !part.isBack)
            .toList();
        final backParts = projectResult.parts
            .where((part) => part.isBack)
            .toList();

        final mainPlan = projectResult.valid && _carcasses.isNotEmpty
            ? _buildSheetPlan(
                materialName: mainBoard.name,
                parts: mainParts,
                sheetLength: mainBoard.sheetLengthMm,
                sheetWidth: mainBoard.sheetWidthMm,
                sheetCost: mainBoard.cost,
                kerf: kerfMm,
              )
            : null;
        final backPlan = projectResult.valid &&
                _carcasses.isNotEmpty &&
                backBoard != null
            ? _buildSheetPlan(
                materialName: backBoard.name,
                parts: backParts,
                sheetLength: backBoard.sheetLengthMm,
                sheetWidth: backBoard.sheetWidthMm,
                sheetCost: backBoard.cost,
                kerf: kerfMm,
              )
            : null;

        return LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 900;

            return SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Joinery Project Calculator',
                    style: Theme.of(context)
                        .textTheme
                        .headlineMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 5),
                  const Text(
                    'Add multiple carcasses, then generate one combined '
                    'cutting list. All measurements are in millimetres.',
                  ),
                  const SizedBox(height: 12),
                  if (_carcasses.isNotEmpty &&
                      projectResult.valid &&
                      mainPlan != null)
                    Align(
                      alignment: Alignment.centerRight,
                      child: FilledButton.icon(
                        onPressed: () => _exportProjectPdf(
                          projectResult: projectResult,
                          mainPlan: mainPlan,
                          backPlan: backPlan,
                          kerfMm: kerfMm,
                        ),
                        icon: const Icon(Icons.picture_as_pdf),
                        label: const Text('Export PDF'),
                      ),
                    ),
                  const SizedBox(height: 18),

                  if (wide)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _addCarcassCard(
                            boards,
                            backBoards,
                            mainBoard,
                            backBoard,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: _projectSummary(
                            projectResult,
                            mainBoard,
                            backBoard,
                          ),
                        ),
                      ],
                    )
                  else ...[
                    _addCarcassCard(
                      boards,
                      backBoards,
                      mainBoard,
                      backBoard,
                    ),
                    const SizedBox(height: 16),
                    _projectSummary(
                      projectResult,
                      mainBoard,
                      backBoard,
                    ),
                  ],

                  const SizedBox(height: 18),
                  _carcassItemsCard(),
                  const SizedBox(height: 18),
                  _combinedCuttingList(
                    projectResult,
                    backBoard == null,
                  ),
                  const SizedBox(height: 16),
                  if (mainPlan != null)
                    _purchasePlanCard(mainPlan, backPlan, kerfMm),
                  const SizedBox(height: 16),
                  _projectNotes(mainBoard, backBoard),
                ],
              ),
            );
          },
        );
      },
    );
  }
    Future<void> _exportProjectPdf({
    required _ProjectCutList projectResult,
    required _SheetPlan mainPlan,
    required _SheetPlan? backPlan,
    required double kerfMm,
  }) async {
    if (!projectResult.valid || _carcasses.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Add valid carcasses before exporting the report.'),
        ),
      );
      return;
    }

    if (mainPlan.error != null || (backPlan?.error != null)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            mainPlan.error ?? backPlan!.error!,
          ),
        ),
      );
      return;
    }

    final carcassRows = _carcasses
        .map(
          (item) => BoardPdfCarcass(
            type: _typeName(item.type),
            length: item.length,
            height: item.height,
            depth: item.depth,
            shelves: item.shelves,
            quantity: item.quantity,
          ),
        )
        .toList();

    final cuttingRows = projectResult.parts
        .map(
          (part) => BoardPdfPart(
            name: part.name,
            length: part.length,
            width: part.width,
            thickness: part.thickness,
            quantity: part.quantity,
            isBack: part.isBack,
          ),
        )
        .toList();

    BoardPdfMaterialPlan convertPlan(_SheetPlan plan) {
      return BoardPdfMaterialPlan(
        materialName: plan.materialName,
        sheetLength: plan.sheetLength,
        sheetWidth: plan.sheetWidth,
        sheetCount: plan.sheetCount,
        sheetCost: plan.sheetCost,
        cutSteps: plan.cutSteps,
        unfittedParts: plan.unfittedParts
            .map(
              (part) => BoardPdfUnfittedPart(
                name: part.name,
                length: part.length,
                width: part.width,
              ),
            )
            .toList(),
        sheets: plan.sheets
            .map(
              (sheet) => BoardPdfSheet(
                sheetNumber: sheet.sheetNumber,
                sheetLength: sheet.sheetLength,
                sheetWidth: sheet.sheetWidth,
                placements: sheet.placements
                    .map(
                      (placement) => BoardPdfPlacement(
                        cutNumber: placement.cutNumber,
                        panelName: placement.panelName,
                        x: placement.x,
                        y: placement.y,
                        length: placement.length,
                        width: placement.width,
                        rotated: placement.rotated,
                      ),
                    )
                    .toList(),
                offcuts: sheet.offcuts
                    .map(
                      (offcut) => BoardPdfOffcut(
                        x: offcut.x,
                        y: offcut.y,
                        length: offcut.length,
                        width: offcut.width,
                      ),
                    )
                    .toList(),
              ),
            )
            .toList(),
      );
    }

    final materialPlans = <BoardPdfMaterialPlan>[
      convertPlan(mainPlan),
      if (backPlan != null) convertPlan(backPlan),
    ];

    const notes = '''
Measurements in this report are in millimetres.

Ground / Base carcass:
- Full outside-size bottom panel.
- Two sides with the height reduced by twice the board thickness.
- Two 100 mm front/rear rails.
- Shelves fit between the two sides.

Overhead / Wall carcass:
- Two full-height sides.
- Top and bottom panels fit between the sides.
- Shelves fit between the sides.
- Two 100 mm nailers.

Tall Pantry carcass:
- Two full-height sides.
- Top and bottom panels fit between the sides.
- Shelves fit between the sides.
- Two 100 mm nailers are included only when selected.

When a 4 mm backboard is selected, one full outside-size back panel
is included for each carcass unit.

The sheet optimizer allows panel rotation when it fits. Check grain
direction and material restrictions before using rotated panels.
''';

    try {
      await BoardCalculatorPdfService.export(
        projectTitle: 'Joinery Project',
        carcasses: carcassRows,
        cuttingList: cuttingRows,
        materialPlans: materialPlans,
        kerfMm: kerfMm,
        calculationNotes: notes,
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not create the PDF report: $error'),
        ),
      );
    }
  }

  Widget _addCarcassCard(
    List<MaterialItem> boards,
    List<MaterialItem> backBoards,
    MaterialItem mainBoard,
    MaterialItem? backBoard,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Add a carcass',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 14),

            DropdownButtonFormField<_CarcassType>(
              initialValue: _type,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Carcass type',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(
                  value: _CarcassType.groundBase,
                  child: Text('Ground / Base'),
                ),
                DropdownMenuItem(
                  value: _CarcassType.overheadWall,
                  child: Text('Overhead / Wall'),
                ),
                DropdownMenuItem(
                  value: _CarcassType.tallPantry,
                  child: Text('Tall Pantry'),
                ),
              ],
              onChanged: _selectType,
            ),

            const SizedBox(height: 14),

            DropdownButtonFormField<String>(
              initialValue: _mainBoardId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Main carcass board',
                border: OutlineInputBorder(),
              ),
              items: boards.map((board) {
                return DropdownMenuItem(
                  value: board.id,
                  child: Text(
                    '${board.name} • ${_fmt(board.thicknessMm)} mm',
                    overflow: TextOverflow.ellipsis,
                  ),
                );
              }).toList(),
              onChanged: (value) {
                setState(() => _mainBoardId = value);
              },
            ),

            const SizedBox(height: 14),

            DropdownButtonFormField<String>(
              initialValue: _backBoardId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: '4 mm backboard material',
                border: OutlineInputBorder(),
              ),
              hint: const Text('Select a 4 mm board'),
              items: backBoards.map((board) {
                return DropdownMenuItem(
                  value: board.id,
                  child: Text(
                    board.name,
                    overflow: TextOverflow.ellipsis,
                  ),
                );
              }).toList(),
              onChanged: backBoards.isEmpty
                  ? null
                  : (value) {
                      setState(() => _backBoardId = value);
                    },
            ),

            if (backBoards.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  'Add an active 4 mm board in Materials to include backboards.',
                  style: TextStyle(color: Colors.red),
                ),
              ),

            const SizedBox(height: 14),

            _field(_length, 'Length (L)', '1200'),
            const SizedBox(height: 10),
            _field(_height, 'Height (H)', '780'),
            const SizedBox(height: 10),
            _field(_depth, 'Depth (D)', '560'),
            const SizedBox(height: 10),
            _field(_shelves, 'Number of shelves', '1', unit: ''),
            const SizedBox(height: 10),
            _field(
              _quantity,
              'Number of identical carcasses',
              '1',
              unit: '',
            ),
            const SizedBox(height: 10),
            _field(_kerf, 'Saw kerf', '2', unit: 'mm'),

            if (_type == _CarcassType.tallPantry)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _pantryNailers,
                onChanged: (value) {
                  setState(() => _pantryNailers = value ?? false);
                },
                title: const Text('Include two 100 mm nailers'),
                controlAffinity: ListTileControlAffinity.leading,
              ),

            const SizedBox(height: 14),

            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _addCarcass,
                icon: const Icon(Icons.add),
                label: const Text('Add carcass to project'),
              ),
            ),

            const SizedBox(height: 8),

            Text(
              'Main board: ${mainBoard.name} '
              '(${_fmt(mainBoard.thicknessMm)} mm). '
              'Backboard: ${backBoard?.name ?? '4 mm board not selected'}.',
              style: const TextStyle(
                fontSize: 12,
                color: Colors.black54,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label,
    String hint, {
    String unit = 'mm',
  }) {
    return TextField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(
        decimal: true,
      ),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        suffixText: unit.isEmpty ? null : unit,
        border: const OutlineInputBorder(),
        isDense: true,
      ),
    );
  }

  Widget _projectSummary(
    _ProjectCutList result,
    MaterialItem mainBoard,
    MaterialItem? backBoard,
  ) {
    final carcassCount = _carcasses.fold<int>(
      0,
      (sum, item) => sum + item.quantity,
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Project summary',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 14),

            _summaryRow(
              'Different carcass entries',
              '${_carcasses.length}',
            ),
            _summaryRow(
              'Total carcass units',
              '$carcassCount',
            ),
            _summaryRow('Main board', mainBoard.name),
            _summaryRow(
              'Main board thickness',
              '${_fmt(mainBoard.thicknessMm)} mm',
            ),
            _summaryRow(
              '4 mm backboard',
              backBoard?.name ?? 'Not selected',
            ),
            _summaryRow(
              'Total main-board panels',
              result.valid ? '${result.mainPanelCount}' : '—',
            ),
            _summaryRow(
              'Total back panels',
              result.valid ? '${result.backPanelCount}' : '—',
            ),
            _summaryRow(
              'Combined panel area',
              result.valid ? '${_fmt(result.totalAreaM2)} m²' : '—',
            ),

            const Divider(height: 24),

            if (!result.valid)
              Text(
                result.error,
                style: const TextStyle(color: Colors.red),
              ),

            const Text(
              'Sheet estimates are calculated from the selected inventory '
              'sheet dimensions. Confirm the cutting sequence and offcuts '
              'with your joiner before purchasing material.',
              style: TextStyle(fontSize: 12, color: Colors.black54),
            ),
          ],
        ),
      ),
    );
  }

  Widget _carcassItemsCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Carcasses in this project',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                TextButton.icon(
                  onPressed: _carcasses.isEmpty
                      ? null
                      : () => setState(_carcasses.clear),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Clear all'),
                ),
              ],
            ),

            const SizedBox(height: 8),

            if (_carcasses.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  'No carcasses added yet. Use the form above '
                  'to add your first carcass.',
                ),
              )
            else
              ..._carcasses.asMap().entries.map((entry) {
                final index = entry.key;
                final item = entry.value;

                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    child: Text('${index + 1}'),
                  ),
                  title: Text(
                    '${_typeName(item.type)} × ${item.quantity}',
                  ),
                  subtitle: Text(
                    'L ${_fmt(item.length)} × '
                    'H ${_fmt(item.height)} × '
                    'D ${_fmt(item.depth)} mm'
                    ' • ${item.shelves} shelves each',
                  ),
                  trailing: IconButton(
                    tooltip: 'Remove carcass',
                    onPressed: () => _removeCarcass(index),
                    icon: const Icon(Icons.delete_outline),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  Widget _combinedCuttingList(
    _ProjectCutList result,
    bool noBackMaterial,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Combined project cutting list',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            const Text(
              'Identical dimensions and thicknesses are grouped '
              'together across all carcasses.',
              style: TextStyle(
                fontSize: 12,
                color: Colors.black54,
              ),
            ),
            const SizedBox(height: 12),

            if (_carcasses.isEmpty)
              const Text(
                'Add carcasses to generate the combined cutting list.',
              )
            else if (!result.valid)
              Text(
                result.error,
                style: const TextStyle(color: Colors.red),
              )
            else
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  columns: const [
                    DataColumn(label: Text('Component')),
                    DataColumn(label: Text('Length (mm)')),
                    DataColumn(label: Text('Width (mm)')),
                    DataColumn(label: Text('Thickness')),
                    DataColumn(label: Text('Total Qty')),
                  ],
                  rows: result.parts.map((part) {
                    return DataRow(
                      cells: [
                        DataCell(Text(part.name)),
                        DataCell(Text(_fmt(part.length))),
                        DataCell(Text(_fmt(part.width))),
                        DataCell(
                          Text('${_fmt(part.thickness)} mm'),
                        ),
                        DataCell(Text('${part.quantity}')),
                      ],
                    );
                  }).toList(),
                ),
              ),

            if (noBackMaterial && _carcasses.isNotEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: Text(
                  'Back panels are not included because a 4 mm board '
                  'is not selected in inventory.',
                  style: TextStyle(color: Colors.red),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _projectNotes(
    MaterialItem mainBoard,
    MaterialItem? backBoard,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Calculation rules',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 6),

            const Text(
              'Ground/base: bottom is full outside length × depth; '
              'sides are height minus bottom and rail thickness; '
              'shelves fit between sides; two 100 mm rails run full outside length.\n\n'
              'Overhead/wall: full-height sides; top, bottom, shelves '
              'and two 100 mm nailers fit between sides.\n\n'
              'Tall pantry: full-height sides; top, bottom and shelves '
              'fit between sides; two 100 mm nailers are optional.\n\n'
              'All carcasses receive one separate full outside-size 4 mm back panel.',
            ),

            const SizedBox(height: 8),

            Text(
              'Main board: ${mainBoard.name}. '
              'Backboard: ${backBoard?.name ?? 'not selected'}. '
              'All quantities in the combined cutting list include '
              'each carcass entry quantity.',
              style: const TextStyle(
                fontSize: 12,
                color: Colors.black54,
              ),
            ),
          ],
        ),
      ),
    );
  }
    Widget _summaryRow(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(child: Text(label)),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                value,
                textAlign: TextAlign.end,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );


  Widget _purchasePlanCard(
    _SheetPlan mainPlan,
    _SheetPlan? backPlan,
    double kerfMm,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Board purchase estimate',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            Text('Saw kerf allowance: ${_fmt(kerfMm)} mm'),
            const SizedBox(height: 12),
            _purchaseMaterialSection(mainPlan),
            if (backPlan != null) ...[
              const Divider(height: 28),
              _purchaseMaterialSection(backPlan),
            ],
            const Divider(height: 24),
            _combinedMaterialCostRow(mainPlan, backPlan),
            const SizedBox(height: 12),
            const Text(
              'Important: this is a first-pass crosscut-first cutting '
              'estimate, not an optimized nesting guarantee. Rotation is '
              'allowed when a panel fits better. Check grain direction, '
              'edge defects, trimming allowance and the actual machine '
              'cutting order before cutting or purchasing.',
              style: TextStyle(fontSize: 12, color: Colors.black54),
            ),
          ],
        ),
      ),
    );
  }

  Widget _combinedMaterialCostRow(
    _SheetPlan mainPlan,
    _SheetPlan? backPlan,
  ) {
    final mainCost = mainPlan.sheetCost == null
        ? null
        : mainPlan.sheetCost! * mainPlan.sheetCount;
    final backCost = backPlan == null
        ? 0.0
        : backPlan.sheetCost == null
            ? null
            : backPlan.sheetCost! * backPlan.sheetCount;

    final total = mainCost == null || backCost == null
        ? null
        : mainCost + backCost;

    return Row(
      children: [
        const Expanded(
          child: Text(
            'TOTAL ESTIMATED MATERIAL COST',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(width: 12),
        Text(
          total == null ? 'Price unavailable' : '\$${total.toStringAsFixed(2)}',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
        ),
      ],
    );
  }

  Widget _purchaseMaterialSection(_SheetPlan plan) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(plan.materialName, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 6),
        if (plan.error != null)
          Text(plan.error!, style: const TextStyle(color: Colors.red))
        else ...[
          _summaryRow('Sheet size', '${_fmt(plan.sheetLength)} × ${_fmt(plan.sheetWidth)} mm'),
          _summaryRow('Sheets required', '${plan.sheetCount}'),
          _summaryRow('Estimated material cost', plan.sheetCost == null
              ? 'Not available'
              : '\$${(plan.sheetCost! * plan.sheetCount).toStringAsFixed(2)}'),
          if (plan.unfittedParts.isNotEmpty) ...[
            const SizedBox(height: 8),
            const Text('Panels that do not fit a full sheet:',
                style: TextStyle(color: Colors.red, fontWeight: FontWeight.w600)),
            ...plan.unfittedParts.map((p) => Text(
              '${p.name}: ${_fmt(p.length)} × ${_fmt(p.width)} mm',
              style: const TextStyle(color: Colors.red),
            )),
          ],
          const SizedBox(height: 10),
          const Text('Cutting sequence', style: TextStyle(fontWeight: FontWeight.w600)),
          if (plan.cutSteps.isEmpty)
            const Text('No panels to cut.')
          else
            ...plan.cutSteps.map((step) => Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(step, style: const TextStyle(fontSize: 12)),
            )),
          if (plan.offcuts.isNotEmpty) ...[
            const SizedBox(height: 10),
            const Text('Reusable rectangular offcuts',
                style: TextStyle(fontWeight: FontWeight.w600)),
            ...plan.offcuts.map((offcut) => Text(
              'Sheet ${offcut.sheetNumber}: ${_fmt(offcut.length)} × ${_fmt(offcut.width)} mm',
              style: const TextStyle(fontSize: 12),
            )),
          ],
          if (plan.sheets.isNotEmpty) ...[
            const SizedBox(height: 16),
            const Text('Sheet-by-sheet cutting diagrams',
                style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            ...plan.sheets.map((sheet) => _sheetDiagram(sheet)),
          ],
        ],
      ],
    );
  }

  Widget _sheetDiagram(OptimizedSheet sheet) {
    final ratio = sheet.sheetLength / sheet.sheetWidth;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Sheet ${sheet.sheetNumber} — ${_fmt(sheet.sheetLength)} × '
              '${_fmt(sheet.sheetWidth)} mm',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: Colors.black54),
              ),
              child: AspectRatio(
                aspectRatio: ratio.clamp(0.35, 4.0).toDouble(),
                child: CustomPaint(
                  painter: _SheetDiagramPainter(sheet),
                  child: const SizedBox.expand(),
                ),
              ),
            ),
            const SizedBox(height: 8),
            const Wrap(
              spacing: 14,
              runSpacing: 6,
              children: [
                _DiagramLegend(color: Color(0xFFDCEBFA), label: 'Cut panel'),
                _DiagramLegend(color: Color(0xFFE5F2E5), label: 'Reusable offcut'),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '${sheet.placements.length} panels placed · '
              '${sheet.offcuts.length} reusable offcuts',
              style: const TextStyle(fontSize: 12, color: Colors.black54),
            ),
          ],
        ),
      ),
    );
  }

  static _SheetPlan _buildSheetPlan({
    required String materialName,
    required List<_CutPart> parts,
    required double sheetLength,
    required double sheetWidth,
    required double? sheetCost,
    required double kerf,
  }) {
    if (!sheetLength.isFinite ||
        !sheetWidth.isFinite ||
        sheetLength <= 0 ||
        sheetWidth <= 0) {
      return _SheetPlan.invalid(
        materialName,
        'Invalid sheet dimensions in Board Materials.',
      );
    }

    try {
      final result = CutListOptimizer.optimize(
        materialName: materialName,
        sheetLength: sheetLength,
        sheetWidth: sheetWidth,
        sheetCost: sheetCost,
        kerf: kerf,
        panels: parts
            .map(
              (part) => CutPanelInput(
                name: part.name,
                length: part.length,
                width: part.width,
                quantity: part.quantity,
              ),
            )
            .toList(),
      );

      final steps = <String>[];
      for (final sheet in result.sheets) {
        for (final placement in sheet.placements) {
          final orientation = placement.rotated ? ' (rotated)' : '';
          steps.add(
            'Sheet ${sheet.sheetNumber} — Cut ${placement.cutNumber}: '
            '${placement.panelName} '
            '${_fmtStatic(placement.length)} × '
            '${_fmtStatic(placement.width)} mm$orientation '
            '[position: ${_fmtStatic(placement.x)}, '
            '${_fmtStatic(placement.y)} mm]',
          );
        }
      }

      final offcuts = <_Offcut>[];
      for (final sheet in result.sheets) {
        for (final offcut in sheet.offcuts) {
          offcuts.add(
            _Offcut(
              sheet.sheetNumber,
              offcut.length,
              offcut.width,
            ),
          );
        }
      }

      final unfitted = result.unfittedPanels
          .map(
            (panel) => _Panel(
              panel.name,
              panel.length,
              panel.width,
            ),
          )
          .toList();

      return _SheetPlan(
        materialName: materialName,
        sheetLength: sheetLength,
        sheetWidth: sheetWidth,
        sheetCount: result.sheetCount,
        sheetCost: sheetCost,
        cutSteps: steps,
        offcuts: offcuts,
        unfittedParts: unfitted,
        sheets: result.sheets,
      );
    } catch (error) {
      return _SheetPlan.invalid(
        materialName,
        'Could not calculate sheet plan: $error',
      );
    }
  }

  static String _fmtStatic(double value) =>
      value.toStringAsFixed(value % 1 == 0 ? 0 : 1);

  static _ProjectCutList _buildProjectCutList(
    List<_CarcassEntry> entries,
    double thickness,
    double? backThickness,
  ) {
    if (entries.isEmpty) {
      return const _ProjectCutList.empty();
    }

    if (!thickness.isFinite || thickness <= 0) {
      return _ProjectCutList.invalid(
        'The selected main board has an invalid thickness.',
      );
    }

    final allParts = <_CutPart>[];

    var mainPanelCount = 0;
    var backPanelCount = 0;
    var totalArea = 0.0;

    for (final entry in entries) {
      final l = entry.length;
      final h = entry.height;
      final d = entry.depth;

      final betweenSides = l - (2 * thickness);

      if ([l, h, d].any((v) => !v.isFinite || v <= 0) ||
          betweenSides <= 0) {
        return _ProjectCutList.invalid(
          'One of the carcasses has invalid dimensions '
          'for the selected board thickness.',
        );
      }

      final parts = <_CutPart>[];

      switch (entry.type) {
        case _CarcassType.groundBase:
          final sideHeight = h - (2 * thickness);

          if (sideHeight <= 0) {
            return _ProjectCutList.invalid(
              'A ground/base carcass is too short for '
              'the selected board thickness.',
            );
          }

          parts.add(
            _CutPart('Ground bottom', l, d, thickness, 1),
          );

          parts.add(
            _CutPart('Ground sides', sideHeight, d, thickness, 2),
          );

          parts.add(
            _CutPart(
              'Ground front/rear rails',
              l,
              100,
              thickness,
              2,
            ),
          );

          if (entry.shelves > 0) {
            parts.add(
              _CutPart(
                'Ground shelves',
                betweenSides,
                d,
                thickness,
                entry.shelves,
              ),
            );
          }
          break;

        case _CarcassType.overheadWall:
          parts.add(
            _CutPart('Overhead sides', h, d, thickness, 2),
          );

          parts.add(
            _CutPart(
              'Overhead top/bottom',
              betweenSides,
              d,
              thickness,
              2,
            ),
          );

          if (entry.shelves > 0) {
            parts.add(
              _CutPart(
                'Overhead shelves',
                betweenSides,
                d,
                thickness,
                entry.shelves,
              ),
            );
          }

          parts.add(
            _CutPart(
              'Overhead nailers',
              betweenSides,
              100,
              thickness,
              2,
            ),
          );
          break;

        case _CarcassType.tallPantry:
          parts.add(
            _CutPart('Pantry sides', h, d, thickness, 2),
          );

          parts.add(
            _CutPart(
              'Pantry top/bottom',
              betweenSides,
              d,
              thickness,
              2,
            ),
          );

          if (entry.shelves > 0) {
            parts.add(
              _CutPart(
                'Pantry shelves',
                betweenSides,
                d,
                thickness,
                entry.shelves,
              ),
            );
          }

          if (entry.pantryNailers) {
            parts.add(
              _CutPart(
                'Pantry nailers',
                betweenSides,
                100,
                thickness,
                2,
              ),
            );
          }
          break;
      }

      // Multiply every component by the number of identical carcasses.
      for (final part in parts) {
        final totalQty = part.quantity * entry.quantity;

        allParts.add(
          part.copyWith(quantity: totalQty),
        );

        mainPanelCount += totalQty;

        totalArea +=
            part.length * part.width * totalQty;
      }

      // Each carcass receives one separate full-size 4 mm back.
      if (backThickness != null && backThickness > 0) {
        allParts.add(
          _CutPart(
            '4 mm full back panel',
            l,
            h,
            backThickness,
            entry.quantity,
            isBack: true,
          ),
        );

        backPanelCount += entry.quantity;

        totalArea += l * h * entry.quantity;
      }
    }

    return _ProjectCutList(
      valid: true,
      error: '',
      parts: _groupParts(allParts),
      mainPanelCount: mainPanelCount,
      backPanelCount: backPanelCount,
      totalAreaM2: totalArea / 1000000,
    );
  }

  static List<_CutPart> _groupParts(List<_CutPart> parts) {
    final grouped = <String, _CutPart>{};

    for (final part in parts) {
      final key =
          '${part.length.toStringAsFixed(2)}|'
          '${part.width.toStringAsFixed(2)}|'
          '${part.thickness.toStringAsFixed(2)}|${part.isBack}';

      final existing = grouped[key];

      if (existing == null) {
        grouped[key] = part;
      } else {
        grouped[key] = _CutPart(
          '${existing.name} / ${part.name}',
          existing.length,
          existing.width,
          existing.thickness,
          existing.quantity + part.quantity,
        );
      }
    }

    return grouped.values.toList();
  }
}

class _CarcassEntry {
  const _CarcassEntry({
    required this.type,
    required this.length,
    required this.height,
    required this.depth,
    required this.shelves,
    required this.quantity,
    required this.pantryNailers,
  });

  final _CarcassType type;
  final double length;
  final double height;
  final double depth;
  final int shelves;
  final int quantity;
  final bool pantryNailers;
}

class _CutPart {
  const _CutPart(
    this.name,
    this.length,
    this.width,
    this.thickness,
    this.quantity, {
    this.isBack = false,
  });

  final String name;
  final double length;
  final double width;
  final double thickness;
  final int quantity;
  final bool isBack;

  _CutPart copyWith({int? quantity}) {
    return _CutPart(
      name,
      length,
      width,
      thickness,
      quantity ?? this.quantity,
      isBack: isBack,
    );
  }
}

class _ProjectCutList {
  const _ProjectCutList({
    required this.valid,
    required this.error,
    this.parts = const [],
    this.mainPanelCount = 0,
    this.backPanelCount = 0,
    this.totalAreaM2 = 0,
  });

  const _ProjectCutList.empty()
      : valid = true,
        error = '',
        parts = const [],
        mainPanelCount = 0,
        backPanelCount = 0,
        totalAreaM2 = 0;

  factory _ProjectCutList.invalid(String error) {
    return _ProjectCutList(
      valid: false,
      error: error,
    );
  }

  final bool valid;
  final String error;
  final List<_CutPart> parts;
  final int mainPanelCount;
  final int backPanelCount;
  final double totalAreaM2;
}

class _Panel {
  const _Panel(this.name, this.length, this.width);
  final String name;
  final double length;
  final double width;
}

class _Offcut {
  const _Offcut(this.sheetNumber, this.length, this.width);
  final int sheetNumber;
  final double length;
  final double width;
}

class _SheetPlan {
  const _SheetPlan({
    required this.materialName,
    required this.sheetLength,
    required this.sheetWidth,
    required this.sheetCount,
    required this.sheetCost,
    required this.cutSteps,
    required this.offcuts,
    required this.unfittedParts,
    this.sheets = const [],
    this.error,
  });

  factory _SheetPlan.invalid(String name, String message) => _SheetPlan(
    materialName: name,
    sheetLength: 0,
    sheetWidth: 0,
    sheetCount: 0,
    sheetCost: null,
    cutSteps: const [],
    offcuts: const [],
    unfittedParts: const [],
    sheets: const [],
    error: message,
  );

  final String materialName;
  final double sheetLength;
  final double sheetWidth;
  final int sheetCount;
  final double? sheetCost;
  final List<String> cutSteps;
  final List<_Offcut> offcuts;
  final List<_Panel> unfittedParts;
  final List<OptimizedSheet> sheets;
  final String? error;
}



class _DiagramLegend extends StatelessWidget {
  const _DiagramLegend({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: color,
              border: Border.all(color: Colors.black45),
            ),
          ),
          const SizedBox(width: 5),
          Text(label, style: const TextStyle(fontSize: 11)),
        ],
      );
}

class _SheetDiagramPainter extends CustomPainter {
  _SheetDiagramPainter(this.sheet);

  final OptimizedSheet sheet;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || sheet.sheetLength <= 0 || sheet.sheetWidth <= 0) {
      return;
    }

    final scale = math.min(
      size.width / sheet.sheetLength,
      size.height / sheet.sheetWidth,
    );
    final drawnWidth = sheet.sheetLength * scale;
    final drawnHeight = sheet.sheetWidth * scale;
    final dx = (size.width - drawnWidth) / 2;
    final dy = (size.height - drawnHeight) / 2;
    canvas.save();
    canvas.translate(dx, dy);
    canvas.scale(scale);

    final sheetPaint = Paint()..color = const Color(0xFFF7F7F7);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, sheet.sheetLength, sheet.sheetWidth),
      sheetPaint,
    );
    final border = Paint()
      ..color = Colors.black87
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2 / scale;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, sheet.sheetLength, sheet.sheetWidth),
      border,
    );

    for (final offcut in sheet.offcuts) {
      final rect = Rect.fromLTWH(
        offcut.x,
        offcut.y,
        offcut.length,
        offcut.width,
      );
      canvas.drawRect(
        rect,
        Paint()..color = const Color(0xFFE5F2E5),
      );
      canvas.drawRect(
        rect,
        Paint()
          ..color = const Color(0xFF548454)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1 / scale,
      );
      _drawLabel(
        canvas,
        rect,
        '${offcut.length.round()}×${offcut.width.round()}',
        scale,
        const Color(0xFF315B31),
      );
    }

    for (final placement in sheet.placements) {
      final rect = Rect.fromLTWH(
        placement.x,
        placement.y,
        placement.length,
        placement.width,
      );
      canvas.drawRect(
        rect,
        Paint()..color = const Color(0xFFDCEBFA),
      );
      canvas.drawRect(
        rect,
        Paint()
          ..color = const Color(0xFF245B91)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5 / scale,
      );
      final rotation = placement.rotated ? ' R' : '';
      _drawLabel(
        canvas,
        rect,
        '#${placement.cutNumber} ${placement.panelName}$rotation\n'
        '${placement.length.round()}×${placement.width.round()}',
        scale,
        const Color(0xFF173B5D),
      );
    }
    canvas.restore();
  }

  void _drawLabel(
    Canvas canvas,
    Rect rect,
    String value,
    double scale,
    Color color,
  ) {
    if (rect.width * scale < 34 || rect.height * scale < 18) return;
    final fontSize = (10 / scale).clamp(2.5, 90.0).toDouble();
    final painter = TextPainter(
      text: TextSpan(
        text: value,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
      maxLines: 3,
    )..layout(maxWidth: math.max(0.0, rect.width - 8 / scale).toDouble());
    if (painter.height > rect.height - 4 / scale) return;
    painter.paint(
      canvas,
      Offset(
        rect.center.dx - painter.width / 2,
        rect.center.dy - painter.height / 2,
      ),
    );
  }

  @override
  bool shouldRepaint(covariant _SheetDiagramPainter oldDelegate) =>
      oldDelegate.sheet != sheet;
}
