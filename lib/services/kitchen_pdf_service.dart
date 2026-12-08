import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

/// Creates and opens a combined kitchen design + carcass cutting report.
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
    final doc = pw.Document();
    final now = DateTime.now();

    pw.Widget heading(String text) => pw.Padding(
      padding: const pw.EdgeInsets.only(top: 12, bottom: 6),
      child: pw.Text(text, style: pw.TextStyle(
        fontSize: 16, fontWeight: pw.FontWeight.bold)),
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

    String n(dynamic v) {
      final d = (v as num?)?.toDouble() ?? 0;
      return d == d.roundToDouble() ? d.toStringAsFixed(0) : d.toStringAsFixed(1);
    }

    pw.Widget elevation(Map<String, dynamic> wall) {
      final length = (wall['length'] as num?)?.toDouble() ?? 1;
      final height = (wall['height'] as num?)?.toDouble() ?? 1;
      final cabinets = (wall['cabinets'] as List? ?? [])
          .whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      final pantryEnd = cabinets.where((c) => c['type'] == 'Tall pantry')
          .fold<double>(0, (v, c) {
        final end = ((c['x'] as num?)?.toDouble() ?? 0) +
            ((c['width'] as num?)?.toDouble() ?? 0);
        return end > v ? end : v;
      });
      final baseHeight = cabinets.where((c) =>
          c['type'] == 'Base' || c['type'] == 'Corner')
          .fold<double>(0, (v, c) {
        final h = (c['height'] as num?)?.toDouble() ?? 0;
        return h > v ? h : v;
      });
      final pantryHeight = cabinets.where((c) => c['type'] == 'Tall pantry')
          .fold<double>(0, (v, c) {
        final h = (c['height'] as num?)?.toDouble() ?? 0;
        return h > v ? h : v;
      });
      final align = wall['overheadAlignment']?.toString() ??
          (pantryHeight > 0 ? 'pantry' : 'wall');
      final overheadTop = align == 'pantry' && pantryHeight > 0 ? pantryHeight : height;
      final overheadBottom = baseHeight + clearance;
      const drawW = 720.0;
      const drawH = 330.0;
      const pad = 36.0;
      final scale = ((drawW - pad * 2) / length)
          .clamp(.001, (drawH - pad * 2) / height);
      final wallW = length * scale;
      final wallH = height * scale;
      final items = <pw.Widget>[
        pw.Positioned(left: pad, top: pad,
          child: pw.SizedBox(
            width: wallW,
            height: wallH,
            child: pw.Container(
              decoration: pw.BoxDecoration(border: pw.Border.all(width: 1.2)),
            ),
          )),
        pw.Positioned(left: pad, top: pad + wallH + 12,
          child: pw.Text('OVERALL ${n(length)} mm',
            style: const pw.TextStyle(fontSize: 9))),
        pw.Positioned(left: 2, top: pad + wallH / 2,
          child: pw.Text('${n(height)} mm', style: const pw.TextStyle(fontSize: 8))),
      ];
      for (final c in cabinets) {
        final type = c['type']?.toString() ?? 'Base';
        final overhead = type == 'Overhead' || type == 'Wall';
        final spacer = type == 'Spacer';
        final x = ((c['x'] as num?)?.toDouble() ?? 0) + (overhead ? pantryEnd : 0);
        final w = (c['width'] as num?)?.toDouble() ?? 0;
        final h = overhead
            ? (overheadTop - overheadBottom).clamp(1.0, height)
            : (spacer ? (baseHeight > 0 ? baseHeight : 720) :
                ((c['height'] as num?)?.toDouble() ?? 0));
        final bottom = overhead ? overheadBottom : 0.0;
        final top = pad + (height - bottom - h) * scale;
        items.add(pw.Positioned(
          left: pad + x * scale, top: top,
          child: pw.SizedBox(
            width: w * scale,
            height: (h * scale).clamp(1.0, drawH),
            child: pw.Container(
            alignment: pw.Alignment.center,
            decoration: pw.BoxDecoration(
              color: spacer ? PdfColors.grey200 : PdfColors.white,
              border: pw.Border.all(width: .8)),
            padding: const pw.EdgeInsets.all(2),
            child: pw.Text('${c['name'] ?? type}\\n${n(w)} mm',
              textAlign: pw.TextAlign.center,
              style: const pw.TextStyle(fontSize: 7)),
            ),
          ),
        ));
      }
      return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Text('${wall['name'] ?? 'Wall'} — ${n(length)} × ${n(height)} mm',
          style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 8),
        pw.Container(
          height: 350,
          width: double.infinity,
          child: pw.FittedBox(
            fit: pw.BoxFit.contain,
            child: pw.SizedBox(width: drawW, height: drawH,
              child: pw.Stack(children: items)),
          ),
        ),
        pw.Text('Working clearance: ${n(clearance)} mm • Overhead alignment: $align',
          style: const pw.TextStyle(fontSize: 8)),
      ]);
    }

    pw.Widget partsTable(List<dynamic> parts) {
      return table(
        ['Component', 'Length (mm)', 'Width (mm)', 'Thickness (mm)', 'Qty'],
        parts.map<List<String>>((p) => <String>[
          p.name.toString(), n(p.length), n(p.width), n(p.thickness),
          p.quantity.toString(),
        ]).toList(),
      );
    }

    pw.Widget planPages(dynamic plan, String title) {
      if (plan == null) return pw.SizedBox();
      final widgets = <pw.Widget>[
        heading(title),
        pw.Text('Material: ${plan.materialName} • Sheet: ${n(plan.sheetLength)} × ${n(plan.sheetWidth)} mm • Sheets: ${plan.sheetCount}'),
        pw.Text('Kerf: ${n(plan.kerf)} mm • Waste: ${plan.wastePercentage.toStringAsFixed(1)}% • Cost: ${plan.totalMaterialCost == null ? 'N/A' : 'FJD ${plan.totalMaterialCost.toStringAsFixed(2)}'}'),
      ];
      for (final sheet in plan.sheets) {
        final scale = 500 / sheet.sheetLength;
        final rects = <pw.Widget>[
          pw.Positioned(left: 0, top: 0,
            child: pw.SizedBox(
              width: sheet.sheetLength * scale,
              height: sheet.sheetWidth * scale,
              child: pw.Container(decoration: pw.BoxDecoration(
                border: pw.Border.all(width: 1.2))),
            )),
        ];
        for (final c in sheet.placements) {
          rects.add(pw.Positioned(
            left: c.x * scale, top: c.y * scale,
            child: pw.SizedBox(
              width: c.length * scale,
              height: c.width * scale,
              child: pw.Container(
              alignment: pw.Alignment.center,
              decoration: pw.BoxDecoration(
                color: PdfColors.grey200,
                border: pw.Border.all(width: .5, color: PdfColors.black)),
              child: pw.Text('#${c.cutNumber} ${c.panelName}\\n${n(c.length)}×${n(c.width)}',
                textAlign: pw.TextAlign.center,
                style: const pw.TextStyle(fontSize: 6)),
              ),
            ),
          ));
        }
        widgets.addAll([
          heading('Sheet ${sheet.sheetNumber} — ${sheet.placements.length} components'),
          pw.Text(sheet.firstStageDescription, style: const pw.TextStyle(fontSize: 8)),
          pw.SizedBox(height: 8),
          pw.Center(child: pw.SizedBox(
            width: sheet.sheetLength * scale,
            height: sheet.sheetWidth * scale,
            child: pw.Stack(children: rects))),
          pw.SizedBox(height: 6),
          table(['Cut #', 'Part', 'Length', 'Width', 'Rotated'], sheet.placements.map<List<String>>((c) => <String>[
            c.cutNumber.toString(), c.panelName.toString(), n(c.length), n(c.width),
            c.rotated ? 'Yes' : 'No',
          ]).toList()),
          if (sheet.offcuts.isNotEmpty) pw.Text(
            'Reusable offcuts: ${sheet.offcuts.map((o) => '${n(o.length)} × ${n(o.width)} mm').join(' • ')}',
            style: const pw.TextStyle(fontSize: 8)),
        ]);
      }
      if (plan.unfittedPanels.isNotEmpty) {
        widgets.add(pw.Text('UNFITTED PANELS: ${plan.unfittedPanels.map((p) => '${p.name} ${n(p.length)}×${n(p.width)}').join('; ')}',
          style: pw.TextStyle(color: PdfColors.red, fontWeight: pw.FontWeight.bold)));
      }
      return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: widgets);
    }

    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(28),
      build: (_) => [
        pw.SizedBox(height: 45),
        pw.Text('KITCHEN DESIGN & CUTTING REPORT',
          style: pw.TextStyle(fontSize: 23, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 10),
        pw.Text(projectName, style: pw.TextStyle(fontSize: 18)),
        pw.Text('Prepared ${now.day}/${now.month}/${now.year}'),
        pw.SizedBox(height: 18),
        pw.Text('Walls: ${walls.length} • Cabinets: ${walls.fold<int>(0, (s, w) => s + ((w['cabinets'] as List? ?? []).length))}'),
        pw.Text('All dimensions are in millimetres.'),
        heading('Kitchen wall elevations'),
        ...walls.map((w) => pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 20), child: elevation(w))),
        pw.NewPage(),
        heading('Cabinet component catalogue'),
        for (final cut in cabinetCuts) ...[
          pw.Text('${cut.cabinetName} • ${cut.typeName} • ${cut.wallName}',
            style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10)),
          partsTable(cut.parts),
          pw.SizedBox(height: 8),
        ],
        pw.NewPage(),
        heading('Combined cutting list — all walls'),
        partsTable(cabinetCuts.expand((c) => c.parts).toList()),
        for (final entry in wallCuts.entries) ...[
          heading('Wall: ${entry.key}'),
          partsTable(entry.value.expand((c) => c.parts).toList()),
        ],
        pw.NewPage(),
        planPages(mainPlan, 'Main carcass board optimisation'),
        if (backPlan != null) ...[
          pw.NewPage(),
          planPages(backPlan, 'Backboard optimisation'),
        ],
        pw.SizedBox(height: 20),
        pw.Text('Cutting notes', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
        pw.Text('Follow the selected cutting sequence shown for each sheet. Confirm grain direction, edge-banding allowances, saw kerf and site measurements before cutting. Reusable offcuts are listed per sheet.'),
      ],
    ));
    final Uint8List bytes = await doc.save();
    await Printing.layoutPdf(onLayout: (_) async => bytes);
  }
}
