import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Harici paket kullanmadan basit ZIP okuma/yazma ve DOCX uretme/okuma.
class DocxUtils {
  // ---------- CRC32 ----------
  static final List<int> _crcTable = _makeCrcTable();

  static List<int> _makeCrcTable() {
    final table = List<int>.filled(256, 0);
    for (int n = 0; n < 256; n++) {
      int c = n;
      for (int k = 0; k < 8; k++) {
        if ((c & 1) != 0) {
          c = 0xEDB88320 ^ (c >> 1);
        } else {
          c = c >> 1;
        }
      }
      table[n] = c;
    }
    return table;
  }

  static int crc32(List<int> data) {
    int c = 0xFFFFFFFF;
    for (final b in data) {
      c = _crcTable[(c ^ b) & 0xFF] ^ (c >> 8);
    }
    return (c ^ 0xFFFFFFFF) & 0xFFFFFFFF;
  }

  static void _u16(BytesBuilder b, int v) {
    b.addByte(v & 0xFF);
    b.addByte((v >> 8) & 0xFF);
  }

  static void _u32(BytesBuilder b, int v) {
    b.addByte(v & 0xFF);
    b.addByte((v >> 8) & 0xFF);
    b.addByte((v >> 16) & 0xFF);
    b.addByte((v >> 24) & 0xFF);
  }

  // ---------- ZIP yazma (sikistirmasiz) ----------
  static Uint8List writeZip(Map<String, Uint8List> files) {
    const dosTime = 0;
    const dosDate = (46 << 9) | (1 << 5) | 1; // 2026-01-01
    final out = BytesBuilder();
    final central = BytesBuilder();
    int count = 0;

    files.forEach((name, data) {
      final nameBytes = utf8.encode(name);
      final crc = crc32(data);
      final offset = out.length;

      // Local file header
      _u32(out, 0x04034B50);
      _u16(out, 20);
      _u16(out, 0x0800);
      _u16(out, 0);
      _u16(out, dosTime);
      _u16(out, dosDate);
      _u32(out, crc);
      _u32(out, data.length);
      _u32(out, data.length);
      _u16(out, nameBytes.length);
      _u16(out, 0);
      out.add(nameBytes);
      out.add(data);

      // Central directory header
      _u32(central, 0x02014B50);
      _u16(central, 20);
      _u16(central, 20);
      _u16(central, 0x0800);
      _u16(central, 0);
      _u16(central, dosTime);
      _u16(central, dosDate);
      _u32(central, crc);
      _u32(central, data.length);
      _u32(central, data.length);
      _u16(central, nameBytes.length);
      _u16(central, 0);
      _u16(central, 0);
      _u16(central, 0);
      _u16(central, 0);
      _u32(central, 0);
      _u32(central, offset);
      central.add(nameBytes);
      count++;
    });

    final cdOffset = out.length;
    final cdBytes = central.toBytes();
    out.add(cdBytes);

    // End of central directory
    _u32(out, 0x06054B50);
    _u16(out, 0);
    _u16(out, 0);
    _u16(out, count);
    _u16(out, count);
    _u32(out, cdBytes.length);
    _u32(out, cdOffset);
    _u16(out, 0);

    return out.toBytes();
  }

  // ---------- ZIP okuma ----------
  static Map<String, Uint8List> readZip(Uint8List data) {
    final bd = ByteData.sublistView(data);
    int eocd = -1;
    final minPos = data.length - 22 - 65535;
    for (int i = data.length - 22; i >= 0 && i >= minPos; i--) {
      if (bd.getUint32(i, Endian.little) == 0x06054B50) {
        eocd = i;
        break;
      }
    }
    if (eocd < 0) {
      throw const FormatException('Gecerli bir ZIP/DOCX dosyasi degil.');
    }

    final count = bd.getUint16(eocd + 10, Endian.little);
    int p = bd.getUint32(eocd + 16, Endian.little);
    final result = <String, Uint8List>{};

    for (int i = 0; i < count; i++) {
      if (p + 46 > data.length ||
          bd.getUint32(p, Endian.little) != 0x02014B50) {
        break;
      }
      final method = bd.getUint16(p + 10, Endian.little);
      final compSize = bd.getUint32(p + 20, Endian.little);
      final nameLen = bd.getUint16(p + 28, Endian.little);
      final extraLen = bd.getUint16(p + 30, Endian.little);
      final commentLen = bd.getUint16(p + 32, Endian.little);
      final localOff = bd.getUint32(p + 42, Endian.little);
      final name = utf8.decode(
        data.sublist(p + 46, p + 46 + nameLen),
        allowMalformed: true,
      );

      final lNameLen = bd.getUint16(localOff + 26, Endian.little);
      final lExtraLen = bd.getUint16(localOff + 28, Endian.little);
      final start = localOff + 30 + lNameLen + lExtraLen;
      final comp = data.sublist(start, start + compSize);

      if (method == 0) {
        result[name] = Uint8List.fromList(comp);
      } else if (method == 8) {
        result[name] = Uint8List.fromList(ZLibCodec(raw: true).decode(comp));
      }

      p += 46 + nameLen + extraLen + commentLen;
    }
    return result;
  }

  // ---------- DOCX -> metin ----------
  static String docxToText(Uint8List docxBytes) {
    final files = readZip(docxBytes);
    final docXml = files['word/document.xml'];
    if (docXml == null) {
      throw const FormatException('Word icerigi (document.xml) bulunamadi.');
    }
    var xml = utf8.decode(docXml, allowMalformed: true);

    xml = xml
        .replaceAll(RegExp(r'<w:tab\s*/>'), '\t')
        .replaceAll(RegExp(r'<w:br\s*/>'), '\n')
        .replaceAll(RegExp(r'<w:cr\s*/>'), '\n')
        .replaceAll('</w:p>', '\n');

    xml = xml.replaceAll(RegExp(r'<[^>]+>'), '');

    xml = xml
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&apos;', "'")
        .replaceAll('&amp;', '&');

    return xml.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
  }

  // ---------- metin -> DOCX ----------
  static String _xmlEscape(String s) {
    final cleaned = s.replaceAll(
      RegExp(r'[\u0000-\u0008\u000B\u000C\u000E-\u001F]'),
      '',
    );
    return cleaned
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;');
  }

  static Uint8List textToDocx(String text) {
    final lines = text.replaceAll('\r\n', '\n').split('\n');
    final paras = StringBuffer();
    for (final line in lines) {
      if (line.trim().isEmpty) {
        paras.write('<w:p/>');
      } else {
        paras.write(
          '<w:p><w:r><w:t xml:space="preserve">${_xmlEscape(line)}</w:t></w:r></w:p>',
        );
      }
    }

    const header = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>';
    final contentTypes = '$header'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
        '</Types>';
    final rels = '$header'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>'
        '</Relationships>';
    final document = '$header'
        '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
        '<w:body>$paras'
        '<w:sectPr><w:pgSz w:w="11906" w:h="16838"/>'
        '<w:pgMar w:top="1134" w:right="1134" w:bottom="1134" w:left="1134" w:header="709" w:footer="709" w:gutter="0"/>'
        '</w:sectPr></w:body></w:document>';

    return writeZip({
      '[Content_Types].xml': Uint8List.fromList(utf8.encode(contentTypes)),
      '_rels/.rels': Uint8List.fromList(utf8.encode(rels)),
      'word/document.xml': Uint8List.fromList(utf8.encode(document)),
    });
  }
}
