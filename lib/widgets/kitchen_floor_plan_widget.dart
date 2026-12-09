
import 'package:flutter/material.dart';

class KitchenFloorPlanWidget extends StatefulWidget {
  const KitchenFloorPlanWidget({
    super.key,
    this.initialLayout,
    required this.onLayoutChanged,
  });

  final Map<String, dynamic>? initialLayout;
  final ValueChanged<Map<String, dynamic>> onLayoutChanged;

  @override
  State<KitchenFloorPlanWidget> createState() =>
      _KitchenFloorPlanWidgetState();
}

class _KitchenFloorPlanWidgetState
    extends State<KitchenFloorPlanWidget> {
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
        side: ((initial['sideLengths'] as Map?)?[side] as num?)
                ?.toDouble() ??
            3000,
    };

    _activeSides = Set<String>.from(
      (initial['activeSides'] as List?)?.cast<String>() ??
          ['A', 'D'],
    );

    _selectedShape =
        initial['shape'] as String? ?? 'L-shaped';

    final island = initial['island'] as Map?;

    if (island != null) {
      _islandEnabled = island['enabled'] == true;
      _islandWidth =
          (island['width'] as num?)?.toDouble() ?? 1800;
      _islandDepth =
          (island['depth'] as num?)?.toDouble() ?? 900;
      _islandX =
          (island['x'] as num?)?.toDouble() ?? 0.5;
      _islandY =
          (island['y'] as num?)?.toDouble() ?? 0.5;
      _islandRotated = island['rotated'] == true;
    }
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
          keyboardType: const TextInputType.numberWithOptions(
            decimal: true,
          ),
          decoration: const InputDecoration(
            labelText: 'Wall length (mm)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final parsed =
                  double.tryParse(controller.text.trim());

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
              keyboardType:
                  const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Island length (mm)',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: depthController,
              keyboardType:
                  const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Island depth (mm)',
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
              final width =
                  double.tryParse(widthController.text.trim());
              final depth =
                  double.tryParse(depthController.text.trim());

              if (width == null ||
                  depth == null ||
                  width <= 0 ||
                  depth <= 0) {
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
            Text(
              'Kitchen floor plan',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            const Text(
              'Choose the wall arrangement, set wall lengths '
              'and position the island.',
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              value: _selectedShape,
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
                  onSelected: (selected) =>
                      _toggleSide(side, selected),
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
                        child: CustomPaint(
                          painter: _FloorPlanPainter(
                            activeSides: _activeSides,
                          ),
                        ),
                      ),
                      _sideLabel(
                        side: 'A',
                        alignment: Alignment.topCenter,
                        width: size.width,
                      ),
                      _sideLabel(
                        side: 'B',
                        alignment: Alignment.centerRight,
                        width: size.width,
                      ),
                      _sideLabel(
                        side: 'C',
                        alignment: Alignment.bottomCenter,
                        width: size.width,
                      ),
                      _sideLabel(
                        side: 'D',
                        alignment: Alignment.centerLeft,
                        width: size.width,
                      ),
                      if (_islandEnabled)
                        Positioned(
                          left: (_islandX * size.width)
                              .clamp(0.0, size.width - 90),
                          top: (_islandY * size.height)
                              .clamp(0.0, size.height - 60),
                          child: GestureDetector(
                            onPanUpdate: (details) {
                              setState(() {
                                _islandX = (_islandX +
                                        details.delta.dx /
                                            size.width)
                                    .clamp(0.05, 0.85);
                                _islandY = (_islandY +
                                        details.delta.dy /
                                            size.height)
                                    .clamp(0.05, 0.85);
                              });
                              _notifyChanged();
                            },
                            child: Container(
                              width: _islandRotated ? 60 : 100,
                              height: _islandRotated ? 100 : 60,
                              decoration: BoxDecoration(
                                color: Theme.of(context)
                                    .colorScheme
                                    .tertiaryContainer,
                                border: Border.all(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .tertiary,
                                  width: 2,
                                ),
                                borderRadius:
                                    BorderRadius.circular(6),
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
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _sideLabel({
    required String side,
    required Alignment alignment,
    required double width,
  }) {
    final active = _activeSides.contains(side);

    return Align(
      alignment: alignment,
      child: Padding(
        padding: const EdgeInsets.all(5),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: 10,
            vertical: 5,
          ),
          decoration: BoxDecoration(
            color: active
                ? Theme.of(context).colorScheme.primaryContainer
                : Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            'SIDE $side',
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 11,
            ),
          ),
        ),
      ),
    );
  }
}

class _FloorPlanPainter extends CustomPainter {
  const _FloorPlanPainter({
    required this.activeSides,
  });

  final Set<String> activeSides;

  @override
  void paint(Canvas canvas, Size size) {
    const margin = 35.0;

    final left = margin;
    final top = margin;
    final right = size.width - margin;
    final bottom = size.height - margin;

    final wallPaint = Paint()
      ..color = const Color(0xFF263B59)
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.square;

    final inactivePaint = Paint()
      ..color = Colors.grey.shade400
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.square;

    void drawSide(
      String side,
      Offset start,
      Offset end,
    ) {
      canvas.drawLine(
        start,
        end,
        activeSides.contains(side)
            ? wallPaint
            : inactivePaint,
      );
    }

    drawSide('A', Offset(left, top), Offset(right, top));
    drawSide('B', Offset(right, top), Offset(right, bottom));
    drawSide('C', Offset(left, bottom), Offset(right, bottom));
    drawSide('D', Offset(left, top), Offset(left, bottom));

    final cornerPaint = Paint()
      ..color = Colors.black12
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    canvas.drawRect(
      Rect.fromLTRB(left, top, right, bottom),
      cornerPaint,
    );
  }

  @override
  bool shouldRepaint(
    covariant _FloorPlanPainter oldDelegate,
  ) {
    return oldDelegate.activeSides != activeSides;
  }
}
