import 'package:dio/dio.dart';
import 'package:field_notes/data/services/http_note_api.dart';
import 'package:field_notes/data/services/note_api.dart';
import 'package:field_notes/domain/models/note.dart';
import 'package:flutter_test/flutter_test.dart';

/// Records outgoing requests and answers them from memory, so the client
/// is exercised end to end without a live server (dio's URLProtocolStub).
class _Recorder extends Interceptor {
  final List<RequestOptions> requests = <RequestOptions>[];
  Response<dynamic> Function(RequestOptions options)? onResolve;
  DioException? failure;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    requests.add(options);
    final f = failure;
    if (f != null) {
      handler.reject(f);
      return;
    }
    handler.resolve(
      onResolve?.call(options) ??
          Response<dynamic>(requestOptions: options, statusCode: 200),
    );
  }
}

void main() {
  late Dio dio;
  late _Recorder recorder;
  late HttpNoteApi api;

  setUp(() {
    dio = Dio(BaseOptions(baseUrl: 'https://example.test'));
    recorder = _Recorder();
    dio.interceptors.add(recorder);
    api = HttpNoteApi(dio);
  });

  test('upload POSTs the note JSON to /notes', () async {
    final note = Note(
      id: 'a',
      text: 'Buy milk',
      createdAt: DateTime.utc(2026, 7, 9),
      syncStatus: SyncStatus.pending,
    );

    await api.upload(note);

    final request = recorder.requests.single;
    expect(request.method, 'POST');
    expect(request.path, '/notes');
    expect(request.data, {
      'id': 'a',
      'text': 'Buy milk',
      'createdAt': '2026-07-09T00:00:00.000Z',
    });
  });

  test('fetchAll GETs /notes and maps them to domain notes', () async {
    recorder.onResolve = (options) => Response<dynamic>(
      requestOptions: options,
      statusCode: 200,
      data: <dynamic>[
        {
          'id': 'a',
          'text': 'Buy milk',
          'createdAt': '2026-07-09T00:00:00.000Z',
        },
      ],
    );

    final notes = await api.fetchAll();

    expect(recorder.requests.single.method, 'GET');
    expect(recorder.requests.single.path, '/notes');
    expect(notes.single.id, 'a');
    expect(notes.single.syncStatus, SyncStatus.synced);
  });

  test('fetchAll skips a malformed record and keeps the rest', () async {
    recorder.onResolve = (options) => Response<dynamic>(
      requestOptions: options,
      statusCode: 200,
      data: <dynamic>[
        {
          'id': 'a',
          'text': 'Buy milk',
          'createdAt': '2026-07-09T00:00:00.000Z',
        },
        {'id': 'b', 'oops': 'no text or date'}, // malformed
      ],
    );

    final notes = await api.fetchAll();

    expect(notes.map((n) => n.id), ['a']);
  });

  test('delete DELETEs /notes/{id}', () async {
    await api.delete('abc');

    final request = recorder.requests.single;
    expect(request.method, 'DELETE');
    expect(request.path, '/notes/abc');
  });

  test('a network failure surfaces as an ApiException', () async {
    recorder.failure = DioException.connectionError(
      requestOptions: RequestOptions(path: '/notes'),
      reason: 'offline',
    );

    await expectLater(api.fetchAll, throwsA(isA<ApiException>()));
  });

  test('delete treats a 404 as success', () async {
    final options = RequestOptions(path: '/notes/gone');
    recorder.failure = DioException.badResponse(
      statusCode: 404,
      requestOptions: options,
      response: Response<dynamic>(requestOptions: options, statusCode: 404),
    );

    // A note the server never had, or already removed, must not throw —
    // the sync worker treats the deletion as done.
    await expectLater(api.delete('gone'), completes);
  });
}
