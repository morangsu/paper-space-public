import 'dart:convert';

import 'package:drift/drift.dart' show Variable;

import '../../core/db/database.dart';

/// 字段类型（v3.1 契约 §2.8：`text` / `image` / `audio`）。
///
/// v3.1.0 只做 `text`；`image` / `audio` 在 v3.1.1 接。
/// 但枚举现在就定下来，免得后面改 JSON 结构要迁移。
enum FieldType {
  text('text', '文本'),
  image('image', '图片'),
  audio('audio', '音频');

  const FieldType(this.wire, this.label);

  final String wire;
  final String label;

  static FieldType fromWire(String? wire) => switch (wire) {
    'image' => FieldType.image,
    'audio' => FieldType.audio,
    _ => FieldType.text,
  };
}

/// 一个字段定义：键名（存进 fields_json 的 key）+ 显示名 + 类型。
class TemplateField {
  const TemplateField({
    required this.key,
    required this.label,
    this.type = FieldType.text,
  });

  /// `fields_json` 里的键。内置模板沿用 v1/v2 的键（front/back/text/...），
  /// 这样老数据一行都不用迁移。
  final String key;
  final String label;
  final FieldType type;

  TemplateField copyWith({String? key, String? label, FieldType? type}) =>
      TemplateField(
        key: key ?? this.key,
        label: label ?? this.label,
        type: type ?? this.type,
      );

  Map<String, dynamic> toJson() => {
    'key': key,
    'label': label,
    'type': type.wire,
  };

  static TemplateField? parse(Object? raw) {
    if (raw is! Map) return null;
    final key = raw['key'];
    if (key is! String || key.trim().isEmpty) return null;
    return TemplateField(
      key: key.trim(),
      label: (raw['label'] as String?)?.trim().isNotEmpty == true
          ? (raw['label'] as String).trim()
          : key.trim(),
      type: FieldType.fromWire(raw['type'] as String?),
    );
  }
}

/// 卡片模板：一套字段定义。
class CardTemplate {
  const CardTemplate({
    required this.id,
    required this.name,
    required this.fields,
    required this.builtin,
    this.builtinModel,
  });

  final int id;
  final String name;
  final List<TemplateField> fields;

  /// 内置模板只读：不能改、不能删，只能「以此为模板新建」。
  final bool builtin;

  /// 内置模板对应的 NoteModelType（自定义模板为 null）。
  final String? builtinModel;

  bool get isBuiltin => builtin;

  CardTemplate copyWith({
    int? id,
    String? name,
    List<TemplateField>? fields,
    bool? builtin,
    String? builtinModel,
  }) => CardTemplate(
    id: id ?? this.id,
    name: name ?? this.name,
    fields: fields ?? this.fields,
    builtin: builtin ?? this.builtin,
    builtinModel: builtinModel ?? this.builtinModel,
  );

  Map<String, dynamic> toJson() => {
    'name': name,
    'builtin': builtin,
    'builtin_model': builtinModel,
    'fields': [for (final f in fields) f.toJson()],
  };

  static CardTemplate? parse(int id, String raw) {
    Map<String, dynamic> json;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      json = decoded;
    } on FormatException {
      return null;
    }
    final fields = <TemplateField>[
      for (final item in (json['fields'] as List?) ?? const [])
        ?TemplateField.parse(item),
    ];
    if (fields.isEmpty) return null;
    return CardTemplate(
      id: id,
      name: (json['name'] as String?) ?? '未命名模板',
      fields: fields,
      builtin: json['builtin'] == true,
      builtinModel: json['builtin_model'] as String?,
    );
  }
}

/// 三个内置模板。键名与 v1/v2 完全一致，老数据无需迁移。
const kBuiltinTemplates = <CardTemplate>[
  CardTemplate(
    id: 0,
    name: '正反面',
    builtin: true,
    builtinModel: 'basic',
    fields: [
      TemplateField(key: 'front', label: '正面'),
      TemplateField(key: 'back', label: '反面'),
    ],
  ),
  CardTemplate(
    id: 0,
    name: '填空',
    builtin: true,
    builtinModel: 'cloze',
    fields: [TemplateField(key: 'text', label: '填空文本')],
  ),
  CardTemplate(
    id: 0,
    name: '选择',
    builtin: true,
    builtinModel: 'choice',
    fields: [
      TemplateField(key: 'question', label: '题干'),
      TemplateField(key: 'options', label: '选项'),
      TemplateField(key: 'answer', label: '正确项'),
    ],
  ),
];

/// 模板存储：存 `app_settings`（键 `card_templates_json`），**不新增表**。
///
/// 为什么值得单独一层：模板是用户资产，删了就是数据丢失。
/// 这里只负责原样读写；「有卡在用能不能删」的判断在 UI 层用库查询做。
class TemplateStore {
  const TemplateStore(this._db);

  final AppDatabase _db;

  static const _key = 'card_templates_json';

  /// 全部模板：内置三个在前，自定义在后。
  Future<List<CardTemplate>> load() async {
    final custom = await _loadCustom();
    return [...kBuiltinTemplates, ...custom];
  }

  Future<List<CardTemplate>> _loadCustom() async {
    final rows = await _db
        .customSelect(
          "SELECT value FROM app_settings WHERE key = ?",
          variables: [Variable.withString(_key)],
        )
        .get();
    if (rows.isEmpty) return const [];
    final raw = rows.first.read<String>('value');
    if (raw.trim().isEmpty) return const [];
    final List<Object?> list;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      list = decoded;
    } on FormatException {
      return const [];
    }
    final out = <CardTemplate>[];
    for (var i = 0; i < list.length; i++) {
      final item = list[i];
      if (item is! Map) continue;
      final parsed = CardTemplate.parse(0, jsonEncode(item));
      if (parsed == null) continue;
      out.add(parsed.copyWith(id: i + 1));
    }
    return out;
  }

  Future<void> _saveCustom(List<CardTemplate> custom) async {
    final payload = jsonEncode([for (final t in custom) t.toJson()]);
    await _db
        .into(_db.appSettings)
        .insertOnConflictUpdate(
          AppSettingsCompanion.insert(key: _key, value: payload),
        );
  }

  /// 新建自定义模板。
  Future<CardTemplate> create({
    required String name,
    required List<TemplateField> fields,
  }) async {
    final custom = await _loadCustom();
    final next = CardTemplate(
      id: custom.length + 1,
      name: name.trim().isEmpty ? '未命名模板' : name.trim(),
      fields: fields,
      builtin: false,
    );
    await _saveCustom([...custom, next]);
    return next;
  }

  /// 更新自定义模板（内置模板拒绝）。
  Future<void> update(CardTemplate template) async {
    if (template.builtin) {
      throw StateError('内置模板只读，只能「以此为模板新建」');
    }
    final custom = await _loadCustom();
    final index = custom.indexWhere((t) => t.id == template.id);
    if (index < 0) throw StateError('模板不存在');
    final next = [...custom];
    next[index] = template;
    await _saveCustom(next);
  }

  /// 删除自定义模板。调用方须先确认没有卡片在用。
  Future<void> delete(int id) async {
    final custom = await _loadCustom();
    await _saveCustom([
      for (final t in custom)
        if (t.id != id) t,
    ]);
  }

  /// 给 [desired] 找一个**没被占用**的名字（v3.10）。
  ///
  /// 为什么必须要这个：模板没有稳定标识，卡片快照里存的是**模板名**，
  /// `countCardsUsingTemplate` 靠 `snap['name'] == templateName` 统计。
  /// 两个同名模板会互相串——各 1 张卡的两个模板，界面上都显示「2 张在用」，
  /// 于是删掉其中一个会被另一个的卡挡住。真机上「正反面 副本」重复两次
  /// 就是这么来的：复制时硬编码 `'${template.name} 副本'`，不查重名。
  ///
  /// 规则：优先用原名；被占了就依次试 `原名 2`、`原名 3`……
  /// [excludeId] 用于「重命名」场景：自己正在用的名字不算占用。
  Future<String> uniqueName(String desired, {int? excludeId}) async {
    final base = desired.trim().isEmpty ? '未命名模板' : desired.trim();
    final custom = await _loadCustom();
    final taken = {
      for (final t in custom)
        if (t.id != excludeId) t.name,
    };
    // 内置名也不许占用：不然新模板会跟「正反面/填空/选择」在胶囊条上撞名。
    taken.addAll(kBuiltinTemplates.map((t) => t.name));

    if (!taken.contains(base)) return base;
    var n = 2;
    while (taken.contains('$base $n')) {
      n++;
    }
    return '$base $n';
  }

  /// 按名称找模板（卡片存的是模板快照，按 name 对齐）。
  Future<CardTemplate?> findByName(String name) async {
    final all = await load();
    for (final t in all) {
      if (t.name == name) return t;
    }
    return null;
  }
}
