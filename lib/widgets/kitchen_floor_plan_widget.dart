import 'dart:math' as math;

import 'package:flutter/material.dart';

class KitchenFloorPlanWidget extends StatefulWidget {
  const KitchenFloorPlanWidget({
    super.key,
    this.initialLayout,
    this.walls = const [],
    this.selectedSide,
    this.onSideSelected,
    this.cabinetLevel = 'base',
    required this.onLayoutChanged,
  });

  final Map<String, dynamic>? initialLayout;
  final List<Map<String, dynamic>> walls;
  final String? selectedSide;

  /// Displays only the requested cabinet plan: 'base' or 'overhead'.
  final String cabinetLevel;
  final ValueChanged<String>? onSideSelected;
  final ValueChanged<Map<String, dynamic>> onLayoutChanged;

  @override
  State<KitchenFloorPlanWidget> createState() => _KitchenFloorPlanWidgetState();
}

class _KitchenFloorPlanWidgetState extends State<KitchenFloorPlanWidget> {
  static const List<String> _sideNames = ['A', 'B', 'C', 'D'];

  late Map<String, double> _sideLengths;
  late Set<String> _activeSides;

  bool _islandEnabled = false;
  double _islandWidth = 1800;
  double _islandDepth = 900;
  double _islandX = 0.5;
  double _islandY = 0.5;
  bool _islandRotated = false;

  String _selectedShape = 'L-shaped';

  @override
  void initState() {
    super.initState();

    final initial = widget.initialLayout ?? {};

    _sideLengths = {
      for (final side in _sideNames)
        side:
            ((initial['sideLengths'] as Map?)?[side] as num?)?.toDouble() ??
            3000,
    };

    _activeSides = Set<String>.from(
      (initial['activeSides'] as List?)?.cast<String>() ?? ['A', 'D'],
    );

    _selectedShape = initial['shape'] as String? ?? 'L-shaped';

    final island = initial['island'] as Map?;

    if (island != null) {
      _islandEnabled = island['enabled'] == true;
      _islandWidth = (island['width'] as num?)?.toDouble() ?? 1800;
      _islandDepth = (island['depth'] as num?)?.toDouble() ?? 900;
      _islandX = (island['x'] as num?)?.toDouble() ?? 0.5;
      _islandY = (island['y'] as num?)?.toDouble() ?? 0.5;
      _islandRotated = island['rotated'] == true;
    }
  }

  @override
  void didUpdateWidget(covariant KitchenFloorPlanWidget oldWidget) {
    super.didUpdateWidget(oldWidget);

    final initial = widget.initialLayout ?? {};
    _sideLengths = {
      for (final side in _sideNames)
        side:
            ((initial['sideLengths'] as Map?)?[side] as num?)?.toDouble() ??
            3000,
    };
    _activeSides = Set<String>.from(
      (initial['activeSides'] as List?)?.whereType<String>() ??
          const ['A', 'D'],
    );
    _selectedShape = initial['shape'] as String? ?? 'L-shaped';

    final island = initial['island'] as Map?;
    if (island != null) {
      _islandEnabled = island['enabled'] == true;
      _islandWidth = (island['width'] as num?)?.toDouble() ?? 1800;
      _islandDepth = (island['depth'] as num?)?.toDouble() ?? 900;
      _islandX = (island['x'] as num?)?.toDouble() ?? 0.5;
      _islandY = (island['y'] as num?)?.toDouble() ?? 0.5;
      _islandRotated = island['rotated'] == true;
    }
  }

  void _openFullScreenPlan() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        final transform = TransformationController();
        return Dialog.fullscreen(
          child: Scaffold(
            appBar: AppBar(
              title: Text(
                widget.cabinetLevel == 'overhead'
                    ? 'Overhead floor plan'
                    : 'Base floor plan',
              ),
              actions: [
                IconButton(
                  tooltip: 'Reset zoom',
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
            body: LayoutBuilder(
              builder: (context, constraints) {
                final side = math.max(
                  constraints.maxWidth,
                  constraints.maxHeight * 0.9,
                );
                return Center(
                  child: GestureDetector(
                    onDoubleTap: () {
                      transform.value = transform.value.isIdentity()
                          ? (Matrix4.identity()
                              ..scaleByDouble(2.0, 2.0, 1.0, 1.0))
                          : Matrix4.identity();
                    },
                    child: InteractiveViewer(
                      transformationController: transform,
                      minScale: 0.25,
                      maxScale: 8,
                      boundaryMargin: const EdgeInsets.all(500),
                      child: SizedBox(
                        width: side,
                        height: side,
                        child: CustomPaint(
                          painter: _FloorPlanPainter(
                            activeSides: _activeSides,
                            selectedSide: widget.selectedSide,
                            walls: widget.walls,
                            sideLengths: _sideLengths,
                            cabinetLevel: widget.cabinetLevel,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }

  void _notifyChanged() {
    widget.onLayoutChanged({
      'shape': _selectedShape,
      'activeSides': _sideNames
          .where((side) => _activeSides.contains(side))
          .toList(),
      'sideLengths': Map<String, double>.from(_sideLengths),
      'island': {
        'enabled': _islandEnabled,
        'width': _islandWidth,
        'depth': _islandDepth,
        'x': _islandX,
        'y': _islandY,
        'rotated': _islandRotated,
      },
    });
  }

  void _setShape(String shape) {
    setState(() {
      _selectedShape = shape;

      switch (shape) {
        case 'Straight':
          _activeSides = {'A'};
          break;
        case 'L-shaped':
          _activeSides = {'A', 'D'};
          break;
        case 'U-shaped':
          _activeSides = {'A', 'C', 'D'};
          break;
        case 'Four-sided':
          _activeSides = {'A', 'B', 'C', 'D'};
          break;
      }
    });

    _notifyChanged();
  }

  Future<void> _editSideLength(String side) async {
    final controller = TextEditingController(
      text: _sideLengths[side]!.toStringAsFixed(0),
    );

    final value = await showDialog<double>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Side $side length'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Wall length (mm)'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final parsed = double.tryParse(controller.text.trim());

              if (parsed == null || parsed <= 0) return;

              Navigator.pop(dialogContext, parsed);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );

    controller.dispose();

    if (value == null) return;

    setState(() {
      _sideLengths[side] = value;
    });

    _notifyChanged();
  }

  Future<void> _editIslandDimensions() async {
    final widthController = TextEditingController(
      text: _islandWidth.toStringAsFixed(0),
    );

    final depthController = TextEditingController(
      text: _islandDepth.toStringAsFixed(0),
    );

    final result = await showDialog<List<double>>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Island dimensions'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: widthController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Island length (mm)',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: depthController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(labelText: 'Island depth (mm)'),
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
              final width = double.tryParse(widthController.text.trim());
              final depth = double.tryParse(depthController.text.trim());

              if (width == null || depth == null || width <= 0 || depth <= 0) {
                return;
              }

              Navigator.pop(dialogContext, [width, depth]);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );

    widthController.dispose();
    depthController.dispose();

    if (result == null) return;

    setState(() {
      _islandWidth = result[0];
      _islandDepth = result[1];
    });

    _notifyChanged();
  }

  void _toggleSide(String side, bool enabled) {
    setState(() {
      if (enabled) {
        _activeSides.add(side);
      } else {
        _activeSides.remove(side);
      }

      _selectedShape = 'Custom';
    });

    _notifyChanged();
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.cabinetLevel == 'overhead'
                        ? 'Overhead cabinet floor plan'
                        : 'Base cabinet floor plan',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: 'Open full screen',
                  onPressed: _openFullScreenPlan,
                  icon: const Icon(Icons.fullscreen),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Choose the wall arrangement, set wall lengths '
              'and position the island.',
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _selectedShape,
              decoration: const InputDecoration(
                labelText: 'Kitchen shape',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(
                  value: 'Straight',
                  child: Text('Straight kitchen – 1 side'),
                ),
                DropdownMenuItem(
                  value: 'L-shaped',
                  child: Text('L-shaped kitchen – 2 sides'),
                ),
                DropdownMenuItem(
                  value: 'U-shaped',
                  child: Text('U-shaped kitchen – 3 sides'),
                ),
                DropdownMenuItem(
                  value: 'Four-sided',
                  child: Text('Four-sided kitchen – 4 sides'),
                ),
                DropdownMenuItem(
                  value: 'Custom',
                  child: Text('Custom arrangement'),
                ),
              ],
              onChanged: (value) {
                if (value != null) _setShape(value);
              },
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _sideNames.map((side) {
                return FilterChip(
                  label: Text('Side $side'),
                  selected: _activeSides.contains(side),
                  onSelected: (selected) => _toggleSide(side, selected),
                );
              }).toList(),
            ),
            const SizedBox(height: 18),
            AspectRatio(
              aspectRatio: 1,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final size = constraints.biggest;

                  return Stack(
                    children: [
                      Positioned.fill(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: _openFullScreenPlan,
                          child: CustomPaint(
                            painter: _FloorPlanPainter(
                              activeSides: _activeSides,
                              selectedSide: widget.selectedSide,
                              walls: widget.walls,
                              sideLengths: _sideLengths,
                              cabinetLevel: widget.cabinetLevel,
                            ),
                          ),
                        ),
                      ),
                      _sideLabel(
                        side: 'A',
                        alignment: Alignment.topCenter,
                        wall: _wallForSide('A'),
                        selected: widget.selectedSide == 'A',
                        onTap: () => widget.onSideSelected?.call('A'),
                      ),
                      _sideLabel(
                        side: 'B',
                        alignment: Alignment.centerRight,
                        wall: _wallForSide('B'),
                        selected: widget.selectedSide == 'B',
                        onTap: () => widget.onSideSelected?.call('B'),
                      ),
                      _sideLabel(
                        side: 'C',
                        alignment: Alignment.bottomCenter,
                        wall: _wallForSide('C'),
                        selected: widget.selectedSide == 'C',
                        onTap: () => widget.onSideSelected?.call('C'),
                      ),
                      _sideLabel(
                        side: 'D',
                        alignment: Alignment.centerLeft,
                        wall: _wallForSide('D'),
                        selected: widget.selectedSide == 'D',
                        onTap: () => widget.onSideSelected?.call('D'),
                      ),
                      if (_islandEnabled)
                        Positioned(
                          left: (_islandX * size.width).clamp(
                            0.0,
                            size.width - 90,
                          ),
                          top: (_islandY * size.height).clamp(
                            0.0,
                            size.height - 60,
                          ),
                          child: GestureDetector(
                            onPanUpdate: (details) {
                              setState(() {
                                _islandX =
                                    (_islandX + details.delta.dx / size.width)
                                        .clamp(0.05, 0.85);
                                _islandY =
                                    (_islandY + details.delta.dy / size.height)
                                        .clamp(0.05, 0.85);
                              });
                            },
                            onPanEnd: (_) => _notifyChanged(),
                            child: Container(
                              width: _islandRotated ? 60 : 100,
                              height: _islandRotated ? 100 : 60,
                              decoration: BoxDecoration(
                                color: Theme.of(context)
                                    .colorScheme
                                    .tertiaryContainer,
                                border: Border.all(
                                  color: Theme.of(context).colorScheme.tertiary,
                                  width: 2,
                                ),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Center(
                                child: Text(
                                  'ISLAND',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Select a side to edit its length:',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _sideNames.map((side) {
                return OutlinedButton(
                  onPressed: () => _editSideLength(side),
                  child: Text(
                    '$side: ${_sideLengths[side]!.toStringAsFixed(0)} mm',
                  ),
                );
              }).toList(),
            ),
            const Divider(height: 28),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Include kitchen island'),
              subtitle: const Text(
                'The island is separate from the four wall sides.',
              ),
              value: _islandEnabled,
              onChanged: (value) {
                setState(() => _islandEnabled = value);
                _notifyChanged();
              },
            ),
            if (_islandEnabled) ...[
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _editIslandDimensions,
                      icon: const Icon(Icons.straighten),
                      label: const Text('Island dimensions'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'Rotate island',
                    onPressed: () {
                      setState(() {
                        _islandRotated = !_islandRotated;
                      });
                      _notifyChanged();
                    },
                    icon: const Icon(Icons.rotate_90_degrees_cw),
                  ),
                ],
              ),
              Text(
                'Island: ${_islandWidth.toStringAsFixed(0)} × '
                '${_islandDepth.toStringAsFixed(0)} mm',
              ),
              const SizedBox(height: 6),
              const Text(
                'Drag the island inside the plan to position it. '
                'The drawing is a layout guide; final clearances '
                'must be checked using actual room measurements.',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Map<String, dynamic>? _wallForSide(String side) {
    for (final wall in widget.walls) {
      if ((wall['side'] as String?) == side) return wall;
    }
    return null;
  }

  Widget _sideLabel({
    required String side,
    required Alignment alignment,
    required Map<String, dynamic>? wall,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final active = _activeSides.contains(side);
    final cabinetCount = (wall?['cabinets'] as List?)?.length ?? 0;
    final wallName = wall?['name'] as String?;
    final label = wallName == null
        ? 'SIDE $side · Not assigned'
        : 'SIDE $side · $wallName · $cabinetCount units';

    final labelChip = Padding(
      padding: const EdgeInsets.all(5),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(6),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 155),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(
              color: selected
                  ? Theme.of(context).colorScheme.primary
                  : active
                  ? Theme.of(context).colorScheme.primaryContainer
                  : Theme.of(context).colorScheme.surfaceContainerHighest,
              border: selected
                  ? Border.all(
                      color: Theme.of(context).colorScheme.primary,
                      width: 2,
                    )
                  : null,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: selected
                    ? Theme.of(context).colorScheme.onPrimary
                    : null,
                fontWeight: FontWeight.bold,
                fontSize: 10,
              ),
            ),
          ),
        ),
      ),
    );

    // Side B and D run vertically, so rotate their labels to follow the
    // vertical dimension strings instead of placing horizontal chips over them.
    return Align(
      alignment: alignment,
      child: (side == 'B' || side == 'D')
          ? Transform.rotate(angle: -math.pi / 2, child: labelChip)
          : labelChip,
    );
  }
}

class _FloorPlanPainter extends CustomPainter {
  const _FloorPlanPainter({
    required this.activeSides,
    required this.selectedSide,
    required this.walls,
    required this.sideLengths,
    required this.cabinetLevel,
  });

  final Set<String> activeSides;
  final String? selectedSide;
  final List<Map<String, dynamic>> walls;
  final Map<String, double> sideLengths;
  final String cabinetLevel;

  // Leave room around the room outline for architectural dimension strings.
  static const double _margin = 68;

  List<Map<String, dynamic>> _planCabinets(Map<String, dynamic>? wall) {
    final raw = (wall?['cabinets'] as List? ?? []).whereType<Map>();
    final overhead = cabinetLevel == 'overhead';
    return raw.map((item) => Map<String, dynamic>.from(item)).where((item) {
      final type = (item['type'] as String? ?? 'Base').toLowerCase();
      final isOverhead = type == 'overhead' || type == 'wall';
      return overhead ? isOverhead : !isOverhead;
    }).toList();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final left = _margin;
    final top = _margin;
    final right = size.width - _margin;
    final bottom = size.height - _margin;
    final planWidth = right - left;
    final planHeight = bottom - top;

    final wallPaint = Paint()
      ..color = const Color(0xFF263B59)
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.square;
    final selectedPaint = Paint()
      ..color = const Color(0xFF1976D2)
      ..strokeWidth = 12
      ..strokeCap = StrokeCap.square;
    final inactivePaint = Paint()
      ..color = Colors.grey.shade400
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.square;

    void drawSide(String side, Offset start, Offset end) {
      canvas.drawLine(
        start,
        end,
        selectedSide == side
            ? selectedPaint
            : activeSides.contains(side)
            ? wallPaint
            : inactivePaint,
      );
    }

    drawSide('A', Offset(left, top), Offset(right, top));
    drawSide('B', Offset(right, top), Offset(right, bottom));
    drawSide('C', Offset(right, bottom), Offset(left, bottom));
    drawSide('D', Offset(left, bottom), Offset(left, top));

    final outlinePaint = Paint()
      ..color = Colors.black12
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.drawRect(Rect.fromLTRB(left, top, right, bottom), outlinePaint);

    // Floor-level cabinet footprints are positioned with corner returns.
    // A carcass on one wall starts after the depth of the carcass meeting it
    // on the adjacent wall. The stored cabinet width/depth are never changed.
    final floorFootprints = <MapEntry<String, Rect>>[];

    // Resolve each corner independently. The cabinet placed first owns the
    // corner; only the later wall's endpoint is shifted by the earlier depth.
    final endpointCandidates = <String, ({double depth, int order})?>{};
    var sequence = 0;
    var maxSavedOrder = -1;
    for (final wall in walls) {
      for (final item in _planCabinets(wall)) {
        final saved = (item['placementOrder'] as num?)?.toInt();
        if (saved != null && saved > maxSavedOrder) maxSavedOrder = saved;
      }
    }
    for (final side in const ['A', 'B', 'C', 'D']) {
      final wall = _wallForSide(side);
      final cabinets = _planCabinets(wall).where((item) {
        final type = item['type'] as String? ?? 'Base';
        final usesDepth = cabinetLevel == 'overhead'
            ? (type == 'Overhead' || type == 'Wall')
            : _usesCornerOffset(type);
        return usesDepth && ((item['width'] as num?)?.toDouble() ?? 0) > 0;
      }).toList();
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

    // Perimeter direction: A left->right, B top->bottom,
    // C right->left, D bottom->top.
    final cornerOffsets = <String, (double, double)>{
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

    double positiveRoomDimension(Iterable<String> sides, double fallback) {
      final values = sides
          .map((side) => sideLengths[side] ?? 0)
          .where((value) => value > 0)
          .toList();
      if (values.isEmpty) return fallback;
      return values.reduce((a, b) => a + b) / values.length;
    }

    final horizontalRoomMm = positiveRoomDimension(const ['A', 'C'], 3000);
    final verticalRoomMm = positiveRoomDimension(const ['B', 'D'], 3000);

    for (final side in const ['A', 'B', 'C', 'D']) {
      final wall = _wallForSide(side);
      if (wall == null || !activeSides.contains(side)) continue;

      final rawCabinets = _planCabinets(wall);
      if (rawCabinets.isEmpty) continue;

      final wallLength = (wall['length'] is num)
          ? (wall['length'] as num).toDouble()
          : (sideLengths[side] ?? 3000);
      if (wallLength <= 0) continue;

      final horizontal = side == 'A' || side == 'C';
      final sidePixels = horizontal ? planWidth : planHeight;
      final offsets = cornerOffsets[side] ?? (0.0, 0.0);
      final startOffset = offsets.$1;

      // Cabinet placement x is measured from the usable run, after the
      // start-side corner clearance. Convert it to the wall coordinate once,
      // then stop the footprint at the opposite corner-clearance boundary.
      // Do not alter the stored cabinet width or depth.

      // Depth is scaled against the room dimension perpendicular to the wall,
      // rather than incorrectly using the wall's own run length.
      final perpendicularMm = horizontal ? verticalRoomMm : horizontalRoomMm;
      final perpendicularPixels = horizontal ? planHeight : planWidth;

      for (final rawCabinet in rawCabinets) {
        final cabinet = Map<String, dynamic>.from(rawCabinet);
        final xMm = (cabinet['x'] as num?)?.toDouble() ?? 0;
        final widthMm = (cabinet['width'] as num?)?.toDouble() ?? 0;
        final depthMm = (cabinet['depth'] as num?)?.toDouble() ?? 600;
        if (widthMm <= 0) continue;

        final type = cabinet['type'] as String? ?? 'Base';
        final isFloorLevel = cabinetLevel == 'overhead'
            ? (type == 'Overhead' || type == 'Wall')
            : _usesCornerOffset(type);

        // xMm is relative to the usable run, whose origin is the corner
        // clearance boundary. Apply that start clearance once. The far end
        // is clipped at the opposite adjacent-wall carcass depth so a
        // cabinet cannot intrude into either corner-return zone.
        // Keep the complete carcass footprint visible. Corner offsets move
        // the cabinet; they never shorten its stored or drawn width.
        final appliesRunOffset = isFloorLevel || type == 'Spacer';
        final effectiveStartMm = xMm + (appliesRunOffset ? startOffset : 0);
        final effectiveEndMm = effectiveStartMm + widthMm;
        if (effectiveEndMm <= effectiveStartMm) continue;

        final startPx = effectiveStartMm / wallLength * sidePixels;
        final endPx = effectiveEndMm / wallLength * sidePixels;
        if (endPx - startPx < 1) continue;

        final depthPx = (depthMm / perpendicularMm * perpendicularPixels)
            .clamp(0.0, perpendicularPixels)
            .toDouble();
        final fillColor = type == 'Overhead' || type == 'Wall'
            ? const Color(0xFFDCE8F8)
            : type.toLowerCase().contains('pantry')
            ? const Color(0xFFFFE5B8)
            : const Color(0xFFDDEBDD);
        final blockPaint = Paint()..color = fillColor;
        final borderPaint = Paint()
          ..color = const Color(0xFF34465F)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2;

        late Rect rect;
        switch (side) {
          case 'A':
            rect = Rect.fromLTRB(
              left + startPx,
              top + 5,
              left + endPx,
              top + depthPx,
            );
            break;
          case 'B':
            // Align the visible carcass flush with the right-hand wall face.
            // Do not inset this edge: it must meet the Side A/C corner return.
            rect = Rect.fromLTRB(
              right - depthPx,
              top + startPx,
              right,
              top + endPx,
            );
            break;
          case 'C':
            rect = Rect.fromLTRB(
              right - endPx,
              bottom - depthPx,
              right - startPx,
              bottom - 5,
            );
            break;
          default:
            // Align the visible carcass flush with the left-hand wall face.
            // Do not inset this edge: it must meet the Side A/C corner return.
            rect = Rect.fromLTRB(
              left,
              bottom - endPx,
              left + depthPx,
              bottom - startPx,
            );
        }

        canvas.drawRect(rect, blockPaint);
        canvas.drawRect(rect, borderPaint);

        if (isFloorLevel) {
          // Collision geometry uses the actual wall-face boundary, not the
          // 5px visual inset used to keep cabinet borders off the wall stroke.
          // This prevents a harmless drawing inset from being reported as
          // a physical cabinet overlap.
          late Rect collisionRect;
          switch (side) {
            case 'A':
              collisionRect = Rect.fromLTRB(
                left + startPx,
                top,
                left + endPx,
                top + depthPx,
              );
              break;
            case 'B':
              collisionRect = Rect.fromLTRB(
                right - depthPx,
                top + startPx,
                right,
                top + endPx,
              );
              break;
            case 'C':
              collisionRect = Rect.fromLTRB(
                right - endPx,
                bottom - depthPx,
                right - startPx,
                bottom,
              );
              break;
            default:
              collisionRect = Rect.fromLTRB(
                left,
                bottom - endPx,
                left + depthPx,
                bottom - startPx,
              );
          }
          floorFootprints.add(MapEntry(side, collisionRect));
        }

        if (rect.width >= 25 && rect.height >= 12) {
          final label = TextPainter(
            text: TextSpan(
              text: widthMm.toStringAsFixed(0),
              style: const TextStyle(
                color: Color(0xFF263238),
                fontSize: 8,
                fontWeight: FontWeight.w600,
              ),
            ),
            textDirection: TextDirection.ltr,
            maxLines: 1,
          )..layout(maxWidth: 48);

          canvas.save();
          canvas.translate(rect.center.dx, rect.center.dy);
          if (side == 'B' || side == 'D') {
            canvas.rotate(-1.57079632679);
          }
          label.paint(canvas, Offset(-label.width / 2, -label.height / 2));
          canvas.restore();
        }
      }
    }

    // Dimension strings for the complete floor plan. These follow the same
    // arrow, extension-line and millimetre-label convention as the wall
    // elevation drawing. Cabinet measurements are the stored widths; corner
    // returns are shown separately and never alter cabinet dimensions.
    final dimensionPaint = Paint()
      ..color = const Color(0xFF263238)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9;
    final extensionPaint = Paint()
      ..color = const Color(0xFF78909C)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.65;

    void drawDimension(Offset p1, Offset p2, String label) {
      canvas.drawLine(p1, p2, dimensionPaint);
      const arrow = 3.5;
      final dx = p2.dx - p1.dx;
      final dy = p2.dy - p1.dy;
      final length = math.sqrt(dx * dx + dy * dy);
      if (length < 1) return;
      final ux = dx / length;
      final uy = dy / length;
      final nx = -uy;
      final ny = ux;
      for (final point in [p1, p2]) {
        final direction = point == p1 ? 1.0 : -1.0;
        canvas.drawLine(
          point,
          Offset(
            point.dx + direction * ux * arrow + nx * arrow,
            point.dy + direction * uy * arrow + ny * arrow,
          ),
          dimensionPaint,
        );
        canvas.drawLine(
          point,
          Offset(
            point.dx + direction * ux * arrow - nx * arrow,
            point.dy + direction * uy * arrow - ny * arrow,
          ),
          dimensionPaint,
        );
      }
      final text = TextPainter(
        text: TextSpan(
          text: label,
          style: const TextStyle(
            color: Color(0xFF263238),
            fontSize: 8,
            fontWeight: FontWeight.w600,
            backgroundColor: Color(0xFFF7F9FC),
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout(maxWidth: 160);
      canvas.save();
      canvas.translate((p1.dx + p2.dx) / 2, (p1.dy + p2.dy) / 2);
      if (dy.abs() > dx.abs()) canvas.rotate(-math.pi / 2);
      text.paint(canvas, Offset(-text.width / 2, -text.height / 2 - 5));
      canvas.restore();
    }

    void drawExtension(Offset from, Offset to) {
      canvas.drawLine(from, to, extensionPaint);
    }

    for (final side in const ['A', 'B', 'C', 'D']) {
      final wall = _wallForSide(side);
      if (wall == null || !activeSides.contains(side)) continue;
      final raw = wall['cabinets'];
      if (raw is! List) continue;
      final wallLength =
          (wall['length'] as num?)?.toDouble() ?? (sideLengths[side] ?? 3000);
      if (wallLength <= 0) continue;
      final horizontal = side == 'A' || side == 'C';
      final pixels = horizontal ? planWidth : planHeight;
      final offsets = cornerOffsets[side] ?? (0.0, 0.0);
      final startOffset = offsets.$1;
      final endOffset = offsets.$2;

      // Individual cabinet width dimensions, in wall order.
      for (final item in raw.whereType<Map>()) {
        final cabinet = Map<String, dynamic>.from(item);
        final type = cabinet['type'] as String? ?? 'Base';
        final x = (cabinet['x'] as num?)?.toDouble() ?? 0;
        final width = (cabinet['width'] as num?)?.toDouble() ?? 0;
        if (width <= 0) continue;
        final isFloor = _usesCornerOffset(type);
        final followsFloorRun = isFloor || type == 'Spacer';
        final fromMm = x + (followsFloorRun ? startOffset : 0);
        final toMm = fromMm + width;
        final fromPx = (fromMm / wallLength * pixels)
            .clamp(0.0, pixels)
            .toDouble();
        final toPx = (toMm / wallLength * pixels).clamp(0.0, pixels).toDouble();
        if (toPx - fromPx < 12) continue;
        if (horizontal) {
          final y = side == 'A' ? top - 17 : bottom + 17;
          final x1 = side == 'A' ? left + fromPx : right - fromPx;
          final x2 = side == 'A' ? left + toPx : right - toPx;
          final p1 = Offset(x1, y);
          final p2 = Offset(x2, y);
          drawExtension(Offset(x1, side == 'A' ? top - 5 : bottom + 5), p1);
          drawExtension(Offset(x2, side == 'A' ? top - 5 : bottom + 5), p2);
          drawDimension(p1, p2, width.toStringAsFixed(0));
        } else {
          final xLine = side == 'B' ? right + 17 : left - 17;
          final y1 = side == 'B' ? top + fromPx : bottom - fromPx;
          final y2 = side == 'B' ? top + toPx : bottom - toPx;
          final p1 = Offset(xLine, y1);
          final p2 = Offset(xLine, y2);
          drawExtension(Offset(side == 'B' ? right + 5 : left - 5, y1), p1);
          drawExtension(Offset(side == 'B' ? right + 5 : left - 5, y2), p2);
          drawDimension(p1, p2, width.toStringAsFixed(0));
        }
      }

      // Overall wall length is on a second dimension row, outside the
      // individual cabinet dimensions.
      if (horizontal) {
        final y = side == 'A' ? top - 39 : bottom + 39;
        final p1 = Offset(left, y);
        final p2 = Offset(right, y);
        drawExtension(Offset(left, side == 'A' ? top - 5 : bottom + 5), p1);
        drawExtension(Offset(right, side == 'A' ? top - 5 : bottom + 5), p2);
        drawDimension(p1, p2, 'OVERALL ${wallLength.toStringAsFixed(0)} mm');
      } else {
        final xLine = side == 'B' ? right + 39 : left - 39;
        final p1 = Offset(xLine, top);
        final p2 = Offset(xLine, bottom);
        drawExtension(Offset(side == 'B' ? right + 5 : left - 5, top), p1);
        drawExtension(Offset(side == 'B' ? right + 5 : left - 5, bottom), p2);
        drawDimension(p1, p2, 'OVERALL ${wallLength.toStringAsFixed(0)} mm');
      }

      // Mark the two corner-return clearances as separate dimensions.
      if (startOffset > 0 || endOffset > 0) {
        final startPx = startOffset / wallLength * pixels;
        final endPx = endOffset / wallLength * pixels;
        if (horizontal) {
          final y = side == 'A' ? top - 55 : bottom + 55;
          if (startOffset > 0) {
            final a = side == 'A' ? left : right;
            final b = side == 'A' ? left + startPx : right - startPx;
            drawDimension(
              Offset(a, y),
              Offset(b, y),
              startOffset.toStringAsFixed(0),
            );
          }
          if (endOffset > 0) {
            final a = side == 'A' ? right - endPx : left + endPx;
            final b = side == 'A' ? right : left;
            drawDimension(
              Offset(a, y),
              Offset(b, y),
              endOffset.toStringAsFixed(0),
            );
          }
        } else {
          final xLine = side == 'B' ? right + 55 : left - 55;
          if (startOffset > 0) {
            final a = side == 'B' ? top : bottom;
            final b = side == 'B' ? top + startPx : bottom - startPx;
            drawDimension(
              Offset(xLine, a),
              Offset(xLine, b),
              startOffset.toStringAsFixed(0),
            );
          }
          if (endOffset > 0) {
            final a = side == 'B' ? bottom - endPx : top + endPx;
            final b = side == 'B' ? bottom : top;
            drawDimension(
              Offset(xLine, a),
              Offset(xLine, b),
              endOffset.toStringAsFixed(0),
            );
          }
        }
      }
    }

    // Only actual area intersections are highlighted. Cabinets that meet
    // after the corner offset touch without being treated as overlapping.
    const adjacentPairs = <(String, String)>[
      ('A', 'B'),
      ('B', 'C'),
      ('C', 'D'),
      ('D', 'A'),
    ];
    final conflictFill = Paint()
      ..color = const Color(0x66E53935)
      ..style = PaintingStyle.fill;
    final conflictBorder = Paint()
      ..color = const Color(0xFFE53935)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    for (final pair in adjacentPairs) {
      final firstRects = floorFootprints
          .where((entry) => entry.key == pair.$1)
          .map((entry) => entry.value);
      final secondRects = floorFootprints
          .where((entry) => entry.key == pair.$2)
          .map((entry) => entry.value);
      for (final firstRect in firstRects) {
        for (final secondRect in secondRects) {
          final overlap = firstRect.intersect(secondRect);
          if (overlap.width > 0.5 && overlap.height > 0.5) {
            canvas.drawRect(overlap, conflictFill);
            canvas.drawRect(overlap, conflictBorder);
          }
        }
      }
    }
  }

  bool _usesCornerOffset(String type) {
    return type == 'Base' || type == 'Corner' || type == 'Tall pantry';
  }

  Map<String, dynamic>? _wallForSide(String side) {
    for (final wall in walls) {
      if (wall['side'] == side) return wall;
    }
    return null;
  }

  @override
  bool shouldRepaint(covariant _FloorPlanPainter oldDelegate) {
    return oldDelegate.activeSides != activeSides ||
        oldDelegate.selectedSide != selectedSide ||
        oldDelegate.walls != walls ||
        oldDelegate.sideLengths != sideLengths ||
        oldDelegate.cabinetLevel != cabinetLevel;
  }
}
