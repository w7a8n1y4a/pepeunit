import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../hive/hex_scene.dart';

class NetworkRowAvatar extends StatelessWidget {
  const NetworkRowAvatar({
    required this.image,
    required this.icon,
    required this.size,
    super.key,
  });

  final Uint8List? image;
  final String icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    final fallback = SvgPicture.asset(
      icon,
      colorFilter: const ColorFilter.mode(hexMuted, BlendMode.srcIn),
    );
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: image == null
            ? fallback
            : Image.memory(
                image!,
                fit: BoxFit.contain,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => fallback,
              ),
      ),
    );
  }
}
