typedef ReadPage<T> = Future<({int total, List<T> items})> Function(int offset);

/// Advances by the number of records actually returned by the server.
Stream<List<T>> readPages<T>({
  required ReadPage<T> fetch,
  int? stopAtOffset,
}) async* {
  var offset = 0;
  while (stopAtOffset == null || offset < stopAtOffset) {
    final page = await fetch(offset);
    if (page.items.isEmpty) return;
    yield page.items;
    offset += page.items.length;
    if (offset >= page.total) return;
  }
}

Future<List<T>> collectPages<T>({required ReadPage<T> fetch}) async => [
  await for (final items in readPages(fetch: fetch, stopAtOffset: 100000))
    ...items,
];
