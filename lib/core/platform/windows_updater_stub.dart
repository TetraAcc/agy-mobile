class WindowsUpdater {
  static bool get isWindowsNative => false;

  static Future<String?> getUpdateTempDir() async => null;

  static Future<({bool ok, String? error})> applyZipUpdateAndRestart(String zipPath) async {
    return (ok: false, error: '当前平台不支持 Windows 原地更新');
  }
}
