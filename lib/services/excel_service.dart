import 'package:excel/excel.dart';
import '../models/outlet.dart';

class ExcelParseResult {
  final bool isValid;
  final List<String> errors;
  final List<Map<String, dynamic>> data;

  ExcelParseResult({
    required this.isValid,
    required this.errors,
    required this.data,
  });
}

class ExcelService {
  /**
   * Parses and validates raw Excel bytes using fuzzy synonym header mapping
   */
  ExcelParseResult parseAndValidateExcel(List<int> bytes) {
    try {
      final excel = Excel.decodeBytes(bytes);
      if (excel.tables.isEmpty) {
        return ExcelParseResult(
          isValid: false,
          errors: ['The workbook does not contain any sheets.'],
          data: [],
        );
      }

      final sheetName = excel.tables.keys.first;
      final sheet = excel.tables[sheetName]!;

      if (sheet.maxRows == 0) {
        return ExcelParseResult(
          isValid: false,
          errors: ['The selected sheet is empty.'],
          data: [],
        );
      }

      // 1. Identify Headers in row 0 using fuzzy synonym mappings
      final headerRow = sheet.rows.first;

      final nameSynonyms = ['outletname', 'name', 'outlet', 'shopname', 'storename', 'customername', 'desc', 'title', 'identifier'];
      final latSynonyms = ['latitude', 'lat', 'y', 'coordinatey', 'coordy'];
      final lngSynonyms = ['longitude', 'lng', 'lon', 'x', 'coordinatex', 'coordx'];
      final codeSynonyms = ['outletcode', 'code', 'customercode', 'storecode', 'shopcode', 'id', 'outletid'];
      final contactSynonyms = ['contactperson', 'contactname', 'manager', 'owner', 'contact', 'person'];
      final phoneSynonyms = ['phonenumber', 'phone', 'telephone', 'mobile', 'tel', 'cell'];
      final segmentSynonyms = ['segmentation', 'segment', 'class', 'tier', 'category'];
      final typeSynonyms = ['type', 'outlettype', 'channel', 'storetype', 'shoptype', 'subchannel'];

      int matchHeader(List<Data?> row, List<String> synonyms) {
        for (var i = 0; i < row.length; i++) {
          final val = row[i]?.value?.toString().toLowerCase().replaceAll(RegExp(r'[\s_\-]'), '') ?? '';
          for (final syn in synonyms) {
            final normSyn = syn.toLowerCase().replaceAll(RegExp(r'[\s_\-]'), '');
            if (val == normSyn || val.contains(normSyn)) {
              return i;
            }
          }
        }
        return -1;
      }

      final nameColIdx = matchHeader(headerRow, nameSynonyms);
      final latColIdx = matchHeader(headerRow, latSynonyms);
      final lngColIdx = matchHeader(headerRow, lngSynonyms);

      // Optional metadata columns
      final codeColIdx = matchHeader(headerRow, codeSynonyms);
      final contactColIdx = matchHeader(headerRow, contactSynonyms);
      final phoneColIdx = matchHeader(headerRow, phoneSynonyms);
      final segmentColIdx = matchHeader(headerRow, segmentSynonyms);
      final typeColIdx = matchHeader(headerRow, typeSynonyms);

      if (nameColIdx == -1 || latColIdx == -1 || lngColIdx == -1) {
        final foundHeaders = headerRow.map((c) => c?.value?.toString() ?? '').where((h) => h.isNotEmpty).join(', ');
        return ExcelParseResult(
          isValid: false,
          errors: [
            'Missing required columns. Found headers: [$foundHeaders]. Coordinates (Latitude, Longitude) and Identifier (Outlet Name) are required.'
          ],
          data: [],
        );
      }

      final errors = <String>[];
      final parsedData = <Map<String, dynamic>>[];

      // 2. Parse Rows
      for (var rowIdx = 1; rowIdx < sheet.maxRows; rowIdx++) {
        final row = sheet.rows[rowIdx];
        if (row.length <= nameColIdx && row.length <= latColIdx && row.length <= lngColIdx) {
          continue; // skip short empty rows
        }

        final nameVal = row.length > nameColIdx ? row[nameColIdx]?.value?.toString().trim() : null;
        final latVal = row.length > latColIdx ? row[latColIdx]?.value : null;
        final lngVal = row.length > lngColIdx ? row[lngColIdx]?.value : null;

        if ((nameVal == null || nameVal.isEmpty) && latVal == null && lngVal == null) {
          continue; // skip completely blank rows
        }

        final rowNum = rowIdx + 1;
        var rowHasErrors = false;

        // Name Validation
        if (nameVal == null || nameVal.isEmpty) {
          errors.add('Row $rowNum: Outlet name/identifier is required');
          rowHasErrors = true;
        }

        // Latitude Validation
        double? latNum;
        if (latVal == null) {
          errors.add('Row $rowNum ($nameVal): Latitude is required');
          rowHasErrors = true;
        } else {
          latNum = double.tryParse(latVal.toString());
          if (latNum == null) {
            errors.add('Row $rowNum ($nameVal): Latitude must be a valid number');
            rowHasErrors = true;
          } else if (latNum < -90.0 || latNum > 90.0) {
            errors.add('Row $rowNum ($nameVal): Latitude must be between -90 and 90 degrees');
            rowHasErrors = true;
          }
        }

        // Longitude Validation
        double? lngNum;
        if (lngVal == null) {
          errors.add('Row $rowNum ($nameVal): Longitude is required');
          rowHasErrors = true;
        } else {
          lngNum = double.tryParse(lngVal.toString());
          if (lngNum == null) {
            errors.add('Row $rowNum ($nameVal): Longitude must be a valid number');
            rowHasErrors = true;
          } else if (lngNum < -180.0 || lngNum > 180.0) {
            errors.add('Row $rowNum ($nameVal): Longitude must be between -180 and 180 degrees');
            rowHasErrors = true;
          }
        }

        // Parse Optional Columns (return null if not matched or empty)
        final codeVal = (codeColIdx != -1 && row.length > codeColIdx) ? row[codeColIdx]?.value?.toString().trim() : null;
        final contactVal = (contactColIdx != -1 && row.length > contactColIdx) ? row[contactColIdx]?.value?.toString().trim() : null;
        final phoneVal = (phoneColIdx != -1 && row.length > phoneColIdx) ? row[phoneColIdx]?.value?.toString().trim() : null;
        final segmentVal = (segmentColIdx != -1 && row.length > segmentColIdx) ? row[segmentColIdx]?.value?.toString().trim() : null;
        final typeVal = (typeColIdx != -1 && row.length > typeColIdx) ? row[typeColIdx]?.value?.toString().trim() : null;

        if (!rowHasErrors && nameVal != null && latNum != null && lngNum != null) {
          parsedData.add({
            'name': nameVal,
            'latitude': latNum,
            'longitude': lngNum,
            'code': codeVal != null && codeVal.isNotEmpty ? codeVal : null,
            'contactPerson': contactVal != null && contactVal.isNotEmpty ? contactVal : null,
            'phone': phoneVal != null && phoneVal.isNotEmpty ? phoneVal : null,
            'segmentation': segmentVal != null && segmentVal.isNotEmpty ? segmentVal : null,
            'type': typeVal != null && typeVal.isNotEmpty ? typeVal : null,
          });
        }
      }

      return ExcelParseResult(
        isValid: errors.isEmpty,
        errors: errors,
        data: parsedData,
      );
    } catch (e) {
      return ExcelParseResult(
        isValid: false,
        errors: ['Failed to read Excel file format: ${e.toString()}'],
        data: [],
      );
    }
  }

  /**
   * Generates clustered outlets Excel file bytes
   */
  List<int>? exportClusteredExcel(List<Outlet> outlets) {
    try {
      final excel = Excel.createExcel();
      final sheetName = excel.sheets.keys.first;
      final sheet = excel[sheetName];

      // Add Headers
      sheet.appendRow([
        TextCellValue('Cluster Number'),
        TextCellValue('Outlet Name'),
        TextCellValue('Latitude'),
        TextCellValue('Longitude'),
        TextCellValue('Distance to Center (m)'),
        TextCellValue('Code'),
        TextCellValue('Contact Person'),
        TextCellValue('Phone'),
        TextCellValue('Segmentation'),
        TextCellValue('Type'),
        TextCellValue('Street'),
        TextCellValue('District'),
        TextCellValue('City'),
        TextCellValue('State'),
        TextCellValue('Country'),
      ]);

      // Sort outlets by cluster then distance
      final sorted = List<Outlet>.from(outlets)
        ..sort((a, b) {
          if (a.clusterNumber != b.clusterNumber) {
            return (a.clusterNumber ?? 0).compareTo(b.clusterNumber ?? 0);
          }
          return (a.distanceFromCentroid ?? 0.0).compareTo(b.distanceFromCentroid ?? 0.0);
        });

      for (final o in sorted) {
        sheet.appendRow([
          TextCellValue(o.clusterNumber != null ? 'Cluster ${o.clusterNumber}' : 'Unassigned'),
          TextCellValue(o.name),
          DoubleCellValue(o.latitude),
          DoubleCellValue(o.longitude),
          DoubleCellValue(o.distanceFromCentroid ?? 0.0),
          TextCellValue(o.code ?? ''),
          TextCellValue(o.contactPerson ?? ''),
          TextCellValue(o.phone ?? ''),
          TextCellValue(o.segmentation ?? ''),
          TextCellValue(o.type ?? ''),
          TextCellValue(o.street ?? ''),
          TextCellValue(o.district ?? ''),
          TextCellValue(o.city ?? ''),
          TextCellValue(o.state ?? ''),
          TextCellValue(o.country ?? ''),
        ]);
      }

      return excel.encode();
    } catch (e) {
      print('Excel export error: $e');
      return null;
    }
  }

  /**
   * Generates a blank sample Excel template with expected headers and a placeholder row
   */
  List<int>? generateTemplateExcel() {
    try {
      final excel = Excel.createExcel();
      final sheetName = excel.sheets.keys.first;
      final sheet = excel[sheetName];

      // Add Headers
      sheet.appendRow([
        TextCellValue('Outlet Name'),
        TextCellValue('Latitude'),
        TextCellValue('Longitude'),
        TextCellValue('Outlet Code'),
        TextCellValue('Outlet Contact Person'),
        TextCellValue('Outlet Phone Number'),
        TextCellValue('Outlet Segmentation'),
        TextCellValue('Outlet Type'),
      ]);

      // Add Sample Row
      sheet.appendRow([
        TextCellValue('Eiffel Tower Cafe (Sample)'),
        DoubleCellValue(48.85837),
        DoubleCellValue(2.294481),
        TextCellValue('ETC-001'),
        TextCellValue('Jean Dupont'),
        TextCellValue('+33 1 44 11 23 23'),
        TextCellValue('Premium'),
        TextCellValue('Cafe/Restaurant'),
      ]);

      return excel.encode();
    } catch (e) {
      print('Template generation error: $e');
      return null;
    }
  }

  /**
   * Generates a raw CSV string containing all cluster outlets and fields
   */
  String exportClusteredCsv(List<Outlet> outlets) {
    final buffer = StringBuffer();
    // Headers
    buffer.writeln('Cluster Number,Outlet ID,Outlet Name,Latitude,Longitude,Outlet Code,Outlet Contact Person,Outlet Phone Number,Outlet Segmentation,Outlet Type,Distance From Centroid (m),Street,District,City,State,Country');
    
    for (final o in outlets) {
      final cluster = o.clusterNumber != null ? o.clusterNumber.toString() : 'Isolated';
      final id = o.id;
      final name = '"${o.name.replaceAll('"', '""')}"';
      final lat = o.latitude;
      final lng = o.longitude;
      final code = '"${(o.code ?? '').replaceAll('"', '""')}"';
      final contact = '"${(o.contactPerson ?? '').replaceAll('"', '""')}"';
      final phone = '"${(o.phone ?? '').replaceAll('"', '""')}"';
      final seg = '"${(o.segmentation ?? '').replaceAll('"', '""')}"';
      final type = '"${(o.type ?? '').replaceAll('"', '""')}"';
      final dist = o.distanceFromCentroid ?? '';
      final street = '"${(o.street ?? '').replaceAll('"', '""')}"';
      final district = '"${(o.district ?? '').replaceAll('"', '""')}"';
      final city = '"${(o.city ?? '').replaceAll('"', '""')}"';
      final state = '"${(o.state ?? '').replaceAll('"', '""')}"';
      final country = '"${(o.country ?? '').replaceAll('"', '""')}"';

      buffer.writeln('$cluster,$id,$name,$lat,$lng,$code,$contact,$phone,$seg,$type,$dist,$street,$district,$city,$state,$country');
    }

    return buffer.toString();
  }
}
