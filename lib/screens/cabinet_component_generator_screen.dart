import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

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
  final TextEditingController _boardThicknessController =
      TextEditingController();
  final TextEditingController _backboardThicknessController =
      TextEditingController();
  final Map<String, TextEditingController> _shelfControllers = {};

  bool _loading = true;
  bool _generating = false;
  String? _error;
  String _projectName = 'Kitchen project';
  List<Map<String, dynamic>> _walls = [];
  List<_CutItem> _allItems = [];
  Map<String, List<_CutItem>> _wallItems = {};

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
    _boardThicknessController.dispose();
    _backboardThicknessController.dispose();
    for (final controller in _shelfControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _loadProject() async {
    try {
      final snapshot = await _projectRef.get();
      final data = snapshot.data();
      if (data == null) throw Exception('Kitchen project not found.');
      final design = Map<String, dynamic>.from(
        data['kitchenDesign'] as Map? ?? const {},
      );
      final settings = Map<String, dynamic>.from(
        design['componentSettings'] as Map? ?? const {},
      );
      _projectName = data['name'] as String? ?? 'Kitchen project';
      _boardThicknessController.text =
          settings['boardThickness']?.toString() ?? '';
      _backboardThicknessController.text =
          settings['backboardThickness']?.toString() ?? '';
      _walls = (design['walls'] as List? ?? [])
          .whereType<Map>()
          .map((wall) => Map<String, dynamic>.from(wall))
          .toList();
      for (final wall in _walls) {
        for (final cabinet in (wall['cabinets'] as List? ?? []).whereType<Map>()) {
          final item = Map<String, dynamic>.from(cabinet);
          final id = item['id']?.toString() ?? '';
          if (id.isNotEmpty && item['type'] != 'Spacer') {
            _shelfControllers[id] = TextEditingController(
              text: (item['shelfQty'] ?? 0).toString(),
            );
          }
        }
      }
      if (mounted) setState(() => _loading = false);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error.toString();
          _loading = false;
        });
      }
    }
  }

  Future<void> _generate() async {
    final boardThickness = double.tryParse(_boardThicknessController.text.trim());
    final backboardThickness =
        double.tryParse(_backboardThicknessController.text.trim());
    if (boardThickness == null || boardThickness <= 0 ||
        backboardThickness == null || backboardThickness <= 0) {
      _message('Enter valid board and backboard thicknesses in millimetres.');
      return;
    }

    setState(() => _generating = true);
    try {
      final updatedWalls = <Map<String, dynamic>>[];
      final allItems = <_CutItem>[];
      final wallItems = <String, List<_CutItem>>{};

      for (final wall in _walls) {
        final wallName = wall['name']?.toString() ?? 'Wall';
        final items = <_CutItem>[];
        final updatedCabinets = <Map<String, dynamic>>[];
        for (final raw in (wall['cabinets'] as List? ?? []).whereType<Map>()) {
          final cabinet = Map<String, dynamic>.from(raw);
          final type = cabinet['type']?.toString() ?? 'Base';
          if (type == 'Spacer') {
            updatedCabinets.add(cabinet);
            continue;
          }
          final id = cabinet['id']?.toString() ?? '';
          final shelfText = _shelfControllers[id]?.text.trim() ?? '0';
          final shelfQty = int.tryParse(shelfText);
          if (shelfQty == null || shelfQty < 0) {
            throw Exception('Enter a whole shelf quantity (0 or more) for ${cabinet['name'] ?? 'a cabinet'}.');
          }
          cabinet['shelfQty'] = shelfQty;
          updatedCabinets.add(cabinet);

          final width = (cabinet['width'] as num?)?.toDouble() ?? 0;
          final height = (cabinet['height'] as num?)?.toDouble() ?? 0;
          final depth = (cabinet['depth'] as num?)?.toDouble() ?? 0;
          if (width <= 0 || height <= 0 || depth <= 0) continue;

          final overhead = type == 'Overhead' || type == 'Wall';
          final tall = type == 'Tall pantry';
          final cabinetName = cabinet['name']?.toString() ?? type;
          final label = '$wallName • $cabinetName';
          if (overhead) {
            _add(items, label, 'Left side', height, depth);
            _add(items, label, 'Right side', height, depth);
            _add(items, label, 'Top', width - 2 * boardThickness, depth);
            _add(items, label, 'Bottom', width - 2 * boardThickness, depth);
          } else {
            _add(items, label, 'Left side', height - 2 * boardThickness, depth);
            _add(items, label, 'Right side', height - 2 * boardThickness, depth);
            _add(items, label, 'Top', width, depth);
            _add(items, label, 'Bottom', width, depth);
          }
          _add(items, label, 'Backboard', height, width,
              thickness: backboardThickness, rotate: true);
          if (shelfQty > 0) {
            _add(items, label, 'Shelf', width - 2 * boardThickness, depth,
                quantity: shelfQty);
          }
          // Tall pantry uses the same standard/base carcass construction orientation.
          if (tall) {
            // Intentionally no special deduction: dimensions are supplied by the designer.
          }
        }
        updatedWalls.add({...wall, 'cabinets': updatedCabinets});
        wallItems[wallName] = items;
        allItems.addAll(items);
      }

      final snapshot = await _projectRef.get();
      final current = Map<String, dynamic>.from(
        snapshot.data()?['kitchenDesign'] as Map? ?? const {},
      );
      await _projectRef.update({
        'kitchenDesign': {
          ...current,
          'walls': updatedWalls,
          'componentSettings': {
            'boardThickness': boardThickness,
            'backboardThickness': backboardThickness,
          },
        },
        'updatedAt': DateTime.now().toIso8601String(),
      });
      if (!mounted) return;
      setState(() {
        _walls = updatedWalls;
        _allItems = allItems;
        _wallItems = wallItems;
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

  void _add(List<_CutItem> list, String cabinet, String component,
      double length, double width, {int quantity = 1, double? thickness,
      bool rotate = false}) {
    if (length <= 0 || width <= 0 || quantity <= 0) {
      throw Exception('Calculated dimensions are invalid for $cabinet – $component. Check cabinet size and board thickness.');
    }
    list.add(_CutItem(
      wallCabinet: cabinet,
      component: component,
      length: rotate ? width : length,
      width: rotate ? length : width,
      thickness: thickness ?? double.tryParse(_boardThicknessController.text.trim())!,
      quantity: quantity,
    ));
  }

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 4)),
    );
  }

  List<_CutItem> _combined(List<_CutItem> source) {
    final grouped = <String, _CutItem>{};
    for (final item in source) {
      final key = '${item.component}|${item.length}|${item.width}|${item.thickness}';
      final existing = grouped[key];
      if (existing == null) {
        grouped[key] = _CutItem(
          wallCabinet: 'Combined', component: item.component,
          length: item.length, width: item.width,
          thickness: item.thickness, quantity: item.quantity,
        );
      } else {
        existing.quantity += item.quantity;
      }
    }
    final result = grouped.values.toList()
      ..sort((a, b) {
        final componentCompare = a.component.compareTo(b.component);
        if (componentCompare != 0) return componentCompare;
        final lengthCompare = b.length.compareTo(a.length);
        return lengthCompare != 0 ? lengthCompare : b.width.compareTo(a.width);
      });
    return result;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Carcass component generator')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!))
              : _buildBody(),
    );
  }

  Widget _buildBody() {
    final cabinets = <Map<String, dynamic>>[];
    for (final wall in _walls) {
      for (final raw in (wall['cabinets'] as List? ?? []).whereType<Map>()) {
        final cabinet = Map<String, dynamic>.from(raw);
        if (cabinet['type'] != 'Spacer') {
          cabinets.add({...cabinet, '_wallName': wall['name']?.toString() ?? 'Wall'});
        }
      }
    }
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(_projectName, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 6),
        const Text('Generate carcass components for every wall in this kitchen.'),
        const SizedBox(height: 18),
        Card(child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Board settings', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: TextField(
                controller: _boardThicknessController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Carcass board thickness (mm)', hintText: 'Enter thickness'),
              )),
              const SizedBox(width: 12),
              Expanded(child: TextField(
                controller: _backboardThicknessController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Backboard thickness (mm)', hintText: 'Enter thickness'),
              )),
            ]),
            const SizedBox(height: 8),
            const Text('The carcass depth stays as entered. Backboard thickness is added behind it to the overall depth.', style: TextStyle(fontSize: 12)),
          ]),
        )),
        const SizedBox(height: 12),
        Text('Shelves per cabinet', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 4),
        const Text('Enter 0 if the cabinet does not need shelves.'),
        const SizedBox(height: 8),
        if (cabinets.isEmpty)
          const Card(child: Padding(padding: EdgeInsets.all(16), child: Text('No cabinets available. Add cabinets in the Kitchen Designer first.')))
        else
          ...cabinets.map((cabinet) {
            final id = cabinet['id']?.toString() ?? '';
            final controller = _shelfControllers[id];
            if (controller == null) return const SizedBox.shrink();
            return Card(child: ListTile(
              title: Text(cabinet['name']?.toString() ?? 'Cabinet'),
              subtitle: Text('${cabinet['_wallName']} • ${cabinet['type']} • ${cabinet['width']} × ${cabinet['height']} × ${cabinet['depth']} mm'),
              trailing: SizedBox(width: 90, child: TextField(
                controller: controller,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                decoration: const InputDecoration(labelText: 'Shelves', isDense: true),
              )),
            ));
          }),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _generating ? null : _generate,
          icon: _generating
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.content_cut),
          label: Text(_generating ? 'Generating...' : 'Generate cutting list'),
        ),
        if (_allItems.isNotEmpty) ...[
          const SizedBox(height: 24),
          Text('General list – all walls', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          _CutListTable(items: _combined(_allItems)),
          for (final entry in _wallItems.entries) ...[
            const SizedBox(height: 22),
            Text(entry.key, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            _CutListTable(items: _combined(entry.value)),
          ],
          const SizedBox(height: 12),
          const Text('Note: Door components, hinges, handles, edge banding and labour are not included in this stage.', style: TextStyle(fontSize: 12)),
        ],
      ],
    );
  }
}

class _CutItem {
  _CutItem({required this.wallCabinet, required this.component,
    required this.length, required this.width, required this.thickness,
    required this.quantity});
  final String wallCabinet;
  final String component;
  final double length;
  final double width;
  final double thickness;
  int quantity;
}

class _CutListTable extends StatelessWidget {
  const _CutListTable({required this.items});
  final List<_CutItem> items;

  String _mm(double value) => value == value.roundToDouble()
      ? value.toStringAsFixed(0) : value.toStringAsFixed(1);

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return const Card(child: Padding(padding: EdgeInsets.all(14), child: Text('No carcass components in this section.')));
    }
    return Card(child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        columns: const [
          DataColumn(label: Text('Component')),
          DataColumn(label: Text('Length (mm)')),
          DataColumn(label: Text('Width (mm)')),
          DataColumn(label: Text('Thickness (mm)')),
          DataColumn(label: Text('Qty')),
        ],
        rows: items.map((item) => DataRow(cells: [
          DataCell(Text(item.component)),
          DataCell(Text(_mm(item.length))),
          DataCell(Text(_mm(item.width))),
          DataCell(Text(_mm(item.thickness))),
          DataCell(Text(item.quantity.toString())),
        ])).toList(),
      ),
    ));
  }
}
