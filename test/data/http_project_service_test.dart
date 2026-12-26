import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:meifagundesdotcom/data/services/http_project_service.dart';

void main() {
  final endpoint = Uri.parse('https://content.example.test/v3/projects.json');

  group('HttpProjectService', () {
    test('loads project objects from schema version 3', () async {
      final service = HttpProjectService(
        client: MockClient((request) async {
          expect(request.url, endpoint);
          expect(request.headers['accept'], 'application/json');
          return http.Response(
            jsonEncode({
              'schemaVersion': 3,
              'projects': [
                {'id': 'sample', 'priority': 0},
              ],
            }),
            200,
          );
        }),
        endpoint: endpoint,
      );

      expect(await service.loadProjects(), [
        {'id': 'sample', 'priority': 0},
      ]);
    });

    test('accepts an empty project list', () async {
      final service = _service(
        endpoint,
        MockClient(
          (_) async => http.Response('{"schemaVersion":3,"projects":[]}', 200),
        ),
      );

      expect(await service.loadProjects(), isEmpty);
    });

    test('rejects an unsupported schema or malformed envelope', () async {
      for (final body in [
        '{"schemaVersion":1,"projects":[]}',
        '{"schemaVersion":2,"projects":[]}',
        '{"schemaVersion":4,"projects":[]}',
        '{"schemaVersion":3.0,"projects":[]}',
        '{"schemaVersion":true,"projects":[]}',
        '{"schemaVersion":3,"projects":{}}',
        '{"schemaVersion":3,"projects":[null]}',
        'not json',
      ]) {
        final service = _service(
          endpoint,
          MockClient((_) async => http.Response(body, 200)),
        );
        await expectLater(service.loadProjects(), throwsFormatException);
      }
    });

    test('reports non-success HTTP responses', () async {
      final service = _service(
        endpoint,
        MockClient((_) async => http.Response('unavailable', 503)),
      );

      await expectLater(
        service.loadProjects(),
        throwsA(isA<http.ClientException>()),
      );
    });

    test('applies the configured timeout', () async {
      final pendingResponse = Completer<http.Response>();
      final service = HttpProjectService(
        client: MockClient((_) => pendingResponse.future),
        endpoint: endpoint,
        timeout: const Duration(milliseconds: 1),
      );

      await expectLater(
        service.loadProjects(),
        throwsA(isA<TimeoutException>()),
      );
      pendingResponse.complete(http.Response('{}', 200));
    });

    test('external cancellation aborts the underlying request', () async {
      final client = _AbortAwareClient();
      final service = HttpProjectService(client: client, endpoint: endpoint);
      final externalAbort = Completer<void>();

      final load = service.loadProjects(abortTrigger: externalAbort.future);
      externalAbort.complete();

      await expectLater(load, throwsA(isA<TimeoutException>()));
      expect(client.aborted, isTrue);
      client.complete();
    });

    test('dispose aborts pending work and closes an owned client', () async {
      final client = _AbortAwareClient();
      final service = HttpProjectService(
        client: client,
        endpoint: endpoint,
        ownsClient: true,
      );

      final load = service.loadProjects();
      service.dispose();

      await expectLater(load, throwsStateError);
      expect(client.aborted, isTrue);
      expect(client.closed, isTrue);
      client.complete();
      await expectLater(service.loadProjects(), throwsStateError);
    });
  });
}

class _AbortAwareClient extends http.BaseClient {
  final response = Completer<http.StreamedResponse>();
  bool aborted = false;
  bool closed = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    final abortTrigger = (request as http.AbortableRequest).abortTrigger;
    abortTrigger?.then((_) => aborted = true);
    return response.future;
  }

  void complete() {
    if (response.isCompleted) return;
    response.complete(
      http.StreamedResponse(
        Stream.value(utf8.encode('{"schemaVersion":3,"projects":[]}')),
        200,
      ),
    );
  }

  @override
  void close() {
    closed = true;
    super.close();
  }
}

HttpProjectService _service(Uri endpoint, http.Client client) =>
    HttpProjectService(client: client, endpoint: endpoint);
