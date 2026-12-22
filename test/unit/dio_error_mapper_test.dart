import 'package:dio/dio.dart';
import 'package:field_notes/data/services/dio_error_mapper.dart';
import 'package:field_notes/data/services/note_api.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final options = RequestOptions(path: '/notes');

  ApiException map(DioExceptionType type, {int? status}) => mapDioError(
    DioException(
      requestOptions: options,
      type: type,
      response: status == null
          ? null
          : Response<dynamic>(requestOptions: options, statusCode: status),
    ),
  );

  test('maps each dio failure type to a user-facing message', () {
    expect(
      map(DioExceptionType.connectionError).message,
      contains('onnection'),
    );
    expect(map(DioExceptionType.receiveTimeout).message, contains('too long'));
    expect(
      map(DioExceptionType.badResponse, status: 500).message,
      contains('500'),
    );
    expect(map(DioExceptionType.unknown).message, contains('went wrong'));
  });
}
