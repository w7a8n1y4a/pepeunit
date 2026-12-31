import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../account/avatar_image.dart';
import '../../account/icon_file.dart';
import '../../hive/hex_scene.dart';
import '../../hive/hint.dart';
import '../../locale/languages.dart';
import '../file_drop.dart';
import 'avatar_crop.dart';
import 'workspace_page.dart';

Future<Uint8List?> editAvatar(
  BuildContext context,
  String language,
  Future<Uint8List?> Function() read, {
  required bool Function() current,
}) => loadAvatar(
  read,
  selectCrop: (image) async {
    if (!context.mounted ||
        !current() ||
        ModalRoute.isCurrentOf(context) == false) {
      return null;
    }
    return showAvatarCrop(context, image, language);
  },
);

class AvatarEditor extends StatefulWidget {
  const AvatarEditor({
    required this.image,
    required this.icon,
    required this.language,
    required this.hint,
    this.onPick,
    this.onDrop,
    this.editable = true,
    this.busy = false,
    super.key,
  });

  final Uint8List? image;
  final String icon;
  final String language;
  final String hint;
  final VoidCallback? onPick;
  final ValueChanged<Future<Uint8List> Function()>? onDrop;
  final bool editable;
  final bool busy;

  @override
  State<AvatarEditor> createState() => _AvatarEditorState();
}

class _AvatarEditorState extends State<AvatarEditor> {
  bool _hot = false;

  @override
  Widget build(BuildContext context) {
    final label = localized(
      widget.language,
      'Загрузить аватар',
      'Upload avatar',
    );
    final fallback = Center(
      child: SvgPicture.asset(
        widget.icon,
        width: 76,
        height: 76,
        colorFilter: const ColorFilter.mode(
          workspaceSecondary,
          BlendMode.srcIn,
        ),
      ),
    );
    final bytes = widget.image;
    final art = bytes == null
        ? fallback
        : Image.memory(
            bytes,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => fallback,
          );
    final drop = widget.onDrop;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: iconSide * 1.0),
        child: AspectRatio(
          aspectRatio: 1,
          child: WorkspaceSurface(
            color: _hot ? addColor : workspaceBorder,
            opacity: .6,
            child: !widget.editable
                ? art
                : FileDrop(
                    enable: drop != null,
                    hot: _hot,
                    onHot: (value) => setState(() => _hot = value),
                    onDrop: (details) {
                      if (_hot) setState(() => _hot = false);
                      if (details.files.isEmpty) return;
                      final file = details.files.first;
                      drop?.call(() async {
                        if (await file.length() > avatarMaxBytes) {
                          throw avatarTooLarge;
                        }
                        return file.readAsBytes();
                      });
                    },
                    child: HintTarget(
                      id: widget.hint,
                      title: label,
                      color: workspaceSecondary,
                      child: Material(
                        type: MaterialType.transparency,
                        child: Semantics(
                          label: label,
                          button: true,
                          enabled: widget.onPick != null,
                          onTap: widget.onPick,
                          excludeSemantics: true,
                          child: InkWell(
                            key: ValueKey(widget.hint),
                            onTap: widget.onPick,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                art,
                                Align(
                                  alignment: Alignment.bottomCenter,
                                  child: ColoredBox(
                                    color: hexFill.withValues(alpha: .88),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 9,
                                      ),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        spacing: 6,
                                        children: [
                                          if (widget.busy)
                                            const SizedBox.square(
                                              dimension: 14,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                              ),
                                            )
                                          else
                                            const Icon(
                                              Icons.photo_camera_outlined,
                                              size: 16,
                                            ),
                                          Flexible(
                                            child: Text(
                                              label,
                                              textAlign: TextAlign.center,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
