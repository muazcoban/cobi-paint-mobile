/// A scene composed into one page by the scene prototype, kept in the app's
/// scenes folder (not the bundled scene drawings under assets/).
bool isScenePage(String path) => !path.startsWith('assets/') && path.contains('/scenes/');

/// Whether a page is read from the app's files instead of the bundle: photos
/// imported before the freeze and composed scenes.
bool isFilePage(String path) => path.contains('/imported/') || isScenePage(path);

class ColoringImage {
  final String id;

  /// Turkish name; [nameEn] is the English one. VoiceOver reads the name in
  /// the app's language; the word card shows [nameEn] big with [name] under
  /// it, so both are short, everyday words a child knows.
  final String name;
  final String nameEn;
  final String category;
  final String imagePath;

  /// Difficulty from the page check: 1 = a few big areas, 2 = more areas,
  /// 3 = fine detail. Pages are never locked; the level only orders them.
  final int level;

  /// A blank or background page for free drawing: the marker is not kept
  /// inside a region, the eraser only clears strokes, and every tap on its
  /// card starts a new picture.
  final bool freeDraw;

  /// Part of the fixed free subset shown before the Full Version is bought.
  final bool free;

  /// Other categories that show this page too (the Celebrations category
  /// gathers winter pages from Nature, Clothes and the rest). The page keeps
  /// its id and its own [category], so saved artworks never move.
  final List<String> alsoIn;
  final bool isImported;
  final DateTime? createdAt;

  const ColoringImage({
    required this.id,
    required this.name,
    this.nameEn = '',
    required this.category,
    required this.imagePath,
    this.level = 2,
    this.freeDraw = false,
    this.free = false,
    this.alsoIn = const [],
    this.isImported = false,
    this.createdAt,
  });

  factory ColoringImage.fromJson(Map<String, dynamic> json) {
    return ColoringImage(
      id: json['id'] ?? '',
      name: json['name'] ?? '',
      nameEn: json['nameEn'] ?? '',
      category: json['category'] ?? '',
      imagePath: json['imagePath'] ?? '',
      level: (json['level'] as num?)?.toInt() ?? 2,
      freeDraw: json['freeDraw'] ?? false,
      free: json['free'] ?? false,
      alsoIn: [for (final c in (json['alsoIn'] as List?) ?? const []) c.toString()],
      isImported: json['isImported'] ?? false,
      createdAt: json['createdAt'] != null
          ? DateTime.parse(json['createdAt'])
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'nameEn': nameEn,
      'category': category,
      'imagePath': imagePath,
      'level': level,
      'freeDraw': freeDraw,
      'free': free,
      if (alsoIn.isNotEmpty) 'alsoIn': alsoIn,
      'isImported': isImported,
      'createdAt': createdAt?.toIso8601String(),
    };
  }

  /// A bundled page whose English name the word card can teach: not the
  /// free drawing page, not a photo or a composed scene.
  bool get hasWord => !freeDraw && !isImported && nameEn.isNotEmpty && imagePath.startsWith('assets/pages/');

  /// The name in the app's language.
  String localizedName(String languageCode) =>
      languageCode.startsWith('tr') || nameEn.isEmpty ? name : nameEn;

  ColoringImage copyWith({
    String? id,
    String? name,
    String? nameEn,
    String? category,
    String? imagePath,
    int? level,
    bool? freeDraw,
    bool? free,
    List<String>? alsoIn,
    bool? isImported,
    DateTime? createdAt,
  }) {
    return ColoringImage(
      id: id ?? this.id,
      name: name ?? this.name,
      nameEn: nameEn ?? this.nameEn,
      category: category ?? this.category,
      imagePath: imagePath ?? this.imagePath,
      level: level ?? this.level,
      freeDraw: freeDraw ?? this.freeDraw,
      free: free ?? this.free,
      alsoIn: alsoIn ?? this.alsoIn,
      isImported: isImported ?? this.isImported,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
