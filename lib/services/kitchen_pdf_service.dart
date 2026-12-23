import 'package:flutter/foundation.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

/// Generates a concise, workshop-ready kitchen cutting report.
/// All measurements and optimiser placements are retained; repeated labels and
/// explanatory text are removed from the PDF presentation only.
class KitchenPdfService {
  static Future<void> generate({
    required String projectName,
    required List<Map<String, dynamic>> walls,
    required double clearance,
    required List<dynamic> cabinetCuts,
    required Map<String, List<dynamic>> wallCuts,
    required dynamic mainPlan,
    dynamic backPlan,
  }) async {
    final payload = <String, dynamic>{
      'projectName': projectName,
      'cabinetCount': walls.fold<int>(
        0,
        (sum, wall) => sum + ((wall['cabinets'] as List?)?.length ?? 0),
      ),
      'cabinetCuts': cabinetCuts.map(_cabinetCutData).toList(),
      'mainPlan': _planData(mainPlan),
      'backPlan': backPlan == null ? null : _planData(backPlan),
      'preparedAt': DateTime.now().toIso8601String(),
    };

    final Uint8List bytes = await compute(_buildKitchenPdfBytes, payload);
    await Printing.layoutPdf(onLayout: (_) async => bytes);
  }

  static Map<String, dynamic> _cabinetCutData(dynamic cut) => {
    'cabinetName': cut.cabinetName.toString(),
    'typeName': cut.typeName.toString(),
    'wallName': cut.wallName.toString(),
    'parts': (cut.parts as List)
        .map(
          (part) => {
            'name': part.name.toString(),
            'length': _number(part.length),
            'width': _number(part.width),
            'thickness': _number(part.thickness),
            'quantity': part.quantity as int,
          },
        )
        .toList(),
  };

  static Map<String, dynamic> _planData(dynamic plan) => {
    'materialName': plan.materialName.toString(),
    'sheetLength': _number(plan.sheetLength),
    'sheetWidth': _number(plan.sheetWidth),
    'sheetCount': plan.sheetCount as int,
    'totalMaterialCost': plan.totalMaterialCost == null
        ? null
        : _number(plan.totalMaterialCost),
    'sheets': (plan.sheets as List)
        .map(
          (sheet) => {
            'sheetNumber': sheet.sheetNumber as int,
            'sheetLength': _number(sheet.sheetLength),
            'sheetWidth': _number(sheet.sheetWidth),
            'placements': (sheet.placements as List)
                .map(
                  (c) => {
                    'cutNumber': c.cutNumber as int,
                    'panelName': c.panelName.toString(),
                    'x': _number(c.x),
                    'y': _number(c.y),
                    'length': _number(c.length),
                    'width': _number(c.width),
                    'rotated': c.rotated == true,
                  },
                )
                .toList(),
            'offcuts': (sheet.offcuts as List)
                .map(
                  (o) => {
                    'length': _number(o.length),
                    'width': _number(o.width),
                  },
                )
                .toList(),
          },
        )
        .toList(),
    'unfittedPanels': (plan.unfittedPanels as List)
        .map(
          (p) => {
            'name': p.name.toString(),
            'length': _number(p.length),
            'width': _number(p.width),
          },
        )
        .toList(),
  };

  static double _number(dynamic value) => value is num ? value.toDouble() : 0;
}

Future<Uint8List> _buildKitchenPdfBytes(Map<String, dynamic> data) async {
  final doc = pw.Document(compress: true);
  final cuts = (data['cabinetCuts'] as List).cast<Map<String, dynamic>>();
  final main = data['mainPlan'] as Map<String, dynamic>;
  final back = data['backPlan'] as Map<String, dynamic>?;
  final project = data['projectName'].toString();
  final cabinetCount = data['cabinetCount'] as int;
  final prepared = DateTime.parse(data['preparedAt'].toString());

  String mm(dynamic value) {
    final number = (value as num?)?.toDouble() ?? 0;
    return number == number.roundToDouble()
        ? number.toStringAsFixed(0)
        : number.toStringAsFixed(1);
  }

  String shortName(String raw) {
    final names = raw
        .split('/')
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toSet();
    if (names.isEmpty) return 'Panel';
    final name = names.first;
    return name.length > 22 ? '${name.substring(0, 21)}…' : name;
  }

  pw.TextStyle sectionStyle() => pw.TextStyle(
    fontSize: 15,
    fontWeight: pw.FontWeight.bold,
    color: PdfColors.blueGrey900,
  );

  pw.Widget section(String title) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: 14, bottom: 7),
    child: pw.Text(title, style: sectionStyle()),
  );

  pw.Widget dataTable(List<String> headers, List<List<String>> rows) =>
      pw.TableHelper.fromTextArray(
        headers: headers,
        data: rows,
        headerStyle: pw.TextStyle(
          fontSize: 8,
          fontWeight: pw.FontWeight.bold,
          color: PdfColors.white,
        ),
        headerDecoration: const pw.BoxDecoration(color: PdfColors.blueGrey800),
        cellStyle: const pw.TextStyle(fontSize: 8),
        cellPadding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
        border: pw.TableBorder(
          horizontalInside: const pw.BorderSide(
            color: PdfColors.grey300,
            width: .5,
          ),
          bottom: const pw.BorderSide(color: PdfColors.grey400, width: .6),
        ),
      );

  // Consolidate identical parts into a concise cutting schedule.
  final aggregated = <String, Map<String, dynamic>>{};
  for (final cabinet in cuts) {
    for (final raw in cabinet['parts'] as List) {
      final part = raw as Map<String, dynamic>;
      final key = [
        part['name'],
        part['length'],
        part['width'],
        part['thickness'],
      ].join('|');
      final existing = aggregated[key];
      if (existing == null) {
        aggregated[key] = {...part};
      } else {
        existing['quantity'] =
            (existing['quantity'] as int) + (part['quantity'] as int);
      }
    }
  }
  final schedule = aggregated.values.toList()
    ..sort((a, b) => a['name'].toString().compareTo(b['name'].toString()));

  pw.Widget boardDiagram(Map<String, dynamic> sheet) {
    const boardDrawWidth = 500.0;
    const boardDrawHeight = 250.0;
    final boardLength = (sheet['sheetLength'] as num).toDouble();
    final boardWidth = (sheet['sheetWidth'] as num).toDouble();
    final scale = (boardDrawWidth / boardLength).clamp(
      0.01,
      boardDrawHeight / boardWidth,
    );
    final placements = (sheet['placements'] as List)
        .cast<Map<String, dynamic>>();
    final children = <pw.Widget>[
      pw.Positioned(
        left: 0,
        top: 0,
        child: pw.Container(
          width: boardLength * scale,
          height: boardWidth * scale,
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: PdfColors.blueGrey900, width: 1.5),
          ),
        ),
      ),
    ];
    for (final panel in placements) {
      final x = (panel['x'] as num).toDouble() * scale;
      final y = (panel['y'] as num).toDouble() * scale;
      final length = (panel['length'] as num).toDouble();
      final width = (panel['width'] as num).toDouble();
      final rectWidth = length * scale;
      final rectHeight = width * scale;
      children.add(
        pw.Positioned(
          left: x,
          top: y,
          child: pw.Container(
            width: rectWidth,
            height: rectHeight,
            alignment: pw.Alignment.center,
            padding: const pw.EdgeInsets.all(2),
            decoration: pw.BoxDecoration(
              color: PdfColors.blueGrey100,
              border: pw.Border.all(color: PdfColors.blueGrey700, width: .7),
            ),
            child: rectWidth >= 42 && rectHeight >= 23
                ? pw.Text(
                    '${panel['cutNumber']}  ${shortName(panel['panelName'].toString())}\n'
                    '${mm(length)} × ${mm(width)}',
                    textAlign: pw.TextAlign.center,
                    maxLines: 2,
                    overflow: pw.TextOverflow.clip,
                    style: const pw.TextStyle(fontSize: 6),
                  )
                : pw.Text(
                    '${panel['cutNumber']}',
                    style: const pw.TextStyle(fontSize: 6),
                  ),
          ),
        ),
      );
    }
    return pw.Center(
      child: pw.SizedBox(
        width: boardLength * scale,
        height: boardWidth * scale,
        child: pw.Stack(children: children),
      ),
    );
  }

  void addBoardSection(Map<String, dynamic> plan, String title) {
    final sheets = (plan['sheets'] as List).cast<Map<String, dynamic>>();
    for (final sheet in sheets) {
      final placements = (sheet['placements'] as List)
          .cast<Map<String, dynamic>>();
      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.fromLTRB(28, 30, 28, 32),
          build: (_) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                project,
                style: const pw.TextStyle(
                  fontSize: 8,
                  color: PdfColors.grey700,
                ),
              ),
              section(title),
              pw.Text(
                '${plan['materialName']}  •  ${mm(plan['sheetLength'])} × '
                '${mm(plan['sheetWidth'])} mm  •  ${plan['sheetCount']} boards',
                style: const pw.TextStyle(fontSize: 9),
              ),
              pw.Padding(
                padding: const pw.EdgeInsets.only(top: 16, bottom: 7),
                child: pw.Text(
                  'BOARD ${sheet['sheetNumber']}  |  ${placements.length} PARTS',
                  style: pw.TextStyle(
                    fontSize: 11,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
              boardDiagram(sheet),
              pw.SizedBox(height: 10),
              dataTable(
                ['CUT', 'COMPONENT', 'LENGTH (mm)', 'WIDTH (mm)'],
                placements
                    .map(
                      (panel) => [
                        panel['cutNumber'].toString(),
                        shortName(panel['panelName'].toString()),
                        mm(panel['length']),
                        mm(panel['width']),
                      ],
                    )
                    .toList(),
              ),
              if ((sheet['offcuts'] as List).isNotEmpty)
                pw.Padding(
                  padding: const pw.EdgeInsets.only(top: 8),
                  child: pw.Text(
                    'Reusable offcuts: ${(sheet['offcuts'] as List).map((raw) {
                      final offcut = raw as Map<String, dynamic>;
                      return '${mm(offcut['length'])} × ${mm(offcut['width'])} mm';
                    }).join('   •   ')}',
                    style: const pw.TextStyle(fontSize: 8),
                  ),
                ),
            ],
          ),
        ),
      );
    }
    final unfitted = (plan['unfittedPanels'] as List);
    if (unfitted.isNotEmpty) {
      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          build: (_) => pw.Text(
            'UNFITTED PANELS: ${unfitted.map((p) => (p as Map)['name']).join(', ')}',
            style: pw.TextStyle(
              color: PdfColors.red,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ),
      );
    }
  }

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(32, 38, 32, 38),
      header: (_) => pw.Text(
        'KITCHEN CUTTING REPORT',
        style: pw.TextStyle(
          fontSize: 8,
          fontWeight: pw.FontWeight.bold,
          color: PdfColors.blueGrey700,
        ),
      ),
      maxPages: 100,
      footer: (context) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text(
          'Page ${context.pageNumber}',
          style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
        ),
      ),
      build: (_) => [
        pw.Text(
          'KITCHEN CUTTING REPORT',
          style: pw.TextStyle(fontSize: 23, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 5),
        pw.Text(project, style: const pw.TextStyle(fontSize: 15)),
        pw.Text(
          'Prepared ${prepared.day}/${prepared.month}/${prepared.year}',
          style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
        ),
        section('PROJECT SUMMARY'),
        dataTable(
          ['CABINETS', 'MAIN BOARDS', 'BACKBOARDS'],
          [
            [
              cabinetCount.toString(),
              main['sheetCount'].toString(),
              back?['sheetCount']?.toString() ?? '0',
            ],
          ],
        ),
        section('CONSOLIDATED CUTTING SCHEDULE'),
        dataTable(
          ['COMPONENT', 'LENGTH (mm)', 'WIDTH (mm)', 'THICKNESS (mm)', 'QTY'],
          schedule
              .map(
                (part) => [
                  part['name'].toString(),
                  mm(part['length']),
                  mm(part['width']),
                  mm(part['thickness']),
                  part['quantity'].toString(),
                ],
              )
              .toList(),
        ),
        if (main['totalMaterialCost'] != null ||
            (back != null && back['totalMaterialCost'] != null)) ...[
          section('MATERIAL COST SUMMARY'),
          dataTable(
            ['MATERIAL', 'BOARDS', 'ESTIMATED COST'],
            [
              [
                main['materialName'].toString(),
                main['sheetCount'].toString(),
                main['totalMaterialCost'] == null
                    ? '—'
                    : 'FJD ${(main['totalMaterialCost'] as num).toStringAsFixed(2)}',
              ],
              if (back != null)
                [
                  back['materialName'].toString(),
                  back['sheetCount'].toString(),
                  back['totalMaterialCost'] == null
                      ? '—'
                      : 'FJD ${(back['totalMaterialCost'] as num).toStringAsFixed(2)}',
                ],
            ],
          ),
        ],
      ],
    ),
  );

  addBoardSection(main, 'MAIN BOARD CUTTING LAYOUTS');
  if (back != null) addBoardSection(back, 'BACKBOARD CUTTING LAYOUTS');

  return doc.save();
}
