import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Minimal pure-Dart OOXML `.docx` ZIP package builder with XML escaping.
///
/// Generates standard compressed Office Open XML `.docx` packages readable by
/// Microsoft Word, LibreOffice Writer, and Google Docs with zero external
/// package dependencies.
class DocxBuilder {
  const DocxBuilder._();

  /// Escapes plain text for safe inclusion in XML element content and attributes.
  static String xmlEscape(String input) {
    return input
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }

  /// Packages WordprocessingML `word/document.xml` content into a valid
  /// OOXML `.docx` ZIP archive.
  static Uint8List buildDocxBytes(String documentXml) {
    final entries = <String, List<int>>{
      '[Content_Types].xml': utf8.encode(_contentTypesXml),
      '_rels/.rels': utf8.encode(_rootRelsXml),
      'word/document.xml': utf8.encode(documentXml),
    };
    return _buildZip(entries);
  }

  static const String _contentTypesXml =
      '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
  <Default Extension="xml" ContentType="application/xml"/>
  <Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
</Types>''';

  static const String _rootRelsXml =
      '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>
</Relationships>''';

  static Uint8List _buildZip(Map<String, List<int>> files) {
    final output = BytesBuilder(copy: false);
    final centralDirectory = BytesBuilder(copy: false);
    final deflate = ZLibCodec(raw: true);
    var entryCount = 0;

    for (final entry in files.entries) {
      final nameBytes = utf8.encode(entry.key);
      final rawBytes = entry.value;
      final compressedBytes = deflate.encode(rawBytes);
      final crc = _crc32(rawBytes);
      final localHeaderOffset = output.length;

      // Local File Header (30 bytes + filename)
      final local = ByteData(30);
      local.setUint32(0, 0x04034b50, Endian.little);
      local.setUint16(4, 20, Endian.little); // version needed: 2.0
      local.setUint16(6, 0x0800, Endian.little); // UTF-8 filename flag
      local.setUint16(8, 8, Endian.little); // compression method: deflate
      local.setUint16(10, 0, Endian.little); // mod time
      local.setUint16(12, 0x5421, Endian.little); // mod date
      local.setUint32(14, crc, Endian.little);
      local.setUint32(18, compressedBytes.length, Endian.little);
      local.setUint32(22, rawBytes.length, Endian.little);
      local.setUint16(26, nameBytes.length, Endian.little);
      local.setUint16(28, 0, Endian.little); // extra length
      output.add(local.buffer.asUint8List());
      output.add(nameBytes);
      output.add(compressedBytes);

      // Central Directory Header (46 bytes + filename)
      final central = ByteData(46);
      central.setUint32(0, 0x02014b50, Endian.little);
      central.setUint16(4, 20, Endian.little); // version made by
      central.setUint16(6, 20, Endian.little); // version needed
      central.setUint16(8, 0x0800, Endian.little); // UTF-8 flag
      central.setUint16(10, 8, Endian.little); // deflate
      central.setUint16(12, 0, Endian.little);
      central.setUint16(14, 0x5421, Endian.little);
      central.setUint32(16, crc, Endian.little);
      central.setUint32(20, compressedBytes.length, Endian.little);
      central.setUint32(24, rawBytes.length, Endian.little);
      central.setUint16(28, nameBytes.length, Endian.little);
      central.setUint16(30, 0, Endian.little); // extra length
      central.setUint16(32, 0, Endian.little); // comment length
      central.setUint16(34, 0, Endian.little); // disk number start
      central.setUint16(36, 0, Endian.little); // internal file attributes
      central.setUint32(38, 0, Endian.little); // external file attributes
      central.setUint32(42, localHeaderOffset, Endian.little);
      centralDirectory.add(central.buffer.asUint8List());
      centralDirectory.add(nameBytes);

      entryCount++;
    }

    final centralOffset = output.length;
    final centralBytes = centralDirectory.toBytes();
    output.add(centralBytes);

    // End of Central Directory Record (22 bytes)
    final eocd = ByteData(22);
    eocd.setUint32(0, 0x06054b50, Endian.little);
    eocd.setUint16(4, 0, Endian.little);
    eocd.setUint16(6, 0, Endian.little);
    eocd.setUint16(8, entryCount, Endian.little);
    eocd.setUint16(10, entryCount, Endian.little);
    eocd.setUint32(12, centralBytes.length, Endian.little);
    eocd.setUint32(16, centralOffset, Endian.little);
    eocd.setUint16(20, 0, Endian.little);
    output.add(eocd.buffer.asUint8List());

    return output.toBytes();
  }

  static int _crc32(List<int> bytes) {
    var crc = 0xffffffff;
    for (final byte in bytes) {
      crc ^= byte & 0xff;
      for (var i = 0; i < 8; i++) {
        final lsb = crc & 1;
        crc = (crc >>> 1) ^ (lsb != 0 ? 0xedb88320 : 0);
      }
    }
    return (~crc) & 0xffffffff;
  }
}
