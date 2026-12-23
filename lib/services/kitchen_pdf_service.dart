import 'package:flutter/foundation.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

/// Creates and opens a combined kitchen design + carcass cutting report.
///
/// The PDF document is built in a background isolate so large kitchen reports
/// do not block Flutter's UI thread. Only simple, sendable data is passed to
/// the isolate; application model objects stay on the main isolate.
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
      'walls': walls.map(_wallData).toList(),
      'clearance': clearance,
      'cabinetCuts': cabinetCuts.map(_cabinetCutData).toList(),
      'wallCuts': wallCuts.map(
        (key, value) => MapEntry(key, value.map(_cabinetCutData).toList()),
      ),
      'mainPlan': _planData(mainPlan),
      'backPlan': backPlan == null ? null : _planData(backPlan),
      'preparedAt': DateTime.now().toIso8601String(),
    };

    // PDF layout and byte generation are CPU-intensive for large projects.
    final Uint8List bytes = await compute(_buildKitchenPdfBytes, payload);

    // Printing/preview remains on the main isolate.
    await Printing.layoutPdf(onLayout: (_) async => bytes);
  }

  static Map<String, dynamic> _wallData(Map<String, dynamic> wall) {
    final cabinets = (wall['cabinets'] as List? ?? []).whereType<Map>().map((
      raw,
    ) {
      final c = Map<String, dynamic>.from(raw);
      return <String, dynamic>{
        'type': c['type']?.toString() ?? 'Base',
        'name': c['name']?.toString() ?? c['type']?.toString() ?? 'Base',
        'x': _number(c['x']),
        'width': _number(c['width']),
        'height': _number(c['height']),
      };
    }).toList();

    return <String, dynamic>{
      'name': wall['name']?.toString() ?? 'Wall',
      'length': _number(wall['length'], fallback: 1),
      'height': _number(wall['height'], fallback: 1),
      'overheadAlignment': wall['overheadAlignment']?.toString(),
      'cabinets': cabinets,
    };
  }

  static Map<String, dynamic> _cabinetCutData(dynamic cut) {
    return <String, dynamic>{
      'cabinetName': cut.cabinetName.toString(),
      'typeName': cut.typeName.toString(),
      'wallName': cut.wallName.toString(),
      'parts': (cut.parts as List)
          .map(
            (part) => <String, dynamic>{
              'name': part.name.toString(),
              'length': _number(part.length),
              'width': _number(part.width),
              'thickness': _number(part.thickness),
              'quantity': part.quantity as int,
            },
          )
          .toList(),
    };
  }

  static Map<String, dynamic> _planData(dynamic plan) {
    return <String, dynamic>{
      'materialName': plan.materialName.toString(),
      'sheetLength': _number(plan.sheetLength),
      'sheetWidth': _number(plan.sheetWidth),
      'sheetCount': plan.sheetCount as int,
      'kerf': _number(plan.kerf),
      'wastePercentage': _number(plan.wastePercentage),
      'totalMaterialCost': plan.totalMaterialCost == null
          ? null
          : _number(plan.totalMaterialCost),
      'sheets': (plan.sheets as List)
          .map(
            (sheet) => <String, dynamic>{
              'sheetNumber': sheet.sheetNumber as int,
              'sheetLength': _number(sheet.sheetLength),
              'sheetWidth': _number(sheet.sheetWidth),
              'firstStageDescription': sheet.firstStageDescription.toString(),
              'placements': (sheet.placements as List)
                  .map(
                    (c) => <String, dynamic>{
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
                    (o) => <String, dynamic>{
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
            (p) => <String, dynamic>{
              'name': p.name.toString(),
              'length': _number(p.length),
              'width': _number(p.width),
            },
          )
          .toList(),
    };
  }

  static double _number(dynamic value, {double fallback = 0}) =>
      value is num ? value.toDouble() : fallback;
}

/// Top-level callback required by [compute]. It receives only isolate-safe data.
Future<Uint8List> _buildKitchenPdfBytes(Map<String, dynamic> data) async {
  final doc = pw.Document();
  final walls = (data['walls'] as List).cast<Map<String, dynamic>>();
  final cabinetCuts = (data['cabinetCuts'] as List)
      .cast<Map<String, dynamic>>();
  final wallCuts = (data['wallCuts'] as Map).cast<String, dynamic>();
  final mainPlan = data['mainPlan'] as Map<String, dynamic>;
  final backPlan = data['backPlan'] as Map<String, dynamic>?;
  final projectName = data['projectName'].toString();
  final clearance = (data['clearance'] as num).toDouble();
  final preparedAt = DateTime.parse(data['preparedAt'].toString());

  String n(dynamic value) {
    final d = (value as num?)?.toDouble() ?? 0;
    return d == d.roundToDouble() ? d.toStringAsFixed(0) : d.toStringAsFixed(1);
  }

  pw.Widget heading(String text) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: 12, bottom: 6),
    child: pw.Text(
      text,
      style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
    ),
  );

  pw.Widget table(List<String> headers, List<List<String>> rows) {
    return pw.TableHelper.fromTextArray(
      headers: headers,
      data: rows,
      headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8),
      cellStyle: const pw.TextStyle(fontSize: 8),
      headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
      border: pw.TableBorder.all(color: PdfColors.grey500, width: .4),
      cellPadding: const pw.EdgeInsets.all(4),
    );
  }

  pw.Widget elevation(Map<String, dynamic> wall) {
    final length = (wall['length'] as num?)?.toDouble() ?? 1;
    final height = (wall['height'] as num?)?.toDouble() ?? 1;
    final cabinets = (wall['cabinets'] as List).cast<Map<String, dynamic>>();

    final pantryEnd = cabinets
        .where((c) => c['type'] == 'Tall pantry')
        .fold<double>(0, (v, c) {
          final end =
              ((c['x'] as num?)?.toDouble() ?? 0) +
              ((c['width'] as num?)?.toDouble() ?? 0);
          return end > v ? end : v;
        });

    final baseHeight = cabinets
        .where((c) => c['type'] == 'Base' || c['type'] == 'Corner')
        .fold<double>(0, (v, c) {
          final h = (c['height'] as num?)?.toDouble() ?? 0;
          return h > v ? h : v;
        });

    final pantryHeight = cabinets
        .where((c) => c['type'] == 'Tall pantry')
        .fold<double>(0, (v, c) {
          final h = (c['height'] as num?)?.toDouble() ?? 0;
          return h > v ? h : v;
        });

    final align =
        wall['overheadAlignment']?.toString() ??
        (pantryHeight > 0 ? 'pantry' : 'wall');
    final overheadTop = align == 'pantry' && pantryHeight > 0
        ? pantryHeight
        : height;
    final overheadBottom = baseHeight + clearance;

    const drawW = 720.0;
    const drawH = 330.0;
    const pad = 36.0;
    final scale = ((drawW - pad * 2) / length).clamp(
      .001,
      (drawH - pad * 2) / height,
    );
    final wallW = length * scale;
    final wallH = height * scale;

    final items = <pw.Widget>[
      pw.Positioned(
        left: pad,
        top: pad,
        child: pw.SizedBox(
          width: wallW,
          height: wallH,
          child: pw.Container(
            decoration: pw.BoxDecoration(border: pw.Border.all(width: 1.2)),
          ),
        ),
      ),
      pw.Positioned(
        left: pad,
        top: pad + wallH + 12,
        child: pw.Text(
          'OVERALL ${n(length)} mm',
          style: const pw.TextStyle(fontSize: 9),
        ),
      ),
      pw.Positioned(
        left: 2,
        top: pad + wallH / 2,
        child: pw.Text(
          '${n(height)} mm',
          style: const pw.TextStyle(fontSize: 8),
        ),
      ),
    ];

    for (final c in cabinets) {
      final type = c['type']?.toString() ?? 'Base';
      final overhead = type == 'Overhead' || type == 'Wall';
      final spacer = type == 'Spacer';
      final x =
          ((c['x'] as num?)?.toDouble() ?? 0) + (overhead ? pantryEnd : 0);
      final w = (c['width'] as num?)?.toDouble() ?? 0;
      final h = overhead
          ? (overheadTop - overheadBottom).clamp(1.0, height)
          : (spacer
                ? (baseHeight > 0 ? baseHeight : 720)
                : ((c['height'] as num?)?.toDouble() ?? 0));
      final bottom = overhead ? overheadBottom : 0.0;
      final top = pad + (height - bottom - h) * scale;

      items.add(
        pw.Positioned(
          left: pad + x * scale,
          top: top,
          child: pw.SizedBox(
            width: w * scale,
            height: (h * scale).clamp(1.0, drawH),
            child: pw.Container(
              alignment: pw.Alignment.center,
              decoration: pw.BoxDecoration(
                color: spacer ? PdfColors.grey200 : PdfColors.white,
                border: pw.Border.all(width: .8),
              ),
              padding: const pw.EdgeInsets.all(2),
              child: pw.Text(
                '${c['name'] ?? type}\n${n(w)} mm',
                textAlign: pw.TextAlign.center,
                style: const pw.TextStyle(fontSize: 7),
              ),
            ),
          ),
        ),
      );
    }

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          '${wall['name'] ?? 'Wall'} — ${n(length)} × ${n(height)} mm',
          style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 8),
        pw.Container(
          height: 350,
          width: double.infinity,
          child: pw.FittedBox(
            fit: pw.BoxFit.contain,
            child: pw.SizedBox(
              width: drawW,
              height: drawH,
              child: pw.Stack(children: items),
            ),
          ),
        ),
        pw.Text(
          'Working clearance: ${n(clearance)} mm • Overhead alignment: $align',
          style: const pw.TextStyle(fontSize: 8),
        ),
      ],
    );
  }

  pw.Widget partsTable(List<dynamic> parts) {
    return table(
      ['Component', 'Length (mm)', 'Width (mm)', 'Thickness (mm)', 'Qty'],
      parts.map<List<String>>((raw) {
        final p = raw as Map<String, dynamic>;
        return [
          p['name'].toString(),
          n(p['length']),
          n(p['width']),
          n(p['thickness']),
          p['quantity'].toString(),
        ];
      }).toList(),
    );
  }

  pw.Widget planPages(Map<String, dynamic> plan, String title) {
    final widgets = <pw.Widget>[
      heading(title),
      pw.Text(
        'Material: ${plan['materialName']} • Sheet: '
        '${n(plan['sheetLength'])} × ${n(plan['sheetWidth'])} mm • '
        'Sheets: ${plan['sheetCount']}',
      ),
      pw.Text(
        'Kerf: ${n(plan['kerf'])} mm • '
        'Waste: ${(plan['wastePercentage'] as num).toStringAsFixed(1)}% • '
        'Cost: ${plan['totalMaterialCost'] == null ? 'N/A' : 'FJD ${(plan['totalMaterialCost'] as num).toStringAsFixed(2)}'}',
      ),
    ];

    final sheets = (plan['sheets'] as List).cast<Map<String, dynamic>>();
    for (final sheet in sheets) {
      final sheetLength = (sheet['sheetLength'] as num).toDouble();
      final sheetWidth = (sheet['sheetWidth'] as num).toDouble();
      final scale = 500 / sheetLength;
      final placements = (sheet['placements'] as List)
          .cast<Map<String, dynamic>>();
      final rects = <pw.Widget>[
        pw.Positioned(
          left: 0,
          top: 0,
          child: pw.SizedBox(
            width: sheetLength * scale,
            height: sheetWidth * scale,
            child: pw.Container(
              decoration: pw.BoxDecoration(border: pw.Border.all(width: 1.2)),
            ),
          ),
        ),
      ];

      for (final c in placements) {
        rects.add(
          pw.Positioned(
            left: (c['x'] as num).toDouble() * scale,
            top: (c['y'] as num).toDouble() * scale,
            child: pw.SizedBox(
              width: (c['length'] as num).toDouble() * scale,
              height: (c['width'] as num).toDouble() * scale,
              child: pw.Container(
                alignment: pw.Alignment.center,
                decoration: pw.BoxDecoration(
                  color: PdfColors.grey200,
                  border: pw.Border.all(width: .5, color: PdfColors.black),
                ),
                child: pw.Text(
                  '#${c['cutNumber']} ${c['panelName']}\n'
                  '${n(c['length'])}×${n(c['width'])}',
                  textAlign: pw.TextAlign.center,
                  style: const pw.TextStyle(fontSize: 6),
                ),
              ),
            ),
          ),
        );
      }

      widgets.addAll([
        heading(
          'Sheet ${sheet['sheetNumber']} — ${placements.length} components',
        ),
        pw.Text(
          sheet['firstStageDescription'].toString(),
          style: const pw.TextStyle(fontSize: 8),
        ),
        pw.SizedBox(height: 8),
        pw.Center(
          child: pw.SizedBox(
            width: sheetLength * scale,
            height: sheetWidth * scale,
            child: pw.Stack(children: rects),
          ),
        ),
        pw.SizedBox(height: 6),
        table(
          ['Cut #', 'Part', 'Length', 'Width', 'Rotated'],
          placements
              .map<List<String>>(
                (c) => [
                  c['cutNumber'].toString(),
                  c['panelName'].toString(),
                  n(c['length']),
                  n(c['width']),
                  c['rotated'] == true ? 'Yes' : 'No',
                ],
              )
              .toList(),
        ),
        if ((sheet['offcuts'] as List).isNotEmpty)
          pw.Text(
            'Reusable offcuts: ${(sheet['offcuts'] as List).map((raw) {
              final o = raw as Map<String, dynamic>;
              return '${n(o['length'])} × ${n(o['width'])} mm';
            }).join(' • ')}',
            style: const pw.TextStyle(fontSize: 8),
          ),
      ]);
    }

    final unfitted = (plan['unfittedPanels'] as List)
        .cast<Map<String, dynamic>>();
    if (unfitted.isNotEmpty) {
      widgets.add(
        pw.Text(
          'UNFITTED PANELS: ${unfitted.map((p) => '${p['name']} '
              '${n(p['length'])}×${n(p['width'])}').join('; ')}',
          style: pw.TextStyle(
            color: PdfColors.red,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
      );
    }

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: widgets,
    );
  }

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(28),
      build: (_) => [
        pw.SizedBox(height: 45),
        pw.Text(
          'KITCHEN DESIGN & CUTTING REPORT',
          style: pw.TextStyle(fontSize: 23, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 10),
        pw.Text(projectName, style: pw.TextStyle(fontSize: 18)),
        pw.Text(
          'Prepared ${preparedAt.day}/${preparedAt.month}/${preparedAt.year}',
        ),
        pw.SizedBox(height: 18),
        pw.Text(
          'Walls: ${walls.length} • Cabinets: '
          '${walls.fold<int>(0, (sum, wall) => sum + (wall['cabinets'] as List).length)}',
        ),
        pw.Text('All dimensions are in millimetres.'),
        heading('Kitchen wall elevations'),
        ...walls.map(
          (wall) => pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 20),
            child: elevation(wall),
          ),
        ),
        pw.NewPage(),
        heading('Cabinet component catalogue'),
        for (final cut in cabinetCuts) ...[
          pw.Text(
            '${cut['cabinetName']} • ${cut['typeName']} • ${cut['wallName']}',
            style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10),
          ),
          partsTable(cut['parts'] as List),
          pw.SizedBox(height: 8),
        ],
        pw.NewPage(),
        heading('Combined cutting list — all walls'),
        partsTable(cabinetCuts.expand((cut) => cut['parts'] as List).toList()),
        for (final entry in wallCuts.entries) ...[
          heading('Wall: ${entry.key}'),
          partsTable(
            (entry.value as List)
                .expand((cut) => (cut as Map<String, dynamic>)['parts'] as List)
                .toList(),
          ),
        ],
        pw.NewPage(),
        planPages(mainPlan, 'Main carcass board optimisation'),
        if (backPlan != null) ...[
          pw.NewPage(),
          planPages(backPlan, 'Backboard optimisation'),
        ],
        pw.SizedBox(height: 20),
        pw.Text(
          'Cutting notes',
          style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
        ),
        pw.Text(
          'Follow the selected cutting sequence shown for each sheet. '
          'Confirm grain direction, edge-banding allowances, saw kerf and '
          'site measurements before cutting. Reusable offcuts are listed '
          'per sheet.',
        ),
      ],
    ),
  );

  return await doc.save();
}
