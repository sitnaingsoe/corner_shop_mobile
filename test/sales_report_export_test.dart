import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:corner_shop_mobile/domain/entities/inventory_entities.dart';
import 'package:corner_shop_mobile/presentation/export/sales_report_excel_builder.dart';
import 'package:corner_shop_mobile/presentation/export/sales_report_export_data.dart';
import 'package:corner_shop_mobile/presentation/export/sales_report_exporter.dart';
import 'package:corner_shop_mobile/presentation/export/sales_report_pdf_builder.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

SalesReportExportData _sampleData({
  bool includeProfit = true,
  bool includeTopSelling = true,
  bool isEnglish = false,
  DateTime? endDate,
}) {
  return SalesReportExportData(
    shopName: 'Corner Shop နမူနာဆိုင်',
    counterName: 'MAIN',
    startDate: DateTime(2026, 12, 29),
    endDate: endDate,
    summary: const DailySalesSummary(
      saleCount: 12,
      subtotalAmount: 155000,
      discountAmount: 5000,
      totalAmount: 150000,
      paidAmount: 130000,
      creditAmount: 20000,
      taxAmount: 0,
      cashAmount: 80000,
      mobileWalletAmount: 35000,
      cardAmount: 10000,
      bankTransferAmount: 5000,
      totalCostAmount: 95000,
      voidedCount: 1,
      voidedAmount: 4500,
      refundedCount: 0,
      refundedAmount: 0,
      cashOutExpenses: 12000,
      topSellingProducts: [
        TopSellingProduct(
          productId: 'p1',
          productName: 'ကော်ဖီမစ် ၃-in-၁',
          unitName: 'ထုပ်',
          qtySold: 15,
          revenueAmount: 75000,
          costAmount: 50000,
        ),
        TopSellingProduct(
          productId: 'p2',
          productName: 'ရေသန့် 1L',
          unitName: 'ဘူး',
          qtySold: 30,
          revenueAmount: 30000,
          costAmount: 18000,
        ),
      ],
    ),
    includeProfit: includeProfit,
    includeTopSelling: includeTopSelling,
    isEnglish: isEnglish,
    generatedAt: DateTime(2026, 12, 29, 20, 30),
    generatedBy: 'U Aung',
  );
}

void main() {
  group('SalesReportExportData', () {
    test('formats single-day and multi-day file names and labels', () {
      final single = _sampleData();
      expect(single.dateRangeLabel, '2026-12-29');
      expect(single.fileBaseName, 'sales_report_2026-12-29');

      final range = _sampleData(endDate: DateTime(2026, 12, 31));
      expect(range.dateRangeLabel, '2026-12-29 → 2026-12-31');
      expect(range.fileBaseName, 'sales_report_2026-12-29_to_2026-12-31');
    });
  });

  group('SalesReportExcelBuilder', () {
    test('builds valid multi-sheet .xlsx with Burmese text and profit data', () {
      const builder = SalesReportExcelBuilder();
      final bytes = builder.build(_sampleData(includeProfit: true));

      // Valid ZIP header ('PK')
      expect(bytes.length, greaterThan(500));
      expect(bytes[0], 0x50);
      expect(bytes[1], 0x4B);

      final archive = ZipDecoder().decodeBytes(bytes);
      final fileNames = archive.files.map((f) => f.name).toSet();
      expect(fileNames, contains('[Content_Types].xml'));
      expect(fileNames, contains('xl/workbook.xml'));
      expect(fileNames, contains('xl/styles.xml'));
      expect(fileNames, contains('xl/worksheets/sheet1.xml'));
      expect(fileNames, contains('xl/worksheets/sheet2.xml'));

      final sheet1Xml = utf8.decode(
        archive.findFile('xl/worksheets/sheet1.xml')!.content as List<int>,
      );
      expect(sheet1Xml, contains('Corner Shop နမူနာဆိုင်'));
      expect(sheet1Xml, contains('150000'));
      expect(sheet1Xml, contains('80000'));
      expect(sheet1Xml, contains('အသားတင် အမြတ်'));
      expect(sheet1Xml, contains('55000'));

      final sheet2Xml = utf8.decode(
        archive.findFile('xl/worksheets/sheet2.xml')!.content as List<int>,
      );
      expect(sheet2Xml, contains('ကော်ဖီမစ် ၃-in-၁'));
      expect(sheet2Xml, contains('ရေသန့် 1L'));
      expect(sheet2Xml, contains('အမြတ် (ကျပ်)'));
    });

    test('hides profit and top selling for cashier export', () {
      const builder = SalesReportExcelBuilder();
      final bytes = builder.build(
        _sampleData(
          includeProfit: false,
          includeTopSelling: false,
          isEnglish: true,
        ),
      );

      final archive = ZipDecoder().decodeBytes(bytes);
      final fileNames = archive.files.map((f) => f.name).toSet();
      expect(fileNames, contains('xl/worksheets/sheet1.xml'));
      expect(fileNames, isNot(contains('xl/worksheets/sheet2.xml')));

      final sheet1Xml = utf8.decode(
        archive.findFile('xl/worksheets/sheet1.xml')!.content as List<int>,
      );
      expect(sheet1Xml, contains('Sales &amp; EOD Report'));
      expect(sheet1Xml, isNot(contains('Gross Profit')));
      expect(sheet1Xml, isNot(contains('Total Cost (COGS)')));
    });
  });

  group('SalesReportPdfBuilder', () {
    testWidgets('generates valid A4 PDF bytes in Burmese and English', (
      tester,
    ) async {
      const builder = SalesReportPdfBuilder();

      final mmPdf = await tester.runAsync(
        () => builder.build(_sampleData(includeProfit: true, isEnglish: false)),
      );
      expect(mmPdf, isNotNull);
      expect(mmPdf!.length, greaterThan(1000));
      expect(ascii.decode(mmPdf.sublist(0, 5)), '%PDF-');

      final enPdf = await tester.runAsync(
        () => builder.build(
          _sampleData(
            includeProfit: false,
            includeTopSelling: false,
            isEnglish: true,
          ),
        ),
      );
      expect(enPdf, isNotNull);
      expect(enPdf!.length, greaterThan(1000));
      expect(ascii.decode(enPdf.sublist(0, 5)), '%PDF-');
    });
  });

  group('Export Dialog UI', () {
    testWidgets('shows PDF and Excel Share/Save actions and hidden-profit note', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showSalesReportExportDialog(
                  context,
                  data: _sampleData(includeProfit: false, isEnglish: false),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('export_pdf_share_button')), findsOneWidget);
      expect(find.byKey(const Key('export_pdf_save_button')), findsOneWidget);
      expect(find.byKey(const Key('export_excel_share_button')), findsOneWidget);
      expect(find.byKey(const Key('export_excel_save_button')), findsOneWidget);
      expect(
        find.text('အရင်းဈေးနှင့် အမြတ်စာရင်းများကို ဤဖိုင်တွင် မထည့်သွင်းပါ။'),
        findsOneWidget,
      );
    });
  });
}
