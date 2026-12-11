abstract interface class ProjectService {
  Future<List<Map<String, dynamic>>> loadProjects({Future<void>? abortTrigger});
}
