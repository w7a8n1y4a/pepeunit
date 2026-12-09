import '../../locale/languages.dart';
import '../../units/unit.dart';

class UnitUpdateDraft {
  const UnitUpdateDraft({
    required this.auto,
    this.tag,
    this.tagUuid,
    this.asset,
  });

  final bool auto;
  final String? tag;
  final String? tagUuid;
  final String? asset;
}

typedef UnitFormProblem = ({String? issue, String? failure});

class UnitFormFields {
  String visibility = 'Internal';
  bool auto = false;
  String branch = '';
  String? tag;
  String? tagUuid;
  String? asset;

  void takeUnit(Unit unit) {
    visibility = unit.visibility.isEmpty ? 'Internal' : unit.visibility;
    auto = unit.auto;
    branch = unit.branch;
    tag = unit.tag;
    tagUuid = unit.selectedTagUuid == null ? null : unit.targetTagUuid;
    asset = unit.asset;
  }

  void takeBranch(String name) {
    if (branch == name) return;
    branch = name;
    tag = null;
    tagUuid = null;
    asset = null;
  }

  bool needsManualPreview(Unit unit) =>
      !auto && tagUuid != unit.selectedTagUuid;

  UnitFormProblem? problem(String language, String name) {
    if (!unitNameOk(name)) {
      return (
        issue: localized(
          language,
          'От 4 до 20: буквы, цифры, _ . -',
          '4 to 20: letters, digits, _ . -',
        ),
        failure: null,
      );
    }
    final String? failure;
    if (branch.isEmpty) {
      failure = localized(language, 'Нужна ветка', 'A branch is required');
    } else if (!auto && (tagUuid == null || tagUuid!.isEmpty)) {
      failure = localized(language, 'Выберите версию', 'Choose a version');
    } else if (auto && (asset == null || asset!.isEmpty)) {
      failure = localized(
        language,
        'Выберите файл релиза',
        'Choose a release asset',
      );
    } else {
      return null;
    }
    return (issue: null, failure: failure);
  }

  Map<String, Object?> body(String name) => {
    'name': name,
    'visibility_level': visibility,
    'target_branch': branch,
    'is_auto_update_unit': auto,
    if (!auto) 'repository_tag_uuid': tagUuid,
    'target_firmware_asset': asset,
  };
}
