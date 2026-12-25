import 'package:flutter_test/flutter_test.dart';
import 'package:mm_shop/services/bluetooth_printer_service.dart';

class FakeTransport implements BtTransport {
  final List<String> calls = [];
  final List<List<int>> writes = [];

  /// Results consumed in order; last value repeats.
  List<bool> connectResults = [true];
  List<bool> writeResults = [true];
  int _connects = 0;
  int _writes = 0;

  @override
  Future<bool> connect(String mac) async {
    calls.add('connect:$mac');
    final i = _connects < connectResults.length
        ? _connects
        : connectResults.length - 1;
    _connects++;
    return connectResults[i];
  }

  @override
  Future<bool> write(List<int> bytes) async {
    calls.add('write:${bytes.length}');
    writes.add(bytes);
    final i = _writes < writeResults.length ? _writes : writeResults.length - 1;
    _writes++;
    return writeResults[i];
  }

  @override
  Future<bool> disconnect() async {
    calls.add('disconnect');
    return true;
  }
}

BtPrinterCore core(FakeTransport t) =>
    BtPrinterCore(t, delay: (_) async {}, chunkSize: 256);

void main() {
  group('BtPrinterCore', () {
    test('print disconnects first, connects fresh, chunks at 256', () async {
      final t = FakeTransport();
      final c = core(t);
      await c.printBytes('AA:BB', List.filled(600, 7));
      expect(t.calls.first, 'disconnect');
      expect(t.calls[1], 'connect:AA:BB');
      expect(t.writes.map((w) => w.length), [256, 256, 88]);
      expect(c.isConnected, isTrue);
      expect(c.connectedMac, 'AA:BB');
      expect(c.lastError, isNull);
    });

    test('second print also reconnects fresh (no stale socket)', () async {
      final t = FakeTransport();
      final c = core(t);
      await c.printBytes('AA:BB', [1, 2, 3]);
      await c.printBytes('AA:BB', [4, 5]);
      expect(t.calls.where((x) => x == 'disconnect').length, 2);
      expect(t.calls.where((x) => x.startsWith('connect')).length, 2);
    });

    test('connect refused once then succeeds on retry', () async {
      final t = FakeTransport()..connectResults = [false, true];
      final c = core(t);
      await c.printBytes('AA:BB', [1]);
      expect(c.isConnected, isTrue);
      expect(t.writes.length, 1);
    });

    test('connect refused twice throws stage=connect', () async {
      final t = FakeTransport()..connectResults = [false, false];
      final c = core(t);
      await expectLater(
        c.printBytes('AA:BB', [1]),
        throwsA(
          isA<BtPrintException>().having((e) => e.stage, 'stage', 'connect'),
        ),
      );
      expect(c.isConnected, isFalse);
      expect(c.lastError, contains('connect returned false'));
    });

    test('write failure reconnects and rewrites whole payload once', () async {
      final t = FakeTransport()..writeResults = [true, false, true, true, true];
      final c = core(t);
      await c.printBytes('AA:BB', List.filled(600, 9));
      // 2 chunks, fail, fresh connect, all 3 chunks again.
      expect(t.calls.where((x) => x.startsWith('connect')).length, 2);
      expect(t.writes.map((w) => w.length), [256, 256, 256, 256, 88]);
      expect(c.lastError, isNull);
    });

    test('write failure twice throws stage=write with byte offset', () async {
      final t = FakeTransport()..writeResults = [false];
      final c = core(t);
      await expectLater(
        c.printBytes('AA:BB', List.filled(600, 9)),
        throwsA(
          isA<BtPrintException>()
              .having((e) => e.stage, 'stage', 'write')
              .having((e) => e.detail, 'detail', contains('byte 0')),
        ),
      );
      expect(c.lastError, contains('write returned false'));
    });
  });

  group('paired device sorting/filter', () {
    test('MP211 is a likely printer; watch/earbuds/mouse are not', () {
      expect(isLikelyPrinterName('MP211'), isTrue);
      expect(isLikelyPrinterName('RPP02N'), isTrue);
      expect(isLikelyPrinterName('POS-58'), isTrue);
      expect(isLikelyPrinterName('Tecno Watch 3 Active'), isFalse);
      expect(isLikelyPrinterName('AirPods'), isFalse);
      expect(isLikelyPrinterName('BT5.2 Mouse'), isFalse);
      expect(isLikelyPrinterName('AlloyBuds M6'), isFalse);
    });

    test('printers sort first', () {
      final sorted = sortBtDevices(const [
        BtDevice('AirPods', '1'),
        BtDevice('MP211', '2'),
        BtDevice('BW99', '3'),
      ]);
      expect(sorted.first.name, 'MP211');
    });
  });
}
