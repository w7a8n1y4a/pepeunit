import 'package:flutter/material.dart';

import '../../app_model.dart';
import '../../app_scope.dart';
import '../../federation/contract.dart';
import '../../federation/directory.dart';
import '../../instances/instance.dart';
import '../../instances/portrait.dart';
import '../../locale/languages.dart';
import '../federation/contract_panel.dart';
import '../federation/peer_search.dart';
import '../../units/unit.dart';
import '../../units/unit_view.dart';
import '../paged_search.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_dialog.dart';
import '../workspace/workspace_page.dart';

Future<bool> showUnitConnection(
  BuildContext context, {
  UnitIo? fixed,
  String? unitName,
  Unit? startingUnit,
  RemoteInput? remoteInput,
}) async {
  final model = AppScope.of(context);
  if (!model.signedIn) return false;
  return await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _UnitConnectionDialog(
          model: model,
          fixed: fixed,
          unitName: unitName,
          startingUnit: startingUnit,
          remoteInput: remoteInput,
        ),
      ) ??
      false;
}

typedef _Endpoint = ({UnitIo io, String? unitName, String unitUuid});

class _UnitConnectionDialog extends StatefulWidget {
  const _UnitConnectionDialog({
    required this.model,
    this.fixed,
    this.unitName,
    this.startingUnit,
    this.remoteInput,
  });

  final AppModel model;
  final UnitIo? fixed;
  final String? unitName;
  final Unit? startingUnit;
  final RemoteInput? remoteInput;

  @override
  State<_UnitConnectionDialog> createState() => _UnitConnectionDialogState();
}

class _UnitConnectionDialogState extends State<_UnitConnectionDialog> {
  late final String? _instance;
  late final String? _token;
  late bool? _selectInput;
  late _Endpoint? _output = _fixed(false);
  late _Endpoint? _input = _fixed(true);
  String? _failure;
  String? _conditionalPath;
  late RemoteInput? _remote = widget.remoteInput;
  late PeerHead? _peer = widget.remoteInput?.peer;
  LinkContract? _contract;
  bool _choosingPeer = false;
  String _peerQuery = '';
  bool _submitting = false;

  _Endpoint? _fixed(bool input) {
    final io = widget.fixed;
    return io != null && io.input == input
        ? (io: io, unitName: widget.unitName, unitUuid: io.unitUuid)
        : null;
  }

  bool get _sameSession =>
      widget.model.target?.url == _instance &&
      widget.model.target?.token == _token;
  String get _language => widget.model.vault.language;
  String _t(String ru, String en) => localized(_language, ru, en);

  @override
  void initState() {
    super.initState();
    // Capture the active session before the dialog starts opening pickers.
    _instance = widget.model.target?.url;
    _token = widget.model.target?.token;
    final device = widget.startingUnit;
    _selectInput =
        widget.fixed?.input == false ||
        device != null &&
            widget.model.federationApiAvailable &&
            device.creatorUuid != widget.model.target?.userUuid;
  }

  void _select(bool input, Unit unit, UnitIo io) {
    if (!_sameSession) return;
    setState(() {
      final endpoint = (io: io, unitName: unit.name, unitUuid: unit.uuid);
      if (input) {
        _input = endpoint;
        _remote = null;
      } else {
        _output = endpoint;
      }
      _selectInput = _output == null
          ? false
          : _input == null && _remote == null
          ? true
          : null;
      _failure = _conditionalPath = null;
    });
  }

  ContractEnd? get _contractInput {
    final remote = _remote;
    if (remote != null) return inputEnd(remote);
    final local = _input;
    final model = widget.model;
    if (local == null ||
        !model.federationApiAvailable ||
        local.io.creatorUuid == model.target?.userUuid) {
      return null;
    }
    return (
      instance: model.federationSummary?.keyHash ?? '',
      unit: local.unitUuid,
      io: local.io.uuid,
      owner: '',
    );
  }

  Future<void> _submit() async {
    final output = _output?.io.uuid;
    final remote = _remote;
    final input = remote?.io.uuid ?? _input?.io.uuid;
    if (_submitting || output == null || input == null || !_sameSession) return;
    setState(() {
      _submitting = true;
      _failure = null;
    });
    try {
      final destination = _contractInput;
      if (destination != null) {
        final preview = _contract;
        if (preview == null) {
          final contract = await widget.model.prepareContract(
            _output!.unitUuid,
            output,
            destination,
          );
          if (mounted && _sameSession) setState(() => _contract = contract);
          return;
        }
        await widget.model.proposeConnection(preview, destination);
        if (mounted && _sameSession) Navigator.of(context).pop(true);
        return;
      }
      if (_conditionalPath == null) {
        final result = await widget.model.checkLinkCompatibility(
          outputUuid: output,
          inputUuid: input,
        );
        if (!mounted || !_sameSession) return;
        final path = result.path.isEmpty ? r'$' : result.path.join('.');
        if (!result.compatible) {
          final (ru, en) = _compatibilityIssue(result.issue);
          setState(() {
            _failure = _t(
              'Выход и вход несовместимы. $path — $ru.',
              'Output and input are incompatible at $path ($en).',
            );
          });
          return;
        }
        if (result.dependsOnValue) {
          setState(() => _conditionalPath = path);
          return;
        }
      }
      await widget.model.createIoLink(outputUuid: output, inputUuid: input);
      if (mounted && _sameSession) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted && _sameSession) setState(() => _failure = '$error');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) =>
      PopScope(canPop: !_submitting, child: _dialog());

  Widget _dialog() {
    final proposal = _contract;
    final chooseInput = _selectInput == true;
    final canPickPeer = chooseInput && widget.model.federationEnabled;
    final peer = _peer;
    final canSubmit =
        !_submitting &&
        _output != null &&
        (_input != null || _remote != null) &&
        _selectInput == null &&
        _sameSession;
    return WorkspaceDialog(
      title: proposal == null
          ? _t('Связать топики', 'Connect topics')
          : _t('Проверить предложение', 'Review proposal'),
      width: 820,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          if (proposal == null) ...[
            LayoutBuilder(
              builder: (_, bounds) {
                final output = _section(false, _output);
                final input = _section(true, _input);
                return bounds.maxWidth >= 600
                    ? Row(
                        spacing: 10,
                        children: [
                          Expanded(child: output),
                          Expanded(child: input),
                        ],
                      )
                    : Column(spacing: 8, children: [output, input]);
              },
            ),
            if (canPickPeer)
              CatalogButton(
                label: peer?.label ?? instanceHost(_instance!),
                icon: Icons.dns_outlined,
                hint: 'choose-input-instance',
                selected: _choosingPeer,
                onPressed: () => setState(() {
                  _choosingPeer = !_choosingPeer;
                  _peerQuery = '';
                }),
              ),
            if (canPickPeer && _choosingPeer) ...[
              CatalogSearchField(
                label: _t('Инстанс или отпечаток', 'Instance or fingerprint'),
                value: _peerQuery,
                onChanged: (value) => setState(() => _peerQuery = value),
              ),
              for (final option in <PeerHead?>[
                null,
                ...widget.model.trustedInstances,
              ])
                if ([
                      option?.label ?? instanceHost(_instance!),
                      option?.keyHash ?? '',
                    ]
                    .join(' ')
                    .toLowerCase()
                    .contains(_peerQuery.trim().toLowerCase()))
                  ListTile(
                    key: ValueKey('input-instance:${option?.uuid}'),
                    title: Text(option?.label ?? instanceHost(_instance!)),
                    subtitle: Text(
                      option == null
                          ? _t('Мой инстанс', 'My instance')
                          : shortFingerprint(option.keyHash),
                    ),
                    selected: option?.uuid == peer?.uuid,
                    onTap: () => setState(() {
                      _peer = option;
                      _choosingPeer = false;
                      _input = null;
                      _remote = null;
                      _conditionalPath = _failure = null;
                    }),
                  ),
            ] else if (canPickPeer && peer != null)
              PeerSearch(
                key: ValueKey(peer.uuid),
                peer: peer,
                inputsOnly: true,
                onInput: (input) => setState(() {
                  _input = null;
                  _remote = input;
                  _selectInput = _output == null ? false : null;
                  _conditionalPath = _failure = null;
                }),
              )
            else if (_selectInput case final input?)
              _EndpointPicker(
                key: ValueKey(input),
                input: input,
                initialUnit:
                    _output == null && _input == null && _remote == null
                    ? widget.startingUnit
                    : null,
                language: _language,
                onSelected: (unit, io) => _select(input, unit, io),
              ),
          ] else ...[
            Text(
              _t(
                'Проверьте оба топика и отпечатки. Подпись отправит предложение владельцу входа.',
                'Review both topics and fingerprints. Signing sends the proposal to the input owner.',
              ),
            ),
            ContractPanel(contract: proposal, language: _language),
          ],
          if (_failure case final failure?)
            CatalogError(language: _language, error: failure),
          if (_conditionalPath case final path?)
            Text(
              _t(
                'Вход получит только подходящие значения поля $path.',
                'The input will receive only matching values at $path.',
              ),
            ),
          if (_submitting) const LinearProgressIndicator(minHeight: 2),
        ],
      ),
      actions: [
        CatalogButton(
          label: _t('Отмена', 'Cancel'),
          hint: 'button-close',
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
        ),
        if (proposal != null)
          CatalogButton(
            label: _t('Назад', 'Back'),
            hint: 'back',
            onPressed: _submitting
                ? null
                : () => setState(() {
                    _contract = null;
                    _failure = null;
                  }),
          ),
        CatalogButton(
          label: proposal != null
              ? _t('Подписать и отправить', 'Sign and send')
              : _contractInput == null
              ? _t('Создать связь', 'Create link')
              : _t('Проверить предложение', 'Review proposal'),
          icon: proposal == null ? Icons.link : Icons.draw_outlined,
          hint: proposal == null ? 'topic-link-add' : 'sign-contract',
          primary: true,
          onPressed: canSubmit ? _submit : null,
        ),
      ],
    );
  }

  Widget _section(bool input, _Endpoint? endpoint) {
    final label = input ? _t('Вход', 'Input') : _t('Выход', 'Output');
    final fixed = widget.fixed?.input == input;
    final remote = input ? _remote : null;
    return WorkspaceSurface(
      child: ListTile(
        dense: true,
        leading: Icon(input ? Icons.input : Icons.output, size: 20),
        title: Text(label),
        subtitle: Text(
          remote != null
              ? [
                  remote.peer.label,
                  remote.unit.name,
                  remote.io.name,
                ].join(' · ')
              : endpoint == null
              ? _t('Выбрать аппарат и топик', 'Choose device and topic')
              : [
                  if (widget.model.federationApiAvailable)
                    instanceHost(_instance!),
                  ?endpoint.unitName,
                  endpoint.io.topic,
                ].join(' · '),
        ),
        trailing: fixed
            ? const Icon(Icons.lock_outline, size: 16)
            : const Icon(Icons.chevron_right, size: 20),
        onTap: fixed || _submitting
            ? null
            : () => setState(() {
                _selectInput = input;
                _choosingPeer = false;
                _failure = _conditionalPath = null;
              }),
      ),
    );
  }
}

class _EndpointPicker extends StatefulWidget {
  const _EndpointPicker({
    required this.input,
    required this.language,
    required this.onSelected,
    this.initialUnit,
    super.key,
  });

  final bool input;
  final String language;
  final Unit? initialUnit;
  final void Function(Unit, UnitIo) onSelected;

  @override
  State<_EndpointPicker> createState() => _EndpointPickerState();
}

class _EndpointPickerState extends State<_EndpointPicker>
    with PagedSearch<_EndpointPicker> {
  late Unit? _unit = widget.initialUnit;
  String _query = '';
  bool _mine = true;
  int _count = 0;
  List<Unit> _units = const [];
  List<UnitIo> _topics = const [];

  String _t(String ru, String en) => localized(widget.language, ru, en);

  @override
  int scopeOf(_EndpointPicker widget) => 0;

  void _switchUnit(Unit? unit) {
    setState(() {
      _unit = unit;
      _query = '';
      _count = 0;
      _units = const [];
      _topics = const [];
    });
    retune();
  }

  @override
  Future<VoidCallback> fetch(AppModel model) async {
    final limit = model.cappedLimit(catalogPageSize);
    final unit = _unit;
    final direction = widget.input ? 'Input' : 'Output';
    if (unit == null) {
      final page = await model.listUnits(
        offset: offset,
        limit: limit,
        query: UnitQuery()
          ..text = _query.trim()
          ..owner = _mine ? 'mine' : 'all',
      );
      return () {
        _count = page.count;
        _units = page.units;
      };
    }
    final page = await model.searchIos(
      offset: offset,
      limit: limit,
      search: _query.trim(),
      unitUuid: unit.uuid,
      types: [direction],
    );
    return () {
      _count = page.count;
      _topics = page.ios;
    };
  }

  @override
  Widget build(BuildContext context) {
    final limit = AppScope.of(context).cappedLimit(catalogPageSize);
    final unit = _unit;
    return Column(
      spacing: 6,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (unit != null)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: CatalogButton(
              label: unit.name,
              icon: Icons.arrow_back,
              hint: 'back',
              onPressed: () => _switchUnit(null),
            ),
          ),
        CatalogToolbar(
          search: CatalogSearchField(
            key: ValueKey(unit?.uuid),
            label: unit == null
                ? _t('Поиск аппарата', 'Find device')
                : _t('Поиск по топику', 'Search by topic'),
            value: _query,
            onChanged: (value) {
              _query = value;
              searchLater();
            },
          ),
          controls: [
            if (unit == null &&
                (widget.input || !AppScope.of(context).federationApiAvailable))
              CatalogButton(
                label: _t('Мои аппараты', 'My devices'),
                icon: _mine ? Icons.check : Icons.circle_outlined,
                hint: 'io-link-mine',
                selected: _mine,
                onPressed: () {
                  setState(() => _mine = !_mine);
                  retune();
                },
              ),
          ],
          pagination: _count > limit
              ? CatalogPagination(
                  language: widget.language,
                  offset: offset,
                  limit: limit,
                  count: _count,
                  busy: loading,
                  onStep: (direction) => step(
                    direction,
                    limit: limit,
                    count: _count,
                    capacity: limit,
                  ),
                )
              : null,
        ),
        if (loading) const LinearProgressIndicator(minHeight: 2),
        if (failure case final error?)
          CatalogError(language: widget.language, error: error, retry: load),
        if (!loading && failure == null && _count == 0)
          Text(
            unit == null
                ? _t('Аппараты не найдены.', 'No devices found.')
                : _t('Топики не найдены.', 'No topics found.'),
          ),
        if (unit == null)
          for (final device in _units)
            ListTile(
              key: ValueKey('connection-unit:${device.uuid}'),
              dense: true,
              title: Text(device.name),
              trailing: const Icon(Icons.chevron_right, size: 20),
              onTap: loading ? null : () => _switchUnit(device),
            )
        else
          for (final io in _topics)
            ListTile(
              key: ValueKey('connection-topic:${io.uuid}'),
              dense: true,
              title: Text(io.topic),
              trailing: const Icon(Icons.chevron_right, size: 20),
              onTap: loading ? null : () => widget.onSelected(unit, io),
            ),
      ],
    );
  }
}

(String, String) _compatibilityIssue(String? issue) => switch (issue) {
  'type' => ('разные типы', 'different types'),
  'nullable' => ('вход не принимает null', 'the input rejects null'),
  'unit' => ('разные единицы измерения', 'different units of measurement'),
  'range' => ('разные диапазоны', 'different ranges'),
  'length' => ('разные ограничения длины', 'different length limits'),
  'required_field' => ('нет обязательного поля', 'a required field is missing'),
  'extra_field' => ('лишнее поле', 'an extra field is present'),
  'variant' => ('несовместимые варианты', 'incompatible variants'),
  'enum' => ('разные наборы значений', 'different allowed values'),
  _ => ('проверьте контракт поля', 'check the field contract'),
};
