
import 'package:flutter/foundation.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

/// Creates a printable cutting report from the Board Calculator results.
class BoardCalculatorPdfService {
  static Future<void> export({
    required String projectTitle,
    required List<BoardPdfCarcass> carcasses,
    required List<BoardPdfPart> cuttingList,
    required List<BoardPdfMaterialPlan> materialPlans,
    required double kerfMm,
    required String calculationNotes,
  }) async {
    final document = pw.Document();

    final totalCarcasses = carcasses.fold<int>(
      0,
      (sum, item) => sum + item.quantity,
    );

    final totalSheets = materialPlans.fold<int>(
      0,
      (sum, plan) => sum + plan.sheetCount,
    );

    final knownCosts = materialPlans
        .where((plan) => plan.sheetCost != null)
        .fold<double>(
          0,
          (sum, plan) => sum + plan.sheetCost! * plan.sheetCount,
        );

    final hasUnknownCost =
        materialPlans.any((plan) => plan.sheetCost == null);

    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(28, 30, 28, 34),
        header: (context) => pw.Container(
          alignment: pw.Alignment.centerRight,
          padding: const pw.EdgeInsets.only(bottom: 8),
          child: pw.Text(
            'CONSTRUCTION ESTIMATOR • BOARD CALCULATOR',
            style: pw.TextStyle(
              fontSize: 8,
              color: PdfColors.grey700,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ),
        footer: (context) => pw.Container(
          alignment: pw.Alignment.center,
          padding: const pw.EdgeInsets.only(top: 8),
          child: pw.Text(
            'Page ${context.pageNumber} of ${context.pagesCount}',
            style: const pw.TextStyle(
              fontSize: 8,
              color: PdfColors.grey600,
            ),
          ),
        ),
        build: (context) => [
          pw.Text(
            'BOARD CUTTING REPORT',
            style: pw.TextStyle(
              fontSize: 21,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
          pw.SizedBox(height: 5),
          pw.Text(
            projectTitle.trim().isEmpty ? 'Joinery Project' : projectTitle,
            style: const pw.TextStyle(fontSize: 14),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            'Generated: ${DateTime.now().toLocal().toString().substring(0, 16)}',
            style: const pw.TextStyle(
              fontSize: 8,
              color: PdfColors.grey700,
            ),
          ),
          pw.Divider(),
          _sectionTitle('1. PROJECT SUMMARY'),
          _dataTable(
            ['Description', 'Value'],
            [
              ['Carcass entries', '${carcasses.length}'],
              ['Total carcass units', '$totalCarcasses'],
              ['Cutting list lines', '${cuttingList.length}'],
              ['Total sheets required', '$totalSheets'],
              [
                'Estimated material cost',
                hasUnknownCost
                    ? 'At least FJD ${knownCosts.toStringAsFixed(2)} '
                        '(some prices unavailable)'
                    : 'FJD ${knownCosts.toStringAsFixed(2)}',
              ],
              ['Saw kerf allowance', '${_fmt(kerfMm)} mm'],
            ],
          ),
          pw.SizedBox(height: 18),
          _sectionTitle('2. CARCASSES'),
          _dataTable(
            ['Type', 'Length', 'Height', 'Depth', 'Shelves', 'Quantity'],
            carcasses
                .map((item) => [
                      item.type,
                      _fmt(item.length),
                      _fmt(item.height),
                      _fmt(item.depth),
                      '${item.shelves}',
                      '${item.quantity}',
                    ])
                .toList(),
          ),
          pw.SizedBox(height: 18),
          _sectionTitle('3. COMBINED CUTTING LIST'),
          _dataTable(
            [
              'Component',
              'Length (mm)',
              'Width (mm)',
              'Thickness (mm)',
              'Quantity',
              'Back',
            ],
            cuttingList
                .map((part) => [
                      part.name,
                      _fmt(part.length),
                      _fmt(part.width),
                      _fmt(part.thickness),
                      '${part.quantity}',
                      part.isBack ? 'Yes' : 'No',
                    ])
                .toList(),
          ),
          pw.SizedBox(height: 18),
          _sectionTitle('4. BOARD PURCHASE PLAN'),
          ...materialPlans.expand((plan) => [
                pw.Container(
                  width: double.infinity,
                  padding: const pw.EdgeInsets.all(7),
                  color: PdfColors.grey300,
                  child: pw.Text(
                    plan.materialName,
                    style: pw.TextStyle(
                      fontWeight: pw.FontWeight.bold,
                      fontSize: 11,
                    ),
                  ),
                ),
                pw.SizedBox(height: 6),
                _dataTable(
                  ['Description', 'Value'],
                  [
                    [
                      'Sheet dimensions',
                      '${_fmt(plan.sheetLength)} × '
                          '${_fmt(plan.sheetWidth)} mm',
                    ],
                    ['Sheets required', '${plan.sheetCount}'],
                    [
                      'Cost per sheet',
                      plan.sheetCost == null
                          ? 'Not recorded'
                          : 'FJD ${plan.sheetCost!.toStringAsFixed(2)}',
                    ],
                    [
                      'Estimated material cost',
                      plan.sheetCost == null
                          ? 'Not available'
                          : 'FJD ${(plan.sheetCost! * plan.sheetCount).toStringAsFixed(2)}',
                    ],
                    ['Panels placed', '${plan.placedPanelCount}'],
                    ['Panels that do not fit', '${plan.unfittedParts.length}'],
                  ],
                ),
                if (plan.unfittedParts.isNotEmpty) ...[
                  pw.SizedBox(height: 8),
                  pw.Text(
                    'Panels that do not fit on the selected sheet:',
                    style: pw.TextStyle(
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.red900,
                    ),
                  ),
                  _dataTable(
                    ['Panel', 'Length (mm)', 'Width (mm)'],
                    plan.unfittedParts
                        .map((part) => [
                              part.name,
                              _fmt(part.length),
                              _fmt(part.width),
                            ])
                        .toList(),
                  ),
                ],
                pw.SizedBox(height: 8),
                pw.Text(
                  'Cutting sequence',
                  style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                ),
                if (plan.cutSteps.isEmpty)
                  pw.Text('No cutting steps available.')
                else
                  ...plan.cutSteps.map(
                    (step) => pw.Padding(
                      padding: const pw.EdgeInsets.only(bottom: 3),
                      child: pw.Text(
                        step,
                        style: const pw.TextStyle(fontSize: 8),
                      ),
                    ),
                  ),
                pw.SizedBox(height: 8),
                if (plan.sheets.isNotEmpty)
                  pw.Text(
                    'Sheet-by-sheet cutting details',
                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                  ),
                ...plan.sheets.expand((sheet) => [
                      pw.SizedBox(height: 5),
                      pw.Text(
                        'Sheet ${sheet.sheetNumber} — '
                        '${_fmt(sheet.sheetLength)} × '
                        '${_fmt(sheet.sheetWidth)} mm',
                        style: pw.TextStyle(
                          fontWeight: pw.FontWeight.bold,
                          fontSize: 9,
                        ),
                      ),
                      pw.SizedBox(height: 5),
                      _sheetLayoutDiagram(sheet),
                      pw.SizedBox(height: 6),
                      _dataTable(
                        [
                          'Cut',
                          'Panel',
                          'Length',
                          'Width',
                          'X position',
                          'Y position',
                          'Rotated',
                        ],
                        sheet.placements
                            .map((cut) => [
                                  '${cut.cutNumber}',
                                  cut.panelName,
                                  _fmt(cut.length),
                                  _fmt(cut.width),
                                  _fmt(cut.x),
                                  _fmt(cut.y),
                                  cut.rotated ? 'Yes' : 'No',
                                ])
                            .toList(),
                      ),
                      if (sheet.offcuts.isNotEmpty) ...[
                        pw.SizedBox(height: 5),
                        pw.Text(
                          'Reusable offcuts (position from top-left)',
                          style: const pw.TextStyle(fontSize: 8),
                        ),
                        _dataTable(
                          ['Length (mm)', 'Width (mm)', 'X', 'Y'],
                          sheet.offcuts
                              .map((offcut) => [
                                    _fmt(offcut.length),
                                    _fmt(offcut.width),
                                    _fmt(offcut.x),
                                    _fmt(offcut.y),
                                  ])
                              .toList(),
                        ),
                      ],
                    ]),
                pw.SizedBox(height: 14),
              ]),
          pw.SizedBox(height: 8),
          _sectionTitle('5. CALCULATION NOTES'),
          pw.Text(
            calculationNotes,
            style: const pw.TextStyle(fontSize: 9),
          ),
          pw.SizedBox(height: 12),
          pw.Container(
            padding: const pw.EdgeInsets.all(9),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.orange),
              color: PdfColors.orange50,
            ),
            child: pw.Text(
              'IMPORTANT: This report is based on the calculator inputs '
              'and the selected board dimensions. Check grain direction, '
              'edge defects, trimming allowance, machine limits and the '
              'actual cutting order before purchasing or cutting boards.',
              style: const pw.TextStyle(fontSize: 8),
            ),
          ),
        ],
      ),
    );

    final safeTitle = projectTitle
        .trim()
        .replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '_');

    final fileName =
        'Board_Cutting_Report_${safeTitle.isEmpty ? 'Project' : safeTitle}.pdf';

    await Printing.layoutPdf(
      name: fileName,
      onLayout: (format) async => document.save(),
    );
  }

  /// Draws the proportional sheet layout using optimizer coordinates.
  static pw.Widget _sheetLayoutDiagram(BoardPdfSheet sheet) {
    if (sheet.sheetLength <= 0 || sheet.sheetWidth <= 0) {
      return pw.Text('Sheet layout is unavailable.');
    }

    const maxDiagramWidth = 510.0;
    const maxDiagramHeight = 300.0;

    final scale = (maxDiagramWidth / sheet.sheetLength)
        .clamp(0.0, maxDiagramHeight / sheet.sheetWidth)
        .toDouble();

    final diagramWidth = sheet.sheetLength * scale;
    final diagramHeight = sheet.sheetWidth * scale;

    final children = <pw.Widget>[
      pw.Positioned.fill(
        child: pw.Container(
          decoration: pw.BoxDecoration(
            color: PdfColor.fromInt(0xFFF7F7F7),
            border: pw.Border.all(color: PdfColors.grey800, width: 1),
          ),
        ),
      ),
    ];

    // Draw offcuts first.
    for (final offcut in sheet.offcuts) {
      final left = offcut.x * scale;
      final top = offcut.y * scale;
      final width = offcut.length * scale;
      final height = offcut.width * scale;

      if (width <= 0 || height <= 0) continue;

      children.add(
        pw.Positioned(
          left: left,
          top: top,
          child: pw.Container(
            width: width,
            height: height,
            alignment: pw.Alignment.center,
            padding: const pw.EdgeInsets.all(1),
            decoration: pw.BoxDecoration(
              color: PdfColor.fromInt(0xFFE5F2E5),
              border: pw.Border.all(
                color: PdfColor.fromInt(0xFF548454),
                width: 0.8,
              ),
            ),
            child: width >= 30 && height >= 15
                ? pw.Text(
                    '${offcut.length.round()}×${offcut.width.round()}',
                    textAlign: pw.TextAlign.center,
                    style: pw.TextStyle(
                      fontSize: _diagramFontSize(width, height),
                      color: PdfColor.fromInt(0xFF315B31),
                    ),
                  )
                : pw.SizedBox(),
          ),
        ),
      );
    }

    // Draw cut panels.
    for (final placement in sheet.placements) {
      final left = placement.x * scale;
      final top = placement.y * scale;
      final width = placement.length * scale;
      final height = placement.width * scale;

      if (width <= 0 || height <= 0) continue;

      final rotation = placement.rotated ? ' R' : '';
      final label = '#${placement.cutNumber} ${placement.panelName}$rotation\n'
          '${placement.length.round()}×${placement.width.round()}';

      children.add(
        pw.Positioned(
          left: left,
          top: top,
          child: pw.Container(
            width: width,
            height: height,
            alignment: pw.Alignment.center,
            padding: const pw.EdgeInsets.all(1),
            decoration: pw.BoxDecoration(
              color: PdfColor.fromInt(0xFFDCEBFA),
              border: pw.Border.all(
                color: PdfColor.fromInt(0xFF245B91),
                width: 0.8,
              ),
            ),
            child: width >= 34 && height >= 18
                ? pw.Text(
                    label,
                    textAlign: pw.TextAlign.center,
                    maxLines: 3,
                    style: pw.TextStyle(
                      fontSize: _diagramFontSize(width, height),
                      color: PdfColor.fromInt(0xFF173B5D),
                    ),
                  )
                : pw.SizedBox(),
          ),
        ),
      );
    }

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Container(
          width: diagramWidth,
          height: diagramHeight,
          child: pw.Stack(
            children: children,
          ),
        ),
        pw.SizedBox(height: 4),
        pw.Row(
          children: [
            pw.Container(
              width: 9,
              height: 9,
              color: PdfColor.fromInt(0xFFDCEBFA),
            ),
            pw.SizedBox(width: 4),
            pw.Text(
              'Cut panel',
              style: const pw.TextStyle(fontSize: 7),
            ),
            pw.SizedBox(width: 14),
            pw.Container(
              width: 9,
              height: 9,
              color: PdfColor.fromInt(0xFFE5F2E5),
            ),
            pw.SizedBox(width: 4),
            pw.Text(
              'Reusable offcut',
              style: const pw.TextStyle(fontSize: 7),
            ),
          ],
        ),
      ],
    );
  }

  static double _diagramFontSize(double width, double height) =>
      ((width < height ? width : height) / 5).clamp(4.0, 8.0).toDouble();

  static pw.Widget _sectionTitle(String title) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 8),
        child: pw.Text(
          title,
          style: pw.TextStyle(
            fontSize: 12,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
      );

  static pw.Widget _dataTable(
    List<String> headers,
    List<List<String>> rows,
  ) {
    if (rows.isEmpty) {
      rows = [
        List<String>.filled(headers.length, '—'),
      ];
    }

    return pw.TableHelper.fromTextArray(
      headers: headers,
      data: rows,
      headerStyle: pw.TextStyle(
        fontSize: 7,
        fontWeight: pw.FontWeight.bold,
      ),
      cellStyle: const pw.TextStyle(fontSize: 7),
      headerDecoration: const pw.BoxDecoration(
        color: PdfColors.grey300,
      ),
      border: pw.TableBorder.all(
        color: PdfColors.grey500,
        width: 0.4,
      ),
      cellPadding: const pw.EdgeInsets.all(4),
      headerAlignment: pw.Alignment.centerLeft,
      cellAlignment: pw.Alignment.centerLeft,
    );
  }

  static String _fmt(double value) =>
      value.toStringAsFixed(value % 1 == 0 ? 0 : 1);
}

@immutable
class BoardPdfCarcass {
  const BoardPdfCarcass({
    required this.type,
    required this.length,
    required this.height,
    required this.depth,
    required this.shelves,
    required this.quantity,
  });

  final String type;
  final double length;
  final double height;
  final double depth;
  final int shelves;
  final int quantity;
}

@immutable
class BoardPdfPart {
  const BoardPdfPart({
    required this.name,
    required this.length,
    required this.width,
    required this.thickness,
    required this.quantity,
    required this.isBack,
  });

  final String name;
  final double length;
  final double width;
  final double thickness;
  final int quantity;
  final bool isBack;
}

@immutable
class BoardPdfMaterialPlan {
  const BoardPdfMaterialPlan({
    required this.materialName,
    required this.sheetLength,
    required this.sheetWidth,
    required this.sheetCount,
    required this.sheetCost,
    required this.cutSteps,
    required this.unfittedParts,
    required this.sheets,
  });

  final String materialName;
  final double sheetLength;
  final double sheetWidth;
  final int sheetCount;
  final double? sheetCost;
  final List<String> cutSteps;
  final List<BoardPdfUnfittedPart> unfittedParts;
  final List<BoardPdfSheet> sheets;

  int get placedPanelCount =>
      sheets.fold(0, (sum, sheet) => sum + sheet.placements.length);
}

@immutable
class BoardPdfUnfittedPart {
  const BoardPdfUnfittedPart({
    required this.name,
    required this.length,
    required this.width,
  });

  final String name;
  final double length;
  final double width;
}

@immutable
class BoardPdfSheet {
  const BoardPdfSheet({
    required this.sheetNumber,
    required this.sheetLength,
    required this.sheetWidth,
    required this.placements,
    required this.offcuts,
  });

  final int sheetNumber;
  final double sheetLength;
  final double sheetWidth;
  final List<BoardPdfPlacement> placements;
  final List<BoardPdfOffcut> offcuts;
}

@immutable
class BoardPdfPlacement {
  const BoardPdfPlacement({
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
}

@immutable
class BoardPdfOffcut {
  const BoardPdfOffcut({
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