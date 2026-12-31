const backendVersionRange = '>= 1.6.0, < 1.9.0';

bool backendCompatible(String version) => _supportedMinor(version) != null;

// 1.7 introduced authenticated overview requests and federation endpoints.
bool backendUsesFederationApi(String? version) =>
    version != null && (_supportedMinor(version) ?? 0) >= 7;

int? _supportedMinor(String version) {
  final parts = version.split('.');
  if (parts.length != 3) return null;
  final major = int.tryParse(parts[0]);
  final minor = int.tryParse(parts[1]);
  final patch = int.tryParse(parts[2]);
  if (major != 1 || minor == null || minor < 6 || minor > 8) return null;
  return patch != null && patch >= 0 ? minor : null;
}
