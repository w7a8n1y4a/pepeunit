import 'package:flutter/material.dart';

import '../../app_model.dart';
import '../../app_scope.dart';
import '../../federation/contract.dart';
import '../../federation/directory.dart';
import '../../instances/portrait.dart';
import '../../locale/languages.dart';
import '../../units/unit.dart';
import '../../units/unit_view.dart';
import '../paged_search.dart';
import '../units/units_chrome.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';

typedef LinkEndpoint = ({
  String unit,
  String name,
  String io,
  String topic,
  String creator,
  String ownerHash,
});

class LinkInstancePicker extends StatefulWidget {
  const LinkInstancePicker({
    required this.input,
    required this.onSelect,
    super.key,
  });

  final bool input;
  final ValueChanged<PeerHead> onSelect;

  @override
  State<LinkInstancePicker> createState() => _LinkInstancePickerState();
}

class _LinkInstancePickerState extends State<LinkInstancePicker> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    String t(String ru, String en) => localized(model.vault.language, ru, en);
    final peers = model
        .directoryPeers(_search.trim())
        .where(
          (p) => p.trusted && p.keyHash != model.federationSummary?.keyHash,
        );
    return Column(
      spacing: 8,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CatalogSearchField(
          fieldKey: const ValueKey('link-instance-search'),
          label: t('Инстанс или отпечаток', 'Instance or fingerprint'),
          value: _search,
          onChanged: (value) => setState(() => _search = value),
        ),
        if (!widget.input)
          Text(
            t(
              'Выберите инстанс, на котором вы вошли по ключу и владеете выходом.',
              'Choose an instance where you signed in with your key and own the output.',
            ),
            style: const TextStyle(color: workspaceSecondary),
          ),
        if (peers.isEmpty)
          Text(
            _search.trim().isEmpty
                ? t('Нет доверенных инстансов.', 'No trusted instances.')
                : t('Инстансы не найдены.', 'No instances found.'),
          ),
        for (final peer in peers) _peer(model, peer, t),
      ],
    );
  }

  Widget _peer(
    AppModel model,
    PeerHead peer,
    String Function(String, String) t,
  ) {
    final enabled = widget.input || model.outputSession(peer) != null;
    final label = peer.portrait?.name;
    return ListTile(
      key: ValueKey('link-peer:${peer.uuid}'),
      contentPadding: const EdgeInsets.symmetric(horizontal: 6),
      leading: const Icon(Icons.dns_outlined, size: 20),
      title: Text(peer.label),
      subtitle: Text(
        [
          if (label != null && label.isNotEmpty) label,
          if (!peer.local) shortFingerprint(peer.keyHash),
          if (!enabled)
            peer.local
                ? t('Нет адреса для входа', 'No sign-in address')
                : t(
                    'Нужна сессия на этом инстансе с включённой федерацией',
                    'Sign in on this instance with federation enabled',
                  ),
        ].join(' · '),
      ),
      enabled: enabled,
      trailing: Icon(
        enabled ? Icons.chevron_right : Icons.lock_outline,
        size: 18,
      ),
      onTap: enabled ? () => widget.onSelect(peer) : null,
    );
  }
}

class LinkEndpointPicker extends StatefulWidget {
  const LinkEndpointPicker({
    required this.input,
    required this.ownOnly,
    required this.peer,
    required this.onSelect,
    super.key,
  });

  final bool input, ownOnly;
  final PeerHead? peer;
  final ValueChanged<LinkEndpoint> onSelect;

  @override
  State<LinkEndpointPicker> createState() => _LinkEndpointPickerState();
}

typedef _Device = ({
  String name,
  String uuid,
  String creator,
  List<UnitIo> ios,
});
typedef _Topic = ({String uuid, String name});

class _LinkEndpointPickerState extends State<LinkEndpointPicker>
    with PagedSearch<LinkEndpointPicker> {
  String _search = '', _topicSearch = '', _ownerHash = '';
  bool _mine = true;
  int _count = 0;
  _Device? _unit;
  List<_Device> _units = const [];
  List<_Topic> _topics = const [];
  final _previous = <int>[];

  String get _direction => widget.input ? 'Input' : 'Output';
  String get _side => widget.input ? 'input' : 'output';

  @override
  int scopeOf(LinkEndpointPicker widget) => 0;

  @override
  Future<VoidCallback> fetch(AppModel model) async {
    final peer = widget.peer;
    final unit = _unit;
    if (unit != null) {
      if (peer != null && widget.input) {
        final page = await model.peerTopics(peer.uuid, unit.uuid);
        if (page.topics.isNotEmpty && !isFingerprint(page.owner)) {
          throw invalidContract;
        }
        return () {
          _ownerHash = page.owner;
          _topics = [
            for (final io in page.topics)
              if (io.type == _direction) (uuid: io.uuid, name: io.name),
          ];
        };
      }
      // Older servers can omit the embedded topics from the device page.
      final page = await model.searchIos(
        offset: offset,
        limit: model.peerSearchLimit,
        search: _topicSearch.trim(),
        unitUuid: unit.uuid,
        types: [_direction],
      );
      return () {
        _count = page.count;
        _topics = _matching(page.ios);
      };
    }
    final query = _search.trim();
    if (peer != null && widget.input) {
      final result = await model.peerUnits(peer.uuid, query, offset);
      return () {
        _count = result.count;
        _units = [
          for (final device in result.rows)
            (
              uuid: device.uuid,
              name: device.name,
              creator: '',
              ios: const <UnitIo>[],
            ),
        ];
      };
    }
    final page = peer == null
        ? await model.listUnits(
            offset: offset,
            limit: model.peerSearchLimit,
            query: UnitQuery()
              ..text = query
              ..owner = _mine ? 'mine' : 'all',
            ioTypes: [_direction],
          )
        : await model.outputUnits(
            peer,
            search: query,
            offset: offset,
            limit: model.peerSearchLimit,
          );
    return () {
      _count = page.count;
      _units = [
        for (final device in page.units)
          (
            uuid: device.uuid,
            name: device.name,
            creator: device.creatorUuid,
            ios: device.ios,
          ),
      ];
    };
  }

  List<_Topic> _matching(List<UnitIo> ios) => [
    for (final io in ios)
      if (io.type == _direction) (uuid: io.uuid, name: io.topic),
  ];

  bool get _pagedTopics =>
      _unit != null && widget.peer == null && _unit!.ios.isEmpty;

  void _switch(_Device? unit) {
    typing.cancel();
    setState(() {
      _unit = unit;
      _ownerHash = _topicSearch = '';
      _topics = unit == null ? const [] : _matching(unit.ios);
      failure = null;
    });
    if (unit == null || _pagedTopics || widget.peer != null && widget.input) {
      _previous.clear();
      retune();
    }
  }

  void _page(int direction, int length) {
    if (direction > 0) {
      _previous.add(offset);
      offset += length;
    } else if (_previous.isNotEmpty) {
      offset = _previous.removeLast();
    }
    load();
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    final unit = _unit;
    final toggle = unit == null && widget.peer == null && !widget.ownOnly;
    final topics = _pagedTopics
        ? _topics
        : _topics
              .where(
                (io) => io.name.toLowerCase().contains(
                  _topicSearch.trim().toLowerCase(),
                ),
              )
              .toList();
    final length = unit == null ? _units.length : _topics.length;
    final paged = unit == null || _pagedTopics;
    final search = CatalogSearchField(
      key: ValueKey(unit?.uuid),
      fieldKey: ValueKey(
        'link-$_side-${unit == null ? 'device' : 'topic'}-search',
      ),
      label: unit == null
          ? t('Поиск аппарата', 'Find device')
          : t('Поиск топика', 'Find topic'),
      value: unit == null ? _search : _topicSearch,
      onChanged: (value) {
        if (unit == null) {
          _search = value;
        } else {
          _topicSearch = value;
        }
        if (paged) {
          _previous.clear();
          searchLater();
        } else {
          setState(() {});
        }
      },
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        if (unit != null)
          CatalogButton(
            label: unit.name,
            icon: Icons.arrow_back,
            hint: 'back',
            fullWidth: true,
            onPressed: () => _switch(null),
          ),
        Row(
          spacing: 6,
          children: [
            Expanded(child: search),
            if (toggle)
              for (final mine in [true, false])
                CatalogButton(
                  key: ValueKey('link-$_side-${mine ? "mine" : "all"}'),
                  label: mine ? t('Мои', 'Mine') : t('Все', 'All'),
                  hint: 'io-link-mine',
                  selected: _mine == mine,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  onPressed: () {
                    if (_mine == mine) return;
                    _mine = mine;
                    _previous.clear();
                    retune();
                  },
                ),
          ],
        ),
        if (loading)
          const LinearProgressIndicator(minHeight: 2)
        else if (failure case final error?)
          CatalogError(language: language, error: error, retry: load)
        else ...[
          if (unit == null && _units.isEmpty)
            Text(t('Аппараты не найдены.', 'No devices found.')),
          if (unit != null && topics.isEmpty)
            Text(
              widget.input
                  ? t('Нет подходящих входов.', 'No matching inputs.')
                  : t('Нет подходящих выходов.', 'No matching outputs.'),
            ),
          if (unit == null)
            for (final device in _units)
              _choice(
                id: 'connection-unit:${device.uuid}',
                label: device.name,
                icon: Icons.memory,
                onTap: () => _switch(device),
              )
          else
            for (final topic in topics)
              _choice(
                id: 'connection-topic:${topic.uuid}',
                label: topic.name,
                icon: widget.input ? Icons.login : Icons.logout,
                onTap: () => widget.onSelect((
                  unit: unit.uuid,
                  name: unit.name,
                  io: topic.uuid,
                  topic: topic.name,
                  creator: unit.creator,
                  ownerHash: _ownerHash,
                )),
              ),
          if (paged && (offset > 0 || _count > length))
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: CatalogPagination(
                language: language,
                count: _count,
                offset: offset,
                limit: length == 0 ? model.peerSearchLimit : length,
                onStep: (direction) => _page(direction, length),
              ),
            ),
        ],
      ],
    );
  }

  Widget _choice({
    required String id,
    required String label,
    required IconData icon,
    required VoidCallback onTap,
  }) => InkWell(
    key: ValueKey(id),
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
      child: Row(
        spacing: 10,
        children: [
          Icon(icon, size: 18, color: unitIoTone(widget.input)),
          Expanded(child: Text(label)),
          const Icon(Icons.chevron_right, size: 18, color: workspaceSecondary),
        ],
      ),
    ),
  );
}
