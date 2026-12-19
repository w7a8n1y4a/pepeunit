import '../../api/page_reads.dart';
import '../../app_model.dart';
import '../../units/unit.dart';
import '../../units/unit_view.dart';

typedef UnitLink = ({String unitName, UnitIo io});

/// Reads links from the viewpoint of a fixed topic.
class UnitIoLinks {
  const UnitIoLinks(this.model, this.topic);

  final AppModel model;
  final UnitIo topic;

  Future<int> count() async {
    if (!topic.input) return (await _inputs(0, 1)).total;
    var count = 0;
    await for (final units in _outputPages()) {
      for (final unit in units) {
        count += unit.ios.length;
      }
    }
    return count;
  }

  Future<List<UnitLink>> load() => topic.input ? _loadOutputs() : _loadInputs();

  Future<void> remove(UnitIo other) => model.deleteIoLink(
    outputUuid: topic.input ? other.uuid : topic.uuid,
    inputUuid: topic.input ? topic.uuid : other.uuid,
  );

  Stream<List<Unit>> _outputPages() {
    final limit = model.pageLimit;
    return readPages(
      fetch: (offset) async {
        final page = await model.listUnits(
          offset: offset,
          limit: limit,
          query: UnitQuery()..owner = 'all',
          inputUuid: topic.uuid,
          includeIos: true,
        );
        return (total: page.count, items: page.units);
      },
    );
  }

  Future<({int total, List<UnitIo> items})> _inputs(
    int offset,
    int limit,
  ) async {
    final page = await model.listLinkedInputs(
      topic.uuid,
      offset: offset,
      limit: limit,
    );
    return (total: page.count, items: page.ios);
  }

  Future<List<UnitLink>> _loadOutputs() async => [
    await for (final units in _outputPages())
      for (final unit in units)
        for (final io in unit.ios) (unitName: unit.name, io: io),
  ];

  Future<List<UnitLink>> _loadInputs() async {
    final links = <UnitLink>[];
    final names = <String, String>{};
    final limit = model.cappedLimit(100);
    await for (final inputs in readPages(
      fetch: (offset) => _inputs(offset, limit),
    )) {
      final missing = {
        for (final io in inputs)
          if (!names.containsKey(io.unitUuid) && io.unitUuid.isNotEmpty)
            io.unitUuid,
      };
      if (missing.isNotEmpty) {
        final visible = await model
            .visibleUnitNames(missing)
            .onError((_, _) => const {});
        for (final uuid in missing) {
          names[uuid] = visible[uuid] ?? uuid;
        }
      }
      links.addAll(
        inputs.map(
          (io) => (unitName: names[io.unitUuid] ?? io.unitUuid, io: io),
        ),
      );
    }
    return links;
  }
}
