import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart' show rootBundle;
import 'package:gl_api/gl_api.dart';
import 'package:gl_ui/gl_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// A4 sheet: 2 columns by 3 rows.
const labelsPerPage = 6;
const _columns = 2;
const _fontRegular = 'packages/gl_ui/fonts/IBMPlexSansArabic-Regular.ttf';
const _fontBold = 'packages/gl_ui/fonts/IBMPlexSansArabic-Bold.ttf';

/// What one sticker shows: the device and the address its QR encodes.
typedef QrLabel = ({String deviceName, String url});

/// The labels in print order, [labelsPerPage] to a page. The builder draws exactly these.
@visibleForTesting
List<List<QrLabel>> qrLabelPages(List<OrderCodeDto> codes) {
  final labels = [for (final c in codes) (deviceName: c.deviceName, url: c.url)];
  return [for (var i = 0; i < labels.length; i += labelsPerPage) labels.sublist(i, i + labelsPerPage > labels.length ? labels.length : i + labelsPerPage)];
}

final _arabic = RegExp(r'[\u0600-\u06FF]');

pw.TextDirection _directionOf(String text) => _arabic.hasMatch(text) ? pw.TextDirection.rtl : pw.TextDirection.ltr;

/// One printable sheet of QR stickers, a label per code. The font comes from the asset bundle.
Future<Uint8List> buildQrSheetPdf(List<OrderCodeDto> codes, {required String shopName, required GlLocalizations t}) async {
  final regular = pw.Font.ttf(await rootBundle.load(_fontRegular));
  final bold = pw.Font.ttf(await rootBundle.load(_fontBold));
  final doc = pw.Document(theme: pw.ThemeData.withFont(base: regular, bold: bold));
  final hintDirection = _directionOf(t.qrLabelHint);

  pw.Widget text(String s, {double size = 11, bool strong = false, PdfColor? color, pw.TextDirection? direction}) => pw.Text(
        s,
        textAlign: pw.TextAlign.center,
        textDirection: direction ?? _directionOf(s),
        style: pw.TextStyle(fontSize: size, fontWeight: strong ? pw.FontWeight.bold : pw.FontWeight.normal, color: color),
      );

  pw.Widget label(QrLabel c) => pw.Expanded(
        child: pw.Container(
          margin: const pw.EdgeInsets.all(6),
          padding: const pw.EdgeInsets.all(10),
          decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey500), borderRadius: pw.BorderRadius.circular(8)),
          child: pw.Column(
            mainAxisAlignment: pw.MainAxisAlignment.center,
            children: [
              text(shopName, size: 10, color: PdfColors.grey700),
              pw.SizedBox(height: 6),
              pw.BarcodeWidget(barcode: pw.Barcode.qrCode(), data: c.url, width: 150, height: 150, drawText: false),
              pw.SizedBox(height: 8),
              text(c.deviceName, size: 18, strong: true),
              pw.SizedBox(height: 4),
              text(t.qrLabelHint, size: 10, direction: hintDirection),
            ],
          ),
        ),
      );

  for (final page in qrLabelPages(codes)) {
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(24),
      build: (_) => pw.Column(children: [
        for (var row = 0; row < labelsPerPage ~/ _columns; row++)
          pw.Expanded(
            child: pw.Row(children: [
              for (var col = 0; col < _columns; col++)
                row * _columns + col < page.length ? label(page[row * _columns + col]) : pw.Expanded(child: pw.SizedBox()),
            ]),
          ),
      ]),
    ));
  }
  return doc.save();
}
