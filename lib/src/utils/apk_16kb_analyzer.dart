import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

enum SixteenKbStatus { pass, fail, unknown }

class SixteenKbReport {
  const SixteenKbReport(this.status, this.details);

  final SixteenKbStatus status;
  final List<String> details;
}

/// Inspects release APK and AAB artifacts statically for Android 16 KB page-size
/// compatibility (ZIP alignment for uncompressed APK native libraries and ELF
/// `PT_LOAD` segment alignment).
class Apk16KbAnalyzer {
  const Apk16KbAnalyzer();

  SixteenKbReport analyze(File artifactFile) {
    RandomAccessFile? raf;
    try {
      final isAab = artifactFile.path.toLowerCase().endsWith('.aab');
      raf = artifactFile.openSync(mode: FileMode.read);
      final fileLength = raf.lengthSync();
      final entries = _readZipEntries(raf, fileLength);
      final soPattern = RegExp(r'^([^/]+/)?lib/.*\.so$');
      final nativeEntries =
          entries
              .where(
                (entry) => isAab
                    ? soPattern.hasMatch(entry.fileName)
                    : (entry.fileName.startsWith('lib/') &&
                          entry.fileName.endsWith('.so')),
              )
              .toList()
            ..sort((a, b) => a.fileName.compareTo(b.fileName));

      if (nativeEntries.isEmpty) {
        return SixteenKbReport(SixteenKbStatus.unknown, [
          'No native .so libraries were found in the ${isAab ? 'AAB' : 'APK'}.',
        ]);
      }

      final details = <String>[
        isAab
            ? 'Static 16 KB AAB checks inspect ELF PT_LOAD segment alignment (APK ZIP alignment is applied by Play/bundletool).'
            : 'Static 16 KB APK checks inspect APK entry alignment and ELF PT_LOAD alignment.',
      ];
      var hasFailure = false;
      var hasUnknown = false;

      for (final entry in nativeEntries) {
        final issues = <String>[];
        if (!isAab) {
          if (entry.dataOffset % 16384 != 0) {
            issues.add(
              'APK entry data offset ${entry.dataOffset} is not 16 KB aligned',
            );
          }

          if (entry.compressionMethod != 0) {
            issues.add(
              'APK entry uses ZIP compression method ${entry.compressionMethod}; expected stored/uncompressed for mmap-friendly loading',
            );
          }
        }

        List<int> libraryBytes;
        try {
          libraryBytes = _extractZipEntry(raf, entry);
        } catch (error) {
          hasUnknown = true;
          details.add(
            'UNKNOWN ${entry.fileName}: could not read library bytes ($error)',
          );
          continue;
        }

        final elfResult = _analyzeElf16Kb(
          libraryBytes,
          is32BitAbi: _is32BitAbiPath(entry.fileName),
        );
        if (elfResult.error != null) {
          hasUnknown = true;
          details.add('UNKNOWN ${entry.fileName}: ${elfResult.error}');
          continue;
        }

        issues.addAll(elfResult.issues);
        if (issues.isEmpty) {
          if (elfResult.notes.isNotEmpty) {
            details.add(
              'NOTE ${entry.fileName}: ${elfResult.notes.join('; ')}',
            );
          } else {
            details.add('PASS ${entry.fileName}');
          }
        } else {
          hasFailure = true;
          details.add('FAIL ${entry.fileName}: ${issues.join('; ')}');
        }
      }

      if (hasFailure) {
        return SixteenKbReport(SixteenKbStatus.fail, details);
      }
      if (hasUnknown) {
        return SixteenKbReport(SixteenKbStatus.unknown, details);
      }
      return SixteenKbReport(SixteenKbStatus.pass, details);
    } catch (error) {
      return SixteenKbReport(SixteenKbStatus.unknown, [
        'Could not inspect artifact for 16 KB compatibility: $error',
      ]);
    } finally {
      raf?.closeSync();
    }
  }

  List<_ZipEntry> _readZipEntries(RandomAccessFile raf, int fileLength) {
    final tailStart = fileLength > (0x10000 + 22)
        ? fileLength - (0x10000 + 22)
        : 0;
    raf.setPositionSync(tailStart);
    final tailBytes = raf.readSync(fileLength - tailStart);
    final eocdRel = _findEndOfCentralDirectory(tailBytes);
    if (eocdRel < 0) {
      throw const FormatException('ZIP end of central directory not found');
    }

    final tailData = ByteData.sublistView(tailBytes);
    var totalEntries = tailData.getUint16(eocdRel + 10, Endian.little);
    var centralDirectoryOffset = tailData.getUint32(
      eocdRel + 16,
      Endian.little,
    );
    var centralDirectorySize = tailData.getUint32(eocdRel + 12, Endian.little);

    if (totalEntries == 0xFFFF ||
        centralDirectoryOffset == 0xFFFFFFFF ||
        centralDirectorySize == 0xFFFFFFFF) {
      final locatorPos = (tailStart + eocdRel) - 20;
      if (locatorPos >= 0) {
        raf.setPositionSync(locatorPos);
        final locBytes = raf.readSync(20);
        final locData = ByteData.sublistView(locBytes);
        if (locBytes.length == 20 &&
            locData.getUint32(0, Endian.little) == 0x07064b50) {
          final eocd64Offset = locData.getUint64(8, Endian.little);
          raf.setPositionSync(eocd64Offset);
          final eocd64Bytes = raf.readSync(56);
          final eocd64Data = ByteData.sublistView(eocd64Bytes);
          if (eocd64Bytes.length == 56 &&
              eocd64Data.getUint32(0, Endian.little) == 0x06064b50) {
            totalEntries = eocd64Data.getUint64(32, Endian.little);
            centralDirectorySize = eocd64Data.getUint64(40, Endian.little);
            centralDirectoryOffset = eocd64Data.getUint64(48, Endian.little);
          }
        }
      }
    }

    if (centralDirectoryOffset + centralDirectorySize > fileLength) {
      throw const FormatException('ZIP central directory exceeds file bounds');
    }
    raf.setPositionSync(centralDirectoryOffset);
    final cdBytes = raf.readSync(centralDirectorySize);
    final data = ByteData.sublistView(cdBytes);

    final entries = <_ZipEntry>[];
    var offset = 0;
    for (var i = 0; i < totalEntries; i++) {
      if (offset + 46 > cdBytes.length) {
        throw const FormatException('Truncated ZIP central directory entry');
      }
      final signature = data.getUint32(offset, Endian.little);
      if (signature != 0x02014b50) {
        throw FormatException(
          'Invalid ZIP central directory signature at CD offset $offset',
        );
      }

      final compressionMethod = data.getUint16(offset + 10, Endian.little);
      var compressedSize = data.getUint32(offset + 20, Endian.little);
      var uncompressedSize = data.getUint32(offset + 24, Endian.little);
      final fileNameLength = data.getUint16(offset + 28, Endian.little);
      final extraFieldLength = data.getUint16(offset + 30, Endian.little);
      final fileCommentLength = data.getUint16(offset + 32, Endian.little);
      var localHeaderOffset = data.getUint32(offset + 42, Endian.little);

      final nameStart = offset + 46;
      final extraStart = nameStart + fileNameLength;
      if (extraStart + extraFieldLength + fileCommentLength > cdBytes.length) {
        throw const FormatException(
          'ZIP central directory entry out of bounds',
        );
      }
      final fileName = utf8.decode(
        cdBytes.sublist(nameStart, extraStart),
        allowMalformed: true,
      );

      if (uncompressedSize == 0xFFFFFFFF ||
          compressedSize == 0xFFFFFFFF ||
          localHeaderOffset == 0xFFFFFFFF) {
        var extraOffset = extraStart;
        final extraEnd = extraStart + extraFieldLength;
        while (extraOffset + 4 <= extraEnd) {
          final headerId = data.getUint16(extraOffset, Endian.little);
          final chunkSize = data.getUint16(extraOffset + 2, Endian.little);
          if (headerId == 0x0001 && extraOffset + 4 + chunkSize <= extraEnd) {
            var pos = extraOffset + 4;
            if (uncompressedSize == 0xFFFFFFFF && pos + 8 <= extraEnd) {
              uncompressedSize = data.getUint64(pos, Endian.little);
              pos += 8;
            }
            if (compressedSize == 0xFFFFFFFF && pos + 8 <= extraEnd) {
              compressedSize = data.getUint64(pos, Endian.little);
              pos += 8;
            }
            if (localHeaderOffset == 0xFFFFFFFF && pos + 8 <= extraEnd) {
              localHeaderOffset = data.getUint64(pos, Endian.little);
            }
            break;
          }
          extraOffset += 4 + chunkSize;
        }
      }

      final dataOffset = _zipEntryDataOffset(raf, localHeaderOffset);

      entries.add(
        _ZipEntry(
          fileName: fileName,
          compressionMethod: compressionMethod,
          compressedSize: compressedSize,
          uncompressedSize: uncompressedSize,
          localHeaderOffset: localHeaderOffset,
          dataOffset: dataOffset,
        ),
      );

      offset += 46 + fileNameLength + extraFieldLength + fileCommentLength;
    }

    return entries;
  }

  int _findEndOfCentralDirectory(List<int> bytes) {
    final minOffset = bytes.length >= 22 ? bytes.length - 22 : 0;
    for (var offset = minOffset; offset >= 0; offset--) {
      if (bytes[offset] == 0x50 &&
          bytes[offset + 1] == 0x4b &&
          bytes[offset + 2] == 0x05 &&
          bytes[offset + 3] == 0x06) {
        return offset;
      }
    }
    return -1;
  }

  int _zipEntryDataOffset(RandomAccessFile raf, int localHeaderOffset) {
    raf.setPositionSync(localHeaderOffset);
    final header = raf.readSync(30);
    if (header.length < 30) {
      throw const FormatException('Truncated ZIP local file header');
    }
    final data = ByteData.sublistView(header);
    final signature = data.getUint32(0, Endian.little);
    if (signature != 0x04034b50) {
      throw FormatException(
        'Invalid ZIP local header signature at offset $localHeaderOffset',
      );
    }
    final fileNameLength = data.getUint16(26, Endian.little);
    final extraFieldLength = data.getUint16(28, Endian.little);
    return localHeaderOffset + 30 + fileNameLength + extraFieldLength;
  }

  List<int> _extractZipEntry(RandomAccessFile raf, _ZipEntry entry) {
    raf.setPositionSync(entry.dataOffset);
    final compressedBytes = raf.readSync(entry.compressedSize);
    if (compressedBytes.length != entry.compressedSize) {
      throw FormatException('Truncated ZIP data for ${entry.fileName}');
    }

    switch (entry.compressionMethod) {
      case 0:
        return compressedBytes;
      case 8:
        final decoded = ZLibDecoder(raw: true).convert(compressedBytes);
        if (decoded.length != entry.uncompressedSize) {
          throw FormatException(
            'Unexpected uncompressed size for ${entry.fileName}: '
            'expected ${entry.uncompressedSize}, got ${decoded.length}',
          );
        }
        return decoded;
      default:
        throw UnsupportedError(
          'Unsupported ZIP compression method ${entry.compressionMethod}',
        );
    }
  }

  static bool _is32BitAbiPath(String entryName) {
    return entryName.contains('/armeabi-v7a/') ||
        entryName.startsWith('lib/armeabi-v7a/') ||
        entryName.contains('/x86/') ||
        entryName.startsWith('lib/x86/');
  }

  _ElfCheckResult _analyzeElf16Kb(List<int> bytes, {required bool is32BitAbi}) {
    if (bytes.length < 16 ||
        bytes[0] != 0x7f ||
        bytes[1] != 0x45 ||
        bytes[2] != 0x4c ||
        bytes[3] != 0x46) {
      return const _ElfCheckResult(error: 'file is not a valid ELF library');
    }

    final elfClass = bytes[4];
    final elfData = bytes[5];
    final endian = switch (elfData) {
      1 => Endian.little,
      2 => Endian.big,
      _ => null,
    };
    if (endian == null) {
      return const _ElfCheckResult(error: 'ELF endianness is unsupported');
    }

    final byteList = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
    final data = ByteData.sublistView(byteList);
    final issues = <String>[];
    final notes = <String>[];

    late final int phoff;
    late final int phentsize;
    late final int phnum;

    if (elfClass == 1) {
      if (bytes.length < 52) {
        return const _ElfCheckResult(error: 'ELF32 header is truncated');
      }
      phoff = data.getUint32(28, endian);
      phentsize = data.getUint16(42, endian);
      phnum = data.getUint16(44, endian);
    } else if (elfClass == 2) {
      if (bytes.length < 64) {
        return const _ElfCheckResult(error: 'ELF64 header is truncated');
      }
      final phoff64 = data.getUint64(32, endian);
      if (phoff64 > bytes.length) {
        return const _ElfCheckResult(
          error: 'ELF64 program header offset is invalid',
        );
      }
      phoff = phoff64.toInt();
      phentsize = data.getUint16(54, endian);
      phnum = data.getUint16(56, endian);
    } else {
      return _ElfCheckResult(error: 'unsupported ELF class $elfClass');
    }

    if (phnum == 0) {
      return const _ElfCheckResult(error: 'ELF file has no program headers');
    }

    for (var i = 0; i < phnum; i++) {
      final entryOffset = phoff + (i * phentsize);
      if (entryOffset + phentsize > bytes.length) {
        return _ElfCheckResult(
          error: 'program header $i extends beyond the ELF file',
        );
      }

      late final int type;
      late final int offset;
      late final int vaddr;
      late final int align;

      if (elfClass == 1) {
        type = data.getUint32(entryOffset, endian);
        offset = data.getUint32(entryOffset + 4, endian);
        vaddr = data.getUint32(entryOffset + 8, endian);
        align = data.getUint32(entryOffset + 28, endian);
      } else {
        type = data.getUint32(entryOffset, endian);
        final offset64 = data.getUint64(entryOffset + 8, endian);
        final vaddr64 = data.getUint64(entryOffset + 16, endian);
        final align64 = data.getUint64(entryOffset + 48, endian);
        if (offset64 > bytes.length || vaddr64 > 0x7fffffffffffffff) {
          return _ElfCheckResult(
            error:
                'program header $i contains values that are too large to inspect',
          );
        }
        offset = offset64.toInt();
        vaddr = vaddr64.toInt();
        align = align64 > 0x7fffffffffffffff ? 0 : align64.toInt();
      }

      if (type != 1) continue;

      if (elfClass == 1 || is32BitAbi) {
        if (align < 16384) {
          notes.add(
            '32-bit ELF PT_LOAD[$i] has p_align=$align (16 KB enforcement targets 64-bit ABIs arm64-v8a/x86_64)',
          );
        }
        continue;
      }

      if (align < 16384) {
        issues.add('PT_LOAD[$i] has p_align=$align, expected at least 16384');
      }
      if (align > 0 && (offset % 16384) != (vaddr % 16384)) {
        issues.add(
          'PT_LOAD[$i] has mismatched p_offset/p_vaddr modulo 16384 (${offset % 16384} vs ${vaddr % 16384})',
        );
      }
    }

    return _ElfCheckResult(issues: issues, notes: notes);
  }
}

class _ZipEntry {
  const _ZipEntry({
    required this.fileName,
    required this.compressionMethod,
    required this.compressedSize,
    required this.uncompressedSize,
    required this.localHeaderOffset,
    required this.dataOffset,
  });

  final String fileName;
  final int compressionMethod;
  final int compressedSize;
  final int uncompressedSize;
  final int localHeaderOffset;
  final int dataOffset;
}

class _ElfCheckResult {
  const _ElfCheckResult({
    this.issues = const [],
    this.notes = const [],
    this.error,
  });

  final List<String> issues;
  final List<String> notes;
  final String? error;
}
