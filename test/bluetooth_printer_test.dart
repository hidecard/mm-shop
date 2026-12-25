import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mm_shop/services/bluetooth_printer_service.dart';

class FakeTransport implements BtTransport {
  final List<String> calls = [];
  final List<List<int>> writes = [];

  /// Results consumed in order; last value repeats.
  List<bool> connectResults = [true];
  List<bool> writeResults = [true];
  String connectDetail = '';
  String writeDetail = '';
  int writeBytesWritten = 0;
  int _connects = 0;
  int _writes = 0;

  @override
  Future<BtOpResult> connect(String mac) async {
    calls.add('connect:$mac');
    final i = _connects < connectResults.length
        ? _connects
        : connectResults.length - 1;
    _connects++;
    return BtOpResult(connectResults[i], detail: connectDetail);
  }

  @override
  Future<BtOpResult> write(List<int> bytes) async {
    calls.add('write:${bytes.length}');
    writes.add(bytes);
    final i = _writes < writeResults.length ? _writes : writeResults.length - 1;
    _writes++;
    return BtOpResult(
      writeResults[i],
      detail: writeDetail,
      bytesWritten: writeResults[i] ? bytes.length : writeBytesWritten,
    );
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
      expect(c.lastError, contains('connect failed'));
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
      expect(c.lastError, contains('write failed'));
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
  channelTests();
  bleTests();
}

class FakeBleTransport implements BleTransport {
  final List<String> calls = [];
  final List<List<int>> writes = [];
  final List<bool> writeModes = [];
  bool found = true;
  bool connectOk = true;

  /// Writes to let through before every write throws
  /// (null = never fail). 0 = fail at byte 0.
  int? failWritesAfter;
  int _okWrites = 0;
  int mtu = 247;
  List<BleSvcInfo> services = const [
    BleSvcInfo('0000fff0-0000-1000-8000-00805f9b34fb', [
      BleCharInfo(
        '0000fff1-0000-1000-8000-00805f9b34fb',
        canWrite: true,
        canWriteWithoutResponse: true,
      ),
    ]),
  ];

  @override
  Future<BleFoundDevice?> scanFor({
    required String mac,
    required String name,
    required Duration timeout,
  }) async {
    calls.add('scan:$mac/$name');
    return found ? BleFoundDevice(mac.toLowerCase(), name) : null;
  }

  @override
  Future<void> connect(String deviceId) async {
    calls.add('connect:$deviceId');
    if (!connectOk) throw Exception('refused');
  }

  @override
  Future<List<BleSvcInfo>> discover(String deviceId) async => services;

  @override
  Future<int> requestMtu(String deviceId, int mtu) async => this.mtu;

  @override
  Future<void> write(
    String deviceId,
    BleWriteTarget target,
    List<int> bytes, {
    required bool withoutResponse,
  }) async {
    calls.add('write:${bytes.length}');
    if (failWritesAfter != null && _okWrites >= failWritesAfter!) {
      throw Exception('write refused');
    }
    _okWrites++;
    writes.add(bytes);
    writeModes.add(withoutResponse);
  }

  @override
  Future<void> disconnect(String deviceId) async {
    calls.add('disconnect:$deviceId');
  }
}

void bleTests() {
  group('BLE printer core', () {
    test('chunk size follows MTU-3 with 20 floor and 512 cap', () {
      expect(bleChunkSize(23), 20);
      expect(bleChunkSize(247), 244);
      expect(bleChunkSize(512), 509);
      expect(bleChunkSize(1024), 512);
      expect(bleChunkSize(0), 20);
    });

    test('picks known FFF0/FFF1 pair, acknowledged write first', () {
      final target = pickBleWriteTarget(const [
        BleSvcInfo('1800', [BleCharInfo('2a00', canWrite: true)]),
        BleSvcInfo('0000fff0-0000-1000-8000-00805f9b34fb', [
          BleCharInfo(
            '0000fff1-0000-1000-8000-00805f9b34fb',
            canWrite: true,
            canWriteWithoutResponse: true,
          ),
        ]),
      ]);
      expect(target, isNotNull);
      expect(target!.characteristicUuid, contains('fff1'));
      expect(target.withoutResponse, isFalse);
    });

    test('falls back to first writable, WNR-only stays WNR', () {
      final target = pickBleWriteTarget(const [
        BleSvcInfo('1801', [BleCharInfo('2a05', canWrite: true)]),
        BleSvcInfo('abcd', [
          BleCharInfo('abce', canWriteWithoutResponse: true),
        ]),
      ]);
      expect(target!.serviceUuid, 'abcd');
      expect(target.withoutResponse, isTrue);
      expect(pickBleWriteTarget(const []), isNull);
    });

    test('print scans, connects, chunks by MTU', () async {
      final ble = FakeBleTransport();
      final core = BlePrinterCore(ble, delay: (_) async {});
      await core.printBytes('DC:0D:51:3F:90:8D', 'MP211', List.filled(600, 1));
      expect(ble.writes.map((w) => w.length), [244, 244, 112]);
      expect(ble.writeModes, [false, false, false]);
      expect(core.lastStage, 'done');
      expect(core.lastMtu, 247);
    });

    test('not found and no-writable stages are distinct', () async {
      final ble = FakeBleTransport()..found = false;
      final core = BlePrinterCore(ble, delay: (_) async {});
      await expectLater(
        core.printBytes('AA', 'MP211', [1]),
        throwsA(
          isA<BtPrintException>().having(
            (e) => e.stage,
            'stage',
            'ble_not_found',
          ),
        ),
      );
      final ble2 = FakeBleTransport()..services = const [];
      final core2 = BlePrinterCore(ble2, delay: (_) async {});
      await expectLater(
        core2.printBytes('AA', 'MP211', [1]),
        throwsA(
          isA<BtPrintException>().having(
            (e) => e.stage,
            'stage',
            'ble_no_writable',
          ),
        ),
      );
    });
  });

  group('dual transport selection', () {
    BtDualCore dual(FakeTransport spp, FakeBleTransport ble) => BtDualCore(
      BtPrinterCore(spp, delay: (_) async {}),
      BlePrinterCore(ble, delay: (_) async {}),
    );

    test('SPP refused falls back to BLE and reports ble', () async {
      final spp = FakeTransport()..connectResults = [false];
      final ble = FakeBleTransport();
      final kind = await dual(
        spp,
        ble,
      ).printBytes(mac: 'DC:0D:51:3F:90:8D', name: 'MP211', bytes: [1, 2, 3]);
      expect(kind, BtTransportKind.ble);
      expect(ble.calls.first, startsWith('scan:'));
    });

    test('remembered BLE is tried first, SPP untouched', () async {
      final spp = FakeTransport();
      final ble = FakeBleTransport();
      final kind = await dual(spp, ble).printBytes(
        mac: 'AA',
        name: 'MP211',
        bytes: [1],
        remembered: BtTransportKind.ble,
      );
      expect(kind, BtTransportKind.ble);
      expect(spp.calls, isEmpty);
    });

    test('SPP write refused at byte 0 falls back to BLE (MP211) and '
        'invalidates remembered SPP', () async {
      // Smith MP211 2026-12-25: SPP connect OK, write false at
      // byte 0 of 48 / 114405, BLE never tried. Nothing printed,
      // so BLE fallback is safe and must happen.
      final spp = FakeTransport()..writeResults = [false];
      final ble = FakeBleTransport();
      final d = dual(spp, ble);
      BtTransportKind? invalidated;
      final kind = await d.printBytes(
        mac: 'DC:0D:51:3F:90:8D',
        name: 'MP211',
        bytes: List.filled(48, 1),
        remembered: BtTransportKind.spp,
        onTransportInvalidated: (k) async => invalidated = k,
      );
      expect(kind, BtTransportKind.ble);
      expect(ble.writes.expand((w) => w).length, 48);
      expect(invalidated, BtTransportKind.spp);
      expect(d.invalidatedTransport, BtTransportKind.spp);
      expect(d.lastError, isNull);
    });

    test('SPP write failure after bytes sent does NOT fall back', () async {
      // Chunk 1 accepted, chunk 2 refused, rewrite same: part of
      // the receipt may be on paper, BLE reprint would duplicate.
      final spp = FakeTransport()..writeResults = [true, false, true, false];
      final ble = FakeBleTransport();
      await expectLater(
        dual(spp, ble).printBytes(
          mac: 'AA',
          name: 'MP211',
          bytes: List.filled(600, 1),
          remembered: BtTransportKind.spp,
        ),
        throwsA(
          isA<BtPrintException>()
              .having((e) => e.stage, 'stage', 'write')
              .having((e) => e.bytesSent, 'bytesSent', greaterThan(0)),
        ),
      );
      expect(ble.calls, isEmpty);
    });

    test('BLE write refused at byte 0 falls back to SPP', () async {
      final spp = FakeTransport();
      final ble = FakeBleTransport()..failWritesAfter = 0;
      final kind = await dual(spp, ble).printBytes(
        mac: 'AA',
        name: 'MP211',
        bytes: [1, 2, 3],
        remembered: BtTransportKind.ble,
      );
      expect(kind, BtTransportKind.spp);
      expect(spp.writes.expand((w) => w).length, 3);
    });

    test('BLE write failure after bytes sent does NOT fall back', () async {
      final spp = FakeTransport();
      // First 244-byte chunk lands, the rest are refused (both
      // the attempt and its retry), so output is partial.
      final ble = FakeBleTransport()..failWritesAfter = 1;
      await expectLater(
        dual(spp, ble).printBytes(
          mac: 'AA',
          name: 'MP211',
          bytes: List.filled(600, 1),
          remembered: BtTransportKind.ble,
        ),
        throwsA(
          isA<BtPrintException>()
              .having((e) => e.stage, 'stage', 'ble_write')
              .having((e) => e.bytesSent, 'bytesSent', greaterThan(0)),
        ),
      );
      expect(spp.calls, isEmpty);
    });

    test('fallback predicate: byte 0 yes, partial no', () {
      expect(btStageAllowsFallback('write', bytesSent: 0), isTrue);
      expect(btStageAllowsFallback('ble_write', bytesSent: 0), isTrue);
      expect(btStageAllowsFallback('write', bytesSent: 256), isFalse);
      expect(btStageAllowsFallback('timeout', bytesSent: 10), isFalse);
      expect(btStageAllowsFallback('permission'), isFalse);
    });

    test('transport order + name parsing', () {
      expect(btTransportOrder(null), [
        BtTransportKind.spp,
        BtTransportKind.ble,
      ]);
      expect(btTransportOrder(BtTransportKind.ble).first, BtTransportKind.ble);
      expect(btTransportKindFromName('ble'), BtTransportKind.ble);
      expect(btTransportKindFromName(''), isNull);
    });
  });
}

void channelTests() {
  group('native SPP channel contract', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel(SppPrinterChannel.channelName);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <MethodCall>[];

    void mock(Future<Object?> Function(MethodCall call) handler) {
      calls.clear();
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return handler(call);
      });
    }

    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    test('connect sends mac, parses socketType detail', () async {
      mock(
        (call) async => {'ok': true, 'socketType': 'insecure', 'error': null},
      );
      final result = await SppPrinterChannel(
        channel,
      ).connect('DC:0D:51:3F:90:8D');
      expect(calls.single.method, 'connect');
      expect(calls.single.arguments, {'mac': 'DC:0D:51:3F:90:8D'});
      expect(result.ok, isTrue);
      expect(result.detail, 'socket=insecure');
    });

    test('connect failure keeps every socket type + native error', () async {
      mock(
        (call) async => {
          'ok': false,
          'socketType': null,
          'error':
              'secure: IOException read failed; insecure: IOException '
              'read failed; reflection-insecure-1: IOException',
        },
      );
      final result = await SppPrinterChannel(channel).connect('AA');
      expect(result.ok, isFalse);
      expect(result.detail, contains('reflection-insecure-1'));
    });

    test('write sends Uint8List, parses bytesWritten + error', () async {
      mock(
        (call) async => {
          'ok': false,
          'bytesWritten': 100,
          'socketType': 'secure',
          'error': 'IOException: Broken pipe',
        },
      );
      final result = await SppPrinterChannel(channel).write([1, 2, 3]);
      expect(calls.single.method, 'write');
      expect(
        (calls.single.arguments as Map)['bytes'],
        isA<Uint8List>().having((b) => b.length, 'length', 3),
      );
      expect(result.bytesWritten, 100);
      expect(result.detail, contains('socket=secure'));
      expect(result.detail, contains('Broken pipe'));
    });

    test(
      'pairedDevices parses name/mac, empty name falls back to mac',
      () async {
        mock(
          (call) async => [
            {'name': 'MP211', 'mac': 'DC:0D:51:3F:90:8D'},
            {'name': '', 'mac': 'AA:BB'},
            {'name': 'ghost', 'mac': ''},
          ],
        );
        final devices = await SppPrinterChannel(channel).pairedDevices();
        expect(devices.map((d) => d.name), ['MP211', 'AA:BB']);
        expect(devices.first.mac, 'DC:0D:51:3F:90:8D');
      },
    );

    test('pairedDevices permission error maps to stage permission', () async {
      mock((call) async {
        throw PlatformException(code: 'permission', message: 'not granted');
      });
      await expectLater(
        SppPrinterChannel(channel).pairedDevices(),
        throwsA(
          isA<BtPrintException>()
              .having((e) => e.stage, 'stage', 'permission')
              .having((e) => e.detail, 'detail', 'not granted'),
        ),
      );
    });

    test('isEnabled/isConnected/disconnect booleans', () async {
      mock((call) async => true);
      final spp = SppPrinterChannel(channel);
      expect(await spp.isEnabled(), isTrue);
      expect(await spp.isConnected(), isTrue);
      expect(await spp.disconnect(), isTrue);
      expect(calls.map((c) => c.method), [
        'isEnabled',
        'isConnected',
        'disconnect',
      ]);
    });

    test('native write detail reaches core lastError + exception', () async {
      final t = FakeTransport()
        ..writeResults = [false]
        ..writeDetail = 'socket=secure IOException: Broken pipe';
      final c = core(t);
      await expectLater(
        c.printBytes('AA', List.filled(48, 1)),
        throwsA(
          isA<BtPrintException>()
              .having((e) => e.stage, 'stage', 'write')
              .having((e) => e.bytesSent, 'bytesSent', 0)
              .having((e) => e.detail, 'detail', contains('Broken pipe')),
        ),
      );
      expect(c.lastError, contains('socket=secure'));
    });

    test('partial native chunk counts toward bytesSent', () async {
      final t = FakeTransport()
        ..writeResults = [false]
        ..writeBytesWritten = 100;
      final c = core(t);
      await expectLater(
        c.printBytes('AA', List.filled(600, 1)),
        throwsA(
          isA<BtPrintException>().having(
            (e) => e.bytesSent,
            'bytesSent',
            200, // 100 per attempt x2
          ),
        ),
      );
    });

    test('connect probe success does not mark working transport', () async {
      final spp = FakeTransport();
      final ble = FakeBleTransport();
      final d = BtDualCore(
        BtPrinterCore(spp, delay: (_) async {}),
        BlePrinterCore(ble, delay: (_) async {}),
      );
      final kind = await d.connectProbe(mac: 'AA', name: 'MP211');
      expect(kind, BtTransportKind.spp);
      expect(d.lastTransport, isNull);
      // Only a successful write marks it.
      await d.printBytes(mac: 'AA', name: 'MP211', bytes: [1]);
      expect(d.lastTransport, BtTransportKind.spp);
    });
  });
}
