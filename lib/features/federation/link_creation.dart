import 'package:flutter/material.dart';

import '../../app_model.dart';
import '../../federation/contract.dart';
import '../../instances/instance.dart';
import '../../instances/portrait.dart';
import '../../locale/failure.dart';
import '../../locale/languages.dart';
import '../units/units_chrome.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';
import 'contract_panel.dart';
import 'link_endpoint_picker.dart';

class UnitConnection extends StatefulWidget {
  const UnitConnection({
    required this.model,
    required this.onCreated,
    required this.onBusy,
    super.key,
  });

  final AppModel model;
  final ValueChanged<bool> onCreated, onBusy;

  @override
  State<UnitConnection> createState() => _UnitConnectionState();
}

enum _Remote { none, input, output }

class _UnitConnectionState extends State<UnitConnection> {
  late final String _url = widget.model.target!.url;
  late final String _token = widget.model.target!.token!;
  _Remote _remote = _Remote.none;
  PeerHead? _peer;
  LinkEndpoint? _output, _input;
  String? _failure, _conditionalPath;
  LinkContract? _contract;
  RemoteOutputProposal? _remoteProposal;
  bool _submitting = false;

  bool get _external => _remote != _Remote.none;
  bool get _fromPeer => _remote == _Remote.output;
  AppModel get _model => widget.model;
  bool get _sameSession =>
      _model.target?.url == _url && _model.target?.token == _token;
  String get _language => _model.vault.language;
  String _t(String ru, String en) => localized(_language, ru, en);

  void _edit(VoidCallback change) {
    if (_submitting) return;
    setState(() {
      change();
      _contract = null;
      _remoteProposal = null;
      _failure = _conditionalPath = null;
    });
  }

  void _mode(_Remote next) {
    if (_remote == next) return;
    _edit(() {
      if (_fromPeer || next == _Remote.output) _output = null;
      _input = null;
      _peer = null;
      _remote = next;
    });
  }

  bool get _requiresSignature =>
      _external ||
      _model.federationApiAvailable &&
          _input != null &&
          _input!.creator != _model.target?.userUuid;

  ContractEnd _destination(LinkEndpoint input) => (
    instance: _peer?.keyHash ?? _model.federationSummary?.keyHash ?? '',
    unit: input.unit,
    io: input.io,
    owner: input.ownerHash,
  );

  Future<void> _submit() async {
    final output = _output, input = _input;
    if (_submitting || output == null || input == null || !_sameSession) return;
    setState(() {
      _submitting = true;
      _failure = null;
    });
    widget.onBusy(true);
    final proposal = _requiresSignature;
    try {
      if (proposal) {
        final preview = _contract;
        if (preview == null) {
          if (_fromPeer) {
            _remoteProposal = await _model.prepareRemoteOutput(
              _peer!,
              unit: output.unit,
              output: output.io,
              inputUnit: input.unit,
              input: input.io,
            );
            _contract = _remoteProposal!.contract;
          } else {
            _contract = await _model.prepareContract(
              output.unit,
              output.io,
              _destination(input),
            );
          }
          return;
        }
        if (_fromPeer) {
          await _model.proposeRemoteOutput(_peer!, _remoteProposal!);
        } else {
          await _model.proposeConnection(preview, _destination(input));
        }
      } else {
        if (_conditionalPath == null) {
          final result = await _model.checkLinkCompatibility(
            outputUuid: output.io,
            inputUuid: input.io,
          );
          if (!mounted || !_sameSession) return;
          final path = result.path.isEmpty ? r'$' : result.path.join('.');
          if (!result.compatible) {
            final (ru, en) = _compatibilityIssue(result.issue);
            throw LocalFailure(
              'Выход и вход несовместимы. $path — $ru.',
              'Output and input are incompatible at $path ($en).',
            );
          }
          if (result.dependsOnValue) {
            _conditionalPath = path;
            return;
          }
        }
        await _model.createIoLink(outputUuid: output.io, inputUuid: input.io);
      }
      if (!mounted || !_sameSession) return;
      _input = _output = null;
      _conditionalPath = null;
      widget.onCreated(proposal);
    } catch (error) {
      if (mounted && _sameSession) _failure = '$error';
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
        widget.onBusy(false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final preview = _contract;
    final enabled =
        _sameSession &&
        _output != null &&
        _input != null &&
        (!_external ||
            _model.federationEnabled &&
                _model.trustedInstances.any(
                  (p) => p.uuid == _peer?.uuid && p.keyHash == _peer?.keyHash,
                ) &&
                (!_fromPeer || _model.outputSession(_peer!) != null));
    return PopScope(
      canPop: !_submitting,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          if (preview == null && _model.federationApiAvailable) _modes(),
          if (_external && !_model.federationEnabled)
            Text(
              _t(
                'Для внешних связей включите федерацию на инстансе.',
                'Enable federation on this instance to create external links.',
              ),
            )
          else ...[
            LayoutBuilder(
              builder: (context, bounds) {
                final output = _panel(false), input = _panel(true);
                if (bounds.maxWidth < 740) {
                  return Column(
                    spacing: 10,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [output, input],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 10,
                  children: [
                    Expanded(child: output),
                    const Padding(
                      padding: EdgeInsets.only(top: 22),
                      child: Icon(
                        Icons.arrow_forward,
                        color: workspaceSecondary,
                        size: 22,
                      ),
                    ),
                    Expanded(child: input),
                  ],
                );
              },
            ),
            if (preview != null) ...[
              Text(
                _t(
                  'Проверьте топики и отпечатки перед подписью. Связь заработает после подтверждения владельцем входа.',
                  'Check the topics and fingerprints before signing. The link becomes active when the input owner accepts.',
                ),
              ),
              ContractPanel(contract: preview, language: _language),
            ],
            if (_failure case final failure?)
              CatalogError(language: _language, error: failure),
            if (_conditionalPath case final path?)
              WorkspaceStatusText(
                tone: WorkspaceStatusTone.pending,
                label: _t(
                  'Вход получит только подходящие значения поля $path.',
                  'The input will receive only matching values at $path.',
                ),
              ),
            if (_output != null && _input != null)
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (preview != null)
                    CatalogButton(
                      label: _t('Назад', 'Back'),
                      hint: 'back',
                      onPressed: _submitting ? null : () => _edit(() {}),
                    ),
                  CatalogButton(
                    key: const ValueKey('link-submit'),
                    label: preview != null
                        ? _t('Подписать и отправить', 'Sign and send')
                        : _requiresSignature
                        ? _t('Проверить предложение', 'Review proposal')
                        : _conditionalPath != null
                        ? _t('Подтвердить создание', 'Confirm creation')
                        : _t('Создать связь', 'Create link'),
                    icon: preview == null ? Icons.link : Icons.draw_outlined,
                    hint: preview == null ? 'topic-link-add' : 'sign-contract',
                    primary: true,
                    busy: _submitting,
                    onPressed: enabled && !_submitting ? _submit : null,
                  ),
                ],
              ),
          ],
        ],
      ),
    );
  }

  Widget _modes() {
    Widget option(
      String label,
      _Remote remote,
      bool selected,
      IconData icon, {
      bool direction = false,
    }) => CatalogButton(
      label: label,
      selected: selected,
      icon: icon,
      hint: direction ? 'link-direction' : 'link-type',
      key: direction ? ValueKey('link-remote-${remote.name}') : null,
      onPressed: _submitting ? null : () => _mode(remote),
    );
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        option(
          _t('Внутренняя', 'Internal'),
          _Remote.none,
          !_external,
          Icons.dns_outlined,
        ),
        option(
          _t('Внешняя', 'External'),
          _external ? _remote : _Remote.input,
          _external,
          Icons.public,
        ),
        if (_external && _model.federationEnabled)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text(
                  _t('На другом инстансе', 'On another instance'),
                  style: const TextStyle(color: workspaceSecondary),
                ),
              ),
              option(
                _t('Выход', 'Output'),
                _Remote.output,
                _fromPeer,
                Icons.logout,
                direction: true,
              ),
              option(
                _t('Вход', 'Input'),
                _Remote.input,
                !_fromPeer,
                Icons.login,
                direction: true,
              ),
            ],
          ),
      ],
    );
  }

  Widget _panel(bool input) {
    final color = unitIoTone(input);
    final remote = _remote == (input ? _Remote.input : _Remote.output);
    final peer = remote ? _peer : null;
    final endpoint = input ? _input : _output;
    final ownOnly = _model.federationApiAvailable && (!input || _fromPeer);
    final label = input ? _t('Вход', 'Input') : _t('Выход', 'Output');
    final side = input ? 'input' : 'output';
    final editing = !_submitting && _contract == null;
    void select(LinkEndpoint? value) => _edit(() {
      if (input) {
        _input = value;
      } else {
        _output = value;
      }
    });
    return WorkspaceSurface(
      key: ValueKey('link-$side'),
      color: color.withValues(alpha: .62),
      padding: const EdgeInsets.all(14),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          spacing: 12,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              spacing: 8,
              children: [
                Icon(
                  input ? Icons.login : Icons.logout,
                  color: color,
                  size: 20,
                ),
                Text(
                  label,
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(color: color, fontWeight: FontWeight.w700),
                ),
                Expanded(
                  child: Text(
                    remote
                        ? peer?.label ??
                              _t('Выберите инстанс', 'Choose instance')
                        : instanceHost(_url),
                    textAlign: TextAlign.end,
                    style: const TextStyle(color: workspaceSecondary),
                  ),
                ),
                if (peer != null && editing)
                  CatalogButton(
                    label: _t('Сменить инстанс', 'Change instance'),
                    hint: 'link-instance',
                    iconOnly: true,
                    icon: Icons.swap_horiz,
                    onPressed: () => _edit(() {
                      _peer = null;
                      if (input) {
                        _input = null;
                      } else {
                        _output = null;
                      }
                    }),
                  ),
              ],
            ),
            if (remote && peer == null)
              LinkInstancePicker(
                input: input,
                onSelect: (value) => _edit(() => _peer = value),
              )
            else if (endpoint != null)
              Row(
                spacing: 8,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 4,
                      children: [
                        Text(
                          endpoint.name,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 18,
                          ),
                        ),
                        Text(endpoint.topic, style: TextStyle(color: color)),
                      ],
                    ),
                  ),
                  if (editing)
                    CatalogButton(
                      key: ValueKey('link-change-$side'),
                      label: _t('Изменить', 'Change'),
                      hint: 'link-change-end',
                      iconOnly: true,
                      icon: Icons.edit_outlined,
                      onPressed: () => select(null),
                    ),
                ],
              )
            else
              LinkEndpointPicker(
                key: ValueKey((side, peer?.uuid, peer?.keyHash, ownOnly)),
                input: input,
                peer: peer,
                ownOnly: ownOnly,
                onSelect: select,
              ),
          ],
        ),
      ),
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
