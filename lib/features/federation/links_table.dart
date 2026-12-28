import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_model.dart';
import '../../app_scope.dart';
import '../../federation/contract.dart';
import '../../federation/directory.dart';
import '../../hive/hint.dart';
import '../../instances/portrait.dart';
import '../../locale/languages.dart';
import '../../navigation/browser_tab.dart';
import '../units/units_chrome.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';

class LinksTable extends StatelessWidget {
  const LinksTable({
    required this.rows,
    required this.names,
    required this.onAction,
    super.key,
  });

  final List<Connection> rows;
  final Map<String, String> names;
  final void Function(Connection, String)? onAction;

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final actionWidth = rows.any((l) => l.canSend && model.federationEnabled)
        ? 144.0
        : rows.any((l) => l.contract != null)
        ? 94.0
        : 44.0;
    return WorkspaceSurface(
      child: Material(
        type: MaterialType.transparency,
        child: LayoutBuilder(
          builder: (context, bounds) {
            final wide = bounds.maxWidth >= 720 * scale + actionWidth;

            Widget columns(
              Widget output,
              Widget input,
              Widget type,
              Widget status,
              Widget actions, {
              bool header = false,
            }) {
              final endpoints = Row(
                spacing: wide ? 12 : 6,
                children: [
                  Expanded(child: output),
                  SizedBox(
                    width: 20,
                    child: header
                        ? null
                        : const Icon(
                            Icons.arrow_forward,
                            size: 18,
                            color: workspaceSecondary,
                          ),
                  ),
                  Expanded(child: input),
                ],
              );
              if (!wide) {
                return Column(
                  children: [
                    endpoints,
                    Row(
                      spacing: 8,
                      children: [
                        Expanded(
                          child: Wrap(
                            spacing: 12,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [type, status],
                          ),
                        ),
                        actions,
                      ],
                    ),
                  ],
                );
              }
              return Row(
                spacing: 12,
                children: [
                  Expanded(child: endpoints),
                  SizedBox(width: 130 * scale, child: type),
                  SizedBox(width: 162 * scale, child: status),
                  SizedBox(width: actionWidth, child: actions),
                ],
              );
            }

            Widget heading(String label, {Color color = workspaceSecondary}) =>
                Semantics(
                  header: true,
                  child: Text(
                    label,
                    style: TextStyle(color: color, fontWeight: FontWeight.w700),
                  ),
                );

            Widget row(Connection link) {
              final remote = link.incoming
                  ? link.contract?.output
                  : link.contract?.input;
              final peer = model.federationPeers
                  .where((p) => p.keyHash == remote?.instance)
                  .firstOrNull;
              final available =
                  !link.external ||
                  model.federationEnabled && peer?.trusted == true;
              final external = link.external;
              final type = external
                  ? t('Внешняя', 'External')
                  : t('Внутренняя', 'Internal');
              final typeColor = external
                  ? const Color(0xFFFFB74D)
                  : const Color(0xFF91C4FF);
              final pending = link.pending;
              final active = available && link.status == 'Active';
              final tone = pending
                  ? WorkspaceStatusTone.pending
                  : active
                  ? WorkspaceStatusTone.success
                  : WorkspaceStatusTone.warning;
              final state = pending
                  ? t('Ожидает подписи', 'Awaiting signature')
                  : active
                  ? t('Активна', 'Active')
                  : t('Неактивна', 'Inactive');

              Widget endpoint(bool input) {
                final local = !external || input == link.incoming;
                final unit = input ? link.inputUnit : link.outputUnit;
                final io = input ? link.input : link.output;
                final unitName = input
                    ? link.inputUnitName
                    : link.outputUnitName;
                final topicName = input
                    ? link.inputTopicName
                    : link.outputTopicName;
                Widget captionFor(String? resolvedUnit, String? resolvedTopic) {
                  final device =
                      resolvedUnit ??
                      unitName ??
                      (local ? names[unit] : peer?.label) ??
                      '${t('Аппарат', 'Device')} · ${shortFingerprint(unit)}';
                  final topic =
                      resolvedTopic ??
                      topicName ??
                      '${t('ID топика', 'Topic ID')} · ${shortFingerprint(io)}';
                  final role = input
                      ? t('Вход', 'Input')
                      : t('Выход', 'Output');
                  final location = local
                      ? '/units/$unit/io/$io'
                      : peer == null
                      ? null
                      : '/peers/view/${peer.uuid}';
                  final color = unitIoTone(input);
                  final caption = '$role · $device\n$topic';
                  return BrowserTabTarget(
                    location: location,
                    child: HintTarget(
                      id: local ? 'link-topic' : 'federation-peer',
                      title: caption,
                      color: color,
                      preferHintOnText: true,
                      child: Tooltip(
                        message:
                            '$caption\n${t('ID аппарата', 'Device ID')} · $unit\n${t('ID топика', 'Topic ID')} · $io',
                        child: InkWell(
                          onTap: location == null
                              ? null
                              : () => context.push(location),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 5),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  device,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: color,
                                    fontWeight: FontWeight.w700,
                                    height: 1.25,
                                    fontSize: 16,
                                  ),
                                ),
                                Text(
                                  topic,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    height: 1.3,
                                    fontSize: 14,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }

                if (!local &&
                    available &&
                    peer != null &&
                    remote != null &&
                    topicName == null) {
                  return _RemoteNames(
                    key: ValueKey((link, peer.uuid)),
                    peer: peer,
                    end: remote,
                    input: input,
                    caption: captionFor,
                  );
                }
                return captionFor(null, null);
              }

              Widget action(
                String id,
                String label,
                String hint,
                IconData icon,
              ) => CatalogButton(
                key: ValueKey('link-$id:${link.uuid}'),
                label: label,
                hint: hint,
                icon: icon,
                iconOnly: true,
                danger: id == 'remove',
                primary: id == 'accept',
                onPressed: onAction == null ? null : () => onAction!(link, id),
              );

              final actions = Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.end,
                spacing: 6,
                children: [
                  if (link.canAccept && available)
                    action(
                      'accept',
                      t('Проверить и принять', 'Review and accept'),
                      'accept-link',
                      Icons.draw_outlined,
                    )
                  else if (link.contract != null)
                    action(
                      'view',
                      t('Контракт', 'Contract'),
                      'view-contract',
                      Icons.article_outlined,
                    ),
                  if (link.canSend && available)
                    action(
                      'send',
                      t('Отправить повторно', 'Resend'),
                      'resend-link',
                      Icons.send_outlined,
                    ),
                  action(
                    'remove',
                    link.canAccept
                        ? t('Отклонить', 'Decline')
                        : t('Удалить', 'Delete'),
                    'topic-link-remove',
                    Icons.delete_outline,
                  ),
                ],
              );

              return Padding(
                key: ValueKey('connection:${link.uuid}'),
                padding: EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    columns(
                      endpoint(false),
                      endpoint(true),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            type,
                            style: TextStyle(
                              color: typeColor,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (link.contract != null)
                            Text(
                              link.incoming
                                  ? t('Входящая', 'Incoming')
                                  : t('Исходящая', 'Outgoing'),
                              style: const TextStyle(
                                color: workspaceSecondary,
                                fontSize: 14,
                              ),
                            ),
                        ],
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 6,
                        children: [
                          Icon(Icons.circle, size: 8, color: tone.color),
                          Flexible(
                            child: WorkspaceStatusText(
                              label: state,
                              tone: tone,
                            ),
                          ),
                        ],
                      ),
                      actions,
                    ),
                    if (link.error case final error? when error.isNotEmpty)
                      CatalogError(language: language, error: error),
                  ],
                ),
              );
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (wide)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: columns(
                      heading(t('Выход', 'Output'), color: unitIoTone(false)),
                      heading(t('Вход', 'Input'), color: unitIoTone(true)),
                      heading(t('Тип', 'Type')),
                      heading(t('Состояние', 'Status')),
                      const SizedBox.shrink(),
                      header: true,
                    ),
                  ),
                for (final link in rows) ...[
                  if (wide || link != rows.first)
                    const Divider(height: 1, color: workspaceBorder),
                  row(link),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

/// A remote device is resolved only on request, never while paging the list.
class _RemoteNames extends StatefulWidget {
  const _RemoteNames({
    required this.peer,
    required this.end,
    required this.input,
    required this.caption,
    super.key,
  });
  final PeerHead peer;
  final ContractEnd end;
  final bool input;
  final Widget Function(String?, String?) caption;

  @override
  State<_RemoteNames> createState() => _RemoteNamesState();
}

class _RemoteNamesState extends State<_RemoteNames> {
  bool _loading = false, _failed = false;
  String? _device, _topic;

  Future<void> _resolve() async {
    final model = AppScope.of(context);
    final end = widget.end, peer = widget.peer.uuid;
    setState(() => _loading = true);
    try {
      final (units, ios) = await (
        model.peerUnits(peer, end.unit, 0),
        model.peerTopics(peer, end.unit),
      ).wait;
      if (!mounted) return;
      final device = units.rows.where((u) => u.uuid == end.unit).firstOrNull;
      final topic = ios.topics
          .where(
            (io) =>
                io.uuid == end.io &&
                io.type == (widget.input ? 'Input' : 'Output'),
          )
          .firstOrNull;
      if (device == null ||
          topic == null ||
          ios.owner != end.owner ||
          model.peerById(peer)?.keyHash != end.instance) {
        throw invalidContract;
      }
      _device = device.name;
      _topic = topic.name;
    } catch (_) {
      _failed = true;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    if (_device != null) {
      return widget.caption(_device, '$_topic · ${widget.peer.label}');
    }
    return Row(
      children: [
        Expanded(child: widget.caption(null, null)),
        CatalogButton(
          key: ValueKey('resolve:${widget.end.io}'),
          label: _failed
              ? localized(
                  language,
                  'Не удалось получить имена. Повторить',
                  'Could not load names. Retry',
                )
              : localized(
                  language,
                  'Показать аппарат и топик',
                  'Show device and topic',
                ),
          hint: 'link-resolve',
          iconOnly: true,
          busy: _loading,
          danger: _failed,
          icon: _failed ? Icons.refresh : Icons.manage_search,
          onPressed: _loading ? null : _resolve,
        ),
      ],
    );
  }
}
