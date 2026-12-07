class WaylandShortcuts {
  WaylandShortcuts(Future<void> Function(String, String?) onShortcut);

  Future<Set<String>> bind(
    Map<String, String> shortcuts,
    String language,
  ) async => const {};

  Future<void> close() async {}
}
