@TestOn('vm')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:meifagundesdotcom/data/repositories/project_repository.dart';
import 'package:meifagundesdotcom/data/services/http_project_service.dart';
import 'package:meifagundesdotcom/models/project_model.dart';

void main() {
  test('the v3 client reads the published catalog and its links', () async {
    final catalog = await File('content/v3/projects.json').readAsBytes();
    final service = HttpProjectService(
      client: MockClient((_) async => http.Response.bytes(catalog, 200)),
      endpoint: Uri.parse('https://content.example.test/v3/projects.json'),
    );
    addTearDown(service.dispose);

    final projects = await DefaultProjectRepository(service).loadProjects();
    expect(projects.map((project) => project.id), [
      'Portfolio',
      'Pokedex-Flutter',
      'MeiScoopBucket',
      'MyQuimicaLab',
      'PolarisAI',
      'Starlight',
      'Sqrt8086',
      'ListDeclutteringTool',
    ]);
    expect(
      projects
          .where((project) => project.featured)
          .map((project) => project.id),
      ['Portfolio', 'Pokedex-Flutter', 'MeiScoopBucket'],
    );
    final polaris = projects.singleWhere(
      (project) => project.id == 'PolarisAI',
    );
    expect(polaris.links.map((link) => link.uri), [
      'https://meifagundes.com/polaris-ai/',
      'https://github.com/MeiFagundes/PolarisAI',
      'https://github.com/MeiFagundes/PolarisAI-Android',
      'https://github.com/MeiFagundes/PolarisAI-Web',
    ]);
    expect(polaris.links.map((link) => link.labelForLanguage('pt')), [
      null,
      'Backend',
      'App Android',
      'Cliente web',
    ]);
    expect(
      projects
          .singleWhere((project) => project.id == 'Portfolio')
          .links
          .first
          .type,
      ProjectLinkType.source,
    );
  });
}
