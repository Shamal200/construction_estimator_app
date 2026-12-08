
enum CuttingMethod {
  crossCutFirst,
  ripCutFirst,
}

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

    if (!minimumReusableOffcut.isFinite ||
        minimumReusableOffcut < 0) {
      throw ArgumentError('Minimum offcut size cannot be negative.');
    }

    final expanded = <_WorkingPanel>[];

    for (final input in panels) {
      if (!input.length.isFinite ||
          !input.width.isFinite ||
          input.length <= 0 ||
          input.width <= 0 ||
          input.quantity < 0) {
        throw ArgumentError('Invalid panel dimensions or quantity.');
      }

      for (var i = 0; i < input.quantity; i++) {
        expanded.add(
          _WorkingPanel(
            name: input.name,
            length: input.length,
            width: input.width,
          ),
        );
      }
    }

    if (expanded.isEmpty) {
      return _buildResult(
        materialName: materialName,
        sheetLength: sheetLength,
        sheetWidth: sheetWidth,
        sheetCost: sheetCost,
        sheets: [],
        unfitted: [],
        kerf: kerf,
      );
    }

    // Compare both two-stage cutting directions.
    final crossCutPlan = _buildPlan(
      panels: expanded,
      sheetLength: sheetLength,
      sheetWidth: sheetWidth,
      kerf: kerf,
      method: CuttingMethod.crossCutFirst,
      minimumReusableOffcut: minimumReusableOffcut,
    );

    final ripCutPlan = _buildPlan(
      panels: expanded,
      sheetLength: sheetLength,
      sheetWidth: sheetWidth,
      kerf: kerf,
      method: CuttingMethod.ripCutFirst,
      minimumReusableOffcut: minimumReusableOffcut,
    );

    // Fewer sheets wins. Cross-cut-first wins a tie.
    final selected = ripCutPlan.sheets.length <
            crossCutPlan.sheets.length
        ? ripCutPlan
        : crossCutPlan;

    return _buildResult(
      materialName: materialName,
      sheetLength: sheetLength,
      sheetWidth: sheetWidth,
      sheetCost: sheetCost,
      sheets: selected.sheets,
      unfitted: selected.unfitted,
      kerf: kerf,
    );
  }

  static _Plan _buildPlan({
    required List<_WorkingPanel> panels,
    required double sheetLength,
    required double sheetWidth,
    required double kerf,
    required CuttingMethod method,
    required double minimumReusableOffcut,
  }) {
    // Cross-cut-first: strips run along the sheet length.
    // Rip-cut-first: strips run along the sheet width.
    final transpose = method == CuttingMethod.ripCutFirst;

    final workingLength = transpose ? sheetWidth : sheetLength;
    final workingWidth = transpose ? sheetLength : sheetWidth;

    final sorted = List<_WorkingPanel>.from(panels)
      ..sort((a, b) {
        final area = (b.length * b.width)
            .compareTo(a.length * a.width);
        if (area != 0) return area;

        final longest = b.length.compareTo(a.length);
        if (longest != 0) return longest;

        return b.width.compareTo(a.width);
      });

    final sheets = <OptimizedSheet>[];
    final unfitted = <UnfittedPanel>[];
    var cutNumber = 0;

    for (final panel in sorted) {
      final orientations = <_Orientation>[
        _Orientation(
          length: panel.length,
          width: panel.width,
          rotated: false,
        ),
        _Orientation(
          length: panel.width,
          width: panel.length,
          rotated: true,
        ),
      ];

      _ShelfChoice? best;

      // Try placing the panel in an existing strip.
      for (var s = 0; s < sheets.length; s++) {
        final sheet = sheets[s];

        for (var r = 0; r < sheet._shelves.length; r++) {
          final shelf = sheet._shelves[r];

          for (final orientation in orientations) {
            final panelLength = orientation.length;
            final panelWidth = orientation.width;

            if (panelLength + (shelf.placements.isEmpty ? 0 : kerf) >
                    shelf.remainingLength ||
                panelWidth > shelf.width) {
              continue;
            }

            final unusedLength =
                shelf.remainingLength - panelLength -
                    (shelf.placements.isEmpty ? 0 : kerf);

            final unusedWidth = shelf.width - panelWidth;

            final score = unusedLength * shelf.width +
                unusedWidth * panelLength;

            final choice = _ShelfChoice(
              sheetIndex: s,
              shelfIndex: r,
              orientation: orientation,
              score: score,
              newShelf: false,
            );

            if (best == null || choice.score < best.score) {
              best = choice;
            }
          }
        }
      }

      // Try opening a new strip on an existing sheet.
      if (best == null) {
        for (var s = 0; s < sheets.length; s++) {
          final sheet = sheets[s];
          final usedWidth = sheet._shelves.fold<double>(
            0,
            (sum, shelf) => sum + shelf.width + kerf,
          );

          final remainingWidth = workingWidth - usedWidth;

          for (final orientation in orientations) {
            if (orientation.length > workingLength ||
                orientation.width > remainingWidth) {
              continue;
            }

            final score =
                (workingLength - orientation.length) *
                    orientation.width;

            final choice = _ShelfChoice(
              sheetIndex: s,
              shelfIndex: -1,
              orientation: orientation,
              score: score,
              newShelf: true,
            );

            if (best == null || choice.score < best.score) {
              best = choice;
            }
          }
        }
      }

      // If necessary, open a new sheet.
      if (best == null) {
        for (final orientation in orientations) {
          if (orientation.length > workingLength ||
              orientation.width > workingWidth) {
            continue;
          }

          final score =
              (workingLength - orientation.length) *
                  orientation.width;

          final choice = _ShelfChoice(
            sheetIndex: sheets.length,
            shelfIndex: -1,
            orientation: orientation,
            score: score,
            newShelf: true,
          );

          if (best == null || choice.score < best.score) {
            best = choice;
          }
        }

        if (best != null) {
          sheets.add(
            OptimizedSheet(
              sheetNumber: sheets.length + 1,
              sheetLength: sheetLength,
              sheetWidth: sheetWidth,
            ),
          );
        }
      }

      if (best == null) {
        unfitted.add(
          UnfittedPanel(
            name: panel.name,
            length: panel.length,
            width: panel.width,
          ),
        );
        continue;
      }

      final sheet = sheets[best.sheetIndex];

      if (best.newShelf) {
        final usedWidth = sheet._shelves.fold<double>(
          0,
          (sum, shelf) => sum + shelf.width + kerf,
        );

        sheet._shelves.add(
          _CutShelf(
            start: usedWidth,
            width: best.orientation.width,
            remainingLength: workingLength,
          ),
        );
        best.shelfIndex = sheet._shelves.length - 1;
      }

      final shelf = sheet._shelves[best.shelfIndex];

      final x = shelf.usedLength;
      final y = shelf.start;

      final panelLength = best.orientation.length;
      final panelWidth = best.orientation.width;

      cutNumber++;

      final placement = transpose
          ? CutPlacement(
              cutNumber: cutNumber,
              panelName: panel.name,
              x: y,
              y: x,
              length: panelWidth,
              width: panelLength,
              rotated: !best.orientation.rotated,
            )
          : CutPlacement(
              cutNumber: cutNumber,
              panelName: panel.name,
              x: x,
              y: y,
              length: panelLength,
              width: panelWidth,
              rotated: best.orientation.rotated,
            );

      sheet.placements.add(placement);
      shelf.placements.add(placement);

      shelf.usedLength += panelLength +
          (shelf.placements.length > 1 ? kerf : 0);

      shelf.remainingLength =
          workingLength - shelf.usedLength;
    }

    // Record reusable rectangular offcuts.
    for (final sheet in sheets) {
      for (final shelf in sheet._shelves) {
        final remainingLength =
            workingLength - shelf.usedLength;

        if (remainingLength >= minimumReusableOffcut &&
            shelf.width >= minimumReusableOffcut) {
          final offcut = transpose
              ? SheetOffcut(
                  x: shelf.start,
                  y: shelf.usedLength,
                  length: shelf.width,
                  width: remainingLength,
                )
              : SheetOffcut(
                  x: shelf.usedLength,
                  y: shelf.start,
                  length: remainingLength,
                  width: shelf.width,
                );

          sheet.offcuts.add(offcut);
        }
      }

      final usedWidth = sheet._shelves.fold<double>(
        0,
        (sum, shelf) => sum + shelf.width + kerf,
      );

      final remainingWidth = workingWidth - usedWidth;

      if (remainingWidth >= minimumReusableOffcut &&
          workingLength >= minimumReusableOffcut) {
        final offcut = transpose
            ? SheetOffcut(
                x: usedWidth,
                y: 0,
                length: remainingWidth,
                width: workingLength,
              )
            : SheetOffcut(
                x: 0,
                y: usedWidth,
                length: workingLength,
                width: remainingWidth,
              );

        sheet.offcuts.add(offcut);
      }

      sheet.cuttingMethod = method;
      sheet.firstStageDescription =
          method == CuttingMethod.crossCutFirst
              ? 'Cross-cut the board into strips first, then rip each strip.'
              : 'Rip the board into strips first, then cross-cut each strip.';
    }

    return _Plan(sheets: sheets, unfitted: unfitted);
  }

  static CutOptimizationResult _buildResult({
    required String materialName,
    required double sheetLength,
    required double sheetWidth,
    required double? sheetCost,
    required List<OptimizedSheet> sheets,
    required List<UnfittedPanel> unfitted,
    required double kerf,
  }) {
    final totalSheetArea =
        sheets.length * sheetLength * sheetWidth;

    final usedPanelArea = sheets.fold<double>(
      0,
      (sum, sheet) => sum + sheet.usedArea,
    );

    final wasteArea =
        (totalSheetArea - usedPanelArea).clamp(0.0, double.infinity);

    final wastePercentage = totalSheetArea == 0
        ? 0.0
        : wasteArea / totalSheetArea * 100;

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
  final List<_CutShelf> _shelves = [];

  CuttingMethod? cuttingMethod;
  String firstStageDescription = '';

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
  });

  final String name;
  final double length;
  final double width;
}

class _Orientation {
  const _Orientation({
    required this.length,
    required this.width,
    required this.rotated,
  });

  final double length;
  final double width;
  final bool rotated;
}

class _CutShelf {
  _CutShelf({
    required this.start,
    required this.width,
    required this.remainingLength,
  });

  final double start;
  final double width;
  double remainingLength;
  double usedLength = 0;
  final List<CutPlacement> placements = [];
}

class _ShelfChoice {
  _ShelfChoice({
    required this.sheetIndex,
    required this.shelfIndex,
    required this.orientation,
    required this.score,
    required this.newShelf,
  });

  final int sheetIndex;
  int shelfIndex;
  final _Orientation orientation;
  final double score;
  final bool newShelf;
}

class _Plan {
  const _Plan({
    required this.sheets,
    required this.unfitted,
  });

  final List<OptimizedSheet> sheets;
  final List<UnfittedPanel> unfitted;
}
