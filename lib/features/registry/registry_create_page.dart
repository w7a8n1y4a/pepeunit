import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_scope.dart';
import '../../hive/hint.dart';
import '../../locale/languages.dart';
import '../../navigation/back.dart';
import '../../registry/registry_view.dart';
import '../../registry/repo.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';
import 'registry_chrome.dart';

class RegistryCreatePage extends StatefulWidget {
  const RegistryCreatePage({super.key});

  @override
  State<RegistryCreatePage> createState() => _RegistryCreatePageState();
}

class _RegistryCreatePageState extends State<RegistryCreatePage> {
  final _url = TextEditingController();
  final _username = TextEditingController();
  final _token = TextEditingController();
  var _platform = 'Gitlab';
  var _public = true;
  String? _failure;
  var _busy = false;

  @override
  void dispose() {
    _url.dispose();
    _username.dispose();
    _token.dispose();
    super.dispose();
  }

  bool get _linkOk => repoUrlOk(_url.text);
  RepoCredsDraft get _credentials =>
      RepoCredsDraft(username: _username.text, token: _token.text);
  bool get _ready => _linkOk && (_public || _credentials.ready);

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    final credentials = localized(language, 'Данные доступа', 'Credentials');
    final help = localized(
      language,
      'Нужна ссылка http(s):// … .git',
      'A http(s):// … .git link is required',
    );
    final badLink = _url.text.trim().isNotEmpty && !_linkOk;
    final linkLabel = localized(
      language,
      'Ссылка на репозиторий',
      'Repository URL',
    );
    return WorkspacePage(
      title: localized(language, 'Добавить репозиторий', 'Add repository'),
      maxWidth: 760,
      onBack: () => popOrHome(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          if (_failure case final failure?)
            CatalogError(language: language, error: failure),
          WorkspaceSurface(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: [
                HintTarget(
                  id: 'url',
                  title: linkLabel,
                  color: registryColor,
                  child: _field(
                    key: const ValueKey('repo-url'),
                    controller: _url,
                    label: linkLabel,
                    hint: 'https://…/name.git',
                    error: badLink ? help : null,
                    keyboardType: TextInputType.url,
                    inputAction: _public
                        ? TextInputAction.done
                        : TextInputAction.next,
                    onSubmitted: (_) {
                      if (_public) {
                        _create();
                      } else {
                        FocusScope.of(context).nextFocus();
                      }
                    },
                  ),
                ),
                _pair(
                  _choose(
                    id: 'platform',
                    title: localized(language, 'Платформа', 'Platform'),
                    options: [
                      for (final platform in repoPlatforms)
                        (
                          label: repoPlatformLabel(language, platform),
                          selected: _platform == platform,
                          change: () => setState(() => _platform = platform),
                        ),
                    ],
                  ),
                  _choose(
                    id: 'access',
                    title: localized(language, 'Видимость', 'Visibility'),
                    options: [
                      for (final isPublic in [true, false])
                        (
                          label: repoAccessLabel(language, isPublic),
                          selected: _public == isPublic,
                          change: () => setState(() => _public = isPublic),
                        ),
                    ],
                  ),
                ),
                if (!_public) ...[
                  const Divider(height: 1, color: workspaceBorder),
                  HintTarget(
                    id: 'credentials',
                    title: credentials,
                    color: registryColor,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 12,
                      children: [
                        Text(
                          credentials,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        _pair(
                          _field(
                            key: const ValueKey('repo-create-name'),
                            controller: _username,
                            label: localized(
                              language,
                              'Имя пользователя',
                              'Username',
                            ),
                            inputAction: TextInputAction.next,
                          ),
                          _field(
                            key: const ValueKey('repo-create-token'),
                            controller: _token,
                            label: localized(
                              language,
                              'Токен доступа',
                              'Access token',
                            ),
                            secret: true,
                            onSubmitted: (_) => _create(),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (_busy) const LinearProgressIndicator(minHeight: 2),
                Align(
                  alignment: Alignment.centerRight,
                  child: CatalogButton(
                    label: localized(language, 'Добавить', 'Add'),
                    icon: Icons.add,
                    hint: 'create',
                    primary: true,
                    onPressed: !_busy && _ready ? _create : null,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _field({
    required Key key,
    required TextEditingController controller,
    required String label,
    String? hint,
    String? error,
    bool secret = false,
    TextInputType? keyboardType,
    TextInputAction inputAction = TextInputAction.done,
    ValueChanged<String>? onSubmitted,
  }) => TextField(
    key: key,
    controller: controller,
    enabled: !_busy,
    autocorrect: false,
    enableSuggestions: false,
    obscureText: secret,
    keyboardType: keyboardType,
    textInputAction: inputAction,
    decoration: InputDecoration(
      isCollapsed: false,
      labelText: label,
      hintText: hint,
      errorText: error,
      contentPadding: const EdgeInsets.all(12),
      border: const OutlineInputBorder(),
      enabledBorder: const OutlineInputBorder(
        borderSide: BorderSide(color: workspaceBorder),
      ),
    ),
    onChanged: (_) => setState(() => _failure = null),
    onSubmitted: onSubmitted,
  );

  Widget _choose({
    required String id,
    required String title,
    required List<({String label, bool selected, VoidCallback change})> options,
  }) => HintTarget(
    id: id,
    title: title,
    color: registryColor,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleSmall),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final option in options)
              ChoiceChip(
                label: Text(option.label),
                selected: option.selected,
                shape: const BeveledRectangleBorder(
                  borderRadius: BorderRadius.all(Radius.circular(5)),
                ),
                selectedColor: registryColor.withValues(alpha: 0.30),
                onSelected: _busy ? null : (_) => option.change(),
              ),
          ],
        ),
      ],
    ),
  );

  Widget _pair(Widget first, Widget second) => LayoutBuilder(
    builder: (context, bounds) {
      if (bounds.maxWidth < 480) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [first, second],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 16,
        children: [
          Expanded(child: first),
          Expanded(child: second),
        ],
      );
    },
  );

  Future<void> _create() async {
    if (_busy || !_ready) return;
    final model = AppScope.of(context);
    if (!model.signedIn) {
      setState(() => _failure = model.notSignedIn);
      return;
    }
    final credentials = _credentials;
    final url = _url.text.trim();
    final platform = _platform;
    final isPublic = _public;
    final target = model.target;
    final session = (target?.url, target?.token);
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      final repo = await model.createRepo(
        url: url,
        platform: platform,
        public: isPublic,
        username: isPublic ? null : credentials.username.trim(),
        pat: isPublic ? null : credentials.token.trim(),
      );
      if (!mounted) return;
      final current = model.target;
      if ((current?.url, current?.token) != session) {
        setState(() => _busy = false);
        return;
      }
      context.pushReplacement('/registry/repo/${repo.uuid}');
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _failure = '$error';
      });
    }
  }
}
