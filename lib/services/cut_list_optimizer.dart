
class CutListOptimizer {
  static CutOptimizationResult optimize({
    required String materialName,
    required double sheetLength,
    required double sheetWidth,
    required double? sheetCost,
    required List<CutPanelInput> panels,
    required double kerf,
    double minimumReusableOffcut = 50,
  }) {
    if (!sheetLength.isFinite ||
        !sheetWidth.isFinite ||
        sheetLength <= 0 ||
        sheetWidth <= 0) {
      throw ArgumentError('Invalid sheet dimensions.');
    }

    if (!kerf.isFinite || kerf < 0 || kerf > 10) {
      throw ArgumentError('Saw kerf must be between 0 and 10 mm.');
    }

    if (minimumReusableOffcut < 0) {
      throw ArgumentError('Minimum offcut size cannot be negative.');
    }

    final expandedPanels = <_WorkingPanel>[];

    for (final input in panels) {
      if (!input.length.isFinite ||
          !input.width.isFinite ||
          input.length <= 0 ||
          input.width <= 0 ||
          input.quantity < 0) {
        throw ArgumentError('Invalid panel dimensions or quantity.');
      }

      for (var i = 0; i < input.quantity; i++) {
        expandedPanels.add(
          _WorkingPanel(
            name: input.name,
            length: input.length,
            width: input.width,
            sourceIndex: i + 1,
          ),
        );
      }
    }

    // Larger panels are processed first.
    expandedPanels.sort((a, b) {
      final areaComparison =
          (b.length * b.width).compareTo(a.length * a.width);

      if (areaComparison != 0) return areaComparison;

      return b.length.compareTo(a.length);
    });

    final sheets = <OptimizedSheet>[];
    final unfitted = <UnfittedPanel>[];
    var globalCutNumber = 0;

    for (final panel in expandedPanels) {
      final canFitNormal =
          panel.length <= sheetLength &&
          panel.width <= sheetWidth;

      final canFitRotated =
          panel.width <= sheetLength &&
          panel.length <= sheetWidth;

      if (!canFitNormal && !canFitRotated) {
        unfitted.add(
          UnfittedPanel(
            name: panel.name,
            length: panel.length,
            width: panel.width,
          ),
        );
        continue;
      }

      _PlacementChoice? bestChoice;

      // First try all available spaces in existing sheets.
      for (var sheetIndex = 0;
          sheetIndex < sheets.length;
          sheetIndex++) {
        final sheet = sheets[sheetIndex];

        for (var rectIndex = 0;
            rectIndex < sheet._availableRects.length;
            rectIndex++) {
          final rect = sheet._availableRects[rectIndex];

          for (final rotated in [false, true]) {
            final cutLength =
                rotated ? panel.width : panel.length;
            final cutWidth =
                rotated ? panel.length : panel.width;

            if (cutLength > rect.length ||
                cutWidth > rect.width) {
              continue;
            }

            final waste =
                rect.length * rect.width -
                cutLength * cutWidth;

            final choice = _PlacementChoice(
              sheetIndex: sheetIndex,
              rectIndex: rectIndex,
              rotated: rotated,
              cutLength: cutLength,
              cutWidth: cutWidth,
              waste: waste,
            );

            if (bestChoice == null ||
                choice.waste < bestChoice.waste) {
              bestChoice = choice;
            }
          }
        }
      }

      // If no existing space fits, open a new sheet.
      if (bestChoice == null) {
        final sheet = OptimizedSheet(
          sheetNumber: sheets.length + 1,
          sheetLength: sheetLength,
          sheetWidth: sheetWidth,
        );

        sheet._availableRects.add(
          _AvailableRect(
            x: 0,
            y: 0,
            length: sheetLength,
            width: sheetWidth,
          ),
        );

        sheets.add(sheet);

        final newSheetIndex = sheets.length - 1;
        final rect = sheets[newSheetIndex]._availableRects.first;

        for (final rotated in [false, true]) {
          final cutLength =
              rotated ? panel.width : panel.length;
          final cutWidth =
              rotated ? panel.length : panel.width;

          if (cutLength <= rect.length &&
              cutWidth <= rect.width) {
            final choice = _PlacementChoice(
              sheetIndex: newSheetIndex,
              rectIndex: 0,
              rotated: rotated,
              cutLength: cutLength,
              cutWidth: cutWidth,
              waste:
                  rect.length * rect.width -
                  cutLength * cutWidth,
            );

            if (bestChoice == null ||
                choice.waste < bestChoice.waste) {
              bestChoice = choice;
            }
          }
        }
      }

      if (bestChoice == null) {
        unfitted.add(
          UnfittedPanel(
            name: panel.name,
            length: panel.length,
            width: panel.width,
          ),
        );
        continue;
      }

      final choice = bestChoice;
      final sheet = sheets[choice.sheetIndex];

      final availableRect =
          sheet._availableRects.removeAt(choice.rectIndex);

      globalCutNumber++;

      // Record the exact panel position on the sheet.
      final placement = CutPlacement(
        cutNumber: globalCutNumber,
        panelName: panel.name,
        x: availableRect.x,
        y: availableRect.y,
        length: choice.cutLength,
        width: choice.cutWidth,
        rotated: choice.rotated,
      );

      sheet.placements.add(placement);

      // Crosscut-first split:
      // 1. Keep the long remainder along the length.
      // 2. Keep the remaining section beside the panel.
      final remainingLength =
          availableRect.length - choice.cutLength - kerf;

      final remainingWidth =
          availableRect.width - choice.cutWidth - kerf;

      if (remainingLength > 0 &&
          availableRect.width > 0) {
        sheet._availableRects.add(
          _AvailableRect(
            x: availableRect.x + choice.cutLength + kerf,
            y: availableRect.y,
            length: remainingLength,
            width: availableRect.width,
          ),
        );
      }

      if (remainingWidth > 0 &&
          choice.cutLength > 0) {
        sheet._availableRects.add(
          _AvailableRect(
            x: availableRect.x,
            y: availableRect.y + choice.cutWidth + kerf,
            length: choice.cutLength,
            width: remainingWidth,
          ),
        );
      }
    }

    // Convert remaining rectangles into reusable offcuts.
    for (final sheet in sheets) {
      for (final rect in sheet._availableRects) {
        if (rect.length >= minimumReusableOffcut &&
            rect.width >= minimumReusableOffcut) {
          sheet.offcuts.add(
            SheetOffcut(
              x: rect.x,
              y: rect.y,
              length: rect.length,
              width: rect.width,
            ),
          );
        }
      }
    }

    final totalSheetArea =
        sheets.length * sheetLength * sheetWidth;

    final usedPanelArea = sheets.fold<double>(
      0,
      (sum, sheet) =>
          sum +
          sheet.placements.fold<double>(
            0,
            (panelSum, placement) =>
                panelSum + placement.length * placement.width,
          ),
    );

    final double wasteArea =
    (totalSheetArea - usedPanelArea).clamp(0.0, double.infinity);

    final wastePercentage = totalSheetArea == 0
        ? 0.0
        : (wasteArea / totalSheetArea) * 100;

    return CutOptimizationResult(
      materialName: materialName,
      sheetLength: sheetLength,
      sheetWidth: sheetWidth,
      sheetCost: sheetCost,
      sheets: sheets,
      unfittedPanels: unfitted,
      kerf: kerf,
      totalPanelCount: sheets.fold<int>(
        0,
        (sum, sheet) => sum + sheet.placements.length,
      ),
      totalSheetArea: totalSheetArea,
      totalUsedPanelArea: usedPanelArea,
      wasteArea: wasteArea,
      wastePercentage: wastePercentage,
    );
  }
}

class CutPanelInput {
  const CutPanelInput({
    required this.name,
    required this.length,
    required this.width,
    required this.quantity,
  });

  final String name;
  final double length;
  final double width;
  final int quantity;
}

class CutOptimizationResult {
  const CutOptimizationResult({
    required this.materialName,
    required this.sheetLength,
    required this.sheetWidth,
    required this.sheetCost,
    required this.sheets,
    required this.unfittedPanels,
    required this.kerf,
    required this.totalPanelCount,
    required this.totalSheetArea,
    required this.totalUsedPanelArea,
    required this.wasteArea,
    required this.wastePercentage,
  });

  final String materialName;
  final double sheetLength;
  final double sheetWidth;
  final double? sheetCost;
  final List<OptimizedSheet> sheets;
  final List<UnfittedPanel> unfittedPanels;
  final double kerf;
  final int totalPanelCount;
  final double totalSheetArea;
  final double totalUsedPanelArea;
  final double wasteArea;
  final double wastePercentage;

  int get sheetCount => sheets.length;

  double? get totalMaterialCost =>
      sheetCost == null ? null : sheetCost! * sheetCount;
}

class OptimizedSheet {
  OptimizedSheet({
    required this.sheetNumber,
    required this.sheetLength,
    required this.sheetWidth,
  });

  final int sheetNumber;
  final double sheetLength;
  final double sheetWidth;

  final List<CutPlacement> placements = [];
  final List<SheetOffcut> offcuts = [];

  final List<_AvailableRect> _availableRects = [];

  double get usedArea => placements.fold<double>(
        0,
        (sum, placement) =>
            sum + placement.length * placement.width,
      );
}

class CutPlacement {
  const CutPlacement({
    required this.cutNumber,
    required this.panelName,
    required this.x,
    required this.y,
    required this.length,
    required this.width,
    required this.rotated,
  });

  final int cutNumber;
  final String panelName;

  // Position measured from the top-left corner of the sheet.
  final double x;
  final double y;

  final double length;
  final double width;
  final bool rotated;

  double get right => x + length;
  double get bottom => y + width;
}

class SheetOffcut {
  const SheetOffcut({
    required this.x,
    required this.y,
    required this.length,
    required this.width,
  });

  final double x;
  final double y;
  final double length;
  final double width;
}

class UnfittedPanel {
  const UnfittedPanel({
    required this.name,
    required this.length,
    required this.width,
  });

  final String name;
  final double length;
  final double width;
}

class _WorkingPanel {
  const _WorkingPanel({
    required this.name,
    required this.length,
    required this.width,
    required this.sourceIndex,
  });

  final String name;
  final double length;
  final double width;
  final int sourceIndex;
}

class _AvailableRect {
  const _AvailableRect({
    required this.x,
    required this.y,
    required this.length,
    required this.width,
  });

  final double x;
  final double y;
  final double length;
  final double width;
}

class _PlacementChoice {
  const _PlacementChoice({
    required this.sheetIndex,
    required this.rectIndex,
    required this.rotated,
    required this.cutLength,
    required this.cutWidth,
    required this.waste,
  });

  final int sheetIndex;
  final int rectIndex;
  final bool rotated;
  final double cutLength;
  final double cutWidth;
  final double waste;
}