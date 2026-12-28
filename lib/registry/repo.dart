import '../locale/languages.dart';
import '../units/manifest.dart';

/// One row of `GET /repos`. `creator_uuid` is not a search filter.
class RegistryRepo {
  const RegistryRepo({
    required this.uuid,
    required this.iconUuid,
    required this.platform,
    required this.repositoryUrl,
    required this.public,
    required this.branches,
    this.childUnitCount = 0,
    this.creationBlocked = false,
    this.creatorUuid = '',
    this.hasManifest = false,
    this.manifest,
    this.latestRelease,
    this.syncStatus,
    this.syncError,
    this.syncLast,
    this.created = '',
    this.updated = '',
  });

  final String uuid;
  final String iconUuid;
  final String platform;
  final String repositoryUrl;
  final bool public;
  final bool creationBlocked;

  /// Set only so the creator can delete this repo. Not sent as a filter.
  final String creatorUuid;

  /// Units linked to this repository.
  final int childUnitCount;
  final bool hasManifest;
  final RepoManifest? manifest;
  final RepoReleaseSummary? latestRelease;
  final String? syncStatus;
  final String? syncError;
  final String? syncLast;
  final String created;
  final String updated;
  final List<String> branches;

  Uri? get gitPage {
    final remote = Uri.tryParse(repositoryUrl.trim());
    if (remote == null ||
        (!remote.isScheme('https') && !remote.isScheme('http')) ||
        remote.host.isEmpty) {
      return null;
    }
    final path = remote.pathSegments.toList();
    while (path.isNotEmpty && path.last.isEmpty) {
      path.removeLast();
    }
    if (path.isEmpty) return null;
    final project = path.last;
    if (project.toLowerCase().endsWith('.git')) {
      path[path.length - 1] = project.substring(0, project.length - 4);
    }
    if (path.last.isEmpty) return null;
    return Uri(
      scheme: remote.scheme,
      host: remote.host,
      port: remote.hasPort ? remote.port : null,
      pathSegments: path,
    );
  }

  Uri? tagPage(String tag, {required bool released}) {
    final project = gitPage;
    if (project == null || tag.isEmpty) return null;
    final page = switch (platform.toLowerCase()) {
      'github' => released ? ['releases', 'tag'] : ['tree'],
      'gitlab' => ['-', released ? 'releases' : 'tags'],
      _ => null,
    };
    if (page == null) return null;
    return project.replace(
      pathSegments: [...project.pathSegments, ...page, tag],
    );
  }

  factory RegistryRepo.fromJson(Map<String, Object?> json) {
    final units = json['child_unit_count'];
    final icon = json['icon_uuid'];
    final creator = json['creator_uuid'];
    final manifest = json['front_unit_yml_search'];
    final latestRelease = json['latest_release'];
    return RegistryRepo(
      uuid: json['uuid'] as String? ?? '',
      iconUuid: icon is String ? icon : '',
      platform: json['platform'] as String? ?? '',
      repositoryUrl: json['repository_url'] as String? ?? '',
      public: json['is_public_repository'] == true,
      creationBlocked: json['is_creation_blocked'] == true,
      creatorUuid: creator is String ? creator : '',
      childUnitCount: units is num ? units.round() : 0,
      hasManifest: json['is_have_front_unit_yml'] == true,
      manifest: manifest is Map
          ? RepoManifest.fromJson(manifest.cast<String, Object?>())
          : null,
      latestRelease: latestRelease is Map
          ? RepoReleaseSummary.fromJson(latestRelease.cast<String, Object?>())
          : null,
      syncStatus: json['sync_status'] as String?,
      syncError: json['sync_error'] as String?,
      syncLast: json['sync_last_datetime'] as String?,
      created: json['create_datetime'] as String? ?? '',
      updated: json['last_update_datetime'] as String? ?? '',
      branches: [
        for (final item in json['branches'] as List<Object?>? ?? const [])
          if (item is String && item.isNotEmpty) item,
      ],
    );
  }
}

class RepoReleaseSummary {
  const RepoReleaseSummary({required this.tag, required this.assetCount});

  final String tag;
  final int assetCount;

  factory RepoReleaseSummary.fromJson(Map<String, Object?> json) =>
      RepoReleaseSummary(
        tag: json['tag_name'] as String,
        assetCount: json['asset_count'] as int,
      );
}

class RepoManifest {
  const RepoManifest({
    required this.name,
    required this.description,
    required this.type,
    required this.platforms,
  });

  final String name;
  final String description;
  final String type;
  final List<String> platforms;

  factory RepoManifest.fromJson(Map<String, Object?> json) {
    return RepoManifest(
      name: json['name'] as String,
      description: json['description'] as String,
      type: json['type'] as String,
      platforms: (json['platforms'] as List).cast<String>(),
    );
  }
}

class RepoCredentials {
  const RepoCredentials({
    required this.username,
    required this.token,
    required this.status,
  });

  final String username;
  final String token;
  final String status;

  factory RepoCredentials.fromJson(Map<String, Object?> json) {
    final raw = json['credentials'];
    final credentials = raw is Map
        ? raw.cast<String, Object?>()
        : const <String, Object?>{};
    return RepoCredentials(
      username: credentials['username'] as String? ?? '',
      token: credentials['pat_token'] as String? ?? '',
      status: json['status'] as String? ?? '',
    );
  }
}

class RepoSummary {
  const RepoSummary({
    required this.title,
    required this.lines,
    this.firstLineUrl,
  });

  final String title;
  final List<String> lines;
  final String? firstLineUrl;
}

/// Host and path of a repository link. `https://`, `http://` and a trailing
/// `.git` are dropped. Past 24 characters the start is cut, so the end stays.
String repoCaption(String url, {int? maxLength = 24}) {
  var text = url.trim();
  final lower = text.toLowerCase();
  if (lower.startsWith('https://')) {
    text = text.substring('https://'.length);
  } else if (lower.startsWith('http://')) {
    text = text.substring('http://'.length);
  }
  if (text.toLowerCase().endsWith('.git')) {
    text = text.substring(0, text.length - '.git'.length);
  }
  return maxLength == null ? text : tailText(text, maxLength);
}

/// Keeps the last [limit] characters. The end of a link or a branch matters more.
String tailText(String text, int limit) {
  final runes = text.runes.toList();
  if (runes.length <= limit) return text;
  return String.fromCharCodes(runes.sublist(runes.length - limit));
}

/// `12 шт.` / `12 pcs`.
String pieceCount(String language, int count) {
  return localized(language, '$count шт.', '$count pcs');
}

/// Bare size: `512 Б` / `512 B`, `1.5 КБ` / `1.5 KB`. Powers of 1024.

/// `Github` and `Gitlab` stay the wire values. The cell shows the name.
String repoPlatformLabel(String language, String platform) {
  switch (platform) {
    case 'Github':
      return localized(language, 'Гитхаб', 'GitHub');
    case 'Gitlab':
      return localized(language, 'Гитлаб', 'GitLab');
    default:
      return platform.trim();
  }
}

String repoAccessLabel(String language, bool public) {
  return phrase(
    language,
    public
        ? {'ru': 'Публичный', 'en': 'Public'}
        : {'ru': 'Приватный', 'en': 'Private'},
  );
}

/// Delete is offered only when the signed-in user created the repo.
bool repoOwnedBy(RegistryRepo? repo, String? userUuid) {
  final creator = repo?.creatorUuid.trim() ?? '';
  final user = userUuid?.trim() ?? '';
  if (creator.isEmpty || user.isEmpty) return false;
  return creator.toLowerCase() == user.toLowerCase();
}

String repoSyncLabel(String language, String? status) {
  switch (status) {
    case 'Updated':
      return localized(language, 'Обновлён', 'Updated');
    case 'Processing':
      return localized(language, 'Обновляется', 'Updating');
    case 'Error':
      return localized(language, 'Ошибка', 'Error');
    default:
      return '—';
  }
}

String credentialStatusLabel(String language, String status) {
  switch (status) {
    case 'Valid':
      return localized(language, 'Действителен', 'Valid');
    case 'NotVerified':
      return localized(language, 'Не проверен', 'Unchecked');
    case 'Error':
      return localized(language, 'Ошибка', 'Error');
    default:
      return '';
  }
}

/// `2025-12-06T11:51:30Z` becomes `2025.12.06 11:51`.
String shortStamp(String? raw) {
  if (raw == null || raw.trim().isEmpty) return '—';
  final text = raw.trim().replaceFirst('T', ' ');
  final head = text.length >= 16 ? text.substring(0, 16) : text;
  return head.replaceAll('-', '.');
}

String _joined(List<String> parts) =>
    parts.where((part) => part.isNotEmpty).join(' · ');

List<RepoSummary> repoSummaries(RegistryRepo repo, String language) {
  final access = repoAccessLabel(language, repo.public);
  final platform = repoPlatformLabel(language, repo.platform);
  final status = repoSyncLabel(language, repo.syncStatus);
  final stamp = repo.syncLast == null || repo.syncLast!.trim().isEmpty
      ? ''
      : shortStamp(repo.syncLast);
  final pages = <RepoSummary>[
    RepoSummary(
      title: localized(language, 'Сводка', 'Summary'),
      firstLineUrl: repo.repositoryUrl.trim().isEmpty
          ? null
          : repo.repositoryUrl.trim(),
      lines: [
        _joined([access, platform]),
        _joined([status, stamp]),
        _joined([
          '${localized(language, 'Ветки', 'Branches')} ${repo.branches.length}',
        ]),
      ],
    ),
  ];
  final manifest = repo.manifest;
  if (repo.hasManifest || manifest != null) {
    pages.add(
      RepoSummary(
        title: unitManifestFilename,
        lines: manifest == null
            ? [localized(language, 'Манифест найден', 'Manifest found')]
            : [
                manifest.name,
                manifest.type,
                if (manifest.platforms.isNotEmpty)
                  manifest.platforms.join(', '),
                if (manifest.description.isNotEmpty) manifest.description,
              ],
      ),
    );
  }
  final error = repo.syncError?.trim() ?? '';
  final syncLines = <String>[if (error.isNotEmpty) error];
  if (syncLines.isNotEmpty) {
    pages.add(
      RepoSummary(
        title: localized(language, 'Синхронизация', 'Sync'),
        lines: syncLines,
      ),
    );
  }
  final when = <String>[
    if (repo.created.isNotEmpty)
      '${localized(language, 'Создан', 'Created')} ${shortStamp(repo.created)}',
    if (repo.updated.isNotEmpty)
      '${localized(language, 'Изменён', 'Updated')} ${shortStamp(repo.updated)}',
  ];
  if (when.isNotEmpty) {
    pages.add(
      RepoSummary(title: localized(language, 'Время', 'Time'), lines: when),
    );
  }
  return pages;
}
