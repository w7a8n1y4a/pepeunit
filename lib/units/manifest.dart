const unitManifestFilename = 'unit.yml';

class ManifestIssue {
  const ManifestIssue({
    required this.path,
    required this.message,
    required this.code,
  });

  final List<Object> path;
  final String message;
  final int code;

  factory ManifestIssue.fromJson(Map<String, Object?> json) {
    return ManifestIssue(
      path: (json['path'] as List).cast<Object>(),
      message: json['message'] as String,
      code: json['error_code'] as int,
    );
  }
}
