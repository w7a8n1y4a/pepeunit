import '../instances/network_view.dart';

/// `is_public_repository` is one flag. Both kinds on means the filter is off.
const repoKinds = ['public', 'private'];

/// Search of `GET /repos`. Only `order_by_repository_url` is sent, ascending first.
class RepoQuery {
  String text = '';
  final Set<String> kinds = {'public', 'private'};
  String order = 'asc';
  bool? hasManifest;

  /// `true` public, `false` private, `null` when both kinds stay on.
  bool? get publicOnly {
    final public = kinds.contains('public');
    final private = kinds.contains('private');
    if (public == private) return null;
    return public;
  }

  bool toggleKind(String kind) {
    if (!repoKinds.contains(kind)) return false;
    if (kinds.contains(kind)) {
      if (kinds.length == 1) return false;
      kinds.remove(kind);
    } else {
      kinds.add(kind);
    }
    return true;
  }

  bool setOrder(String value) {
    if (!takeSort(order, value)) return false;
    order = value;
    return true;
  }
}

/// Back, filter, page window, then repo cards. The tick caps the disk.
NetworkBoard reposBoard({
  required int tick,
  required List<String> uuids,
  bool wide = false,
}) => listBoard(
  tick: tick,
  head: const ['query', 'window'],
  ids: uuids,
  prefix: 'repo:',
  wide: wide,
);

/// Wire values of `platform` in `POST /repos`.
const repoPlatforms = ['Github', 'Gitlab'];

/// Menu of the section: add a repository, then search.
const registryMenuIds = ['add', 'search'];

/// A repository link starts with `http://` or `https://`, has a host, and
/// ends with `.git`. The backend refuses anything else.
bool repoUrlOk(String raw) {
  final text = raw.trim();
  if (!text.startsWith('https://') && !text.startsWith('http://')) {
    return false;
  }
  if (!text.endsWith('.git') || RegExp(r'\s').hasMatch(text)) return false;
  final uri = Uri.tryParse(text);
  if (uri == null || !uri.hasAuthority || uri.host.isEmpty) return false;
  return uri.path.length > '/.git'.length;
}

/// Name and token typed on the credentials screen of the add form.
class RepoCredsDraft {
  const RepoCredsDraft({this.username = '', this.token = ''});

  final String username;
  final String token;

  /// Both parts are required, as on a saved repository.
  bool get ready => username.trim().isNotEmpty && token.trim().isNotEmpty;
}

/// Cells of the add form. The credentials menu goes with a private repository.
List<String> repoCreateIds({required bool public}) {
  return ['url', 'platform', 'access', if (!public) 'credentials', 'create'];
}

/// Cells inside a repository. Credentials stay on a private repo.
/// Delete stays when the signed-in user is the creator.
List<String> repoMenuIds({required bool private, required bool owned}) {
  return [
    'card',
    'summary',
    'unit',
    'sync',
    if (private) 'credentials',
    'branches',
    'versions',
    if (owned) 'delete',
  ];
}

/// One cell per branch. Tick 1 is seven cells. The last tick pages the tail
/// when the names still do not fit.
NetworkBoard branchesBoard({
  required int tick,
  required int page,
  required List<String> names,
  bool wide = false,
}) => pagedBoard<String>(
  tick: tick,
  page: page,
  items: names,
  slot: (name, i, at) => BoardSlot('branch:$i', at.$1, at.$2, url: name),
  wide: wide,
);
