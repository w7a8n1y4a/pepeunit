import 'package:flutter/material.dart';

import '../../app_model.dart';
import '../../app_scope.dart';
import '../../federation/directory.dart';
import '../../instances/portrait.dart';
import '../../locale/failure.dart';
import '../../locale/languages.dart';
import '../network/network_row_avatar.dart';
import '../paged_search.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';

/// Both the instance browser and the input selector use this directory. The
/// selected peer only identifies a row on the user's own instance.
class PeerSearch extends StatefulWidget {
  const PeerSearch({
    required this.peer,
    required this.onInput,
    this.inputsOnly = false,
    super.key,
  });

  final PeerHead peer;
  final ValueChanged<RemoteInput> onInput;
  final bool inputsOnly;

  @override
  State<PeerSearch> createState() => _PeerSearchState();
}

class _PeerSearchState extends State<PeerSearch> with PagedSearch<PeerSearch> {
  bool _users = false, _byIo = false;
  String _text = '', _repository = '';
  PeerUser? _creator;
  PeerUnit? _unit;
  PeerTopics? _topics;
  List<PeerUnit> _devices = const [];
  List<PeerUser> _people = const [];
  int _count = 0;
  final _previous = <int>[];

  @override
  int scopeOf(PeerSearch widget) => 0;

  @override
  bool canLoad(AppModel model) =>
      model.federationEnabled &&
      model.peerById(widget.peer.uuid)?.trusted == true;

  void _switch({bool users = false, PeerUser? creator, PeerUnit? unit}) {
    setState(() {
      _users = users;
      _creator = creator;
      _unit = unit;
      _topics = null;
      _text = _repository = '';
      _byIo = false;
      _people = const [];
      _devices = const [];
      _count = 0;
      _previous.clear();
    });
    retune();
  }

  @override
  Future<VoidCallback> fetch(AppModel model) async {
    final peer = widget.peer.uuid;
    final unit = _unit;
    final creator = _creator;
    if (unit != null) {
      final result = await model.peerTopics(peer, unit.uuid);
      if (result.topics.isNotEmpty &&
          (!isFingerprint(result.owner) ||
              creator != null && creator.owner != result.owner)) {
        throw const LocalFailure(
          'Владелец топика не совпадает с выбранным пользователем.',
          'The topic owner does not match the selected user.',
        );
      }
      return () => _topics = result;
    }
    if (_users) {
      final page = await model.peerUsers(peer, _text, offset);
      return () {
        _count = page.count;
        _people = page.rows;
      };
    }
    final page = await model.peerUnits(
      peer,
      _text,
      offset,
      creator: creator?.uuid,
      repository: _repository.trim().isEmpty ? null : _repository.trim(),
      byIo: _byIo,
    );
    return () {
      _count = page.count;
      _devices = page.rows;
    };
  }

  void _changed() {
    _previous.clear();
    searchLater();
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    final creator = _creator;
    final unit = _unit;
    final users = t('Пользователи', 'Users');
    final units = t('Аппараты', 'Units');
    final length = _users ? _people.length : _devices.length;
    return Column(
      spacing: 10,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            CatalogButton(
              label: units,
              icon: Icons.devices,
              hint: 'peer-units',
              selected: !_users && unit == null,
              onPressed: () => _switch(),
            ),
            CatalogButton(
              label: users,
              icon: Icons.person_search_outlined,
              hint: 'peer-users',
              selected: _users,
              onPressed: () => _switch(users: true),
            ),
            if (creator != null)
              CatalogButton(
                label: creator.label,
                icon: Icons.close,
                hint: 'clear-owner',
                onPressed: () => _switch(),
              ),
            if (unit != null)
              CatalogButton(
                label: unit.name,
                icon: Icons.arrow_back,
                hint: 'back',
                onPressed: () => _switch(creator: creator),
              ),
          ],
        ),
        if (unit == null)
          CatalogPage(
            embedded: true,
            title: _users ? users : units,
            language: language,
            busy: loading,
            failure: failure,
            retry: load,
            search: CatalogSearchField(
              key: ValueKey((_users, creator?.uuid, _byIo)),
              fieldKey: const ValueKey('peer-query'),
              label: _users
                  ? t(
                      'Логин, UUID или отпечаток',
                      'Login, UUID or key fingerprint',
                    )
                  : _byIo
                  ? t('UUID топика или ссылка', 'Topic UUID or link')
                  : t('Имя, UUID или ссылка', 'Name, UUID or link'),
              value: _text,
              onChanged: (value) {
                _text = value;
                _changed();
              },
            ),
            filters: [
              if (!_users) ...[
                CatalogSearchField(
                  fieldKey: const ValueKey('peer-repository'),
                  value: _repository,
                  label: t('URL репозитория', 'Repository URL'),
                  onChanged: (value) {
                    _repository = value;
                    _changed();
                  },
                ),
                CatalogButton(
                  label: t('По UUID топика', 'By topic UUID'),
                  icon: _byIo ? Icons.check : Icons.circle_outlined,
                  selected: _byIo,
                  hint: 'topic-filter',
                  onPressed: () {
                    setState(() => _byIo = !_byIo);
                    _previous.clear();
                    retune();
                  },
                ),
              ],
            ],
            pagination:
                _count > model.peerSearchLimit || offset > 0 || _count > length
                ? CatalogPagination(
                    language: language,
                    offset: offset,
                    limit: length == 0 ? model.peerSearchLimit : length,
                    count: _count,
                    busy: loading,
                    onStep: (direction) {
                      if (direction > 0 &&
                          length > 0 &&
                          offset + length < _count) {
                        _previous.add(offset);
                        offset += length;
                      } else if (direction < 0 && _previous.isNotEmpty) {
                        offset = _previous.removeLast();
                      } else {
                        return;
                      }
                      load();
                    },
                  )
                : null,
            results: loading || failure != null || length == 0
                ? null
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 6,
                    children: [
                      if (_users)
                        for (final user in _people)
                          WorkspaceSurface(
                            child: ListTile(
                              key: ValueKey('peer-user:${user.uuid}'),
                              leading: NetworkRowAvatar(
                                size: 44,
                                image: user.image,
                                icon: 'assets/icons/objects/users.svg',
                              ),
                              title: Text(user.label),
                              subtitle: Text(
                                '${user.uuid}\n${shortFingerprint(user.owner)}',
                              ),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => _switch(creator: user),
                            ),
                          )
                      else
                        for (final device in _devices)
                          WorkspaceSurface(
                            child: ListTile(
                              key: ValueKey('peer-unit:${device.uuid}'),
                              leading: NetworkRowAvatar(
                                size: 44,
                                image: device.image,
                                icon: 'assets/icons/sections/micro.svg',
                              ),
                              title: Text(device.name),
                              subtitle: Text(
                                [
                                  ?device.repo,
                                  device.offline
                                      ? t('Не в сети', 'Offline')
                                      : t('В сети', 'Online'),
                                  device.uuid,
                                ].join(' · '),
                              ),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () =>
                                  _switch(creator: creator, unit: device),
                            ),
                          ),
                    ],
                  ),
          )
        else ...[
          if (loading) const LinearProgressIndicator(minHeight: 2),
          if (failure case final error?)
            CatalogError(language: language, error: error, retry: load),
          if (_topics case final topics?) ...[
            if (topics.owner.isNotEmpty) ...[
              Text(
                t('Отпечаток владельца', 'Owner fingerprint'),
                style: Theme.of(context).textTheme.labelLarge,
              ),
              SelectableText(topics.owner),
            ],
            if (!topics.topics.any(
              (io) => !widget.inputsOnly || io.type == 'Input',
            ))
              Text(t('Нет доступных топиков.', 'No available topics.')),
            for (final io in topics.topics)
              if (!widget.inputsOnly || io.type == 'Input')
                WorkspaceSurface(
                  child: ListTile(
                    key: ValueKey('peer-topic:${io.uuid}'),
                    title: Text(io.name),
                    subtitle: Text('${io.type} · ${io.uuid}'),
                    trailing: io.type == 'Input'
                        ? CatalogButton(
                            label: widget.inputsOnly
                                ? t('Выбрать вход', 'Select input')
                                : t('Подключить выход', 'Connect an output'),
                            icon: Icons.link,
                            hint: 'topic-link-add',
                            iconOnly: true,
                            primary: true,
                            onPressed: () => widget.onInput((
                              peer: widget.peer,
                              unit: unit,
                              io: io,
                              owner: topics.owner,
                            )),
                          )
                        : null,
                  ),
                ),
          ],
        ],
      ],
    );
  }
}
