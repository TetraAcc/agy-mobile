enum AppFontSlot {
  cjk,
  latin,
}

class AppFontOption {
  final String id;
  final String name;
  final String description;
  final String? fontFamily;
  final String? remoteFile;
  final List<String> fallbacks;
  final AppFontSlot slot;

  const AppFontOption({
    required this.id,
    required this.name,
    required this.description,
    required this.fontFamily,
    required this.remoteFile,
    this.fallbacks = const [],
    this.slot = AppFontSlot.cjk,
  });
}

class AppFonts {
  static const String codeFontFamily = 'AgyMono';
  static const List<String> codeFallbacks = [
    'JetBrains Mono',
    'Consolas',
    'Fira Code',
    'Courier New',
    'monospace',
  ];

  static const AppFontOption system = AppFontOption(
    id: 'system',
    name: '系统黑体',
    description: '跟随系统无衬线 · 零加载',
    fontFamily: null,
    remoteFile: null,
    fallbacks: ['PingFang SC', 'Microsoft YaHei UI', 'Noto Sans CJK SC', 'sans-serif'],
    slot: AppFontSlot.cjk,
  );

  static const AppFontOption wenkai = AppFontOption(
    id: 'wenkai',
    name: '仓耳今楷',
    description: '今楷02 W03 · 温润楷韵护眼',
    fontFamily: 'AgyTsangerJinKai',
    remoteFile: 'TsangerJinKai02-W03.ttf',
    fallbacks: ['serif'],
    slot: AppFontSlot.cjk,
  );

  static const AppFontOption pixel = AppFontOption(
    id: 'pixel',
    name: '缝合像素',
    description: '复古点阵 · 中日英全字库',
    fontFamily: 'AgyFusionPixel',
    remoteFile: 'FusionPixel12px-Regular.ttf',
    fallbacks: ['monospace'],
    slot: AppFontSlot.cjk,
  );

  static const AppFontOption serif = AppFontOption(
    id: 'serif',
    name: '人文宋体',
    description: '思源宋体 · 书卷阅读感',
    fontFamily: 'AgySerif',
    remoteFile: 'NotoSerifSC-Regular.ttf',
    fallbacks: ['serif'],
    slot: AppFontSlot.cjk,
  );

  static const AppFontOption bizUdpGothic = AppFontOption(
    id: 'biz_udp_gothic',
    name: 'BIZ UDP 黑体',
    description: '日文标准 UD · 清晰易读',
    fontFamily: 'AgyBizUdpGothic',
    remoteFile: 'BIZUDPGothic-Regular.ttf',
    fallbacks: ['Hiragino Sans', 'Yu Gothic UI', 'Noto Sans JP', 'sans-serif'],
    slot: AppFontSlot.cjk,
  );

  static const AppFontOption shipporiMincho = AppFontOption(
    id: 'shippori_mincho',
    name: '日文明朝体',
    description: 'しっぽり明朝 · 书卷质感',
    fontFamily: 'AgyShipporiMincho',
    remoteFile: 'ShipporiMincho-Regular.ttf',
    fallbacks: ['Hiragino Mincho ProN', 'Yu Mincho', 'Noto Serif JP', 'serif'],
    slot: AppFontSlot.cjk,
  );

  static const AppFontOption inter = AppFontOption(
    id: 'inter',
    name: 'Inter 现代',
    description: '现代几何无衬线 · 推荐英文默认',
    fontFamily: 'AgyInter',
    remoteFile: 'Inter-Regular.ttf',
    fallbacks: ['Inter', 'sans-serif'],
    slot: AppFontSlot.latin,
  );

  static const AppFontOption mono = AppFontOption(
    id: 'mono',
    name: 'JetBrains Mono',
    description: '工程等宽 · 英文数字极客风',
    fontFamily: 'AgyMono',
    remoteFile: 'JetBrainsMono-Regular.ttf',
    fallbacks: ['JetBrains Mono', 'monospace'],
    slot: AppFontSlot.latin,
  );

  static const AppFontOption latinPixel = AppFontOption(
    id: 'latin_pixel',
    name: '缝合像素',
    description: '复古点阵 · 英文数字像素风',
    fontFamily: 'AgyFusionPixel',
    remoteFile: 'FusionPixel12px-Regular.ttf',
    fallbacks: ['monospace'],
    slot: AppFontSlot.latin,
  );

  static const AppFontOption latinSystem = AppFontOption(
    id: 'latin_system',
    name: '跟随系统',
    description: '使用设备默认英文与数字字体',
    fontFamily: null,
    remoteFile: null,
    fallbacks: ['sans-serif'],
    slot: AppFontSlot.latin,
  );

  static const List<AppFontOption> cjkOptions = [
    system,
    wenkai,
    pixel,
    serif,
    bizUdpGothic,
    shipporiMincho,
  ];

  static const List<AppFontOption> latinOptions = [
    inter,
    mono,
    latinPixel,
  ];

  static const List<AppFontOption> jaOptions = [
    system,
    bizUdpGothic,
    shipporiMincho,
    pixel,
  ];

  static const List<AppFontOption> enOptions = [
    latinSystem,
    inter,
    mono,
    latinPixel,
  ];

  static const List<String> jaSystemFallbacks = [
    'Hiragino Sans',
    'Yu Gothic UI',
    'Meiryo',
    'Noto Sans JP',
    'sans-serif',
  ];

  static const List<String> enSystemFallbacks = [
    'Segoe UI',
    'SF Pro Text',
    'Roboto',
    'sans-serif',
  ];

  static List<AppFontOption> primaryOptionsForLocale(String langCode) {
    return switch (langCode) {
      'en' => enOptions,
      'ja' => jaOptions,
      _ => cjkOptions,
    };
  }

  static const List<AppFontOption> options = [
    system,
    wenkai,
    pixel,
    serif,
    mono,
    inter,
    bizUdpGothic,
    shipporiMincho,
  ];

  static AppFontOption getById(String? id) {
    if (id == null || id.isEmpty) return system;
    for (final opt in options) {
      if (opt.id == id) return opt;
    }
    if (id == latinSystem.id) return latinSystem;
    if (id == latinPixel.id) return latinPixel;
    return system;
  }

  static AppFontOption getCjkById(String? id) {
    if (id == null || id.isEmpty) return system;
    for (final opt in cjkOptions) {
      if (opt.id == id) return opt;
    }
    return system;
  }

  static AppFontOption getLatinById(String? id) {
    if (id == null || id.isEmpty) return inter;
    for (final opt in latinOptions) {
      if (opt.id == id) return opt;
    }
    if (id == latinSystem.id || id == 'system') return latinSystem;
    return inter;
  }
}
