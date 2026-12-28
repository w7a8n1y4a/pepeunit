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
  UnitFormFields({this.auto = false});

  String visibility = 'Internal';
  bool auto;
  String branch = '';
  String? tag;
  String? tagUuid;
  String? asset;

  static String visibilityOf(Unit unit) =>
      unit.visibility.isEmpty ? 'Internal' : unit.visibility;

  static String? _targetTagOf(Unit unit) =>
      unit.selectedTagUuid == null ? null : unit.targetTagUuid;

  void takeUnit(Unit unit) {
    visibility = visibilityOf(unit);
    takeUpdates(unit);
  }

  void takeUpdates(Unit unit) {
    auto = unit.auto;
    branch = unit.branch;
    tag = unit.tag;
    tagUuid = _targetTagOf(unit);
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

  bool hasUpdateChanges(Unit unit) =>
      auto != unit.auto ||
      branch != unit.branch ||
      asset != unit.asset ||
      (!auto && tagUuid != _targetTagOf(unit));

  static String nameHint(String language) => localized(
    language,
    '4–20 символов из латинских букв, цифр, _ . -',
    'Use 4–20 letters A–Z, digits, _ . -',
  );

  static String? nameIssue(String language, String name) {
    if (unitNameOk(name)) return null;
    if (name.trim().isEmpty) {
      return localized(language, 'Введите имя аппарата.', 'Enter a unit name.');
    }
    if (name.trim().length < 4 || name.trim().length > 20) {
      return localized(
        language,
        'Длина имени от 4 до 20 символов.',
        'Use 4 to 20 characters.',
      );
    }
    return localized(
      language,
      'Допустимы латинские буквы, цифры, _ . -',
      'Use only letters A–Z, digits, _ . -',
    );
  }

  UnitFormProblem? problem(String language, String name) {
    final issue = nameIssue(language, name);
    if (issue != null) return (issue: issue, failure: null);
    final failure = updateProblem(language);
    return failure == null ? null : (issue: null, failure: failure);
  }

  String? updateProblem(String language) {
    if (branch.isEmpty) {
      return localized(language, 'Нужна ветка', 'A branch is required');
    }
    if (!auto && (tagUuid == null || tagUuid!.isEmpty)) {
      return localized(language, 'Выберите версию', 'Choose a version');
    }
    if (auto && (asset == null || asset!.isEmpty)) {
      return localized(
        language,
        'Для автообновления выберите файл для платформы аппарата.',
        'Select a release file for the unit’s platform to enable auto-update.',
      );
    }
    return null;
  }

  Map<String, Object?> body(String name, {bool visibilityEnabled = true}) => {
    'name': name,
    if (visibilityEnabled) 'visibility_level': visibility,
    ...updateBody(),
  };

  Map<String, Object?> updateBody() => {
    'target_branch': branch,
    'is_auto_update_unit': auto,
    if (!auto) 'repository_tag_uuid': tagUuid,
    'target_firmware_asset': asset,
  };
}
