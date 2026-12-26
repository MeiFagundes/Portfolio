import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'project_service.dart';

class HttpProjectService implements ProjectService {
  HttpProjectService({
    required this.client,
    required this.endpoint,
    this.timeout = const Duration(seconds: 10),
    this.ownsClient = false,
  });

  final http.Client client;
  final Uri endpoint;
  final Duration timeout;
  final bool ownsClient;

  final _abortTriggers = <Completer<void>>{};
  bool _disposed = false;

  @override
  Future<List<Map<String, dynamic>>> loadProjects({
    Future<void>? abortTrigger,
  }) async {
    if (_disposed) {
      throw StateError('The project service has been disposed.');
    }

    final abort = Completer<void>();
    final timer = Timer(timeout, () => _abortRequest(abort));
    if (abortTrigger != null) {
      unawaited(
        abortTrigger.then<void>(
          (_) {
            _abortRequest(abort);
          },
          onError: (Object _, StackTrace _) {
            _abortRequest(abort);
          },
        ),
      );
    }
    final request = http.AbortableRequest(
      'GET',
      endpoint,
      abortTrigger: abort.future,
    )..headers['Accept'] = 'application/json';
    _abortTriggers.add(abort);

    try {
      final response = await Future.any<http.Response>([
        _send(request),
        abort.future.then<http.Response>(
          (_) => throw TimeoutException(
            'Project content request exceeded $timeout.',
          ),
        ),
      ]);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw http.ClientException(
          'Project content request failed with HTTP ${response.statusCode}.',
          endpoint,
        );
      }
      return _decodeProjects(response.bodyBytes);
    } on TimeoutException {
      if (_disposed) {
        throw StateError('The project service has been disposed.');
      }
      rethrow;
    } finally {
      timer.cancel();
      _abortTriggers.remove(abort);
    }
  }

  Future<http.Response> _send(http.AbortableRequest request) async {
    final streamedResponse = await client.send(request);
    return http.Response.fromStream(streamedResponse);
  }

  void _abortRequest(Completer<void> abort) {
    if (!abort.isCompleted) abort.complete();
  }

  List<Map<String, dynamic>> _decodeProjects(List<int> bodyBytes) {
    final decoded = jsonDecode(utf8.decode(bodyBytes));
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Project content must be a JSON object.');
    }
    if (decoded['schemaVersion'] is! int || decoded['schemaVersion'] != 3) {
      throw FormatException(
        'Unsupported project content schema version "${decoded['schemaVersion']}".',
      );
    }
    final rawProjects = decoded['projects'];
    if (rawProjects is! List) {
      throw const FormatException('Project content "projects" must be a list.');
    }

    return List.unmodifiable(
      rawProjects.map((project) {
        if (project is! Map<String, dynamic>) {
          throw const FormatException('Each project must be a JSON object.');
        }
        return Map<String, dynamic>.unmodifiable(project);
      }),
    );
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    for (final abort in List.of(_abortTriggers)) {
      if (!abort.isCompleted) abort.complete();
    }
    if (ownsClient) client.close();
  }
}
