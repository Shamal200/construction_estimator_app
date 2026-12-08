
class CarcassCalculationService {
  /// Converts the cabinet type saved by Kitchen Designer into
  /// the calculation type used by the shared engine.
  static CarcassType? typeFromKitchenDesigner(String value) {
    switch (value.trim().toLowerCase()) {
      case 'base':
      case 'corner':
        return CarcassType.base;

      case 'overhead':
      case 'wall':
        return CarcassType.overhead;

      case 'tall pantry':
      case 'pantry':
        return CarcassType.pantry;

      case 'spacer':
        return null;

      default:
        return null;
    }
  }

  /// Builds all carcass components using the agreed Board
  /// Calculator construction rules.
  static CarcassCalculationResult calculate({
    required List<CarcassEntry> entries,
    required double boardThickness,
    required double? backboardThickness,
  }) {
    if (!boardThickness.isFinite || boardThickness <= 0) {
      return CarcassCalculationResult.invalid(
        'Invalid carcass board thickness.',
      );
    }

    if (backboardThickness != null &&
        (!backboardThickness.isFinite || backboardThickness <= 0)) {
      return CarcassCalculationResult.invalid(
        'Invalid backboard thickness.',
      );
    }

    final allParts = <CarcassPart>[];

    var mainPanelCount = 0;
    var backPanelCount = 0;
    var totalArea = 0.0;

    for (final entry in entries) {
      final length = entry.length;
      final height = entry.height;
      final depth = entry.depth;

      if (![length, height, depth].every(
        (value) => value.isFinite && value > 0,
      )) {
        return CarcassCalculationResult.invalid(
          'Invalid dimensions for ${entry.name}.',
        );
      }

      if (entry.quantity <= 0 ||
          entry.shelves < 0) {
        return CarcassCalculationResult.invalid(
          'Invalid quantity or shelf count for ${entry.name}.',
        );
      }

      final betweenSides = length - (2 * boardThickness);

      if (betweenSides <= 0) {
        return CarcassCalculationResult.invalid(
          '${entry.name} is too narrow for the selected board thickness.',
        );
      }

      final parts = <CarcassPart>[];

      switch (entry.type) {
        case CarcassType.base:
          final sideHeight = height - (2 * boardThickness);

          if (sideHeight <= 0) {
            return CarcassCalculationResult.invalid(
              '${entry.name} is too short for the selected board thickness.',
            );
          }

          // Bottom: full cabinet length x depth.
          parts.add(CarcassPart(
            name: 'Base bottom',
            length: length,
            width: depth,
            thickness: boardThickness,
            quantity: 1,
          ));

          // Two sides.
          parts.add(CarcassPart(
            name: 'Base sides',
            length: sideHeight,
            width: depth,
            thickness: boardThickness,
            quantity: 2,
          ));

          // Front and rear rails.
          parts.add(CarcassPart(
            name: 'Base front/rear rails',
            length: length,
            width: 100,
            thickness: boardThickness,
            quantity: 2,
          ));

          if (entry.shelves > 0) {
            parts.add(CarcassPart(
              name: 'Base shelves',
              length: betweenSides,
              width: depth,
              thickness: boardThickness,
              quantity: entry.shelves,
            ));
          }
          break;

        case CarcassType.overhead:
          // Two full-height sides.
          parts.add(CarcassPart(
            name: 'Overhead sides',
            length: height,
            width: depth,
            thickness: boardThickness,
            quantity: 2,
          ));

          // Top and bottom fit between sides.
          parts.add(CarcassPart(
            name: 'Overhead top/bottom',
            length: betweenSides,
            width: depth,
            thickness: boardThickness,
            quantity: 2,
          ));

          if (entry.shelves > 0) {
            parts.add(CarcassPart(
              name: 'Overhead shelves',
              length: betweenSides,
              width: depth,
              thickness: boardThickness,
              quantity: entry.shelves,
            ));
          }

          // Two 100 mm nailers.
          parts.add(CarcassPart(
            name: 'Overhead nailers',
            length: betweenSides,
            width: 100,
            thickness: boardThickness,
            quantity: 2,
          ));
          break;

        case CarcassType.pantry:
          // Two full-height sides.
          parts.add(CarcassPart(
            name: 'Pantry sides',
            length: height,
            width: depth,
            thickness: boardThickness,
            quantity: 2,
          ));

          // Top and bottom fit between sides.
          parts.add(CarcassPart(
            name: 'Pantry top/bottom',
            length: betweenSides,
            width: depth,
            thickness: boardThickness,
            quantity: 2,
          ));

          if (entry.shelves > 0) {
            parts.add(CarcassPart(
              name: 'Pantry shelves',
              length: betweenSides,
              width: depth,
              thickness: boardThickness,
              quantity: entry.shelves,
            ));
          }

          // Pantry nailers are enabled by default in the entry.
          if (entry.pantryNailers) {
            parts.add(CarcassPart(
              name: 'Pantry nailers',
              length: betweenSides,
              width: 100,
              thickness: boardThickness,
              quantity: 2,
            ));
          }
          break;
      }

      // Multiply every component by cabinet quantity.
      for (final part in parts) {
        final totalQuantity = part.quantity * entry.quantity;

        final multiplied = part.copyWith(
          quantity: totalQuantity,
        );

        allParts.add(multiplied);

        mainPanelCount += totalQuantity;

        totalArea +=
            part.length * part.width * totalQuantity;
      }

      // One full-size back panel per carcass.
      if (backboardThickness != null) {
        allParts.add(CarcassPart(
          name: 'Full back panel',
          length: length,
          width: height,
          thickness: backboardThickness,
          quantity: entry.quantity,
          isBack: true,
        ));

        backPanelCount += entry.quantity;

        totalArea +=
            length * height * entry.quantity;
      }
    }

    return CarcassCalculationResult(
      valid: true,
      error: '',
      parts: _groupParts(allParts),
      mainPanelCount: mainPanelCount,
      backPanelCount: backPanelCount,
      totalAreaM2: totalArea / 1000000,
    );
  }

  /// Group matching components without ever combining
  /// carcass board and backboard materials.
  static List<CarcassPart> _groupParts(
    List<CarcassPart> parts,
  ) {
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

    return grouped.values.toList();
  }
}

enum CarcassType {
  base,
  overhead,
  pantry,
}

class CarcassEntry {
  const CarcassEntry({
    required this.id,
    required this.name,
    required this.type,
    required this.length,
    required this.height,
    required this.depth,
    this.quantity = 1,
    this.shelves = 0,
    this.pantryNailers = true,
  });

  final String id;
  final String name;
  final CarcassType type;

  /// Cabinet width / length in millimetres.
  final double length;

  final double height;
  final double depth;

  final int quantity;
  final int shelves;

  /// Included by default for pantry cabinets.
  final bool pantryNailers;
}

class CarcassPart {
  const CarcassPart({
    required this.name,
    required this.length,
    required this.width,
    required this.thickness,
    required this.quantity,
    this.isBack = false,
  });

  final String name;
  final double length;
  final double width;
  final double thickness;
  final int quantity;
  final bool isBack;

  CarcassPart copyWith({
    String? name,
    double? length,
    double? width,
    double? thickness,
    int? quantity,
    bool? isBack,
  }) {
    return CarcassPart(
      name: name ?? this.name,
      length: length ?? this.length,
      width: width ?? this.width,
      thickness: thickness ?? this.thickness,
      quantity: quantity ?? this.quantity,
      isBack: isBack ?? this.isBack,
    );
  }
}

class CarcassCalculationResult {
  const CarcassCalculationResult({
    required this.valid,
    required this.error,
    required this.parts,
    required this.mainPanelCount,
    required this.backPanelCount,
    required this.totalAreaM2,
  });

  factory CarcassCalculationResult.invalid(String message) {
    return CarcassCalculationResult(
      valid: false,
      error: message,
      parts: const [],
      mainPanelCount: 0,
      backPanelCount: 0,
      totalAreaM2: 0,
    );
  }

  final bool valid;
  final String error;
  final List<CarcassPart> parts;
  final int mainPanelCount;
  final int backPanelCount;
  final double totalAreaM2;
}