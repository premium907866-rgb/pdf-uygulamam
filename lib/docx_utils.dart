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

}
