import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ciro_chat_app/core/network/dio_client.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/datasources/cars_remote_data_source.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/datasources/drivers_remote_data_source.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/datasources/fuel_api.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/datasources/fuel_local_data_source.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/datasources/session_remote_data_source.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/datasources/stations_remote_data_source.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/datasources/transactions_remote_data_source.dart';
import 'package:dio/dio.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _MockClient extends Mock implements DioClient {}

/// A canned reply: JSON envelope + status, or a connection error.
class Reply {
  Reply.ok(Object? data, {int status = 200})
    : status = status,
      body = {'success': true, 'message': 'ok', 'data': data},
      offline = false;

  Reply.error(this.status, String message, {String? code})
    : body = {
        'success': false,
        'statusCode': status,
        'message': message,
        if (code != null) 'error': code,
      },
      offline = false;

  Reply.offline() : status = 0, body = null, offline = true;

  final int status;
  final Object? body;
  final bool offline;
}

class FakeAdapter implements HttpClientAdapter {
  /// `"POST /payment-verification"` → reply (or a function of the request).
  final routes = <String, Reply Function(RequestOptions)>{};
  final calls = <String>[];
  String lastMultipartText = '';

  void on(String key, Reply reply) => routes[key] = (_) => reply;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final key = '${options.method} ${options.path}';
    calls.add(key);
    if (requestStream != null) {
      final chunks = <int>[];
      await for (final c in requestStream) {
        chunks.addAll(c);
      }
      lastMultipartText = latin1.decode(chunks);
    }
    final route = routes[key];
    if (route == null) {
      return _json({'success': false, 'message': 'no route $key'}, 500);
    }
    final reply = route(options);
    if (reply.offline) {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
        error: const SocketException('offline'),
      );
    }
    return _json(reply.body, reply.status);
  }

  ResponseBody _json(Object? body, int status) => ResponseBody.fromString(
    jsonEncode(body),
    status,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
    },
  );

  @override
  void close({bool force = false}) {}
}

class RepoHarness {
  RepoHarness._(this.adapter, this.local, this.client, this.api, this.tmp);

  final FakeAdapter adapter;
  final FuelLocalDataSource local;
  final DioClient client;
  final FuelApi api;
  final Directory tmp;

  late final session = SessionRemoteDataSource(api);
  late final stations = StationsRemoteDataSource(api);
  late final cars = CarsRemoteDataSource(api);
  late final drivers = DriversRemoteDataSource(api);
  late final transactions = TransactionsRemoteDataSource(api);

  static Future<RepoHarness> create() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final tmp = await Directory.systemTemp.createTemp('fuel_repo');
    final adapter = FakeAdapter();
    final dio = Dio(BaseOptions(baseUrl: 'http://test'))
      ..httpClientAdapter = adapter;
    final client = _MockClient();
    when(() => client.dio).thenReturn(dio);
    final local = FuelLocalDataSource.withOpener(
      () => openDatabase(
        inMemoryDatabasePath,
        version: 1,
        singleInstance: false,
        onCreate: (db, _) => FuelLocalDataSource.createSchema(db),
      ),
      clearEvidenceCache: () async {},
      tempDir: () async => tmp,
    );
    return RepoHarness._(adapter, local, client, FuelApi(client), tmp);
  }

  File evidenceFile(String name) =>
      File('${tmp.path}/$name.jpg')..writeAsBytesSync([0xFF, 0xD8, 0xFF, 9]);

  Future<void> dispose() async {
    if (tmp.existsSync()) await tmp.delete(recursive: true);
  }
}

Map<String, dynamic> sessionJson({
  String id = 'v1',
  String status = 'nfc-scanned',
  Map<String, dynamic> extra = const {},
}) => {
  'id': id,
  'carId': 'c1',
  'driverId': 'd1',
  'stationId': 'st1',
  'status': status,
  'createdAt': '2026-05-01T08:00:00.000Z',
  'updatedAt': '2026-05-01T08:00:05.000Z',
  ...extra,
};

Map<String, dynamic> carJson({String id = 'c1', String ownerId = 'd1'}) => {
  'id': id,
  'ownerId': ownerId,
  'brand': 'Toyota',
  'model': 'Camry',
  'licensePlate': 'ABC1234',
  'vehicleCategory': 'sedan',
  'fuelType': 'gasoline_95',
  'tankCapacity': 60,
  'lifeTimeKilometers': 1000,
  'isActive': true,
  'nfcId': '04A23B1C',
  'updatedAt': '2026-05-01T08:00:00.000Z',
};

/// A paged list body (API.md §1): `{ items, nextCursor }`.
Reply page(List<Object?> items, [String? nextCursor]) =>
    Reply.ok({'items': items, 'nextCursor': nextCursor});

Map<String, dynamic> stationJson() => {
  'id': 'st1',
  'name': 'Ciro Station',
  'address': 'Riyadh',
  'location': {
    'type': 'Point',
    'coordinates': [46.7, 24.7],
  },
  'fuelTypes': ['gasoline_91', 'gasoline_95'],
  'isActive': true,
};

/// Cache reads go through the sqflite isolate, so a bare event-queue pump is
/// not enough for a stream to have emitted.
Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 80));

/// Polls until [cond] holds (up to 3 s).
Future<void> until(bool Function() cond) async {
  final end = DateTime.now().add(const Duration(seconds: 3));
  while (!cond() && DateTime.now().isBefore(end)) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

/// A `CiroFuelTransactionResponseDto` (contracts §7.1).
Map<String, dynamic> txJson({
  String id = 't1',
  String status = 'completed',
  String ownerId = 'o1',
  String carId = 'c1',
  String driverId = 'd1',
  String createdAt = '2026-05-10T08:00:00.000Z',
  num amountPaid = 104.2,
  num amountRefueled = 44.72,
  String fuelType = 'gasoline_95',
  Map<String, dynamic> extra = const {},
}) => {
  'id': id,
  'amountPaid': amountPaid,
  'amountRefueled': amountRefueled,
  'stationId': 'st1',
  'carId': carId,
  'driverId': driverId,
  'ownerId': ownerId,
  'paymentVerificationId': 'v-$id',
  'fuelType': fuelType,
  'status': status,
  'createdAt': createdAt,
  'updatedAt': createdAt,
  ...extra,
};
