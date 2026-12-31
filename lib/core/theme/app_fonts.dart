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

  /// 轻量化自托管简体中文兜底子集（GB2312 一级字库 3755 字 + 假名 + 标点），
  /// 避免 Web 首屏及日文字体缺简体字（如「优」）时回落到 fonts.gstatic.com 出现方框。
  static const AppFontOption cjkUiFallback = AppFontOption(
    id: 'cjk_ui_fallback',
    name: 'UI 中文兜底子集',
    description: '自托管 Noto Sans SC GB2312 一级字库子集',
    fontFamily: 'AgyCjkUiFallback',
    remoteFile: 'NotoSansSC-UiSubset.ttf',
    fallbacks: [
      'PingFang SC',
      'Microsoft YaHei UI',
      'Noto Sans CJK SC',
      'sans-serif',
    ],
    slot: AppFontSlot.cjk,
  );

  /// Warm 风格默认正文人文无衬线字体（按需从服务端 /static-fonts 加载，未托管时优雅回退）。
  static const AppFontOption sourceSans3 = AppFontOption(
    id: 'source_sans_3',
    name: 'Source Sans 3',
    description: '人文无衬线 · 暖炭阅读默认',
    fontFamily: 'AgySourceSans3',
    remoteFile: 'SourceSans3-Regular.ttf',
    fallbacks: [
      'Source Sans 3',
      'Segoe UI',
      'PingFang SC',
      'Microsoft YaHei UI',
      'Noto Sans CJK SC',
      'sans-serif',
    ],
    slot: AppFontSlot.latin,
  );

  /// Warm 风格标题专用精简衬线子集（仅切到暖炭风格时按需加载，不影响石板首屏）。
  static const AppFontOption serifHeading = AppFontOption(
    id: 'serif_heading',
    name: '思源宋体标题子集',
    description: '暖炭标题专用轻量衬线子集',
    fontFamily: 'AgySerifHeading',
    remoteFile: 'NotoSerifSC-Headings.ttf',
    fallbacks: [
      'Noto Serif SC',
      'Noto Serif CJK SC',
      'Songti SC',
      'STSong',
      'SimSun',
      'Georgia',
      'serif',
    ],
    slot: AppFontSlot.cjk,
  );

  static const List<String> warmHeadingSerifFallbacks = [
    'Noto Serif SC',
    'Noto Serif CJK SC',
    'Songti SC',
    'STSong',
    'SimSun',
    'Georgia',
    'serif',
  ];

  static const List<String> warmJaHeadingSerifFallbacks = [
    'Shippori Mincho',
    'Hiragino Mincho ProN',
    'Yu Mincho',
    'Noto Serif JP',
    'Georgia',
    'serif',
  ];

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
    if (id == sourceSans3.id) return sourceSans3;
    if (id == serifHeading.id) return serifHeading;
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
