import 'package:flutter/material.dart';

import '../../app_model.dart';
import '../../app_scope.dart';
import '../../instances/instance.dart';
import '../../locale/languages.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';

class NetworkSearchSettings extends StatefulWidget {
  const NetworkSearchSettings({this.initialDeny, super.key});

  final bool? initialDeny;

  @override
  State<NetworkSearchSettings> createState() => _NetworkSearchSettingsState();
}

class _NetworkSearchSettingsState extends State<NetworkSearchSettings> {
  late bool? _deny = widget.initialDeny;
  var _offset = 0;
  String? _pending;
  String? _failure;

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final allowLabel = localized(language, 'Белый список', 'Allow list');
    final denyLabel = localized(language, 'Чёрный список', 'Deny list');
    final deny = _deny;
    final urls = deny == null ? const <String>[] : model.catalog();
    final offset = urls.isEmpty
        ? 0
        : _offset.clamp(
            0,
            ((urls.length - 1) ~/ catalogPageSize) * catalogPageSize,
          );
    return WorkspaceSurface(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              CatalogButton(
                label: model.vault.allow.isEmpty
                    ? '$allowLabel · ${localized(language, 'все', 'all')}'
                    : '$allowLabel · ${model.vault.allow.length}',
                icon: Icons.check_outlined,
                hint: 'allow',
                selected: deny == false,
                onPressed: _pending == null
                    ? () => _select(deny == false ? null : false)
                    : null,
              ),
              CatalogButton(
                label: '$denyLabel · ${model.vault.deny.length}',
                icon: Icons.block_outlined,
                hint: 'deny',
                selected: deny == true,
                onPressed: _pending == null
                    ? () => _select(deny == true ? null : true)
                    : null,
              ),
            ],
          ),
          if (deny != null)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final url in urls.skip(offset).take(catalogPageSize))
                  _instance(
                    model,
                    url,
                    deny: deny,
                    listed: (deny ? model.vault.deny : model.vault.allow)
                        .contains(url),
                  ),
              ],
            ),
          if (urls.length > catalogPageSize)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: CatalogPagination(
                language: language,
                offset: offset,
                limit: catalogPageSize,
                count: urls.length,
                busy: _pending != null,
                onStep: (direction) => setState(() {
                  _offset = offset + direction * catalogPageSize;
                }),
              ),
            ),
          if (_failure case final failure?)
            CatalogError(language: language, error: failure),
        ],
      ),
    );
  }

  Widget _instance(
    AppModel model,
    String url, {
    required bool deny,
    required bool listed,
  }) => CatalogButton(
    label: instanceHost(url),
    hint: deny ? 'deny-instance' : 'allow-instance',
    icon: listed ? Icons.check : Icons.circle_outlined,
    selected: listed,
    busy: _pending == url,
    onPressed: _pending == null
        ? () => _toggle(model, url, deny: deny, listed: listed)
        : null,
  );

  void _select(bool? deny) {
    setState(() {
      _deny = deny;
      _offset = 0;
      _failure = null;
    });
  }

  Future<void> _toggle(
    AppModel model,
    String url, {
    required bool deny,
    required bool listed,
  }) async {
    if (_pending != null) return;
    setState(() {
      _pending = url;
      _failure = null;
    });
    try {
      if (listed) {
        await model.forgetList(url, deny: deny);
      } else if (deny) {
        await model.denyInstance(url);
      } else {
        await model.allowInstance(url);
      }
    } catch (error) {
      if (mounted) setState(() => _failure = '$error');
    } finally {
      if (mounted) setState(() => _pending = null);
    }
  }
}
