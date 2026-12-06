import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../hive/hex_scene.dart';
import '../../instances/network_view.dart';
import '../../locale/languages.dart';
import '../../navigation/pick.dart';
import '../../units/unit.dart';
import '../line_input.dart';
import 'units_chrome.dart';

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

  void takeUpdates(UnitUpdateDraft draft) {
    auto = draft.auto;
    tag = draft.tag;
    tagUuid = draft.tagUuid;
    asset = draft.asset;
  }

  bool needsManualPreview(Unit unit) =>
      !auto && tagUuid != unit.selectedTagUuid;

  Future<UnitUpdateDraft?> pickUpdates(BuildContext context, String repo) {
    final path = Uri(
      path: '/units/new/updates',
      queryParameters: {
        'repo': repo,
        'branch': branch,
        'auto': auto ? '1' : '0',
        'tag': ?tag,
        'tag_uuid': ?tagUuid,
        'asset': ?asset,
      },
    );
    return openPick<UnitUpdateDraft>(context, path.toString());
  }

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

HexSlot unitFormNameSlot(
  BoardSlot slot,
  String language, {
  required TextEditingController controller,
  required FocusNode focusNode,
  required String? issue,
  required bool enabled,
}) {
  final color = unitsColor;
  return HexSlot(
    id: 'name',
    title: localized(language, 'Имя', 'Name'),
    color: color,
    q: slot.q,
    r: slot.r,
    tappable: false,
    enabled: enabled,
    body: LineInput(
      color: color,
      controller: controller,
      focusNode: focusNode,
      fieldKey: const ValueKey('unit-name'),
      hint: localized(language, 'имя', 'name'),
      issue: issue ?? '',
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9_.-]')),
        LengthLimitingTextInputFormatter(20),
      ],
    ),
  );
}

HexSlot unitFormVisibilitySlot(
  BoardSlot slot,
  String language, {
  required UnitFormFields fields,
  required bool enabled,
  required ValueChanged<String> onPick,
}) {
  return HexSlot(
    id: 'visibility',
    title: localized(language, 'Видимость', 'Visibility'),
    color: unitsColor,
    q: slot.q,
    r: slot.r,
    tappable: false,
    enabled: enabled,
    body: ChoiceWords(
      center: true,
      choices: [
        for (final level in unitVisibilities)
          (id: level, label: unitVisibilityLabel(language, level)),
      ],
      selected: (id) => fields.visibility == id,
      onTap: onPick,
    ),
  );
}

HexSlot unitFormBranchSlot(
  BoardSlot slot,
  String language, {
  required UnitFormFields fields,
  required bool enabled,
}) {
  return HexSlot(
    id: 'branch',
    title: localized(language, 'Ветка', 'Branch'),
    footer: fields.branch.isEmpty ? null : fields.branch,
    color: unitsColor,
    enabled: enabled,
    q: slot.q,
    r: slot.r,
    icon: 'assets/icons/objects/repo.svg',
  );
}

HexSlot unitFormUpdatesSlot(
  BoardSlot slot,
  String language, {
  required UnitFormFields fields,
  required bool enabled,
}) {
  return HexSlot(
    id: 'updates',
    title: localized(language, 'Обновления', 'Updates'),
    footer: unitHandsLabel(language, fields.auto),
    footerLeft: fields.auto ? fields.asset : fields.tag,
    color: unitsColor,
    enabled: enabled && fields.branch.isNotEmpty,
    q: slot.q,
    r: slot.r,
    icon: 'assets/icons/actions/updates.svg',
  );
}

/// A cell the form does not know: its id as the title.
HexSlot unitFormFallbackSlot(BoardSlot slot) {
  return HexSlot(
    id: slot.id,
    title: slot.id,
    color: unitsColor,
    q: slot.q,
    r: slot.r,
  );
}
