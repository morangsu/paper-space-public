// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'database.dart';

// ignore_for_file: type=lint
class $DecksTable extends Decks with TableInfo<$DecksTable, DeckRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $DecksTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _configJsonMeta = const VerificationMeta(
    'configJson',
  );
  @override
  late final GeneratedColumn<String> configJson = GeneratedColumn<String>(
    'config_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('{}'),
  );
  static const VerificationMeta _parentIdMeta = const VerificationMeta(
    'parentId',
  );
  @override
  late final GeneratedColumn<int> parentId = GeneratedColumn<int>(
    'parent_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    configJson,
    parentId,
    deletedAt,
    createdAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'decks';
  @override
  VerificationContext validateIntegrity(
    Insertable<DeckRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('config_json')) {
      context.handle(
        _configJsonMeta,
        configJson.isAcceptableOrUnknown(data['config_json']!, _configJsonMeta),
      );
    }
    if (data.containsKey('parent_id')) {
      context.handle(
        _parentIdMeta,
        parentId.isAcceptableOrUnknown(data['parent_id']!, _parentIdMeta),
      );
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  DeckRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return DeckRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      configJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}config_json'],
      )!,
      parentId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}parent_id'],
      ),
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
    );
  }

  @override
  $DecksTable createAlias(String alias) {
    return $DecksTable(attachedDatabase, alias);
  }
}

class DeckRow extends DataClass implements Insertable<DeckRow> {
  final int id;
  final String name;
  final String configJson;
  final int? parentId;
  final int? deletedAt;
  final int createdAt;
  const DeckRow({
    required this.id,
    required this.name,
    required this.configJson,
    this.parentId,
    this.deletedAt,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['name'] = Variable<String>(name);
    map['config_json'] = Variable<String>(configJson);
    if (!nullToAbsent || parentId != null) {
      map['parent_id'] = Variable<int>(parentId);
    }
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    map['created_at'] = Variable<int>(createdAt);
    return map;
  }

  DecksCompanion toCompanion(bool nullToAbsent) {
    return DecksCompanion(
      id: Value(id),
      name: Value(name),
      configJson: Value(configJson),
      parentId: parentId == null && nullToAbsent
          ? const Value.absent()
          : Value(parentId),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      createdAt: Value(createdAt),
    );
  }

  factory DeckRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return DeckRow(
      id: serializer.fromJson<int>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      configJson: serializer.fromJson<String>(json['configJson']),
      parentId: serializer.fromJson<int?>(json['parentId']),
      deletedAt: serializer.fromJson<int?>(json['deletedAt']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'name': serializer.toJson<String>(name),
      'configJson': serializer.toJson<String>(configJson),
      'parentId': serializer.toJson<int?>(parentId),
      'deletedAt': serializer.toJson<int?>(deletedAt),
      'createdAt': serializer.toJson<int>(createdAt),
    };
  }

  DeckRow copyWith({
    int? id,
    String? name,
    String? configJson,
    Value<int?> parentId = const Value.absent(),
    Value<int?> deletedAt = const Value.absent(),
    int? createdAt,
  }) => DeckRow(
    id: id ?? this.id,
    name: name ?? this.name,
    configJson: configJson ?? this.configJson,
    parentId: parentId.present ? parentId.value : this.parentId,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    createdAt: createdAt ?? this.createdAt,
  );
  DeckRow copyWithCompanion(DecksCompanion data) {
    return DeckRow(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      configJson: data.configJson.present
          ? data.configJson.value
          : this.configJson,
      parentId: data.parentId.present ? data.parentId.value : this.parentId,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('DeckRow(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('configJson: $configJson, ')
          ..write('parentId: $parentId, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, name, configJson, parentId, deletedAt, createdAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DeckRow &&
          other.id == this.id &&
          other.name == this.name &&
          other.configJson == this.configJson &&
          other.parentId == this.parentId &&
          other.deletedAt == this.deletedAt &&
          other.createdAt == this.createdAt);
}

class DecksCompanion extends UpdateCompanion<DeckRow> {
  final Value<int> id;
  final Value<String> name;
  final Value<String> configJson;
  final Value<int?> parentId;
  final Value<int?> deletedAt;
  final Value<int> createdAt;
  const DecksCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.configJson = const Value.absent(),
    this.parentId = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.createdAt = const Value.absent(),
  });
  DecksCompanion.insert({
    this.id = const Value.absent(),
    required String name,
    this.configJson = const Value.absent(),
    this.parentId = const Value.absent(),
    this.deletedAt = const Value.absent(),
    required int createdAt,
  }) : name = Value(name),
       createdAt = Value(createdAt);
  static Insertable<DeckRow> custom({
    Expression<int>? id,
    Expression<String>? name,
    Expression<String>? configJson,
    Expression<int>? parentId,
    Expression<int>? deletedAt,
    Expression<int>? createdAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (configJson != null) 'config_json': configJson,
      if (parentId != null) 'parent_id': parentId,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (createdAt != null) 'created_at': createdAt,
    });
  }

  DecksCompanion copyWith({
    Value<int>? id,
    Value<String>? name,
    Value<String>? configJson,
    Value<int?>? parentId,
    Value<int?>? deletedAt,
    Value<int>? createdAt,
  }) {
    return DecksCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      configJson: configJson ?? this.configJson,
      parentId: parentId ?? this.parentId,
      deletedAt: deletedAt ?? this.deletedAt,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (configJson.present) {
      map['config_json'] = Variable<String>(configJson.value);
    }
    if (parentId.present) {
      map['parent_id'] = Variable<int>(parentId.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('DecksCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('configJson: $configJson, ')
          ..write('parentId: $parentId, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }
}

class $NotesTable extends Notes with TableInfo<$NotesTable, NoteRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $NotesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _deckIdMeta = const VerificationMeta('deckId');
  @override
  late final GeneratedColumn<int> deckId = GeneratedColumn<int>(
    'deck_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES decks (id)',
    ),
  );
  static const VerificationMeta _modelTypeMeta = const VerificationMeta(
    'modelType',
  );
  @override
  late final GeneratedColumn<String> modelType = GeneratedColumn<String>(
    'model_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _fieldsJsonMeta = const VerificationMeta(
    'fieldsJson',
  );
  @override
  late final GeneratedColumn<String> fieldsJson = GeneratedColumn<String>(
    'fields_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _tagsJsonMeta = const VerificationMeta(
    'tagsJson',
  );
  @override
  late final GeneratedColumn<String> tagsJson = GeneratedColumn<String>(
    'tags_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  static const VerificationMeta _sourceMeta = const VerificationMeta('source');
  @override
  late final GeneratedColumn<String> source = GeneratedColumn<String>(
    'source',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _uidMeta = const VerificationMeta('uid');
  @override
  late final GeneratedColumn<String> uid = GeneratedColumn<String>(
    'uid',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    deckId,
    modelType,
    fieldsJson,
    tagsJson,
    source,
    uid,
    deletedAt,
    createdAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'notes';
  @override
  VerificationContext validateIntegrity(
    Insertable<NoteRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('deck_id')) {
      context.handle(
        _deckIdMeta,
        deckId.isAcceptableOrUnknown(data['deck_id']!, _deckIdMeta),
      );
    } else if (isInserting) {
      context.missing(_deckIdMeta);
    }
    if (data.containsKey('model_type')) {
      context.handle(
        _modelTypeMeta,
        modelType.isAcceptableOrUnknown(data['model_type']!, _modelTypeMeta),
      );
    } else if (isInserting) {
      context.missing(_modelTypeMeta);
    }
    if (data.containsKey('fields_json')) {
      context.handle(
        _fieldsJsonMeta,
        fieldsJson.isAcceptableOrUnknown(data['fields_json']!, _fieldsJsonMeta),
      );
    } else if (isInserting) {
      context.missing(_fieldsJsonMeta);
    }
    if (data.containsKey('tags_json')) {
      context.handle(
        _tagsJsonMeta,
        tagsJson.isAcceptableOrUnknown(data['tags_json']!, _tagsJsonMeta),
      );
    }
    if (data.containsKey('source')) {
      context.handle(
        _sourceMeta,
        source.isAcceptableOrUnknown(data['source']!, _sourceMeta),
      );
    } else if (isInserting) {
      context.missing(_sourceMeta);
    }
    if (data.containsKey('uid')) {
      context.handle(
        _uidMeta,
        uid.isAcceptableOrUnknown(data['uid']!, _uidMeta),
      );
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  NoteRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return NoteRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      deckId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deck_id'],
      )!,
      modelType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}model_type'],
      )!,
      fieldsJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}fields_json'],
      )!,
      tagsJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}tags_json'],
      )!,
      source: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source'],
      )!,
      uid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uid'],
      ),
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $NotesTable createAlias(String alias) {
    return $NotesTable(attachedDatabase, alias);
  }
}

class NoteRow extends DataClass implements Insertable<NoteRow> {
  final int id;
  final int deckId;
  final String modelType;
  final String fieldsJson;
  final String tagsJson;
  final String source;

  /// schema v3：跨设备稳定标识（UUID v4）。双向同步按它认「同一篇笔记」，
  /// 旧行在打开数据库时由 backfillNoteUids 补写。
  final String? uid;
  final int? deletedAt;
  final int createdAt;
  final int updatedAt;
  const NoteRow({
    required this.id,
    required this.deckId,
    required this.modelType,
    required this.fieldsJson,
    required this.tagsJson,
    required this.source,
    this.uid,
    this.deletedAt,
    required this.createdAt,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['deck_id'] = Variable<int>(deckId);
    map['model_type'] = Variable<String>(modelType);
    map['fields_json'] = Variable<String>(fieldsJson);
    map['tags_json'] = Variable<String>(tagsJson);
    map['source'] = Variable<String>(source);
    if (!nullToAbsent || uid != null) {
      map['uid'] = Variable<String>(uid);
    }
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    return map;
  }

  NotesCompanion toCompanion(bool nullToAbsent) {
    return NotesCompanion(
      id: Value(id),
      deckId: Value(deckId),
      modelType: Value(modelType),
      fieldsJson: Value(fieldsJson),
      tagsJson: Value(tagsJson),
      source: Value(source),
      uid: uid == null && nullToAbsent ? const Value.absent() : Value(uid),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory NoteRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return NoteRow(
      id: serializer.fromJson<int>(json['id']),
      deckId: serializer.fromJson<int>(json['deckId']),
      modelType: serializer.fromJson<String>(json['modelType']),
      fieldsJson: serializer.fromJson<String>(json['fieldsJson']),
      tagsJson: serializer.fromJson<String>(json['tagsJson']),
      source: serializer.fromJson<String>(json['source']),
      uid: serializer.fromJson<String?>(json['uid']),
      deletedAt: serializer.fromJson<int?>(json['deletedAt']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'deckId': serializer.toJson<int>(deckId),
      'modelType': serializer.toJson<String>(modelType),
      'fieldsJson': serializer.toJson<String>(fieldsJson),
      'tagsJson': serializer.toJson<String>(tagsJson),
      'source': serializer.toJson<String>(source),
      'uid': serializer.toJson<String?>(uid),
      'deletedAt': serializer.toJson<int?>(deletedAt),
      'createdAt': serializer.toJson<int>(createdAt),
      'updatedAt': serializer.toJson<int>(updatedAt),
    };
  }

  NoteRow copyWith({
    int? id,
    int? deckId,
    String? modelType,
    String? fieldsJson,
    String? tagsJson,
    String? source,
    Value<String?> uid = const Value.absent(),
    Value<int?> deletedAt = const Value.absent(),
    int? createdAt,
    int? updatedAt,
  }) => NoteRow(
    id: id ?? this.id,
    deckId: deckId ?? this.deckId,
    modelType: modelType ?? this.modelType,
    fieldsJson: fieldsJson ?? this.fieldsJson,
    tagsJson: tagsJson ?? this.tagsJson,
    source: source ?? this.source,
    uid: uid.present ? uid.value : this.uid,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  NoteRow copyWithCompanion(NotesCompanion data) {
    return NoteRow(
      id: data.id.present ? data.id.value : this.id,
      deckId: data.deckId.present ? data.deckId.value : this.deckId,
      modelType: data.modelType.present ? data.modelType.value : this.modelType,
      fieldsJson: data.fieldsJson.present
          ? data.fieldsJson.value
          : this.fieldsJson,
      tagsJson: data.tagsJson.present ? data.tagsJson.value : this.tagsJson,
      source: data.source.present ? data.source.value : this.source,
      uid: data.uid.present ? data.uid.value : this.uid,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('NoteRow(')
          ..write('id: $id, ')
          ..write('deckId: $deckId, ')
          ..write('modelType: $modelType, ')
          ..write('fieldsJson: $fieldsJson, ')
          ..write('tagsJson: $tagsJson, ')
          ..write('source: $source, ')
          ..write('uid: $uid, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    deckId,
    modelType,
    fieldsJson,
    tagsJson,
    source,
    uid,
    deletedAt,
    createdAt,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is NoteRow &&
          other.id == this.id &&
          other.deckId == this.deckId &&
          other.modelType == this.modelType &&
          other.fieldsJson == this.fieldsJson &&
          other.tagsJson == this.tagsJson &&
          other.source == this.source &&
          other.uid == this.uid &&
          other.deletedAt == this.deletedAt &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class NotesCompanion extends UpdateCompanion<NoteRow> {
  final Value<int> id;
  final Value<int> deckId;
  final Value<String> modelType;
  final Value<String> fieldsJson;
  final Value<String> tagsJson;
  final Value<String> source;
  final Value<String?> uid;
  final Value<int?> deletedAt;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  const NotesCompanion({
    this.id = const Value.absent(),
    this.deckId = const Value.absent(),
    this.modelType = const Value.absent(),
    this.fieldsJson = const Value.absent(),
    this.tagsJson = const Value.absent(),
    this.source = const Value.absent(),
    this.uid = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
  });
  NotesCompanion.insert({
    this.id = const Value.absent(),
    required int deckId,
    required String modelType,
    required String fieldsJson,
    this.tagsJson = const Value.absent(),
    required String source,
    this.uid = const Value.absent(),
    this.deletedAt = const Value.absent(),
    required int createdAt,
    required int updatedAt,
  }) : deckId = Value(deckId),
       modelType = Value(modelType),
       fieldsJson = Value(fieldsJson),
       source = Value(source),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<NoteRow> custom({
    Expression<int>? id,
    Expression<int>? deckId,
    Expression<String>? modelType,
    Expression<String>? fieldsJson,
    Expression<String>? tagsJson,
    Expression<String>? source,
    Expression<String>? uid,
    Expression<int>? deletedAt,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (deckId != null) 'deck_id': deckId,
      if (modelType != null) 'model_type': modelType,
      if (fieldsJson != null) 'fields_json': fieldsJson,
      if (tagsJson != null) 'tags_json': tagsJson,
      if (source != null) 'source': source,
      if (uid != null) 'uid': uid,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
    });
  }

  NotesCompanion copyWith({
    Value<int>? id,
    Value<int>? deckId,
    Value<String>? modelType,
    Value<String>? fieldsJson,
    Value<String>? tagsJson,
    Value<String>? source,
    Value<String?>? uid,
    Value<int?>? deletedAt,
    Value<int>? createdAt,
    Value<int>? updatedAt,
  }) {
    return NotesCompanion(
      id: id ?? this.id,
      deckId: deckId ?? this.deckId,
      modelType: modelType ?? this.modelType,
      fieldsJson: fieldsJson ?? this.fieldsJson,
      tagsJson: tagsJson ?? this.tagsJson,
      source: source ?? this.source,
      uid: uid ?? this.uid,
      deletedAt: deletedAt ?? this.deletedAt,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (deckId.present) {
      map['deck_id'] = Variable<int>(deckId.value);
    }
    if (modelType.present) {
      map['model_type'] = Variable<String>(modelType.value);
    }
    if (fieldsJson.present) {
      map['fields_json'] = Variable<String>(fieldsJson.value);
    }
    if (tagsJson.present) {
      map['tags_json'] = Variable<String>(tagsJson.value);
    }
    if (source.present) {
      map['source'] = Variable<String>(source.value);
    }
    if (uid.present) {
      map['uid'] = Variable<String>(uid.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('NotesCompanion(')
          ..write('id: $id, ')
          ..write('deckId: $deckId, ')
          ..write('modelType: $modelType, ')
          ..write('fieldsJson: $fieldsJson, ')
          ..write('tagsJson: $tagsJson, ')
          ..write('source: $source, ')
          ..write('uid: $uid, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }
}

class $CardsTable extends Cards with TableInfo<$CardsTable, CardRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CardsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _noteIdMeta = const VerificationMeta('noteId');
  @override
  late final GeneratedColumn<int> noteId = GeneratedColumn<int>(
    'note_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES notes (id)',
    ),
  );
  static const VerificationMeta _deckIdMeta = const VerificationMeta('deckId');
  @override
  late final GeneratedColumn<int> deckId = GeneratedColumn<int>(
    'deck_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES decks (id)',
    ),
  );
  static const VerificationMeta _ordMeta = const VerificationMeta('ord');
  @override
  late final GeneratedColumn<int> ord = GeneratedColumn<int>(
    'ord',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _stateMeta = const VerificationMeta('state');
  @override
  late final GeneratedColumn<int> state = GeneratedColumn<int>(
    'state',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _stepIdxMeta = const VerificationMeta(
    'stepIdx',
  );
  @override
  late final GeneratedColumn<int> stepIdx = GeneratedColumn<int>(
    'step_idx',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _stabilityMeta = const VerificationMeta(
    'stability',
  );
  @override
  late final GeneratedColumn<double> stability = GeneratedColumn<double>(
    'stability',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _difficultyMeta = const VerificationMeta(
    'difficulty',
  );
  @override
  late final GeneratedColumn<double> difficulty = GeneratedColumn<double>(
    'difficulty',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _fsrsVersionMeta = const VerificationMeta(
    'fsrsVersion',
  );
  @override
  late final GeneratedColumn<String> fsrsVersion = GeneratedColumn<String>(
    'fsrs_version',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _dueMeta = const VerificationMeta('due');
  @override
  late final GeneratedColumn<int> due = GeneratedColumn<int>(
    'due',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _lastReviewMeta = const VerificationMeta(
    'lastReview',
  );
  @override
  late final GeneratedColumn<int> lastReview = GeneratedColumn<int>(
    'last_review',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _repsMeta = const VerificationMeta('reps');
  @override
  late final GeneratedColumn<int> reps = GeneratedColumn<int>(
    'reps',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _lapsesMeta = const VerificationMeta('lapses');
  @override
  late final GeneratedColumn<int> lapses = GeneratedColumn<int>(
    'lapses',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _suspendedMeta = const VerificationMeta(
    'suspended',
  );
  @override
  late final GeneratedColumn<int> suspended = GeneratedColumn<int>(
    'suspended',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _buriedUntilMeta = const VerificationMeta(
    'buriedUntil',
  );
  @override
  late final GeneratedColumn<int> buriedUntil = GeneratedColumn<int>(
    'buried_until',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _leechMeta = const VerificationMeta('leech');
  @override
  late final GeneratedColumn<int> leech = GeneratedColumn<int>(
    'leech',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _starredMeta = const VerificationMeta(
    'starred',
  );
  @override
  late final GeneratedColumn<int> starred = GeneratedColumn<int>(
    'starred',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _embeddingMeta = const VerificationMeta(
    'embedding',
  );
  @override
  late final GeneratedColumn<Uint8List> embedding = GeneratedColumn<Uint8List>(
    'embedding',
    aliasedName,
    true,
    type: DriftSqlType.blob,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _embeddingModelVersionMeta =
      const VerificationMeta('embeddingModelVersion');
  @override
  late final GeneratedColumn<String> embeddingModelVersion =
      GeneratedColumn<String>(
        'embedding_model_version',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    noteId,
    deckId,
    ord,
    state,
    stepIdx,
    stability,
    difficulty,
    fsrsVersion,
    due,
    lastReview,
    reps,
    lapses,
    suspended,
    buriedUntil,
    leech,
    starred,
    deletedAt,
    embedding,
    embeddingModelVersion,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'cards';
  @override
  VerificationContext validateIntegrity(
    Insertable<CardRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('note_id')) {
      context.handle(
        _noteIdMeta,
        noteId.isAcceptableOrUnknown(data['note_id']!, _noteIdMeta),
      );
    } else if (isInserting) {
      context.missing(_noteIdMeta);
    }
    if (data.containsKey('deck_id')) {
      context.handle(
        _deckIdMeta,
        deckId.isAcceptableOrUnknown(data['deck_id']!, _deckIdMeta),
      );
    } else if (isInserting) {
      context.missing(_deckIdMeta);
    }
    if (data.containsKey('ord')) {
      context.handle(
        _ordMeta,
        ord.isAcceptableOrUnknown(data['ord']!, _ordMeta),
      );
    } else if (isInserting) {
      context.missing(_ordMeta);
    }
    if (data.containsKey('state')) {
      context.handle(
        _stateMeta,
        state.isAcceptableOrUnknown(data['state']!, _stateMeta),
      );
    } else if (isInserting) {
      context.missing(_stateMeta);
    }
    if (data.containsKey('step_idx')) {
      context.handle(
        _stepIdxMeta,
        stepIdx.isAcceptableOrUnknown(data['step_idx']!, _stepIdxMeta),
      );
    }
    if (data.containsKey('stability')) {
      context.handle(
        _stabilityMeta,
        stability.isAcceptableOrUnknown(data['stability']!, _stabilityMeta),
      );
    }
    if (data.containsKey('difficulty')) {
      context.handle(
        _difficultyMeta,
        difficulty.isAcceptableOrUnknown(data['difficulty']!, _difficultyMeta),
      );
    }
    if (data.containsKey('fsrs_version')) {
      context.handle(
        _fsrsVersionMeta,
        fsrsVersion.isAcceptableOrUnknown(
          data['fsrs_version']!,
          _fsrsVersionMeta,
        ),
      );
    }
    if (data.containsKey('due')) {
      context.handle(
        _dueMeta,
        due.isAcceptableOrUnknown(data['due']!, _dueMeta),
      );
    } else if (isInserting) {
      context.missing(_dueMeta);
    }
    if (data.containsKey('last_review')) {
      context.handle(
        _lastReviewMeta,
        lastReview.isAcceptableOrUnknown(data['last_review']!, _lastReviewMeta),
      );
    }
    if (data.containsKey('reps')) {
      context.handle(
        _repsMeta,
        reps.isAcceptableOrUnknown(data['reps']!, _repsMeta),
      );
    }
    if (data.containsKey('lapses')) {
      context.handle(
        _lapsesMeta,
        lapses.isAcceptableOrUnknown(data['lapses']!, _lapsesMeta),
      );
    }
    if (data.containsKey('suspended')) {
      context.handle(
        _suspendedMeta,
        suspended.isAcceptableOrUnknown(data['suspended']!, _suspendedMeta),
      );
    }
    if (data.containsKey('buried_until')) {
      context.handle(
        _buriedUntilMeta,
        buriedUntil.isAcceptableOrUnknown(
          data['buried_until']!,
          _buriedUntilMeta,
        ),
      );
    }
    if (data.containsKey('leech')) {
      context.handle(
        _leechMeta,
        leech.isAcceptableOrUnknown(data['leech']!, _leechMeta),
      );
    }
    if (data.containsKey('starred')) {
      context.handle(
        _starredMeta,
        starred.isAcceptableOrUnknown(data['starred']!, _starredMeta),
      );
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('embedding')) {
      context.handle(
        _embeddingMeta,
        embedding.isAcceptableOrUnknown(data['embedding']!, _embeddingMeta),
      );
    }
    if (data.containsKey('embedding_model_version')) {
      context.handle(
        _embeddingModelVersionMeta,
        embeddingModelVersion.isAcceptableOrUnknown(
          data['embedding_model_version']!,
          _embeddingModelVersionMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  CardRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return CardRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      noteId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}note_id'],
      )!,
      deckId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deck_id'],
      )!,
      ord: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}ord'],
      )!,
      state: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}state'],
      )!,
      stepIdx: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}step_idx'],
      )!,
      stability: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}stability'],
      )!,
      difficulty: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}difficulty'],
      )!,
      fsrsVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}fsrs_version'],
      ),
      due: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}due'],
      )!,
      lastReview: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_review'],
      ),
      reps: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}reps'],
      )!,
      lapses: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}lapses'],
      )!,
      suspended: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}suspended'],
      )!,
      buriedUntil: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}buried_until'],
      ),
      leech: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}leech'],
      )!,
      starred: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}starred'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      embedding: attachedDatabase.typeMapping.read(
        DriftSqlType.blob,
        data['${effectivePrefix}embedding'],
      ),
      embeddingModelVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}embedding_model_version'],
      ),
    );
  }

  @override
  $CardsTable createAlias(String alias) {
    return $CardsTable(attachedDatabase, alias);
  }
}

class CardRow extends DataClass implements Insertable<CardRow> {
  final int id;
  final int noteId;
  final int deckId;
  final int ord;
  final int state;
  final int stepIdx;
  final double stability;
  final double difficulty;
  final String? fsrsVersion;
  final int due;
  final int? lastReview;
  final int reps;
  final int lapses;
  final int suspended;
  final int? buriedUntil;
  final int leech;
  final int starred;
  final int? deletedAt;
  final Uint8List? embedding;
  final String? embeddingModelVersion;
  const CardRow({
    required this.id,
    required this.noteId,
    required this.deckId,
    required this.ord,
    required this.state,
    required this.stepIdx,
    required this.stability,
    required this.difficulty,
    this.fsrsVersion,
    required this.due,
    this.lastReview,
    required this.reps,
    required this.lapses,
    required this.suspended,
    this.buriedUntil,
    required this.leech,
    required this.starred,
    this.deletedAt,
    this.embedding,
    this.embeddingModelVersion,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['note_id'] = Variable<int>(noteId);
    map['deck_id'] = Variable<int>(deckId);
    map['ord'] = Variable<int>(ord);
    map['state'] = Variable<int>(state);
    map['step_idx'] = Variable<int>(stepIdx);
    map['stability'] = Variable<double>(stability);
    map['difficulty'] = Variable<double>(difficulty);
    if (!nullToAbsent || fsrsVersion != null) {
      map['fsrs_version'] = Variable<String>(fsrsVersion);
    }
    map['due'] = Variable<int>(due);
    if (!nullToAbsent || lastReview != null) {
      map['last_review'] = Variable<int>(lastReview);
    }
    map['reps'] = Variable<int>(reps);
    map['lapses'] = Variable<int>(lapses);
    map['suspended'] = Variable<int>(suspended);
    if (!nullToAbsent || buriedUntil != null) {
      map['buried_until'] = Variable<int>(buriedUntil);
    }
    map['leech'] = Variable<int>(leech);
    map['starred'] = Variable<int>(starred);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    if (!nullToAbsent || embedding != null) {
      map['embedding'] = Variable<Uint8List>(embedding);
    }
    if (!nullToAbsent || embeddingModelVersion != null) {
      map['embedding_model_version'] = Variable<String>(embeddingModelVersion);
    }
    return map;
  }

  CardsCompanion toCompanion(bool nullToAbsent) {
    return CardsCompanion(
      id: Value(id),
      noteId: Value(noteId),
      deckId: Value(deckId),
      ord: Value(ord),
      state: Value(state),
      stepIdx: Value(stepIdx),
      stability: Value(stability),
      difficulty: Value(difficulty),
      fsrsVersion: fsrsVersion == null && nullToAbsent
          ? const Value.absent()
          : Value(fsrsVersion),
      due: Value(due),
      lastReview: lastReview == null && nullToAbsent
          ? const Value.absent()
          : Value(lastReview),
      reps: Value(reps),
      lapses: Value(lapses),
      suspended: Value(suspended),
      buriedUntil: buriedUntil == null && nullToAbsent
          ? const Value.absent()
          : Value(buriedUntil),
      leech: Value(leech),
      starred: Value(starred),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      embedding: embedding == null && nullToAbsent
          ? const Value.absent()
          : Value(embedding),
      embeddingModelVersion: embeddingModelVersion == null && nullToAbsent
          ? const Value.absent()
          : Value(embeddingModelVersion),
    );
  }

  factory CardRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return CardRow(
      id: serializer.fromJson<int>(json['id']),
      noteId: serializer.fromJson<int>(json['noteId']),
      deckId: serializer.fromJson<int>(json['deckId']),
      ord: serializer.fromJson<int>(json['ord']),
      state: serializer.fromJson<int>(json['state']),
      stepIdx: serializer.fromJson<int>(json['stepIdx']),
      stability: serializer.fromJson<double>(json['stability']),
      difficulty: serializer.fromJson<double>(json['difficulty']),
      fsrsVersion: serializer.fromJson<String?>(json['fsrsVersion']),
      due: serializer.fromJson<int>(json['due']),
      lastReview: serializer.fromJson<int?>(json['lastReview']),
      reps: serializer.fromJson<int>(json['reps']),
      lapses: serializer.fromJson<int>(json['lapses']),
      suspended: serializer.fromJson<int>(json['suspended']),
      buriedUntil: serializer.fromJson<int?>(json['buriedUntil']),
      leech: serializer.fromJson<int>(json['leech']),
      starred: serializer.fromJson<int>(json['starred']),
      deletedAt: serializer.fromJson<int?>(json['deletedAt']),
      embedding: serializer.fromJson<Uint8List?>(json['embedding']),
      embeddingModelVersion: serializer.fromJson<String?>(
        json['embeddingModelVersion'],
      ),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'noteId': serializer.toJson<int>(noteId),
      'deckId': serializer.toJson<int>(deckId),
      'ord': serializer.toJson<int>(ord),
      'state': serializer.toJson<int>(state),
      'stepIdx': serializer.toJson<int>(stepIdx),
      'stability': serializer.toJson<double>(stability),
      'difficulty': serializer.toJson<double>(difficulty),
      'fsrsVersion': serializer.toJson<String?>(fsrsVersion),
      'due': serializer.toJson<int>(due),
      'lastReview': serializer.toJson<int?>(lastReview),
      'reps': serializer.toJson<int>(reps),
      'lapses': serializer.toJson<int>(lapses),
      'suspended': serializer.toJson<int>(suspended),
      'buriedUntil': serializer.toJson<int?>(buriedUntil),
      'leech': serializer.toJson<int>(leech),
      'starred': serializer.toJson<int>(starred),
      'deletedAt': serializer.toJson<int?>(deletedAt),
      'embedding': serializer.toJson<Uint8List?>(embedding),
      'embeddingModelVersion': serializer.toJson<String?>(
        embeddingModelVersion,
      ),
    };
  }

  CardRow copyWith({
    int? id,
    int? noteId,
    int? deckId,
    int? ord,
    int? state,
    int? stepIdx,
    double? stability,
    double? difficulty,
    Value<String?> fsrsVersion = const Value.absent(),
    int? due,
    Value<int?> lastReview = const Value.absent(),
    int? reps,
    int? lapses,
    int? suspended,
    Value<int?> buriedUntil = const Value.absent(),
    int? leech,
    int? starred,
    Value<int?> deletedAt = const Value.absent(),
    Value<Uint8List?> embedding = const Value.absent(),
    Value<String?> embeddingModelVersion = const Value.absent(),
  }) => CardRow(
    id: id ?? this.id,
    noteId: noteId ?? this.noteId,
    deckId: deckId ?? this.deckId,
    ord: ord ?? this.ord,
    state: state ?? this.state,
    stepIdx: stepIdx ?? this.stepIdx,
    stability: stability ?? this.stability,
    difficulty: difficulty ?? this.difficulty,
    fsrsVersion: fsrsVersion.present ? fsrsVersion.value : this.fsrsVersion,
    due: due ?? this.due,
    lastReview: lastReview.present ? lastReview.value : this.lastReview,
    reps: reps ?? this.reps,
    lapses: lapses ?? this.lapses,
    suspended: suspended ?? this.suspended,
    buriedUntil: buriedUntil.present ? buriedUntil.value : this.buriedUntil,
    leech: leech ?? this.leech,
    starred: starred ?? this.starred,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    embedding: embedding.present ? embedding.value : this.embedding,
    embeddingModelVersion: embeddingModelVersion.present
        ? embeddingModelVersion.value
        : this.embeddingModelVersion,
  );
  CardRow copyWithCompanion(CardsCompanion data) {
    return CardRow(
      id: data.id.present ? data.id.value : this.id,
      noteId: data.noteId.present ? data.noteId.value : this.noteId,
      deckId: data.deckId.present ? data.deckId.value : this.deckId,
      ord: data.ord.present ? data.ord.value : this.ord,
      state: data.state.present ? data.state.value : this.state,
      stepIdx: data.stepIdx.present ? data.stepIdx.value : this.stepIdx,
      stability: data.stability.present ? data.stability.value : this.stability,
      difficulty: data.difficulty.present
          ? data.difficulty.value
          : this.difficulty,
      fsrsVersion: data.fsrsVersion.present
          ? data.fsrsVersion.value
          : this.fsrsVersion,
      due: data.due.present ? data.due.value : this.due,
      lastReview: data.lastReview.present
          ? data.lastReview.value
          : this.lastReview,
      reps: data.reps.present ? data.reps.value : this.reps,
      lapses: data.lapses.present ? data.lapses.value : this.lapses,
      suspended: data.suspended.present ? data.suspended.value : this.suspended,
      buriedUntil: data.buriedUntil.present
          ? data.buriedUntil.value
          : this.buriedUntil,
      leech: data.leech.present ? data.leech.value : this.leech,
      starred: data.starred.present ? data.starred.value : this.starred,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      embedding: data.embedding.present ? data.embedding.value : this.embedding,
      embeddingModelVersion: data.embeddingModelVersion.present
          ? data.embeddingModelVersion.value
          : this.embeddingModelVersion,
    );
  }

  @override
  String toString() {
    return (StringBuffer('CardRow(')
          ..write('id: $id, ')
          ..write('noteId: $noteId, ')
          ..write('deckId: $deckId, ')
          ..write('ord: $ord, ')
          ..write('state: $state, ')
          ..write('stepIdx: $stepIdx, ')
          ..write('stability: $stability, ')
          ..write('difficulty: $difficulty, ')
          ..write('fsrsVersion: $fsrsVersion, ')
          ..write('due: $due, ')
          ..write('lastReview: $lastReview, ')
          ..write('reps: $reps, ')
          ..write('lapses: $lapses, ')
          ..write('suspended: $suspended, ')
          ..write('buriedUntil: $buriedUntil, ')
          ..write('leech: $leech, ')
          ..write('starred: $starred, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('embedding: $embedding, ')
          ..write('embeddingModelVersion: $embeddingModelVersion')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    noteId,
    deckId,
    ord,
    state,
    stepIdx,
    stability,
    difficulty,
    fsrsVersion,
    due,
    lastReview,
    reps,
    lapses,
    suspended,
    buriedUntil,
    leech,
    starred,
    deletedAt,
    $driftBlobEquality.hash(embedding),
    embeddingModelVersion,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CardRow &&
          other.id == this.id &&
          other.noteId == this.noteId &&
          other.deckId == this.deckId &&
          other.ord == this.ord &&
          other.state == this.state &&
          other.stepIdx == this.stepIdx &&
          other.stability == this.stability &&
          other.difficulty == this.difficulty &&
          other.fsrsVersion == this.fsrsVersion &&
          other.due == this.due &&
          other.lastReview == this.lastReview &&
          other.reps == this.reps &&
          other.lapses == this.lapses &&
          other.suspended == this.suspended &&
          other.buriedUntil == this.buriedUntil &&
          other.leech == this.leech &&
          other.starred == this.starred &&
          other.deletedAt == this.deletedAt &&
          $driftBlobEquality.equals(other.embedding, this.embedding) &&
          other.embeddingModelVersion == this.embeddingModelVersion);
}

class CardsCompanion extends UpdateCompanion<CardRow> {
  final Value<int> id;
  final Value<int> noteId;
  final Value<int> deckId;
  final Value<int> ord;
  final Value<int> state;
  final Value<int> stepIdx;
  final Value<double> stability;
  final Value<double> difficulty;
  final Value<String?> fsrsVersion;
  final Value<int> due;
  final Value<int?> lastReview;
  final Value<int> reps;
  final Value<int> lapses;
  final Value<int> suspended;
  final Value<int?> buriedUntil;
  final Value<int> leech;
  final Value<int> starred;
  final Value<int?> deletedAt;
  final Value<Uint8List?> embedding;
  final Value<String?> embeddingModelVersion;
  const CardsCompanion({
    this.id = const Value.absent(),
    this.noteId = const Value.absent(),
    this.deckId = const Value.absent(),
    this.ord = const Value.absent(),
    this.state = const Value.absent(),
    this.stepIdx = const Value.absent(),
    this.stability = const Value.absent(),
    this.difficulty = const Value.absent(),
    this.fsrsVersion = const Value.absent(),
    this.due = const Value.absent(),
    this.lastReview = const Value.absent(),
    this.reps = const Value.absent(),
    this.lapses = const Value.absent(),
    this.suspended = const Value.absent(),
    this.buriedUntil = const Value.absent(),
    this.leech = const Value.absent(),
    this.starred = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.embedding = const Value.absent(),
    this.embeddingModelVersion = const Value.absent(),
  });
  CardsCompanion.insert({
    this.id = const Value.absent(),
    required int noteId,
    required int deckId,
    required int ord,
    required int state,
    this.stepIdx = const Value.absent(),
    this.stability = const Value.absent(),
    this.difficulty = const Value.absent(),
    this.fsrsVersion = const Value.absent(),
    required int due,
    this.lastReview = const Value.absent(),
    this.reps = const Value.absent(),
    this.lapses = const Value.absent(),
    this.suspended = const Value.absent(),
    this.buriedUntil = const Value.absent(),
    this.leech = const Value.absent(),
    this.starred = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.embedding = const Value.absent(),
    this.embeddingModelVersion = const Value.absent(),
  }) : noteId = Value(noteId),
       deckId = Value(deckId),
       ord = Value(ord),
       state = Value(state),
       due = Value(due);
  static Insertable<CardRow> custom({
    Expression<int>? id,
    Expression<int>? noteId,
    Expression<int>? deckId,
    Expression<int>? ord,
    Expression<int>? state,
    Expression<int>? stepIdx,
    Expression<double>? stability,
    Expression<double>? difficulty,
    Expression<String>? fsrsVersion,
    Expression<int>? due,
    Expression<int>? lastReview,
    Expression<int>? reps,
    Expression<int>? lapses,
    Expression<int>? suspended,
    Expression<int>? buriedUntil,
    Expression<int>? leech,
    Expression<int>? starred,
    Expression<int>? deletedAt,
    Expression<Uint8List>? embedding,
    Expression<String>? embeddingModelVersion,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (noteId != null) 'note_id': noteId,
      if (deckId != null) 'deck_id': deckId,
      if (ord != null) 'ord': ord,
      if (state != null) 'state': state,
      if (stepIdx != null) 'step_idx': stepIdx,
      if (stability != null) 'stability': stability,
      if (difficulty != null) 'difficulty': difficulty,
      if (fsrsVersion != null) 'fsrs_version': fsrsVersion,
      if (due != null) 'due': due,
      if (lastReview != null) 'last_review': lastReview,
      if (reps != null) 'reps': reps,
      if (lapses != null) 'lapses': lapses,
      if (suspended != null) 'suspended': suspended,
      if (buriedUntil != null) 'buried_until': buriedUntil,
      if (leech != null) 'leech': leech,
      if (starred != null) 'starred': starred,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (embedding != null) 'embedding': embedding,
      if (embeddingModelVersion != null)
        'embedding_model_version': embeddingModelVersion,
    });
  }

  CardsCompanion copyWith({
    Value<int>? id,
    Value<int>? noteId,
    Value<int>? deckId,
    Value<int>? ord,
    Value<int>? state,
    Value<int>? stepIdx,
    Value<double>? stability,
    Value<double>? difficulty,
    Value<String?>? fsrsVersion,
    Value<int>? due,
    Value<int?>? lastReview,
    Value<int>? reps,
    Value<int>? lapses,
    Value<int>? suspended,
    Value<int?>? buriedUntil,
    Value<int>? leech,
    Value<int>? starred,
    Value<int?>? deletedAt,
    Value<Uint8List?>? embedding,
    Value<String?>? embeddingModelVersion,
  }) {
    return CardsCompanion(
      id: id ?? this.id,
      noteId: noteId ?? this.noteId,
      deckId: deckId ?? this.deckId,
      ord: ord ?? this.ord,
      state: state ?? this.state,
      stepIdx: stepIdx ?? this.stepIdx,
      stability: stability ?? this.stability,
      difficulty: difficulty ?? this.difficulty,
      fsrsVersion: fsrsVersion ?? this.fsrsVersion,
      due: due ?? this.due,
      lastReview: lastReview ?? this.lastReview,
      reps: reps ?? this.reps,
      lapses: lapses ?? this.lapses,
      suspended: suspended ?? this.suspended,
      buriedUntil: buriedUntil ?? this.buriedUntil,
      leech: leech ?? this.leech,
      starred: starred ?? this.starred,
      deletedAt: deletedAt ?? this.deletedAt,
      embedding: embedding ?? this.embedding,
      embeddingModelVersion:
          embeddingModelVersion ?? this.embeddingModelVersion,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (noteId.present) {
      map['note_id'] = Variable<int>(noteId.value);
    }
    if (deckId.present) {
      map['deck_id'] = Variable<int>(deckId.value);
    }
    if (ord.present) {
      map['ord'] = Variable<int>(ord.value);
    }
    if (state.present) {
      map['state'] = Variable<int>(state.value);
    }
    if (stepIdx.present) {
      map['step_idx'] = Variable<int>(stepIdx.value);
    }
    if (stability.present) {
      map['stability'] = Variable<double>(stability.value);
    }
    if (difficulty.present) {
      map['difficulty'] = Variable<double>(difficulty.value);
    }
    if (fsrsVersion.present) {
      map['fsrs_version'] = Variable<String>(fsrsVersion.value);
    }
    if (due.present) {
      map['due'] = Variable<int>(due.value);
    }
    if (lastReview.present) {
      map['last_review'] = Variable<int>(lastReview.value);
    }
    if (reps.present) {
      map['reps'] = Variable<int>(reps.value);
    }
    if (lapses.present) {
      map['lapses'] = Variable<int>(lapses.value);
    }
    if (suspended.present) {
      map['suspended'] = Variable<int>(suspended.value);
    }
    if (buriedUntil.present) {
      map['buried_until'] = Variable<int>(buriedUntil.value);
    }
    if (leech.present) {
      map['leech'] = Variable<int>(leech.value);
    }
    if (starred.present) {
      map['starred'] = Variable<int>(starred.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (embedding.present) {
      map['embedding'] = Variable<Uint8List>(embedding.value);
    }
    if (embeddingModelVersion.present) {
      map['embedding_model_version'] = Variable<String>(
        embeddingModelVersion.value,
      );
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CardsCompanion(')
          ..write('id: $id, ')
          ..write('noteId: $noteId, ')
          ..write('deckId: $deckId, ')
          ..write('ord: $ord, ')
          ..write('state: $state, ')
          ..write('stepIdx: $stepIdx, ')
          ..write('stability: $stability, ')
          ..write('difficulty: $difficulty, ')
          ..write('fsrsVersion: $fsrsVersion, ')
          ..write('due: $due, ')
          ..write('lastReview: $lastReview, ')
          ..write('reps: $reps, ')
          ..write('lapses: $lapses, ')
          ..write('suspended: $suspended, ')
          ..write('buriedUntil: $buriedUntil, ')
          ..write('leech: $leech, ')
          ..write('starred: $starred, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('embedding: $embedding, ')
          ..write('embeddingModelVersion: $embeddingModelVersion')
          ..write(')'))
        .toString();
  }
}

class $ReviewLogsTable extends ReviewLogs
    with TableInfo<$ReviewLogsTable, ReviewLogRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ReviewLogsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _cardIdMeta = const VerificationMeta('cardId');
  @override
  late final GeneratedColumn<int> cardId = GeneratedColumn<int>(
    'card_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _gradeMeta = const VerificationMeta('grade');
  @override
  late final GeneratedColumn<int> grade = GeneratedColumn<int>(
    'grade',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _reviewedAtMeta = const VerificationMeta(
    'reviewedAt',
  );
  @override
  late final GeneratedColumn<int> reviewedAt = GeneratedColumn<int>(
    'reviewed_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _reviewedLocalDateMeta = const VerificationMeta(
    'reviewedLocalDate',
  );
  @override
  late final GeneratedColumn<String> reviewedLocalDate =
      GeneratedColumn<String>(
        'reviewed_local_date',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      );
  static const VerificationMeta _fsrsVersionMeta = const VerificationMeta(
    'fsrsVersion',
  );
  @override
  late final GeneratedColumn<String> fsrsVersion = GeneratedColumn<String>(
    'fsrs_version',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _stateBeforeMeta = const VerificationMeta(
    'stateBefore',
  );
  @override
  late final GeneratedColumn<int> stateBefore = GeneratedColumn<int>(
    'state_before',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _stateAfterMeta = const VerificationMeta(
    'stateAfter',
  );
  @override
  late final GeneratedColumn<int> stateAfter = GeneratedColumn<int>(
    'state_after',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _elapsedMsMeta = const VerificationMeta(
    'elapsedMs',
  );
  @override
  late final GeneratedColumn<int> elapsedMs = GeneratedColumn<int>(
    'elapsed_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _elapsedDaysMeta = const VerificationMeta(
    'elapsedDays',
  );
  @override
  late final GeneratedColumn<double> elapsedDays = GeneratedColumn<double>(
    'elapsed_days',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _scheduledDaysMeta = const VerificationMeta(
    'scheduledDays',
  );
  @override
  late final GeneratedColumn<double> scheduledDays = GeneratedColumn<double>(
    'scheduled_days',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _intervalBeforeMsMeta = const VerificationMeta(
    'intervalBeforeMs',
  );
  @override
  late final GeneratedColumn<int> intervalBeforeMs = GeneratedColumn<int>(
    'interval_before_ms',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _stabilityAfterMeta = const VerificationMeta(
    'stabilityAfter',
  );
  @override
  late final GeneratedColumn<double> stabilityAfter = GeneratedColumn<double>(
    'stability_after',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _difficultyAfterMeta = const VerificationMeta(
    'difficultyAfter',
  );
  @override
  late final GeneratedColumn<double> difficultyAfter = GeneratedColumn<double>(
    'difficulty_after',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    cardId,
    grade,
    reviewedAt,
    reviewedLocalDate,
    fsrsVersion,
    stateBefore,
    stateAfter,
    elapsedMs,
    elapsedDays,
    scheduledDays,
    intervalBeforeMs,
    stabilityAfter,
    difficultyAfter,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'review_logs';
  @override
  VerificationContext validateIntegrity(
    Insertable<ReviewLogRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('card_id')) {
      context.handle(
        _cardIdMeta,
        cardId.isAcceptableOrUnknown(data['card_id']!, _cardIdMeta),
      );
    }
    if (data.containsKey('grade')) {
      context.handle(
        _gradeMeta,
        grade.isAcceptableOrUnknown(data['grade']!, _gradeMeta),
      );
    } else if (isInserting) {
      context.missing(_gradeMeta);
    }
    if (data.containsKey('reviewed_at')) {
      context.handle(
        _reviewedAtMeta,
        reviewedAt.isAcceptableOrUnknown(data['reviewed_at']!, _reviewedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_reviewedAtMeta);
    }
    if (data.containsKey('reviewed_local_date')) {
      context.handle(
        _reviewedLocalDateMeta,
        reviewedLocalDate.isAcceptableOrUnknown(
          data['reviewed_local_date']!,
          _reviewedLocalDateMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_reviewedLocalDateMeta);
    }
    if (data.containsKey('fsrs_version')) {
      context.handle(
        _fsrsVersionMeta,
        fsrsVersion.isAcceptableOrUnknown(
          data['fsrs_version']!,
          _fsrsVersionMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_fsrsVersionMeta);
    }
    if (data.containsKey('state_before')) {
      context.handle(
        _stateBeforeMeta,
        stateBefore.isAcceptableOrUnknown(
          data['state_before']!,
          _stateBeforeMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_stateBeforeMeta);
    }
    if (data.containsKey('state_after')) {
      context.handle(
        _stateAfterMeta,
        stateAfter.isAcceptableOrUnknown(data['state_after']!, _stateAfterMeta),
      );
    } else if (isInserting) {
      context.missing(_stateAfterMeta);
    }
    if (data.containsKey('elapsed_ms')) {
      context.handle(
        _elapsedMsMeta,
        elapsedMs.isAcceptableOrUnknown(data['elapsed_ms']!, _elapsedMsMeta),
      );
    } else if (isInserting) {
      context.missing(_elapsedMsMeta);
    }
    if (data.containsKey('elapsed_days')) {
      context.handle(
        _elapsedDaysMeta,
        elapsedDays.isAcceptableOrUnknown(
          data['elapsed_days']!,
          _elapsedDaysMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_elapsedDaysMeta);
    }
    if (data.containsKey('scheduled_days')) {
      context.handle(
        _scheduledDaysMeta,
        scheduledDays.isAcceptableOrUnknown(
          data['scheduled_days']!,
          _scheduledDaysMeta,
        ),
      );
    }
    if (data.containsKey('interval_before_ms')) {
      context.handle(
        _intervalBeforeMsMeta,
        intervalBeforeMs.isAcceptableOrUnknown(
          data['interval_before_ms']!,
          _intervalBeforeMsMeta,
        ),
      );
    }
    if (data.containsKey('stability_after')) {
      context.handle(
        _stabilityAfterMeta,
        stabilityAfter.isAcceptableOrUnknown(
          data['stability_after']!,
          _stabilityAfterMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_stabilityAfterMeta);
    }
    if (data.containsKey('difficulty_after')) {
      context.handle(
        _difficultyAfterMeta,
        difficultyAfter.isAcceptableOrUnknown(
          data['difficulty_after']!,
          _difficultyAfterMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_difficultyAfterMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ReviewLogRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ReviewLogRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      cardId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}card_id'],
      ),
      grade: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}grade'],
      )!,
      reviewedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}reviewed_at'],
      )!,
      reviewedLocalDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}reviewed_local_date'],
      )!,
      fsrsVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}fsrs_version'],
      )!,
      stateBefore: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}state_before'],
      )!,
      stateAfter: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}state_after'],
      )!,
      elapsedMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}elapsed_ms'],
      )!,
      elapsedDays: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}elapsed_days'],
      )!,
      scheduledDays: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}scheduled_days'],
      ),
      intervalBeforeMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}interval_before_ms'],
      ),
      stabilityAfter: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}stability_after'],
      )!,
      difficultyAfter: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}difficulty_after'],
      )!,
    );
  }

  @override
  $ReviewLogsTable createAlias(String alias) {
    return $ReviewLogsTable(attachedDatabase, alias);
  }
}

class ReviewLogRow extends DataClass implements Insertable<ReviewLogRow> {
  final int id;
  final int? cardId;
  final int grade;
  final int reviewedAt;
  final String reviewedLocalDate;
  final String fsrsVersion;
  final int stateBefore;
  final int stateAfter;
  final int elapsedMs;
  final double elapsedDays;
  final double? scheduledDays;
  final int? intervalBeforeMs;
  final double stabilityAfter;
  final double difficultyAfter;
  const ReviewLogRow({
    required this.id,
    this.cardId,
    required this.grade,
    required this.reviewedAt,
    required this.reviewedLocalDate,
    required this.fsrsVersion,
    required this.stateBefore,
    required this.stateAfter,
    required this.elapsedMs,
    required this.elapsedDays,
    this.scheduledDays,
    this.intervalBeforeMs,
    required this.stabilityAfter,
    required this.difficultyAfter,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    if (!nullToAbsent || cardId != null) {
      map['card_id'] = Variable<int>(cardId);
    }
    map['grade'] = Variable<int>(grade);
    map['reviewed_at'] = Variable<int>(reviewedAt);
    map['reviewed_local_date'] = Variable<String>(reviewedLocalDate);
    map['fsrs_version'] = Variable<String>(fsrsVersion);
    map['state_before'] = Variable<int>(stateBefore);
    map['state_after'] = Variable<int>(stateAfter);
    map['elapsed_ms'] = Variable<int>(elapsedMs);
    map['elapsed_days'] = Variable<double>(elapsedDays);
    if (!nullToAbsent || scheduledDays != null) {
      map['scheduled_days'] = Variable<double>(scheduledDays);
    }
    if (!nullToAbsent || intervalBeforeMs != null) {
      map['interval_before_ms'] = Variable<int>(intervalBeforeMs);
    }
    map['stability_after'] = Variable<double>(stabilityAfter);
    map['difficulty_after'] = Variable<double>(difficultyAfter);
    return map;
  }

  ReviewLogsCompanion toCompanion(bool nullToAbsent) {
    return ReviewLogsCompanion(
      id: Value(id),
      cardId: cardId == null && nullToAbsent
          ? const Value.absent()
          : Value(cardId),
      grade: Value(grade),
      reviewedAt: Value(reviewedAt),
      reviewedLocalDate: Value(reviewedLocalDate),
      fsrsVersion: Value(fsrsVersion),
      stateBefore: Value(stateBefore),
      stateAfter: Value(stateAfter),
      elapsedMs: Value(elapsedMs),
      elapsedDays: Value(elapsedDays),
      scheduledDays: scheduledDays == null && nullToAbsent
          ? const Value.absent()
          : Value(scheduledDays),
      intervalBeforeMs: intervalBeforeMs == null && nullToAbsent
          ? const Value.absent()
          : Value(intervalBeforeMs),
      stabilityAfter: Value(stabilityAfter),
      difficultyAfter: Value(difficultyAfter),
    );
  }

  factory ReviewLogRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ReviewLogRow(
      id: serializer.fromJson<int>(json['id']),
      cardId: serializer.fromJson<int?>(json['cardId']),
      grade: serializer.fromJson<int>(json['grade']),
      reviewedAt: serializer.fromJson<int>(json['reviewedAt']),
      reviewedLocalDate: serializer.fromJson<String>(json['reviewedLocalDate']),
      fsrsVersion: serializer.fromJson<String>(json['fsrsVersion']),
      stateBefore: serializer.fromJson<int>(json['stateBefore']),
      stateAfter: serializer.fromJson<int>(json['stateAfter']),
      elapsedMs: serializer.fromJson<int>(json['elapsedMs']),
      elapsedDays: serializer.fromJson<double>(json['elapsedDays']),
      scheduledDays: serializer.fromJson<double?>(json['scheduledDays']),
      intervalBeforeMs: serializer.fromJson<int?>(json['intervalBeforeMs']),
      stabilityAfter: serializer.fromJson<double>(json['stabilityAfter']),
      difficultyAfter: serializer.fromJson<double>(json['difficultyAfter']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'cardId': serializer.toJson<int?>(cardId),
      'grade': serializer.toJson<int>(grade),
      'reviewedAt': serializer.toJson<int>(reviewedAt),
      'reviewedLocalDate': serializer.toJson<String>(reviewedLocalDate),
      'fsrsVersion': serializer.toJson<String>(fsrsVersion),
      'stateBefore': serializer.toJson<int>(stateBefore),
      'stateAfter': serializer.toJson<int>(stateAfter),
      'elapsedMs': serializer.toJson<int>(elapsedMs),
      'elapsedDays': serializer.toJson<double>(elapsedDays),
      'scheduledDays': serializer.toJson<double?>(scheduledDays),
      'intervalBeforeMs': serializer.toJson<int?>(intervalBeforeMs),
      'stabilityAfter': serializer.toJson<double>(stabilityAfter),
      'difficultyAfter': serializer.toJson<double>(difficultyAfter),
    };
  }

  ReviewLogRow copyWith({
    int? id,
    Value<int?> cardId = const Value.absent(),
    int? grade,
    int? reviewedAt,
    String? reviewedLocalDate,
    String? fsrsVersion,
    int? stateBefore,
    int? stateAfter,
    int? elapsedMs,
    double? elapsedDays,
    Value<double?> scheduledDays = const Value.absent(),
    Value<int?> intervalBeforeMs = const Value.absent(),
    double? stabilityAfter,
    double? difficultyAfter,
  }) => ReviewLogRow(
    id: id ?? this.id,
    cardId: cardId.present ? cardId.value : this.cardId,
    grade: grade ?? this.grade,
    reviewedAt: reviewedAt ?? this.reviewedAt,
    reviewedLocalDate: reviewedLocalDate ?? this.reviewedLocalDate,
    fsrsVersion: fsrsVersion ?? this.fsrsVersion,
    stateBefore: stateBefore ?? this.stateBefore,
    stateAfter: stateAfter ?? this.stateAfter,
    elapsedMs: elapsedMs ?? this.elapsedMs,
    elapsedDays: elapsedDays ?? this.elapsedDays,
    scheduledDays: scheduledDays.present
        ? scheduledDays.value
        : this.scheduledDays,
    intervalBeforeMs: intervalBeforeMs.present
        ? intervalBeforeMs.value
        : this.intervalBeforeMs,
    stabilityAfter: stabilityAfter ?? this.stabilityAfter,
    difficultyAfter: difficultyAfter ?? this.difficultyAfter,
  );
  ReviewLogRow copyWithCompanion(ReviewLogsCompanion data) {
    return ReviewLogRow(
      id: data.id.present ? data.id.value : this.id,
      cardId: data.cardId.present ? data.cardId.value : this.cardId,
      grade: data.grade.present ? data.grade.value : this.grade,
      reviewedAt: data.reviewedAt.present
          ? data.reviewedAt.value
          : this.reviewedAt,
      reviewedLocalDate: data.reviewedLocalDate.present
          ? data.reviewedLocalDate.value
          : this.reviewedLocalDate,
      fsrsVersion: data.fsrsVersion.present
          ? data.fsrsVersion.value
          : this.fsrsVersion,
      stateBefore: data.stateBefore.present
          ? data.stateBefore.value
          : this.stateBefore,
      stateAfter: data.stateAfter.present
          ? data.stateAfter.value
          : this.stateAfter,
      elapsedMs: data.elapsedMs.present ? data.elapsedMs.value : this.elapsedMs,
      elapsedDays: data.elapsedDays.present
          ? data.elapsedDays.value
          : this.elapsedDays,
      scheduledDays: data.scheduledDays.present
          ? data.scheduledDays.value
          : this.scheduledDays,
      intervalBeforeMs: data.intervalBeforeMs.present
          ? data.intervalBeforeMs.value
          : this.intervalBeforeMs,
      stabilityAfter: data.stabilityAfter.present
          ? data.stabilityAfter.value
          : this.stabilityAfter,
      difficultyAfter: data.difficultyAfter.present
          ? data.difficultyAfter.value
          : this.difficultyAfter,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ReviewLogRow(')
          ..write('id: $id, ')
          ..write('cardId: $cardId, ')
          ..write('grade: $grade, ')
          ..write('reviewedAt: $reviewedAt, ')
          ..write('reviewedLocalDate: $reviewedLocalDate, ')
          ..write('fsrsVersion: $fsrsVersion, ')
          ..write('stateBefore: $stateBefore, ')
          ..write('stateAfter: $stateAfter, ')
          ..write('elapsedMs: $elapsedMs, ')
          ..write('elapsedDays: $elapsedDays, ')
          ..write('scheduledDays: $scheduledDays, ')
          ..write('intervalBeforeMs: $intervalBeforeMs, ')
          ..write('stabilityAfter: $stabilityAfter, ')
          ..write('difficultyAfter: $difficultyAfter')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    cardId,
    grade,
    reviewedAt,
    reviewedLocalDate,
    fsrsVersion,
    stateBefore,
    stateAfter,
    elapsedMs,
    elapsedDays,
    scheduledDays,
    intervalBeforeMs,
    stabilityAfter,
    difficultyAfter,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ReviewLogRow &&
          other.id == this.id &&
          other.cardId == this.cardId &&
          other.grade == this.grade &&
          other.reviewedAt == this.reviewedAt &&
          other.reviewedLocalDate == this.reviewedLocalDate &&
          other.fsrsVersion == this.fsrsVersion &&
          other.stateBefore == this.stateBefore &&
          other.stateAfter == this.stateAfter &&
          other.elapsedMs == this.elapsedMs &&
          other.elapsedDays == this.elapsedDays &&
          other.scheduledDays == this.scheduledDays &&
          other.intervalBeforeMs == this.intervalBeforeMs &&
          other.stabilityAfter == this.stabilityAfter &&
          other.difficultyAfter == this.difficultyAfter);
}

class ReviewLogsCompanion extends UpdateCompanion<ReviewLogRow> {
  final Value<int> id;
  final Value<int?> cardId;
  final Value<int> grade;
  final Value<int> reviewedAt;
  final Value<String> reviewedLocalDate;
  final Value<String> fsrsVersion;
  final Value<int> stateBefore;
  final Value<int> stateAfter;
  final Value<int> elapsedMs;
  final Value<double> elapsedDays;
  final Value<double?> scheduledDays;
  final Value<int?> intervalBeforeMs;
  final Value<double> stabilityAfter;
  final Value<double> difficultyAfter;
  const ReviewLogsCompanion({
    this.id = const Value.absent(),
    this.cardId = const Value.absent(),
    this.grade = const Value.absent(),
    this.reviewedAt = const Value.absent(),
    this.reviewedLocalDate = const Value.absent(),
    this.fsrsVersion = const Value.absent(),
    this.stateBefore = const Value.absent(),
    this.stateAfter = const Value.absent(),
    this.elapsedMs = const Value.absent(),
    this.elapsedDays = const Value.absent(),
    this.scheduledDays = const Value.absent(),
    this.intervalBeforeMs = const Value.absent(),
    this.stabilityAfter = const Value.absent(),
    this.difficultyAfter = const Value.absent(),
  });
  ReviewLogsCompanion.insert({
    this.id = const Value.absent(),
    this.cardId = const Value.absent(),
    required int grade,
    required int reviewedAt,
    required String reviewedLocalDate,
    required String fsrsVersion,
    required int stateBefore,
    required int stateAfter,
    required int elapsedMs,
    required double elapsedDays,
    this.scheduledDays = const Value.absent(),
    this.intervalBeforeMs = const Value.absent(),
    required double stabilityAfter,
    required double difficultyAfter,
  }) : grade = Value(grade),
       reviewedAt = Value(reviewedAt),
       reviewedLocalDate = Value(reviewedLocalDate),
       fsrsVersion = Value(fsrsVersion),
       stateBefore = Value(stateBefore),
       stateAfter = Value(stateAfter),
       elapsedMs = Value(elapsedMs),
       elapsedDays = Value(elapsedDays),
       stabilityAfter = Value(stabilityAfter),
       difficultyAfter = Value(difficultyAfter);
  static Insertable<ReviewLogRow> custom({
    Expression<int>? id,
    Expression<int>? cardId,
    Expression<int>? grade,
    Expression<int>? reviewedAt,
    Expression<String>? reviewedLocalDate,
    Expression<String>? fsrsVersion,
    Expression<int>? stateBefore,
    Expression<int>? stateAfter,
    Expression<int>? elapsedMs,
    Expression<double>? elapsedDays,
    Expression<double>? scheduledDays,
    Expression<int>? intervalBeforeMs,
    Expression<double>? stabilityAfter,
    Expression<double>? difficultyAfter,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (cardId != null) 'card_id': cardId,
      if (grade != null) 'grade': grade,
      if (reviewedAt != null) 'reviewed_at': reviewedAt,
      if (reviewedLocalDate != null) 'reviewed_local_date': reviewedLocalDate,
      if (fsrsVersion != null) 'fsrs_version': fsrsVersion,
      if (stateBefore != null) 'state_before': stateBefore,
      if (stateAfter != null) 'state_after': stateAfter,
      if (elapsedMs != null) 'elapsed_ms': elapsedMs,
      if (elapsedDays != null) 'elapsed_days': elapsedDays,
      if (scheduledDays != null) 'scheduled_days': scheduledDays,
      if (intervalBeforeMs != null) 'interval_before_ms': intervalBeforeMs,
      if (stabilityAfter != null) 'stability_after': stabilityAfter,
      if (difficultyAfter != null) 'difficulty_after': difficultyAfter,
    });
  }

  ReviewLogsCompanion copyWith({
    Value<int>? id,
    Value<int?>? cardId,
    Value<int>? grade,
    Value<int>? reviewedAt,
    Value<String>? reviewedLocalDate,
    Value<String>? fsrsVersion,
    Value<int>? stateBefore,
    Value<int>? stateAfter,
    Value<int>? elapsedMs,
    Value<double>? elapsedDays,
    Value<double?>? scheduledDays,
    Value<int?>? intervalBeforeMs,
    Value<double>? stabilityAfter,
    Value<double>? difficultyAfter,
  }) {
    return ReviewLogsCompanion(
      id: id ?? this.id,
      cardId: cardId ?? this.cardId,
      grade: grade ?? this.grade,
      reviewedAt: reviewedAt ?? this.reviewedAt,
      reviewedLocalDate: reviewedLocalDate ?? this.reviewedLocalDate,
      fsrsVersion: fsrsVersion ?? this.fsrsVersion,
      stateBefore: stateBefore ?? this.stateBefore,
      stateAfter: stateAfter ?? this.stateAfter,
      elapsedMs: elapsedMs ?? this.elapsedMs,
      elapsedDays: elapsedDays ?? this.elapsedDays,
      scheduledDays: scheduledDays ?? this.scheduledDays,
      intervalBeforeMs: intervalBeforeMs ?? this.intervalBeforeMs,
      stabilityAfter: stabilityAfter ?? this.stabilityAfter,
      difficultyAfter: difficultyAfter ?? this.difficultyAfter,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (cardId.present) {
      map['card_id'] = Variable<int>(cardId.value);
    }
    if (grade.present) {
      map['grade'] = Variable<int>(grade.value);
    }
    if (reviewedAt.present) {
      map['reviewed_at'] = Variable<int>(reviewedAt.value);
    }
    if (reviewedLocalDate.present) {
      map['reviewed_local_date'] = Variable<String>(reviewedLocalDate.value);
    }
    if (fsrsVersion.present) {
      map['fsrs_version'] = Variable<String>(fsrsVersion.value);
    }
    if (stateBefore.present) {
      map['state_before'] = Variable<int>(stateBefore.value);
    }
    if (stateAfter.present) {
      map['state_after'] = Variable<int>(stateAfter.value);
    }
    if (elapsedMs.present) {
      map['elapsed_ms'] = Variable<int>(elapsedMs.value);
    }
    if (elapsedDays.present) {
      map['elapsed_days'] = Variable<double>(elapsedDays.value);
    }
    if (scheduledDays.present) {
      map['scheduled_days'] = Variable<double>(scheduledDays.value);
    }
    if (intervalBeforeMs.present) {
      map['interval_before_ms'] = Variable<int>(intervalBeforeMs.value);
    }
    if (stabilityAfter.present) {
      map['stability_after'] = Variable<double>(stabilityAfter.value);
    }
    if (difficultyAfter.present) {
      map['difficulty_after'] = Variable<double>(difficultyAfter.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ReviewLogsCompanion(')
          ..write('id: $id, ')
          ..write('cardId: $cardId, ')
          ..write('grade: $grade, ')
          ..write('reviewedAt: $reviewedAt, ')
          ..write('reviewedLocalDate: $reviewedLocalDate, ')
          ..write('fsrsVersion: $fsrsVersion, ')
          ..write('stateBefore: $stateBefore, ')
          ..write('stateAfter: $stateAfter, ')
          ..write('elapsedMs: $elapsedMs, ')
          ..write('elapsedDays: $elapsedDays, ')
          ..write('scheduledDays: $scheduledDays, ')
          ..write('intervalBeforeMs: $intervalBeforeMs, ')
          ..write('stabilityAfter: $stabilityAfter, ')
          ..write('difficultyAfter: $difficultyAfter')
          ..write(')'))
        .toString();
  }
}

class $DailyCountersTable extends DailyCounters
    with TableInfo<$DailyCountersTable, DailyCounterRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $DailyCountersTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _dateLocalMeta = const VerificationMeta(
    'dateLocal',
  );
  @override
  late final GeneratedColumn<String> dateLocal = GeneratedColumn<String>(
    'date_local',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deckIdMeta = const VerificationMeta('deckId');
  @override
  late final GeneratedColumn<int> deckId = GeneratedColumn<int>(
    'deck_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES decks (id)',
    ),
  );
  static const VerificationMeta _newCountMeta = const VerificationMeta(
    'newCount',
  );
  @override
  late final GeneratedColumn<int> newCount = GeneratedColumn<int>(
    'new_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _reviewCountMeta = const VerificationMeta(
    'reviewCount',
  );
  @override
  late final GeneratedColumn<int> reviewCount = GeneratedColumn<int>(
    'review_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _reservedReviewMeta = const VerificationMeta(
    'reservedReview',
  );
  @override
  late final GeneratedColumn<int> reservedReview = GeneratedColumn<int>(
    'reserved_review',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _reservedNewMeta = const VerificationMeta(
    'reservedNew',
  );
  @override
  late final GeneratedColumn<int> reservedNew = GeneratedColumn<int>(
    'reserved_new',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  @override
  List<GeneratedColumn> get $columns => [
    dateLocal,
    deckId,
    newCount,
    reviewCount,
    reservedReview,
    reservedNew,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'daily_counters';
  @override
  VerificationContext validateIntegrity(
    Insertable<DailyCounterRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('date_local')) {
      context.handle(
        _dateLocalMeta,
        dateLocal.isAcceptableOrUnknown(data['date_local']!, _dateLocalMeta),
      );
    } else if (isInserting) {
      context.missing(_dateLocalMeta);
    }
    if (data.containsKey('deck_id')) {
      context.handle(
        _deckIdMeta,
        deckId.isAcceptableOrUnknown(data['deck_id']!, _deckIdMeta),
      );
    } else if (isInserting) {
      context.missing(_deckIdMeta);
    }
    if (data.containsKey('new_count')) {
      context.handle(
        _newCountMeta,
        newCount.isAcceptableOrUnknown(data['new_count']!, _newCountMeta),
      );
    }
    if (data.containsKey('review_count')) {
      context.handle(
        _reviewCountMeta,
        reviewCount.isAcceptableOrUnknown(
          data['review_count']!,
          _reviewCountMeta,
        ),
      );
    }
    if (data.containsKey('reserved_review')) {
      context.handle(
        _reservedReviewMeta,
        reservedReview.isAcceptableOrUnknown(
          data['reserved_review']!,
          _reservedReviewMeta,
        ),
      );
    }
    if (data.containsKey('reserved_new')) {
      context.handle(
        _reservedNewMeta,
        reservedNew.isAcceptableOrUnknown(
          data['reserved_new']!,
          _reservedNewMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {dateLocal, deckId};
  @override
  DailyCounterRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return DailyCounterRow(
      dateLocal: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}date_local'],
      )!,
      deckId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deck_id'],
      )!,
      newCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}new_count'],
      )!,
      reviewCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}review_count'],
      )!,
      reservedReview: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}reserved_review'],
      )!,
      reservedNew: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}reserved_new'],
      )!,
    );
  }

  @override
  $DailyCountersTable createAlias(String alias) {
    return $DailyCountersTable(attachedDatabase, alias);
  }
}

class DailyCounterRow extends DataClass implements Insertable<DailyCounterRow> {
  final String dateLocal;
  final int deckId;
  final int newCount;
  final int reviewCount;
  final int reservedReview;
  final int reservedNew;
  const DailyCounterRow({
    required this.dateLocal,
    required this.deckId,
    required this.newCount,
    required this.reviewCount,
    required this.reservedReview,
    required this.reservedNew,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['date_local'] = Variable<String>(dateLocal);
    map['deck_id'] = Variable<int>(deckId);
    map['new_count'] = Variable<int>(newCount);
    map['review_count'] = Variable<int>(reviewCount);
    map['reserved_review'] = Variable<int>(reservedReview);
    map['reserved_new'] = Variable<int>(reservedNew);
    return map;
  }

  DailyCountersCompanion toCompanion(bool nullToAbsent) {
    return DailyCountersCompanion(
      dateLocal: Value(dateLocal),
      deckId: Value(deckId),
      newCount: Value(newCount),
      reviewCount: Value(reviewCount),
      reservedReview: Value(reservedReview),
      reservedNew: Value(reservedNew),
    );
  }

  factory DailyCounterRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return DailyCounterRow(
      dateLocal: serializer.fromJson<String>(json['dateLocal']),
      deckId: serializer.fromJson<int>(json['deckId']),
      newCount: serializer.fromJson<int>(json['newCount']),
      reviewCount: serializer.fromJson<int>(json['reviewCount']),
      reservedReview: serializer.fromJson<int>(json['reservedReview']),
      reservedNew: serializer.fromJson<int>(json['reservedNew']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'dateLocal': serializer.toJson<String>(dateLocal),
      'deckId': serializer.toJson<int>(deckId),
      'newCount': serializer.toJson<int>(newCount),
      'reviewCount': serializer.toJson<int>(reviewCount),
      'reservedReview': serializer.toJson<int>(reservedReview),
      'reservedNew': serializer.toJson<int>(reservedNew),
    };
  }

  DailyCounterRow copyWith({
    String? dateLocal,
    int? deckId,
    int? newCount,
    int? reviewCount,
    int? reservedReview,
    int? reservedNew,
  }) => DailyCounterRow(
    dateLocal: dateLocal ?? this.dateLocal,
    deckId: deckId ?? this.deckId,
    newCount: newCount ?? this.newCount,
    reviewCount: reviewCount ?? this.reviewCount,
    reservedReview: reservedReview ?? this.reservedReview,
    reservedNew: reservedNew ?? this.reservedNew,
  );
  DailyCounterRow copyWithCompanion(DailyCountersCompanion data) {
    return DailyCounterRow(
      dateLocal: data.dateLocal.present ? data.dateLocal.value : this.dateLocal,
      deckId: data.deckId.present ? data.deckId.value : this.deckId,
      newCount: data.newCount.present ? data.newCount.value : this.newCount,
      reviewCount: data.reviewCount.present
          ? data.reviewCount.value
          : this.reviewCount,
      reservedReview: data.reservedReview.present
          ? data.reservedReview.value
          : this.reservedReview,
      reservedNew: data.reservedNew.present
          ? data.reservedNew.value
          : this.reservedNew,
    );
  }

  @override
  String toString() {
    return (StringBuffer('DailyCounterRow(')
          ..write('dateLocal: $dateLocal, ')
          ..write('deckId: $deckId, ')
          ..write('newCount: $newCount, ')
          ..write('reviewCount: $reviewCount, ')
          ..write('reservedReview: $reservedReview, ')
          ..write('reservedNew: $reservedNew')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    dateLocal,
    deckId,
    newCount,
    reviewCount,
    reservedReview,
    reservedNew,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DailyCounterRow &&
          other.dateLocal == this.dateLocal &&
          other.deckId == this.deckId &&
          other.newCount == this.newCount &&
          other.reviewCount == this.reviewCount &&
          other.reservedReview == this.reservedReview &&
          other.reservedNew == this.reservedNew);
}

class DailyCountersCompanion extends UpdateCompanion<DailyCounterRow> {
  final Value<String> dateLocal;
  final Value<int> deckId;
  final Value<int> newCount;
  final Value<int> reviewCount;
  final Value<int> reservedReview;
  final Value<int> reservedNew;
  final Value<int> rowid;
  const DailyCountersCompanion({
    this.dateLocal = const Value.absent(),
    this.deckId = const Value.absent(),
    this.newCount = const Value.absent(),
    this.reviewCount = const Value.absent(),
    this.reservedReview = const Value.absent(),
    this.reservedNew = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  DailyCountersCompanion.insert({
    required String dateLocal,
    required int deckId,
    this.newCount = const Value.absent(),
    this.reviewCount = const Value.absent(),
    this.reservedReview = const Value.absent(),
    this.reservedNew = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : dateLocal = Value(dateLocal),
       deckId = Value(deckId);
  static Insertable<DailyCounterRow> custom({
    Expression<String>? dateLocal,
    Expression<int>? deckId,
    Expression<int>? newCount,
    Expression<int>? reviewCount,
    Expression<int>? reservedReview,
    Expression<int>? reservedNew,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (dateLocal != null) 'date_local': dateLocal,
      if (deckId != null) 'deck_id': deckId,
      if (newCount != null) 'new_count': newCount,
      if (reviewCount != null) 'review_count': reviewCount,
      if (reservedReview != null) 'reserved_review': reservedReview,
      if (reservedNew != null) 'reserved_new': reservedNew,
      if (rowid != null) 'rowid': rowid,
    });
  }

  DailyCountersCompanion copyWith({
    Value<String>? dateLocal,
    Value<int>? deckId,
    Value<int>? newCount,
    Value<int>? reviewCount,
    Value<int>? reservedReview,
    Value<int>? reservedNew,
    Value<int>? rowid,
  }) {
    return DailyCountersCompanion(
      dateLocal: dateLocal ?? this.dateLocal,
      deckId: deckId ?? this.deckId,
      newCount: newCount ?? this.newCount,
      reviewCount: reviewCount ?? this.reviewCount,
      reservedReview: reservedReview ?? this.reservedReview,
      reservedNew: reservedNew ?? this.reservedNew,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (dateLocal.present) {
      map['date_local'] = Variable<String>(dateLocal.value);
    }
    if (deckId.present) {
      map['deck_id'] = Variable<int>(deckId.value);
    }
    if (newCount.present) {
      map['new_count'] = Variable<int>(newCount.value);
    }
    if (reviewCount.present) {
      map['review_count'] = Variable<int>(reviewCount.value);
    }
    if (reservedReview.present) {
      map['reserved_review'] = Variable<int>(reservedReview.value);
    }
    if (reservedNew.present) {
      map['reserved_new'] = Variable<int>(reservedNew.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('DailyCountersCompanion(')
          ..write('dateLocal: $dateLocal, ')
          ..write('deckId: $deckId, ')
          ..write('newCount: $newCount, ')
          ..write('reviewCount: $reviewCount, ')
          ..write('reservedReview: $reservedReview, ')
          ..write('reservedNew: $reservedNew, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ReviewSessionsTable extends ReviewSessions
    with TableInfo<$ReviewSessionsTable, ReviewSessionRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ReviewSessionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deckIdMeta = const VerificationMeta('deckId');
  @override
  late final GeneratedColumn<int> deckId = GeneratedColumn<int>(
    'deck_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES decks (id)',
    ),
  );
  static const VerificationMeta _reservedByDeckMeta = const VerificationMeta(
    'reservedByDeck',
  );
  @override
  late final GeneratedColumn<String> reservedByDeck = GeneratedColumn<String>(
    'reserved_by_deck',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _dateLocalMeta = const VerificationMeta(
    'dateLocal',
  );
  @override
  late final GeneratedColumn<String> dateLocal = GeneratedColumn<String>(
    'date_local',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _startedAtMeta = const VerificationMeta(
    'startedAt',
  );
  @override
  late final GeneratedColumn<int> startedAt = GeneratedColumn<int>(
    'started_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _expiresAtMeta = const VerificationMeta(
    'expiresAt',
  );
  @override
  late final GeneratedColumn<int> expiresAt = GeneratedColumn<int>(
    'expires_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<int> status = GeneratedColumn<int>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _reservedReviewMeta = const VerificationMeta(
    'reservedReview',
  );
  @override
  late final GeneratedColumn<int> reservedReview = GeneratedColumn<int>(
    'reserved_review',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _reservedNewMeta = const VerificationMeta(
    'reservedNew',
  );
  @override
  late final GeneratedColumn<int> reservedNew = GeneratedColumn<int>(
    'reserved_new',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _finishedAtMeta = const VerificationMeta(
    'finishedAt',
  );
  @override
  late final GeneratedColumn<int> finishedAt = GeneratedColumn<int>(
    'finished_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _cardIdsJsonMeta = const VerificationMeta(
    'cardIdsJson',
  );
  @override
  late final GeneratedColumn<String> cardIdsJson = GeneratedColumn<String>(
    'card_ids_json',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _mixQueueJsonMeta = const VerificationMeta(
    'mixQueueJson',
  );
  @override
  late final GeneratedColumn<String> mixQueueJson = GeneratedColumn<String>(
    'mix_queue_json',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    deckId,
    reservedByDeck,
    dateLocal,
    startedAt,
    expiresAt,
    status,
    reservedReview,
    reservedNew,
    finishedAt,
    cardIdsJson,
    mixQueueJson,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'review_sessions';
  @override
  VerificationContext validateIntegrity(
    Insertable<ReviewSessionRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('deck_id')) {
      context.handle(
        _deckIdMeta,
        deckId.isAcceptableOrUnknown(data['deck_id']!, _deckIdMeta),
      );
    }
    if (data.containsKey('reserved_by_deck')) {
      context.handle(
        _reservedByDeckMeta,
        reservedByDeck.isAcceptableOrUnknown(
          data['reserved_by_deck']!,
          _reservedByDeckMeta,
        ),
      );
    }
    if (data.containsKey('date_local')) {
      context.handle(
        _dateLocalMeta,
        dateLocal.isAcceptableOrUnknown(data['date_local']!, _dateLocalMeta),
      );
    } else if (isInserting) {
      context.missing(_dateLocalMeta);
    }
    if (data.containsKey('started_at')) {
      context.handle(
        _startedAtMeta,
        startedAt.isAcceptableOrUnknown(data['started_at']!, _startedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_startedAtMeta);
    }
    if (data.containsKey('expires_at')) {
      context.handle(
        _expiresAtMeta,
        expiresAt.isAcceptableOrUnknown(data['expires_at']!, _expiresAtMeta),
      );
    } else if (isInserting) {
      context.missing(_expiresAtMeta);
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    } else if (isInserting) {
      context.missing(_statusMeta);
    }
    if (data.containsKey('reserved_review')) {
      context.handle(
        _reservedReviewMeta,
        reservedReview.isAcceptableOrUnknown(
          data['reserved_review']!,
          _reservedReviewMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_reservedReviewMeta);
    }
    if (data.containsKey('reserved_new')) {
      context.handle(
        _reservedNewMeta,
        reservedNew.isAcceptableOrUnknown(
          data['reserved_new']!,
          _reservedNewMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_reservedNewMeta);
    }
    if (data.containsKey('finished_at')) {
      context.handle(
        _finishedAtMeta,
        finishedAt.isAcceptableOrUnknown(data['finished_at']!, _finishedAtMeta),
      );
    }
    if (data.containsKey('card_ids_json')) {
      context.handle(
        _cardIdsJsonMeta,
        cardIdsJson.isAcceptableOrUnknown(
          data['card_ids_json']!,
          _cardIdsJsonMeta,
        ),
      );
    }
    if (data.containsKey('mix_queue_json')) {
      context.handle(
        _mixQueueJsonMeta,
        mixQueueJson.isAcceptableOrUnknown(
          data['mix_queue_json']!,
          _mixQueueJsonMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ReviewSessionRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ReviewSessionRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      deckId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deck_id'],
      ),
      reservedByDeck: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}reserved_by_deck'],
      ),
      dateLocal: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}date_local'],
      )!,
      startedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}started_at'],
      )!,
      expiresAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}expires_at'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}status'],
      )!,
      reservedReview: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}reserved_review'],
      )!,
      reservedNew: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}reserved_new'],
      )!,
      finishedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}finished_at'],
      ),
      cardIdsJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}card_ids_json'],
      ),
      mixQueueJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}mix_queue_json'],
      ),
    );
  }

  @override
  $ReviewSessionsTable createAlias(String alias) {
    return $ReviewSessionsTable(attachedDatabase, alias);
  }
}

class ReviewSessionRow extends DataClass
    implements Insertable<ReviewSessionRow> {
  final String id;

  /// 单科会话 = 该科 id；**混合会话 = NULL**（v3.0.1，schema v6）。
  ///
  /// 契约原本写「约定 deck_id = 0 表示混合」，但这一列是外键，而打开库时
  /// 有 PRAGMA foreign_keys = ON，插 0 直接 FOREIGN KEY constraint failed。
  /// 所以改成可空：NULL 才是「不属于任何单科」的正确表达。
  final int? deckId;

  /// 混合会话按科目拆分的预留：「{"3":{"r":5,"n":1}}」（JSON）。
  ///
  /// 单科会话为 NULL，沿用列上的 reserved_review / reserved_new 即可。
  /// 混合会话结束时必须**按科目**归还预留，而这两列只存得下总数，
  /// 不记拆分就会出现「结束混合复习后某科额度凭空少了」。
  final String? reservedByDeck;
  final String dateLocal;
  final int startedAt;
  final int expiresAt;
  final int status;
  final int reservedReview;
  final int reservedNew;
  final int? finishedAt;

  /// 这一轮的完整卡片队列（JSON 数组，v3.15 / schema v8）。
  ///
  /// 会话原本只存额度预留，**不存「这一批有哪几张」**——队列只活在内存里。
  /// 进程被杀 / 切后台被回收 / 重启后队列就没了：已评过的卡记在
  /// review_logs 里，但「还剩哪几张没做」无从得知，用户只能重新开一批。
  ///
  /// 恢复只在**同一天内**发生：隔天回来应该直接进新一天的复习。
  /// 昨天的队列今天可能已经不 due（用户可能在别的设备复习过），
  /// 硬恢复等于给出一个过期队列；而且昨天的剩余额度对今天没有意义。
  ///
  /// NULL = 旧会话，或混合会话（混合的队列另存 mixQueueJson）。
  final String? cardIdsJson;

  /// 混合会话的队列 + 每张卡的科目 id。
  ///
  /// 混合复习跨科目，恢复时既要卡片顺序，也要每张卡属于哪一科
  /// （画科目胶囊、按科目结算都靠它），所以单独一列存
  /// {"cardIds":[],"deckIds":[]}。
  final String? mixQueueJson;
  const ReviewSessionRow({
    required this.id,
    this.deckId,
    this.reservedByDeck,
    required this.dateLocal,
    required this.startedAt,
    required this.expiresAt,
    required this.status,
    required this.reservedReview,
    required this.reservedNew,
    this.finishedAt,
    this.cardIdsJson,
    this.mixQueueJson,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    if (!nullToAbsent || deckId != null) {
      map['deck_id'] = Variable<int>(deckId);
    }
    if (!nullToAbsent || reservedByDeck != null) {
      map['reserved_by_deck'] = Variable<String>(reservedByDeck);
    }
    map['date_local'] = Variable<String>(dateLocal);
    map['started_at'] = Variable<int>(startedAt);
    map['expires_at'] = Variable<int>(expiresAt);
    map['status'] = Variable<int>(status);
    map['reserved_review'] = Variable<int>(reservedReview);
    map['reserved_new'] = Variable<int>(reservedNew);
    if (!nullToAbsent || finishedAt != null) {
      map['finished_at'] = Variable<int>(finishedAt);
    }
    if (!nullToAbsent || cardIdsJson != null) {
      map['card_ids_json'] = Variable<String>(cardIdsJson);
    }
    if (!nullToAbsent || mixQueueJson != null) {
      map['mix_queue_json'] = Variable<String>(mixQueueJson);
    }
    return map;
  }

  ReviewSessionsCompanion toCompanion(bool nullToAbsent) {
    return ReviewSessionsCompanion(
      id: Value(id),
      deckId: deckId == null && nullToAbsent
          ? const Value.absent()
          : Value(deckId),
      reservedByDeck: reservedByDeck == null && nullToAbsent
          ? const Value.absent()
          : Value(reservedByDeck),
      dateLocal: Value(dateLocal),
      startedAt: Value(startedAt),
      expiresAt: Value(expiresAt),
      status: Value(status),
      reservedReview: Value(reservedReview),
      reservedNew: Value(reservedNew),
      finishedAt: finishedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(finishedAt),
      cardIdsJson: cardIdsJson == null && nullToAbsent
          ? const Value.absent()
          : Value(cardIdsJson),
      mixQueueJson: mixQueueJson == null && nullToAbsent
          ? const Value.absent()
          : Value(mixQueueJson),
    );
  }

  factory ReviewSessionRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ReviewSessionRow(
      id: serializer.fromJson<String>(json['id']),
      deckId: serializer.fromJson<int?>(json['deckId']),
      reservedByDeck: serializer.fromJson<String?>(json['reservedByDeck']),
      dateLocal: serializer.fromJson<String>(json['dateLocal']),
      startedAt: serializer.fromJson<int>(json['startedAt']),
      expiresAt: serializer.fromJson<int>(json['expiresAt']),
      status: serializer.fromJson<int>(json['status']),
      reservedReview: serializer.fromJson<int>(json['reservedReview']),
      reservedNew: serializer.fromJson<int>(json['reservedNew']),
      finishedAt: serializer.fromJson<int?>(json['finishedAt']),
      cardIdsJson: serializer.fromJson<String?>(json['cardIdsJson']),
      mixQueueJson: serializer.fromJson<String?>(json['mixQueueJson']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'deckId': serializer.toJson<int?>(deckId),
      'reservedByDeck': serializer.toJson<String?>(reservedByDeck),
      'dateLocal': serializer.toJson<String>(dateLocal),
      'startedAt': serializer.toJson<int>(startedAt),
      'expiresAt': serializer.toJson<int>(expiresAt),
      'status': serializer.toJson<int>(status),
      'reservedReview': serializer.toJson<int>(reservedReview),
      'reservedNew': serializer.toJson<int>(reservedNew),
      'finishedAt': serializer.toJson<int?>(finishedAt),
      'cardIdsJson': serializer.toJson<String?>(cardIdsJson),
      'mixQueueJson': serializer.toJson<String?>(mixQueueJson),
    };
  }

  ReviewSessionRow copyWith({
    String? id,
    Value<int?> deckId = const Value.absent(),
    Value<String?> reservedByDeck = const Value.absent(),
    String? dateLocal,
    int? startedAt,
    int? expiresAt,
    int? status,
    int? reservedReview,
    int? reservedNew,
    Value<int?> finishedAt = const Value.absent(),
    Value<String?> cardIdsJson = const Value.absent(),
    Value<String?> mixQueueJson = const Value.absent(),
  }) => ReviewSessionRow(
    id: id ?? this.id,
    deckId: deckId.present ? deckId.value : this.deckId,
    reservedByDeck: reservedByDeck.present
        ? reservedByDeck.value
        : this.reservedByDeck,
    dateLocal: dateLocal ?? this.dateLocal,
    startedAt: startedAt ?? this.startedAt,
    expiresAt: expiresAt ?? this.expiresAt,
    status: status ?? this.status,
    reservedReview: reservedReview ?? this.reservedReview,
    reservedNew: reservedNew ?? this.reservedNew,
    finishedAt: finishedAt.present ? finishedAt.value : this.finishedAt,
    cardIdsJson: cardIdsJson.present ? cardIdsJson.value : this.cardIdsJson,
    mixQueueJson: mixQueueJson.present ? mixQueueJson.value : this.mixQueueJson,
  );
  ReviewSessionRow copyWithCompanion(ReviewSessionsCompanion data) {
    return ReviewSessionRow(
      id: data.id.present ? data.id.value : this.id,
      deckId: data.deckId.present ? data.deckId.value : this.deckId,
      reservedByDeck: data.reservedByDeck.present
          ? data.reservedByDeck.value
          : this.reservedByDeck,
      dateLocal: data.dateLocal.present ? data.dateLocal.value : this.dateLocal,
      startedAt: data.startedAt.present ? data.startedAt.value : this.startedAt,
      expiresAt: data.expiresAt.present ? data.expiresAt.value : this.expiresAt,
      status: data.status.present ? data.status.value : this.status,
      reservedReview: data.reservedReview.present
          ? data.reservedReview.value
          : this.reservedReview,
      reservedNew: data.reservedNew.present
          ? data.reservedNew.value
          : this.reservedNew,
      finishedAt: data.finishedAt.present
          ? data.finishedAt.value
          : this.finishedAt,
      cardIdsJson: data.cardIdsJson.present
          ? data.cardIdsJson.value
          : this.cardIdsJson,
      mixQueueJson: data.mixQueueJson.present
          ? data.mixQueueJson.value
          : this.mixQueueJson,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ReviewSessionRow(')
          ..write('id: $id, ')
          ..write('deckId: $deckId, ')
          ..write('reservedByDeck: $reservedByDeck, ')
          ..write('dateLocal: $dateLocal, ')
          ..write('startedAt: $startedAt, ')
          ..write('expiresAt: $expiresAt, ')
          ..write('status: $status, ')
          ..write('reservedReview: $reservedReview, ')
          ..write('reservedNew: $reservedNew, ')
          ..write('finishedAt: $finishedAt, ')
          ..write('cardIdsJson: $cardIdsJson, ')
          ..write('mixQueueJson: $mixQueueJson')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    deckId,
    reservedByDeck,
    dateLocal,
    startedAt,
    expiresAt,
    status,
    reservedReview,
    reservedNew,
    finishedAt,
    cardIdsJson,
    mixQueueJson,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ReviewSessionRow &&
          other.id == this.id &&
          other.deckId == this.deckId &&
          other.reservedByDeck == this.reservedByDeck &&
          other.dateLocal == this.dateLocal &&
          other.startedAt == this.startedAt &&
          other.expiresAt == this.expiresAt &&
          other.status == this.status &&
          other.reservedReview == this.reservedReview &&
          other.reservedNew == this.reservedNew &&
          other.finishedAt == this.finishedAt &&
          other.cardIdsJson == this.cardIdsJson &&
          other.mixQueueJson == this.mixQueueJson);
}

class ReviewSessionsCompanion extends UpdateCompanion<ReviewSessionRow> {
  final Value<String> id;
  final Value<int?> deckId;
  final Value<String?> reservedByDeck;
  final Value<String> dateLocal;
  final Value<int> startedAt;
  final Value<int> expiresAt;
  final Value<int> status;
  final Value<int> reservedReview;
  final Value<int> reservedNew;
  final Value<int?> finishedAt;
  final Value<String?> cardIdsJson;
  final Value<String?> mixQueueJson;
  final Value<int> rowid;
  const ReviewSessionsCompanion({
    this.id = const Value.absent(),
    this.deckId = const Value.absent(),
    this.reservedByDeck = const Value.absent(),
    this.dateLocal = const Value.absent(),
    this.startedAt = const Value.absent(),
    this.expiresAt = const Value.absent(),
    this.status = const Value.absent(),
    this.reservedReview = const Value.absent(),
    this.reservedNew = const Value.absent(),
    this.finishedAt = const Value.absent(),
    this.cardIdsJson = const Value.absent(),
    this.mixQueueJson = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ReviewSessionsCompanion.insert({
    required String id,
    this.deckId = const Value.absent(),
    this.reservedByDeck = const Value.absent(),
    required String dateLocal,
    required int startedAt,
    required int expiresAt,
    required int status,
    required int reservedReview,
    required int reservedNew,
    this.finishedAt = const Value.absent(),
    this.cardIdsJson = const Value.absent(),
    this.mixQueueJson = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       dateLocal = Value(dateLocal),
       startedAt = Value(startedAt),
       expiresAt = Value(expiresAt),
       status = Value(status),
       reservedReview = Value(reservedReview),
       reservedNew = Value(reservedNew);
  static Insertable<ReviewSessionRow> custom({
    Expression<String>? id,
    Expression<int>? deckId,
    Expression<String>? reservedByDeck,
    Expression<String>? dateLocal,
    Expression<int>? startedAt,
    Expression<int>? expiresAt,
    Expression<int>? status,
    Expression<int>? reservedReview,
    Expression<int>? reservedNew,
    Expression<int>? finishedAt,
    Expression<String>? cardIdsJson,
    Expression<String>? mixQueueJson,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (deckId != null) 'deck_id': deckId,
      if (reservedByDeck != null) 'reserved_by_deck': reservedByDeck,
      if (dateLocal != null) 'date_local': dateLocal,
      if (startedAt != null) 'started_at': startedAt,
      if (expiresAt != null) 'expires_at': expiresAt,
      if (status != null) 'status': status,
      if (reservedReview != null) 'reserved_review': reservedReview,
      if (reservedNew != null) 'reserved_new': reservedNew,
      if (finishedAt != null) 'finished_at': finishedAt,
      if (cardIdsJson != null) 'card_ids_json': cardIdsJson,
      if (mixQueueJson != null) 'mix_queue_json': mixQueueJson,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ReviewSessionsCompanion copyWith({
    Value<String>? id,
    Value<int?>? deckId,
    Value<String?>? reservedByDeck,
    Value<String>? dateLocal,
    Value<int>? startedAt,
    Value<int>? expiresAt,
    Value<int>? status,
    Value<int>? reservedReview,
    Value<int>? reservedNew,
    Value<int?>? finishedAt,
    Value<String?>? cardIdsJson,
    Value<String?>? mixQueueJson,
    Value<int>? rowid,
  }) {
    return ReviewSessionsCompanion(
      id: id ?? this.id,
      deckId: deckId ?? this.deckId,
      reservedByDeck: reservedByDeck ?? this.reservedByDeck,
      dateLocal: dateLocal ?? this.dateLocal,
      startedAt: startedAt ?? this.startedAt,
      expiresAt: expiresAt ?? this.expiresAt,
      status: status ?? this.status,
      reservedReview: reservedReview ?? this.reservedReview,
      reservedNew: reservedNew ?? this.reservedNew,
      finishedAt: finishedAt ?? this.finishedAt,
      cardIdsJson: cardIdsJson ?? this.cardIdsJson,
      mixQueueJson: mixQueueJson ?? this.mixQueueJson,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (deckId.present) {
      map['deck_id'] = Variable<int>(deckId.value);
    }
    if (reservedByDeck.present) {
      map['reserved_by_deck'] = Variable<String>(reservedByDeck.value);
    }
    if (dateLocal.present) {
      map['date_local'] = Variable<String>(dateLocal.value);
    }
    if (startedAt.present) {
      map['started_at'] = Variable<int>(startedAt.value);
    }
    if (expiresAt.present) {
      map['expires_at'] = Variable<int>(expiresAt.value);
    }
    if (status.present) {
      map['status'] = Variable<int>(status.value);
    }
    if (reservedReview.present) {
      map['reserved_review'] = Variable<int>(reservedReview.value);
    }
    if (reservedNew.present) {
      map['reserved_new'] = Variable<int>(reservedNew.value);
    }
    if (finishedAt.present) {
      map['finished_at'] = Variable<int>(finishedAt.value);
    }
    if (cardIdsJson.present) {
      map['card_ids_json'] = Variable<String>(cardIdsJson.value);
    }
    if (mixQueueJson.present) {
      map['mix_queue_json'] = Variable<String>(mixQueueJson.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ReviewSessionsCompanion(')
          ..write('id: $id, ')
          ..write('deckId: $deckId, ')
          ..write('reservedByDeck: $reservedByDeck, ')
          ..write('dateLocal: $dateLocal, ')
          ..write('startedAt: $startedAt, ')
          ..write('expiresAt: $expiresAt, ')
          ..write('status: $status, ')
          ..write('reservedReview: $reservedReview, ')
          ..write('reservedNew: $reservedNew, ')
          ..write('finishedAt: $finishedAt, ')
          ..write('cardIdsJson: $cardIdsJson, ')
          ..write('mixQueueJson: $mixQueueJson, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AppSettingsTable extends AppSettings
    with TableInfo<$AppSettingsTable, AppSettingRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AppSettingsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  @override
  late final GeneratedColumn<String> value = GeneratedColumn<String>(
    'value',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [key, value];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'app_settings';
  @override
  VerificationContext validateIntegrity(
    Insertable<AppSettingRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('key')) {
      context.handle(
        _keyMeta,
        key.isAcceptableOrUnknown(data['key']!, _keyMeta),
      );
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('value')) {
      context.handle(
        _valueMeta,
        value.isAcceptableOrUnknown(data['value']!, _valueMeta),
      );
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {key};
  @override
  AppSettingRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AppSettingRow(
      key: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}key'],
      )!,
      value: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}value'],
      )!,
    );
  }

  @override
  $AppSettingsTable createAlias(String alias) {
    return $AppSettingsTable(attachedDatabase, alias);
  }
}

class AppSettingRow extends DataClass implements Insertable<AppSettingRow> {
  final String key;
  final String value;
  const AppSettingRow({required this.key, required this.value});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    map['value'] = Variable<String>(value);
    return map;
  }

  AppSettingsCompanion toCompanion(bool nullToAbsent) {
    return AppSettingsCompanion(key: Value(key), value: Value(value));
  }

  factory AppSettingRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AppSettingRow(
      key: serializer.fromJson<String>(json['key']),
      value: serializer.fromJson<String>(json['value']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'key': serializer.toJson<String>(key),
      'value': serializer.toJson<String>(value),
    };
  }

  AppSettingRow copyWith({String? key, String? value}) =>
      AppSettingRow(key: key ?? this.key, value: value ?? this.value);
  AppSettingRow copyWithCompanion(AppSettingsCompanion data) {
    return AppSettingRow(
      key: data.key.present ? data.key.value : this.key,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AppSettingRow(')
          ..write('key: $key, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(key, value);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AppSettingRow &&
          other.key == this.key &&
          other.value == this.value);
}

class AppSettingsCompanion extends UpdateCompanion<AppSettingRow> {
  final Value<String> key;
  final Value<String> value;
  final Value<int> rowid;
  const AppSettingsCompanion({
    this.key = const Value.absent(),
    this.value = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AppSettingsCompanion.insert({
    required String key,
    required String value,
    this.rowid = const Value.absent(),
  }) : key = Value(key),
       value = Value(value);
  static Insertable<AppSettingRow> custom({
    Expression<String>? key,
    Expression<String>? value,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (key != null) 'key': key,
      if (value != null) 'value': value,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AppSettingsCompanion copyWith({
    Value<String>? key,
    Value<String>? value,
    Value<int>? rowid,
  }) {
    return AppSettingsCompanion(
      key: key ?? this.key,
      value: value ?? this.value,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (value.present) {
      map['value'] = Variable<String>(value.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AppSettingsCompanion(')
          ..write('key: $key, ')
          ..write('value: $value, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AiSessionsTable extends AiSessions
    with TableInfo<$AiSessionsTable, AiSessionRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AiSessionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('新会话'),
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('thread'),
  );
  static const VerificationMeta _promptMeta = const VerificationMeta('prompt');
  @override
  late final GeneratedColumn<String> prompt = GeneratedColumn<String>(
    'prompt',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _modelMeta = const VerificationMeta('model');
  @override
  late final GeneratedColumn<String> model = GeneratedColumn<String>(
    'model',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    title,
    kind,
    prompt,
    model,
    createdAt,
    updatedAt,
    deletedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'ai_sessions';
  @override
  VerificationContext validateIntegrity(
    Insertable<AiSessionRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    }
    if (data.containsKey('prompt')) {
      context.handle(
        _promptMeta,
        prompt.isAcceptableOrUnknown(data['prompt']!, _promptMeta),
      );
    }
    if (data.containsKey('model')) {
      context.handle(
        _modelMeta,
        model.isAcceptableOrUnknown(data['model']!, _modelMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  AiSessionRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AiSessionRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      prompt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}prompt'],
      )!,
      model: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}model'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
    );
  }

  @override
  $AiSessionsTable createAlias(String alias) {
    return $AiSessionsTable(attachedDatabase, alias);
  }
}

class AiSessionRow extends DataClass implements Insertable<AiSessionRow> {
  final int id;

  /// 会话标题（用户可改，默认取首条消息前 20 字）。
  final String title;

  /// one_shot（一次性提问） / thread（持续讨论）。见契约 §3.6。
  final String kind;

  /// 本会话专属提示词（会话设置抽屉里可改）。
  final String prompt;

  /// 本会话用的模型名（空 = 跟随全局默认）。
  final String model;
  final int createdAt;
  final int updatedAt;

  /// 软删：清理会话时不物理删除，便于「撤销」。
  final int? deletedAt;
  const AiSessionRow({
    required this.id,
    required this.title,
    required this.kind,
    required this.prompt,
    required this.model,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['title'] = Variable<String>(title);
    map['kind'] = Variable<String>(kind);
    map['prompt'] = Variable<String>(prompt);
    map['model'] = Variable<String>(model);
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    return map;
  }

  AiSessionsCompanion toCompanion(bool nullToAbsent) {
    return AiSessionsCompanion(
      id: Value(id),
      title: Value(title),
      kind: Value(kind),
      prompt: Value(prompt),
      model: Value(model),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
    );
  }

  factory AiSessionRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AiSessionRow(
      id: serializer.fromJson<int>(json['id']),
      title: serializer.fromJson<String>(json['title']),
      kind: serializer.fromJson<String>(json['kind']),
      prompt: serializer.fromJson<String>(json['prompt']),
      model: serializer.fromJson<String>(json['model']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      deletedAt: serializer.fromJson<int?>(json['deletedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'title': serializer.toJson<String>(title),
      'kind': serializer.toJson<String>(kind),
      'prompt': serializer.toJson<String>(prompt),
      'model': serializer.toJson<String>(model),
      'createdAt': serializer.toJson<int>(createdAt),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'deletedAt': serializer.toJson<int?>(deletedAt),
    };
  }

  AiSessionRow copyWith({
    int? id,
    String? title,
    String? kind,
    String? prompt,
    String? model,
    int? createdAt,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
  }) => AiSessionRow(
    id: id ?? this.id,
    title: title ?? this.title,
    kind: kind ?? this.kind,
    prompt: prompt ?? this.prompt,
    model: model ?? this.model,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
  );
  AiSessionRow copyWithCompanion(AiSessionsCompanion data) {
    return AiSessionRow(
      id: data.id.present ? data.id.value : this.id,
      title: data.title.present ? data.title.value : this.title,
      kind: data.kind.present ? data.kind.value : this.kind,
      prompt: data.prompt.present ? data.prompt.value : this.prompt,
      model: data.model.present ? data.model.value : this.model,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AiSessionRow(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('kind: $kind, ')
          ..write('prompt: $prompt, ')
          ..write('model: $model, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    title,
    kind,
    prompt,
    model,
    createdAt,
    updatedAt,
    deletedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AiSessionRow &&
          other.id == this.id &&
          other.title == this.title &&
          other.kind == this.kind &&
          other.prompt == this.prompt &&
          other.model == this.model &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt);
}

class AiSessionsCompanion extends UpdateCompanion<AiSessionRow> {
  final Value<int> id;
  final Value<String> title;
  final Value<String> kind;
  final Value<String> prompt;
  final Value<String> model;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  const AiSessionsCompanion({
    this.id = const Value.absent(),
    this.title = const Value.absent(),
    this.kind = const Value.absent(),
    this.prompt = const Value.absent(),
    this.model = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
  });
  AiSessionsCompanion.insert({
    this.id = const Value.absent(),
    this.title = const Value.absent(),
    this.kind = const Value.absent(),
    this.prompt = const Value.absent(),
    this.model = const Value.absent(),
    required int createdAt,
    required int updatedAt,
    this.deletedAt = const Value.absent(),
  }) : createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<AiSessionRow> custom({
    Expression<int>? id,
    Expression<String>? title,
    Expression<String>? kind,
    Expression<String>? prompt,
    Expression<String>? model,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (title != null) 'title': title,
      if (kind != null) 'kind': kind,
      if (prompt != null) 'prompt': prompt,
      if (model != null) 'model': model,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
    });
  }

  AiSessionsCompanion copyWith({
    Value<int>? id,
    Value<String>? title,
    Value<String>? kind,
    Value<String>? prompt,
    Value<String>? model,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
  }) {
    return AiSessionsCompanion(
      id: id ?? this.id,
      title: title ?? this.title,
      kind: kind ?? this.kind,
      prompt: prompt ?? this.prompt,
      model: model ?? this.model,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (prompt.present) {
      map['prompt'] = Variable<String>(prompt.value);
    }
    if (model.present) {
      map['model'] = Variable<String>(model.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AiSessionsCompanion(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('kind: $kind, ')
          ..write('prompt: $prompt, ')
          ..write('model: $model, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt')
          ..write(')'))
        .toString();
  }
}

class $AiMessagesTable extends AiMessages
    with TableInfo<$AiMessagesTable, AiMessageRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AiMessagesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _sessionIdMeta = const VerificationMeta(
    'sessionId',
  );
  @override
  late final GeneratedColumn<int> sessionId = GeneratedColumn<int>(
    'session_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES ai_sessions (id)',
    ),
  );
  static const VerificationMeta _roleMeta = const VerificationMeta('role');
  @override
  late final GeneratedColumn<String> role = GeneratedColumn<String>(
    'role',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _contentMeta = const VerificationMeta(
    'content',
  );
  @override
  late final GeneratedColumn<String> content = GeneratedColumn<String>(
    'content',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _citedCardIdsMeta = const VerificationMeta(
    'citedCardIds',
  );
  @override
  late final GeneratedColumn<String> citedCardIds = GeneratedColumn<String>(
    'cited_card_ids',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  static const VerificationMeta _trimmedMeta = const VerificationMeta(
    'trimmed',
  );
  @override
  late final GeneratedColumn<int> trimmed = GeneratedColumn<int>(
    'trimmed',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    sessionId,
    role,
    content,
    citedCardIds,
    trimmed,
    createdAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'ai_messages';
  @override
  VerificationContext validateIntegrity(
    Insertable<AiMessageRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('session_id')) {
      context.handle(
        _sessionIdMeta,
        sessionId.isAcceptableOrUnknown(data['session_id']!, _sessionIdMeta),
      );
    } else if (isInserting) {
      context.missing(_sessionIdMeta);
    }
    if (data.containsKey('role')) {
      context.handle(
        _roleMeta,
        role.isAcceptableOrUnknown(data['role']!, _roleMeta),
      );
    } else if (isInserting) {
      context.missing(_roleMeta);
    }
    if (data.containsKey('content')) {
      context.handle(
        _contentMeta,
        content.isAcceptableOrUnknown(data['content']!, _contentMeta),
      );
    } else if (isInserting) {
      context.missing(_contentMeta);
    }
    if (data.containsKey('cited_card_ids')) {
      context.handle(
        _citedCardIdsMeta,
        citedCardIds.isAcceptableOrUnknown(
          data['cited_card_ids']!,
          _citedCardIdsMeta,
        ),
      );
    }
    if (data.containsKey('trimmed')) {
      context.handle(
        _trimmedMeta,
        trimmed.isAcceptableOrUnknown(data['trimmed']!, _trimmedMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  AiMessageRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AiMessageRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      sessionId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}session_id'],
      )!,
      role: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}role'],
      )!,
      content: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}content'],
      )!,
      citedCardIds: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cited_card_ids'],
      )!,
      trimmed: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}trimmed'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
    );
  }

  @override
  $AiMessagesTable createAlias(String alias) {
    return $AiMessagesTable(attachedDatabase, alias);
  }
}

class AiMessageRow extends DataClass implements Insertable<AiMessageRow> {
  final int id;
  final int sessionId;

  /// user / assistant / system。
  final String role;
  final String content;

  /// 被引用的卡片 id（JSON 数组，可空）；发送时作为召回证据带进上下文。
  final String citedCardIds;

  /// 这条消息是否被上下文裁剪掉（本地永远保留全文，ADR-001 §3）。
  final int trimmed;
  final int createdAt;
  const AiMessageRow({
    required this.id,
    required this.sessionId,
    required this.role,
    required this.content,
    required this.citedCardIds,
    required this.trimmed,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['session_id'] = Variable<int>(sessionId);
    map['role'] = Variable<String>(role);
    map['content'] = Variable<String>(content);
    map['cited_card_ids'] = Variable<String>(citedCardIds);
    map['trimmed'] = Variable<int>(trimmed);
    map['created_at'] = Variable<int>(createdAt);
    return map;
  }

  AiMessagesCompanion toCompanion(bool nullToAbsent) {
    return AiMessagesCompanion(
      id: Value(id),
      sessionId: Value(sessionId),
      role: Value(role),
      content: Value(content),
      citedCardIds: Value(citedCardIds),
      trimmed: Value(trimmed),
      createdAt: Value(createdAt),
    );
  }

  factory AiMessageRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AiMessageRow(
      id: serializer.fromJson<int>(json['id']),
      sessionId: serializer.fromJson<int>(json['sessionId']),
      role: serializer.fromJson<String>(json['role']),
      content: serializer.fromJson<String>(json['content']),
      citedCardIds: serializer.fromJson<String>(json['citedCardIds']),
      trimmed: serializer.fromJson<int>(json['trimmed']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'sessionId': serializer.toJson<int>(sessionId),
      'role': serializer.toJson<String>(role),
      'content': serializer.toJson<String>(content),
      'citedCardIds': serializer.toJson<String>(citedCardIds),
      'trimmed': serializer.toJson<int>(trimmed),
      'createdAt': serializer.toJson<int>(createdAt),
    };
  }

  AiMessageRow copyWith({
    int? id,
    int? sessionId,
    String? role,
    String? content,
    String? citedCardIds,
    int? trimmed,
    int? createdAt,
  }) => AiMessageRow(
    id: id ?? this.id,
    sessionId: sessionId ?? this.sessionId,
    role: role ?? this.role,
    content: content ?? this.content,
    citedCardIds: citedCardIds ?? this.citedCardIds,
    trimmed: trimmed ?? this.trimmed,
    createdAt: createdAt ?? this.createdAt,
  );
  AiMessageRow copyWithCompanion(AiMessagesCompanion data) {
    return AiMessageRow(
      id: data.id.present ? data.id.value : this.id,
      sessionId: data.sessionId.present ? data.sessionId.value : this.sessionId,
      role: data.role.present ? data.role.value : this.role,
      content: data.content.present ? data.content.value : this.content,
      citedCardIds: data.citedCardIds.present
          ? data.citedCardIds.value
          : this.citedCardIds,
      trimmed: data.trimmed.present ? data.trimmed.value : this.trimmed,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AiMessageRow(')
          ..write('id: $id, ')
          ..write('sessionId: $sessionId, ')
          ..write('role: $role, ')
          ..write('content: $content, ')
          ..write('citedCardIds: $citedCardIds, ')
          ..write('trimmed: $trimmed, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    sessionId,
    role,
    content,
    citedCardIds,
    trimmed,
    createdAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AiMessageRow &&
          other.id == this.id &&
          other.sessionId == this.sessionId &&
          other.role == this.role &&
          other.content == this.content &&
          other.citedCardIds == this.citedCardIds &&
          other.trimmed == this.trimmed &&
          other.createdAt == this.createdAt);
}

class AiMessagesCompanion extends UpdateCompanion<AiMessageRow> {
  final Value<int> id;
  final Value<int> sessionId;
  final Value<String> role;
  final Value<String> content;
  final Value<String> citedCardIds;
  final Value<int> trimmed;
  final Value<int> createdAt;
  const AiMessagesCompanion({
    this.id = const Value.absent(),
    this.sessionId = const Value.absent(),
    this.role = const Value.absent(),
    this.content = const Value.absent(),
    this.citedCardIds = const Value.absent(),
    this.trimmed = const Value.absent(),
    this.createdAt = const Value.absent(),
  });
  AiMessagesCompanion.insert({
    this.id = const Value.absent(),
    required int sessionId,
    required String role,
    required String content,
    this.citedCardIds = const Value.absent(),
    this.trimmed = const Value.absent(),
    required int createdAt,
  }) : sessionId = Value(sessionId),
       role = Value(role),
       content = Value(content),
       createdAt = Value(createdAt);
  static Insertable<AiMessageRow> custom({
    Expression<int>? id,
    Expression<int>? sessionId,
    Expression<String>? role,
    Expression<String>? content,
    Expression<String>? citedCardIds,
    Expression<int>? trimmed,
    Expression<int>? createdAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (sessionId != null) 'session_id': sessionId,
      if (role != null) 'role': role,
      if (content != null) 'content': content,
      if (citedCardIds != null) 'cited_card_ids': citedCardIds,
      if (trimmed != null) 'trimmed': trimmed,
      if (createdAt != null) 'created_at': createdAt,
    });
  }

  AiMessagesCompanion copyWith({
    Value<int>? id,
    Value<int>? sessionId,
    Value<String>? role,
    Value<String>? content,
    Value<String>? citedCardIds,
    Value<int>? trimmed,
    Value<int>? createdAt,
  }) {
    return AiMessagesCompanion(
      id: id ?? this.id,
      sessionId: sessionId ?? this.sessionId,
      role: role ?? this.role,
      content: content ?? this.content,
      citedCardIds: citedCardIds ?? this.citedCardIds,
      trimmed: trimmed ?? this.trimmed,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (sessionId.present) {
      map['session_id'] = Variable<int>(sessionId.value);
    }
    if (role.present) {
      map['role'] = Variable<String>(role.value);
    }
    if (content.present) {
      map['content'] = Variable<String>(content.value);
    }
    if (citedCardIds.present) {
      map['cited_card_ids'] = Variable<String>(citedCardIds.value);
    }
    if (trimmed.present) {
      map['trimmed'] = Variable<int>(trimmed.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AiMessagesCompanion(')
          ..write('id: $id, ')
          ..write('sessionId: $sessionId, ')
          ..write('role: $role, ')
          ..write('content: $content, ')
          ..write('citedCardIds: $citedCardIds, ')
          ..write('trimmed: $trimmed, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }
}

class $AiMemoriesTable extends AiMemories
    with TableInfo<$AiMemoriesTable, AiMemoryRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AiMemoriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _scopeMeta = const VerificationMeta('scope');
  @override
  late final GeneratedColumn<String> scope = GeneratedColumn<String>(
    'scope',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sessionIdMeta = const VerificationMeta(
    'sessionId',
  );
  @override
  late final GeneratedColumn<int> sessionId = GeneratedColumn<int>(
    'session_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _contentMeta = const VerificationMeta(
    'content',
  );
  @override
  late final GeneratedColumn<String> content = GeneratedColumn<String>(
    'content',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _enabledMeta = const VerificationMeta(
    'enabled',
  );
  @override
  late final GeneratedColumn<int> enabled = GeneratedColumn<int>(
    'enabled',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(1),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    scope,
    sessionId,
    title,
    content,
    enabled,
    createdAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'ai_memories';
  @override
  VerificationContext validateIntegrity(
    Insertable<AiMemoryRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('scope')) {
      context.handle(
        _scopeMeta,
        scope.isAcceptableOrUnknown(data['scope']!, _scopeMeta),
      );
    } else if (isInserting) {
      context.missing(_scopeMeta);
    }
    if (data.containsKey('session_id')) {
      context.handle(
        _sessionIdMeta,
        sessionId.isAcceptableOrUnknown(data['session_id']!, _sessionIdMeta),
      );
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('content')) {
      context.handle(
        _contentMeta,
        content.isAcceptableOrUnknown(data['content']!, _contentMeta),
      );
    } else if (isInserting) {
      context.missing(_contentMeta);
    }
    if (data.containsKey('enabled')) {
      context.handle(
        _enabledMeta,
        enabled.isAcceptableOrUnknown(data['enabled']!, _enabledMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  AiMemoryRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AiMemoryRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      scope: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}scope'],
      )!,
      sessionId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}session_id'],
      ),
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      content: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}content'],
      )!,
      enabled: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}enabled'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $AiMemoriesTable createAlias(String alias) {
    return $AiMemoriesTable(attachedDatabase, alias);
  }
}

class AiMemoryRow extends DataClass implements Insertable<AiMemoryRow> {
  final int id;

  /// 'global' 或 'session'。两套独立，发送时全局在前（契约 §7.20）。
  final String scope;

  /// scope='session' 时指向的会话；global 时为 NULL。
  final int? sessionId;
  final String title;
  final String content;
  final int enabled;
  final int createdAt;
  final int updatedAt;
  const AiMemoryRow({
    required this.id,
    required this.scope,
    this.sessionId,
    required this.title,
    required this.content,
    required this.enabled,
    required this.createdAt,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['scope'] = Variable<String>(scope);
    if (!nullToAbsent || sessionId != null) {
      map['session_id'] = Variable<int>(sessionId);
    }
    map['title'] = Variable<String>(title);
    map['content'] = Variable<String>(content);
    map['enabled'] = Variable<int>(enabled);
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    return map;
  }

  AiMemoriesCompanion toCompanion(bool nullToAbsent) {
    return AiMemoriesCompanion(
      id: Value(id),
      scope: Value(scope),
      sessionId: sessionId == null && nullToAbsent
          ? const Value.absent()
          : Value(sessionId),
      title: Value(title),
      content: Value(content),
      enabled: Value(enabled),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory AiMemoryRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AiMemoryRow(
      id: serializer.fromJson<int>(json['id']),
      scope: serializer.fromJson<String>(json['scope']),
      sessionId: serializer.fromJson<int?>(json['sessionId']),
      title: serializer.fromJson<String>(json['title']),
      content: serializer.fromJson<String>(json['content']),
      enabled: serializer.fromJson<int>(json['enabled']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'scope': serializer.toJson<String>(scope),
      'sessionId': serializer.toJson<int?>(sessionId),
      'title': serializer.toJson<String>(title),
      'content': serializer.toJson<String>(content),
      'enabled': serializer.toJson<int>(enabled),
      'createdAt': serializer.toJson<int>(createdAt),
      'updatedAt': serializer.toJson<int>(updatedAt),
    };
  }

  AiMemoryRow copyWith({
    int? id,
    String? scope,
    Value<int?> sessionId = const Value.absent(),
    String? title,
    String? content,
    int? enabled,
    int? createdAt,
    int? updatedAt,
  }) => AiMemoryRow(
    id: id ?? this.id,
    scope: scope ?? this.scope,
    sessionId: sessionId.present ? sessionId.value : this.sessionId,
    title: title ?? this.title,
    content: content ?? this.content,
    enabled: enabled ?? this.enabled,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  AiMemoryRow copyWithCompanion(AiMemoriesCompanion data) {
    return AiMemoryRow(
      id: data.id.present ? data.id.value : this.id,
      scope: data.scope.present ? data.scope.value : this.scope,
      sessionId: data.sessionId.present ? data.sessionId.value : this.sessionId,
      title: data.title.present ? data.title.value : this.title,
      content: data.content.present ? data.content.value : this.content,
      enabled: data.enabled.present ? data.enabled.value : this.enabled,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AiMemoryRow(')
          ..write('id: $id, ')
          ..write('scope: $scope, ')
          ..write('sessionId: $sessionId, ')
          ..write('title: $title, ')
          ..write('content: $content, ')
          ..write('enabled: $enabled, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    scope,
    sessionId,
    title,
    content,
    enabled,
    createdAt,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AiMemoryRow &&
          other.id == this.id &&
          other.scope == this.scope &&
          other.sessionId == this.sessionId &&
          other.title == this.title &&
          other.content == this.content &&
          other.enabled == this.enabled &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class AiMemoriesCompanion extends UpdateCompanion<AiMemoryRow> {
  final Value<int> id;
  final Value<String> scope;
  final Value<int?> sessionId;
  final Value<String> title;
  final Value<String> content;
  final Value<int> enabled;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  const AiMemoriesCompanion({
    this.id = const Value.absent(),
    this.scope = const Value.absent(),
    this.sessionId = const Value.absent(),
    this.title = const Value.absent(),
    this.content = const Value.absent(),
    this.enabled = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
  });
  AiMemoriesCompanion.insert({
    this.id = const Value.absent(),
    required String scope,
    this.sessionId = const Value.absent(),
    required String title,
    required String content,
    this.enabled = const Value.absent(),
    required int createdAt,
    required int updatedAt,
  }) : scope = Value(scope),
       title = Value(title),
       content = Value(content),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<AiMemoryRow> custom({
    Expression<int>? id,
    Expression<String>? scope,
    Expression<int>? sessionId,
    Expression<String>? title,
    Expression<String>? content,
    Expression<int>? enabled,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (scope != null) 'scope': scope,
      if (sessionId != null) 'session_id': sessionId,
      if (title != null) 'title': title,
      if (content != null) 'content': content,
      if (enabled != null) 'enabled': enabled,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
    });
  }

  AiMemoriesCompanion copyWith({
    Value<int>? id,
    Value<String>? scope,
    Value<int?>? sessionId,
    Value<String>? title,
    Value<String>? content,
    Value<int>? enabled,
    Value<int>? createdAt,
    Value<int>? updatedAt,
  }) {
    return AiMemoriesCompanion(
      id: id ?? this.id,
      scope: scope ?? this.scope,
      sessionId: sessionId ?? this.sessionId,
      title: title ?? this.title,
      content: content ?? this.content,
      enabled: enabled ?? this.enabled,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (scope.present) {
      map['scope'] = Variable<String>(scope.value);
    }
    if (sessionId.present) {
      map['session_id'] = Variable<int>(sessionId.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (content.present) {
      map['content'] = Variable<String>(content.value);
    }
    if (enabled.present) {
      map['enabled'] = Variable<int>(enabled.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AiMemoriesCompanion(')
          ..write('id: $id, ')
          ..write('scope: $scope, ')
          ..write('sessionId: $sessionId, ')
          ..write('title: $title, ')
          ..write('content: $content, ')
          ..write('enabled: $enabled, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }
}

class $AiDraftsTable extends AiDrafts
    with TableInfo<$AiDraftsTable, AiDraftRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AiDraftsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _frontMeta = const VerificationMeta('front');
  @override
  late final GeneratedColumn<String> front = GeneratedColumn<String>(
    'front',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _backMeta = const VerificationMeta('back');
  @override
  late final GeneratedColumn<String> back = GeneratedColumn<String>(
    'back',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _tagsJsonMeta = const VerificationMeta(
    'tagsJson',
  );
  @override
  late final GeneratedColumn<String> tagsJson = GeneratedColumn<String>(
    'tags_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  static const VerificationMeta _modelTypeMeta = const VerificationMeta(
    'modelType',
  );
  @override
  late final GeneratedColumn<String> modelType = GeneratedColumn<String>(
    'model_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('basic'),
  );
  static const VerificationMeta _fieldsJsonMeta = const VerificationMeta(
    'fieldsJson',
  );
  @override
  late final GeneratedColumn<String> fieldsJson = GeneratedColumn<String>(
    'fields_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('{}'),
  );
  static const VerificationMeta _sessionIdMeta = const VerificationMeta(
    'sessionId',
  );
  @override
  late final GeneratedColumn<int> sessionId = GeneratedColumn<int>(
    'session_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _messageIdMeta = const VerificationMeta(
    'messageId',
  );
  @override
  late final GeneratedColumn<int> messageId = GeneratedColumn<int>(
    'message_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _deckIdMeta = const VerificationMeta('deckId');
  @override
  late final GeneratedColumn<int> deckId = GeneratedColumn<int>(
    'deck_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _importedCardIdMeta = const VerificationMeta(
    'importedCardId',
  );
  @override
  late final GeneratedColumn<int> importedCardId = GeneratedColumn<int>(
    'imported_card_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    front,
    back,
    tagsJson,
    modelType,
    fieldsJson,
    sessionId,
    messageId,
    deckId,
    importedCardId,
    createdAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'ai_drafts';
  @override
  VerificationContext validateIntegrity(
    Insertable<AiDraftRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('front')) {
      context.handle(
        _frontMeta,
        front.isAcceptableOrUnknown(data['front']!, _frontMeta),
      );
    } else if (isInserting) {
      context.missing(_frontMeta);
    }
    if (data.containsKey('back')) {
      context.handle(
        _backMeta,
        back.isAcceptableOrUnknown(data['back']!, _backMeta),
      );
    } else if (isInserting) {
      context.missing(_backMeta);
    }
    if (data.containsKey('tags_json')) {
      context.handle(
        _tagsJsonMeta,
        tagsJson.isAcceptableOrUnknown(data['tags_json']!, _tagsJsonMeta),
      );
    }
    if (data.containsKey('model_type')) {
      context.handle(
        _modelTypeMeta,
        modelType.isAcceptableOrUnknown(data['model_type']!, _modelTypeMeta),
      );
    }
    if (data.containsKey('fields_json')) {
      context.handle(
        _fieldsJsonMeta,
        fieldsJson.isAcceptableOrUnknown(data['fields_json']!, _fieldsJsonMeta),
      );
    }
    if (data.containsKey('session_id')) {
      context.handle(
        _sessionIdMeta,
        sessionId.isAcceptableOrUnknown(data['session_id']!, _sessionIdMeta),
      );
    }
    if (data.containsKey('message_id')) {
      context.handle(
        _messageIdMeta,
        messageId.isAcceptableOrUnknown(data['message_id']!, _messageIdMeta),
      );
    }
    if (data.containsKey('deck_id')) {
      context.handle(
        _deckIdMeta,
        deckId.isAcceptableOrUnknown(data['deck_id']!, _deckIdMeta),
      );
    }
    if (data.containsKey('imported_card_id')) {
      context.handle(
        _importedCardIdMeta,
        importedCardId.isAcceptableOrUnknown(
          data['imported_card_id']!,
          _importedCardIdMeta,
        ),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  AiDraftRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AiDraftRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      front: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}front'],
      )!,
      back: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}back'],
      )!,
      tagsJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}tags_json'],
      )!,
      modelType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}model_type'],
      )!,
      fieldsJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}fields_json'],
      )!,
      sessionId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}session_id'],
      ),
      messageId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}message_id'],
      ),
      deckId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deck_id'],
      ),
      importedCardId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}imported_card_id'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
    );
  }

  @override
  $AiDraftsTable createAlias(String alias) {
    return $AiDraftsTable(attachedDatabase, alias);
  }
}

class AiDraftRow extends DataClass implements Insertable<AiDraftRow> {
  final int id;

  /// 展示用摘要：列表里没必要为每张草稿解析 fields_json。
  /// 真正的内容以 [fieldsJson] 为准（basic 时两者一致）。
  final String front;
  final String back;
  final String tagsJson;

  /// schema v5：卡型。basic / cloze / choice，与 notes.model_type 同一套取值，
  /// 这样草稿入库时能直接按卡型走 createClozeNote / createChoiceNote。
  final String modelType;

  /// schema v5：与 notes.fields_json 同构的内容（basic: front/back，
  /// cloze: text，choice: question/options/answer）。
  final String fieldsJson;

  /// 来源会话与消息（可空：手工粘贴也允许进草稿）。
  final int? sessionId;
  final int? messageId;

  /// 目标科目；入库时用它建卡。
  final int? deckId;

  /// 入库后写回新卡 id，避免重复入库。
  final int? importedCardId;
  final int createdAt;
  const AiDraftRow({
    required this.id,
    required this.front,
    required this.back,
    required this.tagsJson,
    required this.modelType,
    required this.fieldsJson,
    this.sessionId,
    this.messageId,
    this.deckId,
    this.importedCardId,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['front'] = Variable<String>(front);
    map['back'] = Variable<String>(back);
    map['tags_json'] = Variable<String>(tagsJson);
    map['model_type'] = Variable<String>(modelType);
    map['fields_json'] = Variable<String>(fieldsJson);
    if (!nullToAbsent || sessionId != null) {
      map['session_id'] = Variable<int>(sessionId);
    }
    if (!nullToAbsent || messageId != null) {
      map['message_id'] = Variable<int>(messageId);
    }
    if (!nullToAbsent || deckId != null) {
      map['deck_id'] = Variable<int>(deckId);
    }
    if (!nullToAbsent || importedCardId != null) {
      map['imported_card_id'] = Variable<int>(importedCardId);
    }
    map['created_at'] = Variable<int>(createdAt);
    return map;
  }

  AiDraftsCompanion toCompanion(bool nullToAbsent) {
    return AiDraftsCompanion(
      id: Value(id),
      front: Value(front),
      back: Value(back),
      tagsJson: Value(tagsJson),
      modelType: Value(modelType),
      fieldsJson: Value(fieldsJson),
      sessionId: sessionId == null && nullToAbsent
          ? const Value.absent()
          : Value(sessionId),
      messageId: messageId == null && nullToAbsent
          ? const Value.absent()
          : Value(messageId),
      deckId: deckId == null && nullToAbsent
          ? const Value.absent()
          : Value(deckId),
      importedCardId: importedCardId == null && nullToAbsent
          ? const Value.absent()
          : Value(importedCardId),
      createdAt: Value(createdAt),
    );
  }

  factory AiDraftRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AiDraftRow(
      id: serializer.fromJson<int>(json['id']),
      front: serializer.fromJson<String>(json['front']),
      back: serializer.fromJson<String>(json['back']),
      tagsJson: serializer.fromJson<String>(json['tagsJson']),
      modelType: serializer.fromJson<String>(json['modelType']),
      fieldsJson: serializer.fromJson<String>(json['fieldsJson']),
      sessionId: serializer.fromJson<int?>(json['sessionId']),
      messageId: serializer.fromJson<int?>(json['messageId']),
      deckId: serializer.fromJson<int?>(json['deckId']),
      importedCardId: serializer.fromJson<int?>(json['importedCardId']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'front': serializer.toJson<String>(front),
      'back': serializer.toJson<String>(back),
      'tagsJson': serializer.toJson<String>(tagsJson),
      'modelType': serializer.toJson<String>(modelType),
      'fieldsJson': serializer.toJson<String>(fieldsJson),
      'sessionId': serializer.toJson<int?>(sessionId),
      'messageId': serializer.toJson<int?>(messageId),
      'deckId': serializer.toJson<int?>(deckId),
      'importedCardId': serializer.toJson<int?>(importedCardId),
      'createdAt': serializer.toJson<int>(createdAt),
    };
  }

  AiDraftRow copyWith({
    int? id,
    String? front,
    String? back,
    String? tagsJson,
    String? modelType,
    String? fieldsJson,
    Value<int?> sessionId = const Value.absent(),
    Value<int?> messageId = const Value.absent(),
    Value<int?> deckId = const Value.absent(),
    Value<int?> importedCardId = const Value.absent(),
    int? createdAt,
  }) => AiDraftRow(
    id: id ?? this.id,
    front: front ?? this.front,
    back: back ?? this.back,
    tagsJson: tagsJson ?? this.tagsJson,
    modelType: modelType ?? this.modelType,
    fieldsJson: fieldsJson ?? this.fieldsJson,
    sessionId: sessionId.present ? sessionId.value : this.sessionId,
    messageId: messageId.present ? messageId.value : this.messageId,
    deckId: deckId.present ? deckId.value : this.deckId,
    importedCardId: importedCardId.present
        ? importedCardId.value
        : this.importedCardId,
    createdAt: createdAt ?? this.createdAt,
  );
  AiDraftRow copyWithCompanion(AiDraftsCompanion data) {
    return AiDraftRow(
      id: data.id.present ? data.id.value : this.id,
      front: data.front.present ? data.front.value : this.front,
      back: data.back.present ? data.back.value : this.back,
      tagsJson: data.tagsJson.present ? data.tagsJson.value : this.tagsJson,
      modelType: data.modelType.present ? data.modelType.value : this.modelType,
      fieldsJson: data.fieldsJson.present
          ? data.fieldsJson.value
          : this.fieldsJson,
      sessionId: data.sessionId.present ? data.sessionId.value : this.sessionId,
      messageId: data.messageId.present ? data.messageId.value : this.messageId,
      deckId: data.deckId.present ? data.deckId.value : this.deckId,
      importedCardId: data.importedCardId.present
          ? data.importedCardId.value
          : this.importedCardId,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AiDraftRow(')
          ..write('id: $id, ')
          ..write('front: $front, ')
          ..write('back: $back, ')
          ..write('tagsJson: $tagsJson, ')
          ..write('modelType: $modelType, ')
          ..write('fieldsJson: $fieldsJson, ')
          ..write('sessionId: $sessionId, ')
          ..write('messageId: $messageId, ')
          ..write('deckId: $deckId, ')
          ..write('importedCardId: $importedCardId, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    front,
    back,
    tagsJson,
    modelType,
    fieldsJson,
    sessionId,
    messageId,
    deckId,
    importedCardId,
    createdAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AiDraftRow &&
          other.id == this.id &&
          other.front == this.front &&
          other.back == this.back &&
          other.tagsJson == this.tagsJson &&
          other.modelType == this.modelType &&
          other.fieldsJson == this.fieldsJson &&
          other.sessionId == this.sessionId &&
          other.messageId == this.messageId &&
          other.deckId == this.deckId &&
          other.importedCardId == this.importedCardId &&
          other.createdAt == this.createdAt);
}

class AiDraftsCompanion extends UpdateCompanion<AiDraftRow> {
  final Value<int> id;
  final Value<String> front;
  final Value<String> back;
  final Value<String> tagsJson;
  final Value<String> modelType;
  final Value<String> fieldsJson;
  final Value<int?> sessionId;
  final Value<int?> messageId;
  final Value<int?> deckId;
  final Value<int?> importedCardId;
  final Value<int> createdAt;
  const AiDraftsCompanion({
    this.id = const Value.absent(),
    this.front = const Value.absent(),
    this.back = const Value.absent(),
    this.tagsJson = const Value.absent(),
    this.modelType = const Value.absent(),
    this.fieldsJson = const Value.absent(),
    this.sessionId = const Value.absent(),
    this.messageId = const Value.absent(),
    this.deckId = const Value.absent(),
    this.importedCardId = const Value.absent(),
    this.createdAt = const Value.absent(),
  });
  AiDraftsCompanion.insert({
    this.id = const Value.absent(),
    required String front,
    required String back,
    this.tagsJson = const Value.absent(),
    this.modelType = const Value.absent(),
    this.fieldsJson = const Value.absent(),
    this.sessionId = const Value.absent(),
    this.messageId = const Value.absent(),
    this.deckId = const Value.absent(),
    this.importedCardId = const Value.absent(),
    required int createdAt,
  }) : front = Value(front),
       back = Value(back),
       createdAt = Value(createdAt);
  static Insertable<AiDraftRow> custom({
    Expression<int>? id,
    Expression<String>? front,
    Expression<String>? back,
    Expression<String>? tagsJson,
    Expression<String>? modelType,
    Expression<String>? fieldsJson,
    Expression<int>? sessionId,
    Expression<int>? messageId,
    Expression<int>? deckId,
    Expression<int>? importedCardId,
    Expression<int>? createdAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (front != null) 'front': front,
      if (back != null) 'back': back,
      if (tagsJson != null) 'tags_json': tagsJson,
      if (modelType != null) 'model_type': modelType,
      if (fieldsJson != null) 'fields_json': fieldsJson,
      if (sessionId != null) 'session_id': sessionId,
      if (messageId != null) 'message_id': messageId,
      if (deckId != null) 'deck_id': deckId,
      if (importedCardId != null) 'imported_card_id': importedCardId,
      if (createdAt != null) 'created_at': createdAt,
    });
  }

  AiDraftsCompanion copyWith({
    Value<int>? id,
    Value<String>? front,
    Value<String>? back,
    Value<String>? tagsJson,
    Value<String>? modelType,
    Value<String>? fieldsJson,
    Value<int?>? sessionId,
    Value<int?>? messageId,
    Value<int?>? deckId,
    Value<int?>? importedCardId,
    Value<int>? createdAt,
  }) {
    return AiDraftsCompanion(
      id: id ?? this.id,
      front: front ?? this.front,
      back: back ?? this.back,
      tagsJson: tagsJson ?? this.tagsJson,
      modelType: modelType ?? this.modelType,
      fieldsJson: fieldsJson ?? this.fieldsJson,
      sessionId: sessionId ?? this.sessionId,
      messageId: messageId ?? this.messageId,
      deckId: deckId ?? this.deckId,
      importedCardId: importedCardId ?? this.importedCardId,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (front.present) {
      map['front'] = Variable<String>(front.value);
    }
    if (back.present) {
      map['back'] = Variable<String>(back.value);
    }
    if (tagsJson.present) {
      map['tags_json'] = Variable<String>(tagsJson.value);
    }
    if (modelType.present) {
      map['model_type'] = Variable<String>(modelType.value);
    }
    if (fieldsJson.present) {
      map['fields_json'] = Variable<String>(fieldsJson.value);
    }
    if (sessionId.present) {
      map['session_id'] = Variable<int>(sessionId.value);
    }
    if (messageId.present) {
      map['message_id'] = Variable<int>(messageId.value);
    }
    if (deckId.present) {
      map['deck_id'] = Variable<int>(deckId.value);
    }
    if (importedCardId.present) {
      map['imported_card_id'] = Variable<int>(importedCardId.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AiDraftsCompanion(')
          ..write('id: $id, ')
          ..write('front: $front, ')
          ..write('back: $back, ')
          ..write('tagsJson: $tagsJson, ')
          ..write('modelType: $modelType, ')
          ..write('fieldsJson: $fieldsJson, ')
          ..write('sessionId: $sessionId, ')
          ..write('messageId: $messageId, ')
          ..write('deckId: $deckId, ')
          ..write('importedCardId: $importedCardId, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $DecksTable decks = $DecksTable(this);
  late final $NotesTable notes = $NotesTable(this);
  late final $CardsTable cards = $CardsTable(this);
  late final $ReviewLogsTable reviewLogs = $ReviewLogsTable(this);
  late final $DailyCountersTable dailyCounters = $DailyCountersTable(this);
  late final $ReviewSessionsTable reviewSessions = $ReviewSessionsTable(this);
  late final $AppSettingsTable appSettings = $AppSettingsTable(this);
  late final $AiSessionsTable aiSessions = $AiSessionsTable(this);
  late final $AiMessagesTable aiMessages = $AiMessagesTable(this);
  late final $AiMemoriesTable aiMemories = $AiMemoriesTable(this);
  late final $AiDraftsTable aiDrafts = $AiDraftsTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    decks,
    notes,
    cards,
    reviewLogs,
    dailyCounters,
    reviewSessions,
    appSettings,
    aiSessions,
    aiMessages,
    aiMemories,
    aiDrafts,
  ];
}

typedef $$DecksTableCreateCompanionBuilder = DecksCompanion Function({
  Value<int> id,
  required String name,
  Value<String> configJson,
  Value<int?> parentId,
  Value<int?> deletedAt,
  required int createdAt,
});
typedef $$DecksTableUpdateCompanionBuilder = DecksCompanion Function({
  Value<int> id,
  Value<String> name,
  Value<String> configJson,
  Value<int?> parentId,
  Value<int?> deletedAt,
  Value<int> createdAt,
});

final class $$DecksTableReferences
    extends BaseReferences<_$AppDatabase, $DecksTable, DeckRow> {
  $$DecksTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$NotesTable, List<NoteRow>> _notesRefsTable(
    _$AppDatabase db,
  ) => MultiTypedResultKey.fromTable(
    db.notes,
    aliasName: 'decks__id__notes__deck_id',
  );

  $$NotesTableProcessedTableManager get notesRefs {
    final manager = $$NotesTableTableManager(
      $_db,
      $_db.notes,
    ).filter((f) => f.deckId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_notesRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$CardsTable, List<CardRow>> _cardsRefsTable(
    _$AppDatabase db,
  ) => MultiTypedResultKey.fromTable(
    db.cards,
    aliasName: 'decks__id__cards__deck_id',
  );

  $$CardsTableProcessedTableManager get cardsRefs {
    final manager = $$CardsTableTableManager(
      $_db,
      $_db.cards,
    ).filter((f) => f.deckId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_cardsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$DailyCountersTable, List<DailyCounterRow>>
  _dailyCountersRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.dailyCounters,
    aliasName: 'decks__id__daily_counters__deck_id',
  );

  $$DailyCountersTableProcessedTableManager get dailyCountersRefs {
    final manager = $$DailyCountersTableTableManager(
      $_db,
      $_db.dailyCounters,
    ).filter((f) => f.deckId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_dailyCountersRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$ReviewSessionsTable, List<ReviewSessionRow>>
  _reviewSessionsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.reviewSessions,
    aliasName: 'decks__id__review_sessions__deck_id',
  );

  $$ReviewSessionsTableProcessedTableManager get reviewSessionsRefs {
    final manager = $$ReviewSessionsTableTableManager(
      $_db,
      $_db.reviewSessions,
    ).filter((f) => f.deckId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_reviewSessionsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$DecksTableFilterComposer extends Composer<_$AppDatabase, $DecksTable> {
  $$DecksTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get configJson => $composableBuilder(
    column: $table.configJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get parentId => $composableBuilder(
    column: $table.parentId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> notesRefs(
    Expression<bool> Function($$NotesTableFilterComposer f) f,
  ) {
    final $$NotesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.notes,
      getReferencedColumn: (t) => t.deckId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$NotesTableFilterComposer(
            $db: $db,
            $table: $db.notes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> cardsRefs(
    Expression<bool> Function($$CardsTableFilterComposer f) f,
  ) {
    final $$CardsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.cards,
      getReferencedColumn: (t) => t.deckId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CardsTableFilterComposer(
            $db: $db,
            $table: $db.cards,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> dailyCountersRefs(
    Expression<bool> Function($$DailyCountersTableFilterComposer f) f,
  ) {
    final $$DailyCountersTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.dailyCounters,
      getReferencedColumn: (t) => t.deckId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$DailyCountersTableFilterComposer(
            $db: $db,
            $table: $db.dailyCounters,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> reviewSessionsRefs(
    Expression<bool> Function($$ReviewSessionsTableFilterComposer f) f,
  ) {
    final $$ReviewSessionsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.reviewSessions,
      getReferencedColumn: (t) => t.deckId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ReviewSessionsTableFilterComposer(
            $db: $db,
            $table: $db.reviewSessions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$DecksTableOrderingComposer
    extends Composer<_$AppDatabase, $DecksTable> {
  $$DecksTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get configJson => $composableBuilder(
    column: $table.configJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get parentId => $composableBuilder(
    column: $table.parentId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$DecksTableAnnotationComposer
    extends Composer<_$AppDatabase, $DecksTable> {
  $$DecksTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get configJson => $composableBuilder(
    column: $table.configJson,
    builder: (column) => column,
  );

  GeneratedColumn<int> get parentId =>
      $composableBuilder(column: $table.parentId, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  Expression<T> notesRefs<T extends Object>(
    Expression<T> Function($$NotesTableAnnotationComposer a) f,
  ) {
    final $$NotesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.notes,
      getReferencedColumn: (t) => t.deckId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$NotesTableAnnotationComposer(
            $db: $db,
            $table: $db.notes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> cardsRefs<T extends Object>(
    Expression<T> Function($$CardsTableAnnotationComposer a) f,
  ) {
    final $$CardsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.cards,
      getReferencedColumn: (t) => t.deckId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CardsTableAnnotationComposer(
            $db: $db,
            $table: $db.cards,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> dailyCountersRefs<T extends Object>(
    Expression<T> Function($$DailyCountersTableAnnotationComposer a) f,
  ) {
    final $$DailyCountersTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.dailyCounters,
      getReferencedColumn: (t) => t.deckId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$DailyCountersTableAnnotationComposer(
            $db: $db,
            $table: $db.dailyCounters,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> reviewSessionsRefs<T extends Object>(
    Expression<T> Function($$ReviewSessionsTableAnnotationComposer a) f,
  ) {
    final $$ReviewSessionsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.reviewSessions,
      getReferencedColumn: (t) => t.deckId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ReviewSessionsTableAnnotationComposer(
            $db: $db,
            $table: $db.reviewSessions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$DecksTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $DecksTable,
          DeckRow,
          $$DecksTableFilterComposer,
          $$DecksTableOrderingComposer,
          $$DecksTableAnnotationComposer,
          $$DecksTableCreateCompanionBuilder,
          $$DecksTableUpdateCompanionBuilder,
          (DeckRow, $$DecksTableReferences),
          DeckRow,
          PrefetchHooks Function({
            bool notesRefs,
            bool cardsRefs,
            bool dailyCountersRefs,
            bool reviewSessionsRefs,
          })
        > {
  $$DecksTableTableManager(_$AppDatabase db, $DecksTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$DecksTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$DecksTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$DecksTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> configJson = const Value.absent(),
                Value<int?> parentId = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
              }) => DecksCompanion(
                id: id,
                name: name,
                configJson: configJson,
                parentId: parentId,
                deletedAt: deletedAt,
                createdAt: createdAt,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String name,
                Value<String> configJson = const Value.absent(),
                Value<int?> parentId = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                required int createdAt,
              }) => DecksCompanion.insert(
                id: id,
                name: name,
                configJson: configJson,
                parentId: parentId,
                deletedAt: deletedAt,
                createdAt: createdAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$DecksTable, DeckRow>(table),
                  $$DecksTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                notesRefs = false,
                cardsRefs = false,
                dailyCountersRefs = false,
                reviewSessionsRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (notesRefs) db.notes,
                    if (cardsRefs) db.cards,
                    if (dailyCountersRefs) db.dailyCounters,
                    if (reviewSessionsRefs) db.reviewSessions,
                  ],
                  addJoins: null,
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (notesRefs)
                        await $_getPrefetchedDataByColumns<
                          DeckRow,
                          $DecksTable,
                          NoteRow,
                          $NotesTable
                        >(
                          currentTable: table,
                          referencedTable: $$DecksTableReferences
                              ._notesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$DecksTableReferences(db, table, p0).notesRefs,
                          currentColumn: 'id',
                          referencedColumn: 'deck_id',
                          typedResults: items,
                        ),
                      if (cardsRefs)
                        await $_getPrefetchedDataByColumns<
                          DeckRow,
                          $DecksTable,
                          CardRow,
                          $CardsTable
                        >(
                          currentTable: table,
                          referencedTable: $$DecksTableReferences
                              ._cardsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$DecksTableReferences(db, table, p0).cardsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'deck_id',
                          typedResults: items,
                        ),
                      if (dailyCountersRefs)
                        await $_getPrefetchedDataByColumns<
                          DeckRow,
                          $DecksTable,
                          DailyCounterRow,
                          $DailyCountersTable
                        >(
                          currentTable: table,
                          referencedTable: $$DecksTableReferences
                              ._dailyCountersRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$DecksTableReferences(
                                db,
                                table,
                                p0,
                              ).dailyCountersRefs,
                          currentColumn: 'id',
                          referencedColumn: 'deck_id',
                          typedResults: items,
                        ),
                      if (reviewSessionsRefs)
                        await $_getPrefetchedDataByColumns<
                          DeckRow,
                          $DecksTable,
                          ReviewSessionRow,
                          $ReviewSessionsTable
                        >(
                          currentTable: table,
                          referencedTable: $$DecksTableReferences
                              ._reviewSessionsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$DecksTableReferences(
                                db,
                                table,
                                p0,
                              ).reviewSessionsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'deck_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$DecksTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $DecksTable,
      DeckRow,
      $$DecksTableFilterComposer,
      $$DecksTableOrderingComposer,
      $$DecksTableAnnotationComposer,
      $$DecksTableCreateCompanionBuilder,
      $$DecksTableUpdateCompanionBuilder,
      (DeckRow, $$DecksTableReferences),
      DeckRow,
      PrefetchHooks Function({
        bool notesRefs,
        bool cardsRefs,
        bool dailyCountersRefs,
        bool reviewSessionsRefs,
      })
    >;
typedef $$NotesTableCreateCompanionBuilder = NotesCompanion Function({
  Value<int> id,
  required int deckId,
  required String modelType,
  required String fieldsJson,
  Value<String> tagsJson,
  required String source,
  Value<String?> uid,
  Value<int?> deletedAt,
  required int createdAt,
  required int updatedAt,
});
typedef $$NotesTableUpdateCompanionBuilder = NotesCompanion Function({
  Value<int> id,
  Value<int> deckId,
  Value<String> modelType,
  Value<String> fieldsJson,
  Value<String> tagsJson,
  Value<String> source,
  Value<String?> uid,
  Value<int?> deletedAt,
  Value<int> createdAt,
  Value<int> updatedAt,
});

final class $$NotesTableReferences
    extends BaseReferences<_$AppDatabase, $NotesTable, NoteRow> {
  $$NotesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $DecksTable _deckIdTable(_$AppDatabase db) =>
      db.decks.createAlias('notes__deck_id__decks__id');

  $$DecksTableProcessedTableManager get deckId {
    final $_column = $_itemColumn<int>('deck_id')!;

    final manager = $$DecksTableTableManager(
      $_db,
      $_db.decks,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_deckIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static MultiTypedResultKey<$CardsTable, List<CardRow>> _cardsRefsTable(
    _$AppDatabase db,
  ) => MultiTypedResultKey.fromTable(
    db.cards,
    aliasName: 'notes__id__cards__note_id',
  );

  $$CardsTableProcessedTableManager get cardsRefs {
    final manager = $$CardsTableTableManager(
      $_db,
      $_db.cards,
    ).filter((f) => f.noteId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_cardsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$NotesTableFilterComposer extends Composer<_$AppDatabase, $NotesTable> {
  $$NotesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get modelType => $composableBuilder(
    column: $table.modelType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get fieldsJson => $composableBuilder(
    column: $table.fieldsJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get tagsJson => $composableBuilder(
    column: $table.tagsJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  $$DecksTableFilterComposer get deckId {
    final $$DecksTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.deckId,
      referencedTable: $db.decks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$DecksTableFilterComposer(
            $db: $db,
            $table: $db.decks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> cardsRefs(
    Expression<bool> Function($$CardsTableFilterComposer f) f,
  ) {
    final $$CardsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.cards,
      getReferencedColumn: (t) => t.noteId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CardsTableFilterComposer(
            $db: $db,
            $table: $db.cards,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$NotesTableOrderingComposer
    extends Composer<_$AppDatabase, $NotesTable> {
  $$NotesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get modelType => $composableBuilder(
    column: $table.modelType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get fieldsJson => $composableBuilder(
    column: $table.fieldsJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get tagsJson => $composableBuilder(
    column: $table.tagsJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  $$DecksTableOrderingComposer get deckId {
    final $$DecksTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.deckId,
      referencedTable: $db.decks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$DecksTableOrderingComposer(
            $db: $db,
            $table: $db.decks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$NotesTableAnnotationComposer
    extends Composer<_$AppDatabase, $NotesTable> {
  $$NotesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get modelType =>
      $composableBuilder(column: $table.modelType, builder: (column) => column);

  GeneratedColumn<String> get fieldsJson => $composableBuilder(
    column: $table.fieldsJson,
    builder: (column) => column,
  );

  GeneratedColumn<String> get tagsJson =>
      $composableBuilder(column: $table.tagsJson, builder: (column) => column);

  GeneratedColumn<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => column);

  GeneratedColumn<String> get uid =>
      $composableBuilder(column: $table.uid, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  $$DecksTableAnnotationComposer get deckId {
    final $$DecksTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.deckId,
      referencedTable: $db.decks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$DecksTableAnnotationComposer(
            $db: $db,
            $table: $db.decks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> cardsRefs<T extends Object>(
    Expression<T> Function($$CardsTableAnnotationComposer a) f,
  ) {
    final $$CardsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.cards,
      getReferencedColumn: (t) => t.noteId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CardsTableAnnotationComposer(
            $db: $db,
            $table: $db.cards,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$NotesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $NotesTable,
          NoteRow,
          $$NotesTableFilterComposer,
          $$NotesTableOrderingComposer,
          $$NotesTableAnnotationComposer,
          $$NotesTableCreateCompanionBuilder,
          $$NotesTableUpdateCompanionBuilder,
          (NoteRow, $$NotesTableReferences),
          NoteRow,
          PrefetchHooks Function({bool deckId, bool cardsRefs})
        > {
  $$NotesTableTableManager(_$AppDatabase db, $NotesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$NotesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$NotesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$NotesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> deckId = const Value.absent(),
                Value<String> modelType = const Value.absent(),
                Value<String> fieldsJson = const Value.absent(),
                Value<String> tagsJson = const Value.absent(),
                Value<String> source = const Value.absent(),
                Value<String?> uid = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
              }) => NotesCompanion(
                id: id,
                deckId: deckId,
                modelType: modelType,
                fieldsJson: fieldsJson,
                tagsJson: tagsJson,
                source: source,
                uid: uid,
                deletedAt: deletedAt,
                createdAt: createdAt,
                updatedAt: updatedAt,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int deckId,
                required String modelType,
                required String fieldsJson,
                Value<String> tagsJson = const Value.absent(),
                required String source,
                Value<String?> uid = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                required int createdAt,
                required int updatedAt,
              }) => NotesCompanion.insert(
                id: id,
                deckId: deckId,
                modelType: modelType,
                fieldsJson: fieldsJson,
                tagsJson: tagsJson,
                source: source,
                uid: uid,
                deletedAt: deletedAt,
                createdAt: createdAt,
                updatedAt: updatedAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$NotesTable, NoteRow>(table),
                  $$NotesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({deckId = false, cardsRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [if (cardsRefs) db.cards],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (deckId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.deckId,
                        referencedTable: $$NotesTableReferences._deckIdTable(
                          db,
                        ),
                        referencedColumn: $$NotesTableReferences
                            ._deckIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [
                  if (cardsRefs)
                    await $_getPrefetchedDataByColumns<
                      NoteRow,
                      $NotesTable,
                      CardRow,
                      $CardsTable
                    >(
                      currentTable: table,
                      referencedTable: $$NotesTableReferences._cardsRefsTable(
                        db,
                      ),
                      managerFromTypedResult: (p0) =>
                          $$NotesTableReferences(db, table, p0).cardsRefs,
                      currentColumn: 'id',
                      referencedColumn: 'note_id',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$NotesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $NotesTable,
      NoteRow,
      $$NotesTableFilterComposer,
      $$NotesTableOrderingComposer,
      $$NotesTableAnnotationComposer,
      $$NotesTableCreateCompanionBuilder,
      $$NotesTableUpdateCompanionBuilder,
      (NoteRow, $$NotesTableReferences),
      NoteRow,
      PrefetchHooks Function({bool deckId, bool cardsRefs})
    >;
typedef $$CardsTableCreateCompanionBuilder = CardsCompanion Function({
  Value<int> id,
  required int noteId,
  required int deckId,
  required int ord,
  required int state,
  Value<int> stepIdx,
  Value<double> stability,
  Value<double> difficulty,
  Value<String?> fsrsVersion,
  required int due,
  Value<int?> lastReview,
  Value<int> reps,
  Value<int> lapses,
  Value<int> suspended,
  Value<int?> buriedUntil,
  Value<int> leech,
  Value<int> starred,
  Value<int?> deletedAt,
  Value<Uint8List?> embedding,
  Value<String?> embeddingModelVersion,
});
typedef $$CardsTableUpdateCompanionBuilder = CardsCompanion Function({
  Value<int> id,
  Value<int> noteId,
  Value<int> deckId,
  Value<int> ord,
  Value<int> state,
  Value<int> stepIdx,
  Value<double> stability,
  Value<double> difficulty,
  Value<String?> fsrsVersion,
  Value<int> due,
  Value<int?> lastReview,
  Value<int> reps,
  Value<int> lapses,
  Value<int> suspended,
  Value<int?> buriedUntil,
  Value<int> leech,
  Value<int> starred,
  Value<int?> deletedAt,
  Value<Uint8List?> embedding,
  Value<String?> embeddingModelVersion,
});

final class $$CardsTableReferences
    extends BaseReferences<_$AppDatabase, $CardsTable, CardRow> {
  $$CardsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $NotesTable _noteIdTable(_$AppDatabase db) =>
      db.notes.createAlias('cards__note_id__notes__id');

  $$NotesTableProcessedTableManager get noteId {
    final $_column = $_itemColumn<int>('note_id')!;

    final manager = $$NotesTableTableManager(
      $_db,
      $_db.notes,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_noteIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $DecksTable _deckIdTable(_$AppDatabase db) =>
      db.decks.createAlias('cards__deck_id__decks__id');

  $$DecksTableProcessedTableManager get deckId {
    final $_column = $_itemColumn<int>('deck_id')!;

    final manager = $$DecksTableTableManager(
      $_db,
      $_db.decks,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_deckIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$CardsTableFilterComposer extends Composer<_$AppDatabase, $CardsTable> {
  $$CardsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get ord => $composableBuilder(
    column: $table.ord,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get state => $composableBuilder(
    column: $table.state,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get stepIdx => $composableBuilder(
    column: $table.stepIdx,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get stability => $composableBuilder(
    column: $table.stability,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get difficulty => $composableBuilder(
    column: $table.difficulty,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get fsrsVersion => $composableBuilder(
    column: $table.fsrsVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get due => $composableBuilder(
    column: $table.due,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lastReview => $composableBuilder(
    column: $table.lastReview,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get reps => $composableBuilder(
    column: $table.reps,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lapses => $composableBuilder(
    column: $table.lapses,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get suspended => $composableBuilder(
    column: $table.suspended,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get buriedUntil => $composableBuilder(
    column: $table.buriedUntil,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get leech => $composableBuilder(
    column: $table.leech,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get starred => $composableBuilder(
    column: $table.starred,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<Uint8List> get embedding => $composableBuilder(
    column: $table.embedding,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get embeddingModelVersion => $composableBuilder(
    column: $table.embeddingModelVersion,
    builder: (column) => ColumnFilters(column),
  );

  $$NotesTableFilterComposer get noteId {
    final $$NotesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.noteId,
      referencedTable: $db.notes,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$NotesTableFilterComposer(
            $db: $db,
            $table: $db.notes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$DecksTableFilterComposer get deckId {
    final $$DecksTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.deckId,
      referencedTable: $db.decks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$DecksTableFilterComposer(
            $db: $db,
            $table: $db.decks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$CardsTableOrderingComposer
    extends Composer<_$AppDatabase, $CardsTable> {
  $$CardsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get ord => $composableBuilder(
    column: $table.ord,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get state => $composableBuilder(
    column: $table.state,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get stepIdx => $composableBuilder(
    column: $table.stepIdx,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get stability => $composableBuilder(
    column: $table.stability,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get difficulty => $composableBuilder(
    column: $table.difficulty,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get fsrsVersion => $composableBuilder(
    column: $table.fsrsVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get due => $composableBuilder(
    column: $table.due,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastReview => $composableBuilder(
    column: $table.lastReview,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get reps => $composableBuilder(
    column: $table.reps,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lapses => $composableBuilder(
    column: $table.lapses,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get suspended => $composableBuilder(
    column: $table.suspended,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get buriedUntil => $composableBuilder(
    column: $table.buriedUntil,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get leech => $composableBuilder(
    column: $table.leech,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get starred => $composableBuilder(
    column: $table.starred,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<Uint8List> get embedding => $composableBuilder(
    column: $table.embedding,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get embeddingModelVersion => $composableBuilder(
    column: $table.embeddingModelVersion,
    builder: (column) => ColumnOrderings(column),
  );

  $$NotesTableOrderingComposer get noteId {
    final $$NotesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.noteId,
      referencedTable: $db.notes,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$NotesTableOrderingComposer(
            $db: $db,
            $table: $db.notes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$DecksTableOrderingComposer get deckId {
    final $$DecksTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.deckId,
      referencedTable: $db.decks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$DecksTableOrderingComposer(
            $db: $db,
            $table: $db.decks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$CardsTableAnnotationComposer
    extends Composer<_$AppDatabase, $CardsTable> {
  $$CardsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get ord =>
      $composableBuilder(column: $table.ord, builder: (column) => column);

  GeneratedColumn<int> get state =>
      $composableBuilder(column: $table.state, builder: (column) => column);

  GeneratedColumn<int> get stepIdx =>
      $composableBuilder(column: $table.stepIdx, builder: (column) => column);

  GeneratedColumn<double> get stability =>
      $composableBuilder(column: $table.stability, builder: (column) => column);

  GeneratedColumn<double> get difficulty => $composableBuilder(
    column: $table.difficulty,
    builder: (column) => column,
  );

  GeneratedColumn<String> get fsrsVersion => $composableBuilder(
    column: $table.fsrsVersion,
    builder: (column) => column,
  );

  GeneratedColumn<int> get due =>
      $composableBuilder(column: $table.due, builder: (column) => column);

  GeneratedColumn<int> get lastReview => $composableBuilder(
    column: $table.lastReview,
    builder: (column) => column,
  );

  GeneratedColumn<int> get reps =>
      $composableBuilder(column: $table.reps, builder: (column) => column);

  GeneratedColumn<int> get lapses =>
      $composableBuilder(column: $table.lapses, builder: (column) => column);

  GeneratedColumn<int> get suspended =>
      $composableBuilder(column: $table.suspended, builder: (column) => column);

  GeneratedColumn<int> get buriedUntil => $composableBuilder(
    column: $table.buriedUntil,
    builder: (column) => column,
  );

  GeneratedColumn<int> get leech =>
      $composableBuilder(column: $table.leech, builder: (column) => column);

  GeneratedColumn<int> get starred =>
      $composableBuilder(column: $table.starred, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<Uint8List> get embedding =>
      $composableBuilder(column: $table.embedding, builder: (column) => column);

  GeneratedColumn<String> get embeddingModelVersion => $composableBuilder(
    column: $table.embeddingModelVersion,
    builder: (column) => column,
  );

  $$NotesTableAnnotationComposer get noteId {
    final $$NotesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.noteId,
      referencedTable: $db.notes,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$NotesTableAnnotationComposer(
            $db: $db,
            $table: $db.notes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$DecksTableAnnotationComposer get deckId {
    final $$DecksTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.deckId,
      referencedTable: $db.decks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$DecksTableAnnotationComposer(
            $db: $db,
            $table: $db.decks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$CardsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $CardsTable,
          CardRow,
          $$CardsTableFilterComposer,
          $$CardsTableOrderingComposer,
          $$CardsTableAnnotationComposer,
          $$CardsTableCreateCompanionBuilder,
          $$CardsTableUpdateCompanionBuilder,
          (CardRow, $$CardsTableReferences),
          CardRow,
          PrefetchHooks Function({bool noteId, bool deckId})
        > {
  $$CardsTableTableManager(_$AppDatabase db, $CardsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CardsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CardsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$CardsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> noteId = const Value.absent(),
                Value<int> deckId = const Value.absent(),
                Value<int> ord = const Value.absent(),
                Value<int> state = const Value.absent(),
                Value<int> stepIdx = const Value.absent(),
                Value<double> stability = const Value.absent(),
                Value<double> difficulty = const Value.absent(),
                Value<String?> fsrsVersion = const Value.absent(),
                Value<int> due = const Value.absent(),
                Value<int?> lastReview = const Value.absent(),
                Value<int> reps = const Value.absent(),
                Value<int> lapses = const Value.absent(),
                Value<int> suspended = const Value.absent(),
                Value<int?> buriedUntil = const Value.absent(),
                Value<int> leech = const Value.absent(),
                Value<int> starred = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<Uint8List?> embedding = const Value.absent(),
                Value<String?> embeddingModelVersion = const Value.absent(),
              }) => CardsCompanion(
                id: id,
                noteId: noteId,
                deckId: deckId,
                ord: ord,
                state: state,
                stepIdx: stepIdx,
                stability: stability,
                difficulty: difficulty,
                fsrsVersion: fsrsVersion,
                due: due,
                lastReview: lastReview,
                reps: reps,
                lapses: lapses,
                suspended: suspended,
                buriedUntil: buriedUntil,
                leech: leech,
                starred: starred,
                deletedAt: deletedAt,
                embedding: embedding,
                embeddingModelVersion: embeddingModelVersion,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int noteId,
                required int deckId,
                required int ord,
                required int state,
                Value<int> stepIdx = const Value.absent(),
                Value<double> stability = const Value.absent(),
                Value<double> difficulty = const Value.absent(),
                Value<String?> fsrsVersion = const Value.absent(),
                required int due,
                Value<int?> lastReview = const Value.absent(),
                Value<int> reps = const Value.absent(),
                Value<int> lapses = const Value.absent(),
                Value<int> suspended = const Value.absent(),
                Value<int?> buriedUntil = const Value.absent(),
                Value<int> leech = const Value.absent(),
                Value<int> starred = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<Uint8List?> embedding = const Value.absent(),
                Value<String?> embeddingModelVersion = const Value.absent(),
              }) => CardsCompanion.insert(
                id: id,
                noteId: noteId,
                deckId: deckId,
                ord: ord,
                state: state,
                stepIdx: stepIdx,
                stability: stability,
                difficulty: difficulty,
                fsrsVersion: fsrsVersion,
                due: due,
                lastReview: lastReview,
                reps: reps,
                lapses: lapses,
                suspended: suspended,
                buriedUntil: buriedUntil,
                leech: leech,
                starred: starred,
                deletedAt: deletedAt,
                embedding: embedding,
                embeddingModelVersion: embeddingModelVersion,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$CardsTable, CardRow>(table),
                  $$CardsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({noteId = false, deckId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (noteId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.noteId,
                        referencedTable: $$CardsTableReferences._noteIdTable(
                          db,
                        ),
                        referencedColumn: $$CardsTableReferences
                            ._noteIdTable(db)
                            .id,
                      ) as T;
                    }
                    if (deckId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.deckId,
                        referencedTable: $$CardsTableReferences._deckIdTable(
                          db,
                        ),
                        referencedColumn: $$CardsTableReferences
                            ._deckIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$CardsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $CardsTable,
      CardRow,
      $$CardsTableFilterComposer,
      $$CardsTableOrderingComposer,
      $$CardsTableAnnotationComposer,
      $$CardsTableCreateCompanionBuilder,
      $$CardsTableUpdateCompanionBuilder,
      (CardRow, $$CardsTableReferences),
      CardRow,
      PrefetchHooks Function({bool noteId, bool deckId})
    >;
typedef $$ReviewLogsTableCreateCompanionBuilder = ReviewLogsCompanion Function({
  Value<int> id,
  Value<int?> cardId,
  required int grade,
  required int reviewedAt,
  required String reviewedLocalDate,
  required String fsrsVersion,
  required int stateBefore,
  required int stateAfter,
  required int elapsedMs,
  required double elapsedDays,
  Value<double?> scheduledDays,
  Value<int?> intervalBeforeMs,
  required double stabilityAfter,
  required double difficultyAfter,
});
typedef $$ReviewLogsTableUpdateCompanionBuilder = ReviewLogsCompanion Function({
  Value<int> id,
  Value<int?> cardId,
  Value<int> grade,
  Value<int> reviewedAt,
  Value<String> reviewedLocalDate,
  Value<String> fsrsVersion,
  Value<int> stateBefore,
  Value<int> stateAfter,
  Value<int> elapsedMs,
  Value<double> elapsedDays,
  Value<double?> scheduledDays,
  Value<int?> intervalBeforeMs,
  Value<double> stabilityAfter,
  Value<double> difficultyAfter,
});

class $$ReviewLogsTableFilterComposer
    extends Composer<_$AppDatabase, $ReviewLogsTable> {
  $$ReviewLogsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get cardId => $composableBuilder(
    column: $table.cardId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get grade => $composableBuilder(
    column: $table.grade,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get reviewedAt => $composableBuilder(
    column: $table.reviewedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get reviewedLocalDate => $composableBuilder(
    column: $table.reviewedLocalDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get fsrsVersion => $composableBuilder(
    column: $table.fsrsVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get stateBefore => $composableBuilder(
    column: $table.stateBefore,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get stateAfter => $composableBuilder(
    column: $table.stateAfter,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get elapsedMs => $composableBuilder(
    column: $table.elapsedMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get elapsedDays => $composableBuilder(
    column: $table.elapsedDays,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get scheduledDays => $composableBuilder(
    column: $table.scheduledDays,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get intervalBeforeMs => $composableBuilder(
    column: $table.intervalBeforeMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get stabilityAfter => $composableBuilder(
    column: $table.stabilityAfter,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get difficultyAfter => $composableBuilder(
    column: $table.difficultyAfter,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ReviewLogsTableOrderingComposer
    extends Composer<_$AppDatabase, $ReviewLogsTable> {
  $$ReviewLogsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get cardId => $composableBuilder(
    column: $table.cardId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get grade => $composableBuilder(
    column: $table.grade,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get reviewedAt => $composableBuilder(
    column: $table.reviewedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get reviewedLocalDate => $composableBuilder(
    column: $table.reviewedLocalDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get fsrsVersion => $composableBuilder(
    column: $table.fsrsVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get stateBefore => $composableBuilder(
    column: $table.stateBefore,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get stateAfter => $composableBuilder(
    column: $table.stateAfter,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get elapsedMs => $composableBuilder(
    column: $table.elapsedMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get elapsedDays => $composableBuilder(
    column: $table.elapsedDays,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get scheduledDays => $composableBuilder(
    column: $table.scheduledDays,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get intervalBeforeMs => $composableBuilder(
    column: $table.intervalBeforeMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get stabilityAfter => $composableBuilder(
    column: $table.stabilityAfter,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get difficultyAfter => $composableBuilder(
    column: $table.difficultyAfter,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ReviewLogsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ReviewLogsTable> {
  $$ReviewLogsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get cardId =>
      $composableBuilder(column: $table.cardId, builder: (column) => column);

  GeneratedColumn<int> get grade =>
      $composableBuilder(column: $table.grade, builder: (column) => column);

  GeneratedColumn<int> get reviewedAt => $composableBuilder(
    column: $table.reviewedAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get reviewedLocalDate => $composableBuilder(
    column: $table.reviewedLocalDate,
    builder: (column) => column,
  );

  GeneratedColumn<String> get fsrsVersion => $composableBuilder(
    column: $table.fsrsVersion,
    builder: (column) => column,
  );

  GeneratedColumn<int> get stateBefore => $composableBuilder(
    column: $table.stateBefore,
    builder: (column) => column,
  );

  GeneratedColumn<int> get stateAfter => $composableBuilder(
    column: $table.stateAfter,
    builder: (column) => column,
  );

  GeneratedColumn<int> get elapsedMs =>
      $composableBuilder(column: $table.elapsedMs, builder: (column) => column);

  GeneratedColumn<double> get elapsedDays => $composableBuilder(
    column: $table.elapsedDays,
    builder: (column) => column,
  );

  GeneratedColumn<double> get scheduledDays => $composableBuilder(
    column: $table.scheduledDays,
    builder: (column) => column,
  );

  GeneratedColumn<int> get intervalBeforeMs => $composableBuilder(
    column: $table.intervalBeforeMs,
    builder: (column) => column,
  );

  GeneratedColumn<double> get stabilityAfter => $composableBuilder(
    column: $table.stabilityAfter,
    builder: (column) => column,
  );

  GeneratedColumn<double> get difficultyAfter => $composableBuilder(
    column: $table.difficultyAfter,
    builder: (column) => column,
  );
}

class $$ReviewLogsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ReviewLogsTable,
          ReviewLogRow,
          $$ReviewLogsTableFilterComposer,
          $$ReviewLogsTableOrderingComposer,
          $$ReviewLogsTableAnnotationComposer,
          $$ReviewLogsTableCreateCompanionBuilder,
          $$ReviewLogsTableUpdateCompanionBuilder,
          (
            ReviewLogRow,
            BaseReferences<_$AppDatabase, $ReviewLogsTable, ReviewLogRow>,
          ),
          ReviewLogRow,
          PrefetchHooks Function()
        > {
  $$ReviewLogsTableTableManager(_$AppDatabase db, $ReviewLogsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ReviewLogsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ReviewLogsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ReviewLogsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int?> cardId = const Value.absent(),
                Value<int> grade = const Value.absent(),
                Value<int> reviewedAt = const Value.absent(),
                Value<String> reviewedLocalDate = const Value.absent(),
                Value<String> fsrsVersion = const Value.absent(),
                Value<int> stateBefore = const Value.absent(),
                Value<int> stateAfter = const Value.absent(),
                Value<int> elapsedMs = const Value.absent(),
                Value<double> elapsedDays = const Value.absent(),
                Value<double?> scheduledDays = const Value.absent(),
                Value<int?> intervalBeforeMs = const Value.absent(),
                Value<double> stabilityAfter = const Value.absent(),
                Value<double> difficultyAfter = const Value.absent(),
              }) => ReviewLogsCompanion(
                id: id,
                cardId: cardId,
                grade: grade,
                reviewedAt: reviewedAt,
                reviewedLocalDate: reviewedLocalDate,
                fsrsVersion: fsrsVersion,
                stateBefore: stateBefore,
                stateAfter: stateAfter,
                elapsedMs: elapsedMs,
                elapsedDays: elapsedDays,
                scheduledDays: scheduledDays,
                intervalBeforeMs: intervalBeforeMs,
                stabilityAfter: stabilityAfter,
                difficultyAfter: difficultyAfter,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int?> cardId = const Value.absent(),
                required int grade,
                required int reviewedAt,
                required String reviewedLocalDate,
                required String fsrsVersion,
                required int stateBefore,
                required int stateAfter,
                required int elapsedMs,
                required double elapsedDays,
                Value<double?> scheduledDays = const Value.absent(),
                Value<int?> intervalBeforeMs = const Value.absent(),
                required double stabilityAfter,
                required double difficultyAfter,
              }) => ReviewLogsCompanion.insert(
                id: id,
                cardId: cardId,
                grade: grade,
                reviewedAt: reviewedAt,
                reviewedLocalDate: reviewedLocalDate,
                fsrsVersion: fsrsVersion,
                stateBefore: stateBefore,
                stateAfter: stateAfter,
                elapsedMs: elapsedMs,
                elapsedDays: elapsedDays,
                scheduledDays: scheduledDays,
                intervalBeforeMs: intervalBeforeMs,
                stabilityAfter: stabilityAfter,
                difficultyAfter: difficultyAfter,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ReviewLogsTable, ReviewLogRow>(table),
                  BaseReferences<_$AppDatabase, $ReviewLogsTable, ReviewLogRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ReviewLogsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ReviewLogsTable,
      ReviewLogRow,
      $$ReviewLogsTableFilterComposer,
      $$ReviewLogsTableOrderingComposer,
      $$ReviewLogsTableAnnotationComposer,
      $$ReviewLogsTableCreateCompanionBuilder,
      $$ReviewLogsTableUpdateCompanionBuilder,
      (
        ReviewLogRow,
        BaseReferences<_$AppDatabase, $ReviewLogsTable, ReviewLogRow>,
      ),
      ReviewLogRow,
      PrefetchHooks Function()
    >;
typedef $$DailyCountersTableCreateCompanionBuilder =
    DailyCountersCompanion Function({
      required String dateLocal,
      required int deckId,
      Value<int> newCount,
      Value<int> reviewCount,
      Value<int> reservedReview,
      Value<int> reservedNew,
      Value<int> rowid,
    });
typedef $$DailyCountersTableUpdateCompanionBuilder =
    DailyCountersCompanion Function({
      Value<String> dateLocal,
      Value<int> deckId,
      Value<int> newCount,
      Value<int> reviewCount,
      Value<int> reservedReview,
      Value<int> reservedNew,
      Value<int> rowid,
    });

final class $$DailyCountersTableReferences
    extends
        BaseReferences<_$AppDatabase, $DailyCountersTable, DailyCounterRow> {
  $$DailyCountersTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $DecksTable _deckIdTable(_$AppDatabase db) =>
      db.decks.createAlias('daily_counters__deck_id__decks__id');

  $$DecksTableProcessedTableManager get deckId {
    final $_column = $_itemColumn<int>('deck_id')!;

    final manager = $$DecksTableTableManager(
      $_db,
      $_db.decks,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_deckIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$DailyCountersTableFilterComposer
    extends Composer<_$AppDatabase, $DailyCountersTable> {
  $$DailyCountersTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get dateLocal => $composableBuilder(
    column: $table.dateLocal,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get newCount => $composableBuilder(
    column: $table.newCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get reviewCount => $composableBuilder(
    column: $table.reviewCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get reservedReview => $composableBuilder(
    column: $table.reservedReview,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get reservedNew => $composableBuilder(
    column: $table.reservedNew,
    builder: (column) => ColumnFilters(column),
  );

  $$DecksTableFilterComposer get deckId {
    final $$DecksTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.deckId,
      referencedTable: $db.decks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$DecksTableFilterComposer(
            $db: $db,
            $table: $db.decks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$DailyCountersTableOrderingComposer
    extends Composer<_$AppDatabase, $DailyCountersTable> {
  $$DailyCountersTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get dateLocal => $composableBuilder(
    column: $table.dateLocal,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get newCount => $composableBuilder(
    column: $table.newCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get reviewCount => $composableBuilder(
    column: $table.reviewCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get reservedReview => $composableBuilder(
    column: $table.reservedReview,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get reservedNew => $composableBuilder(
    column: $table.reservedNew,
    builder: (column) => ColumnOrderings(column),
  );

  $$DecksTableOrderingComposer get deckId {
    final $$DecksTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.deckId,
      referencedTable: $db.decks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$DecksTableOrderingComposer(
            $db: $db,
            $table: $db.decks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$DailyCountersTableAnnotationComposer
    extends Composer<_$AppDatabase, $DailyCountersTable> {
  $$DailyCountersTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get dateLocal =>
      $composableBuilder(column: $table.dateLocal, builder: (column) => column);

  GeneratedColumn<int> get newCount =>
      $composableBuilder(column: $table.newCount, builder: (column) => column);

  GeneratedColumn<int> get reviewCount => $composableBuilder(
    column: $table.reviewCount,
    builder: (column) => column,
  );

  GeneratedColumn<int> get reservedReview => $composableBuilder(
    column: $table.reservedReview,
    builder: (column) => column,
  );

  GeneratedColumn<int> get reservedNew => $composableBuilder(
    column: $table.reservedNew,
    builder: (column) => column,
  );

  $$DecksTableAnnotationComposer get deckId {
    final $$DecksTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.deckId,
      referencedTable: $db.decks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$DecksTableAnnotationComposer(
            $db: $db,
            $table: $db.decks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$DailyCountersTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $DailyCountersTable,
          DailyCounterRow,
          $$DailyCountersTableFilterComposer,
          $$DailyCountersTableOrderingComposer,
          $$DailyCountersTableAnnotationComposer,
          $$DailyCountersTableCreateCompanionBuilder,
          $$DailyCountersTableUpdateCompanionBuilder,
          (DailyCounterRow, $$DailyCountersTableReferences),
          DailyCounterRow,
          PrefetchHooks Function({bool deckId})
        > {
  $$DailyCountersTableTableManager(_$AppDatabase db, $DailyCountersTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$DailyCountersTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$DailyCountersTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$DailyCountersTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> dateLocal = const Value.absent(),
                Value<int> deckId = const Value.absent(),
                Value<int> newCount = const Value.absent(),
                Value<int> reviewCount = const Value.absent(),
                Value<int> reservedReview = const Value.absent(),
                Value<int> reservedNew = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => DailyCountersCompanion(
                dateLocal: dateLocal,
                deckId: deckId,
                newCount: newCount,
                reviewCount: reviewCount,
                reservedReview: reservedReview,
                reservedNew: reservedNew,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String dateLocal,
                required int deckId,
                Value<int> newCount = const Value.absent(),
                Value<int> reviewCount = const Value.absent(),
                Value<int> reservedReview = const Value.absent(),
                Value<int> reservedNew = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => DailyCountersCompanion.insert(
                dateLocal: dateLocal,
                deckId: deckId,
                newCount: newCount,
                reviewCount: reviewCount,
                reservedReview: reservedReview,
                reservedNew: reservedNew,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$DailyCountersTable, DailyCounterRow>(table),
                  $$DailyCountersTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({deckId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (deckId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.deckId,
                        referencedTable: $$DailyCountersTableReferences
                            ._deckIdTable(db),
                        referencedColumn: $$DailyCountersTableReferences
                            ._deckIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$DailyCountersTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $DailyCountersTable,
      DailyCounterRow,
      $$DailyCountersTableFilterComposer,
      $$DailyCountersTableOrderingComposer,
      $$DailyCountersTableAnnotationComposer,
      $$DailyCountersTableCreateCompanionBuilder,
      $$DailyCountersTableUpdateCompanionBuilder,
      (DailyCounterRow, $$DailyCountersTableReferences),
      DailyCounterRow,
      PrefetchHooks Function({bool deckId})
    >;
typedef $$ReviewSessionsTableCreateCompanionBuilder =
    ReviewSessionsCompanion Function({
      required String id,
      Value<int?> deckId,
      Value<String?> reservedByDeck,
      required String dateLocal,
      required int startedAt,
      required int expiresAt,
      required int status,
      required int reservedReview,
      required int reservedNew,
      Value<int?> finishedAt,
      Value<String?> cardIdsJson,
      Value<String?> mixQueueJson,
      Value<int> rowid,
    });
typedef $$ReviewSessionsTableUpdateCompanionBuilder =
    ReviewSessionsCompanion Function({
      Value<String> id,
      Value<int?> deckId,
      Value<String?> reservedByDeck,
      Value<String> dateLocal,
      Value<int> startedAt,
      Value<int> expiresAt,
      Value<int> status,
      Value<int> reservedReview,
      Value<int> reservedNew,
      Value<int?> finishedAt,
      Value<String?> cardIdsJson,
      Value<String?> mixQueueJson,
      Value<int> rowid,
    });

final class $$ReviewSessionsTableReferences
    extends
        BaseReferences<_$AppDatabase, $ReviewSessionsTable, ReviewSessionRow> {
  $$ReviewSessionsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $DecksTable _deckIdTable(_$AppDatabase db) =>
      db.decks.createAlias('review_sessions__deck_id__decks__id');

  $$DecksTableProcessedTableManager? get deckId {
    final $_column = $_itemColumn<int>('deck_id');
    if ($_column == null) return null;
    final manager = $$DecksTableTableManager(
      $_db,
      $_db.decks,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_deckIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$ReviewSessionsTableFilterComposer
    extends Composer<_$AppDatabase, $ReviewSessionsTable> {
  $$ReviewSessionsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get reservedByDeck => $composableBuilder(
    column: $table.reservedByDeck,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get dateLocal => $composableBuilder(
    column: $table.dateLocal,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get startedAt => $composableBuilder(
    column: $table.startedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get expiresAt => $composableBuilder(
    column: $table.expiresAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get reservedReview => $composableBuilder(
    column: $table.reservedReview,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get reservedNew => $composableBuilder(
    column: $table.reservedNew,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get finishedAt => $composableBuilder(
    column: $table.finishedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get cardIdsJson => $composableBuilder(
    column: $table.cardIdsJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get mixQueueJson => $composableBuilder(
    column: $table.mixQueueJson,
    builder: (column) => ColumnFilters(column),
  );

  $$DecksTableFilterComposer get deckId {
    final $$DecksTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.deckId,
      referencedTable: $db.decks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$DecksTableFilterComposer(
            $db: $db,
            $table: $db.decks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ReviewSessionsTableOrderingComposer
    extends Composer<_$AppDatabase, $ReviewSessionsTable> {
  $$ReviewSessionsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get reservedByDeck => $composableBuilder(
    column: $table.reservedByDeck,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get dateLocal => $composableBuilder(
    column: $table.dateLocal,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get startedAt => $composableBuilder(
    column: $table.startedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get expiresAt => $composableBuilder(
    column: $table.expiresAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get reservedReview => $composableBuilder(
    column: $table.reservedReview,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get reservedNew => $composableBuilder(
    column: $table.reservedNew,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get finishedAt => $composableBuilder(
    column: $table.finishedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get cardIdsJson => $composableBuilder(
    column: $table.cardIdsJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mixQueueJson => $composableBuilder(
    column: $table.mixQueueJson,
    builder: (column) => ColumnOrderings(column),
  );

  $$DecksTableOrderingComposer get deckId {
    final $$DecksTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.deckId,
      referencedTable: $db.decks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$DecksTableOrderingComposer(
            $db: $db,
            $table: $db.decks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ReviewSessionsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ReviewSessionsTable> {
  $$ReviewSessionsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get reservedByDeck => $composableBuilder(
    column: $table.reservedByDeck,
    builder: (column) => column,
  );

  GeneratedColumn<String> get dateLocal =>
      $composableBuilder(column: $table.dateLocal, builder: (column) => column);

  GeneratedColumn<int> get startedAt =>
      $composableBuilder(column: $table.startedAt, builder: (column) => column);

  GeneratedColumn<int> get expiresAt =>
      $composableBuilder(column: $table.expiresAt, builder: (column) => column);

  GeneratedColumn<int> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<int> get reservedReview => $composableBuilder(
    column: $table.reservedReview,
    builder: (column) => column,
  );

  GeneratedColumn<int> get reservedNew => $composableBuilder(
    column: $table.reservedNew,
    builder: (column) => column,
  );

  GeneratedColumn<int> get finishedAt => $composableBuilder(
    column: $table.finishedAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get cardIdsJson => $composableBuilder(
    column: $table.cardIdsJson,
    builder: (column) => column,
  );

  GeneratedColumn<String> get mixQueueJson => $composableBuilder(
    column: $table.mixQueueJson,
    builder: (column) => column,
  );

  $$DecksTableAnnotationComposer get deckId {
    final $$DecksTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.deckId,
      referencedTable: $db.decks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$DecksTableAnnotationComposer(
            $db: $db,
            $table: $db.decks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ReviewSessionsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ReviewSessionsTable,
          ReviewSessionRow,
          $$ReviewSessionsTableFilterComposer,
          $$ReviewSessionsTableOrderingComposer,
          $$ReviewSessionsTableAnnotationComposer,
          $$ReviewSessionsTableCreateCompanionBuilder,
          $$ReviewSessionsTableUpdateCompanionBuilder,
          (ReviewSessionRow, $$ReviewSessionsTableReferences),
          ReviewSessionRow,
          PrefetchHooks Function({bool deckId})
        > {
  $$ReviewSessionsTableTableManager(
    _$AppDatabase db,
    $ReviewSessionsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ReviewSessionsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ReviewSessionsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ReviewSessionsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<int?> deckId = const Value.absent(),
                Value<String?> reservedByDeck = const Value.absent(),
                Value<String> dateLocal = const Value.absent(),
                Value<int> startedAt = const Value.absent(),
                Value<int> expiresAt = const Value.absent(),
                Value<int> status = const Value.absent(),
                Value<int> reservedReview = const Value.absent(),
                Value<int> reservedNew = const Value.absent(),
                Value<int?> finishedAt = const Value.absent(),
                Value<String?> cardIdsJson = const Value.absent(),
                Value<String?> mixQueueJson = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ReviewSessionsCompanion(
                id: id,
                deckId: deckId,
                reservedByDeck: reservedByDeck,
                dateLocal: dateLocal,
                startedAt: startedAt,
                expiresAt: expiresAt,
                status: status,
                reservedReview: reservedReview,
                reservedNew: reservedNew,
                finishedAt: finishedAt,
                cardIdsJson: cardIdsJson,
                mixQueueJson: mixQueueJson,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                Value<int?> deckId = const Value.absent(),
                Value<String?> reservedByDeck = const Value.absent(),
                required String dateLocal,
                required int startedAt,
                required int expiresAt,
                required int status,
                required int reservedReview,
                required int reservedNew,
                Value<int?> finishedAt = const Value.absent(),
                Value<String?> cardIdsJson = const Value.absent(),
                Value<String?> mixQueueJson = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ReviewSessionsCompanion.insert(
                id: id,
                deckId: deckId,
                reservedByDeck: reservedByDeck,
                dateLocal: dateLocal,
                startedAt: startedAt,
                expiresAt: expiresAt,
                status: status,
                reservedReview: reservedReview,
                reservedNew: reservedNew,
                finishedAt: finishedAt,
                cardIdsJson: cardIdsJson,
                mixQueueJson: mixQueueJson,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ReviewSessionsTable, ReviewSessionRow>(table),
                  $$ReviewSessionsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({deckId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (deckId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.deckId,
                        referencedTable: $$ReviewSessionsTableReferences
                            ._deckIdTable(db),
                        referencedColumn: $$ReviewSessionsTableReferences
                            ._deckIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$ReviewSessionsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ReviewSessionsTable,
      ReviewSessionRow,
      $$ReviewSessionsTableFilterComposer,
      $$ReviewSessionsTableOrderingComposer,
      $$ReviewSessionsTableAnnotationComposer,
      $$ReviewSessionsTableCreateCompanionBuilder,
      $$ReviewSessionsTableUpdateCompanionBuilder,
      (ReviewSessionRow, $$ReviewSessionsTableReferences),
      ReviewSessionRow,
      PrefetchHooks Function({bool deckId})
    >;
typedef $$AppSettingsTableCreateCompanionBuilder =
    AppSettingsCompanion Function({
      required String key,
      required String value,
      Value<int> rowid,
    });
typedef $$AppSettingsTableUpdateCompanionBuilder =
    AppSettingsCompanion Function({
      Value<String> key,
      Value<String> value,
      Value<int> rowid,
    });

class $$AppSettingsTableFilterComposer
    extends Composer<_$AppDatabase, $AppSettingsTable> {
  $$AppSettingsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnFilters(column),
  );
}

class $$AppSettingsTableOrderingComposer
    extends Composer<_$AppDatabase, $AppSettingsTable> {
  $$AppSettingsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AppSettingsTableAnnotationComposer
    extends Composer<_$AppDatabase, $AppSettingsTable> {
  $$AppSettingsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => column);
}

class $$AppSettingsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AppSettingsTable,
          AppSettingRow,
          $$AppSettingsTableFilterComposer,
          $$AppSettingsTableOrderingComposer,
          $$AppSettingsTableAnnotationComposer,
          $$AppSettingsTableCreateCompanionBuilder,
          $$AppSettingsTableUpdateCompanionBuilder,
          (
            AppSettingRow,
            BaseReferences<_$AppDatabase, $AppSettingsTable, AppSettingRow>,
          ),
          AppSettingRow,
          PrefetchHooks Function()
        > {
  $$AppSettingsTableTableManager(_$AppDatabase db, $AppSettingsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AppSettingsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AppSettingsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AppSettingsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> key = const Value.absent(),
            Value<String> value = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) => AppSettingsCompanion(key: key, value: value, rowid: rowid),
          createCompanionCallback:
              ({
                required String key,
                required String value,
                Value<int> rowid = const Value.absent(),
              }) => AppSettingsCompanion.insert(
                key: key,
                value: value,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AppSettingsTable, AppSettingRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $AppSettingsTable,
                    AppSettingRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AppSettingsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AppSettingsTable,
      AppSettingRow,
      $$AppSettingsTableFilterComposer,
      $$AppSettingsTableOrderingComposer,
      $$AppSettingsTableAnnotationComposer,
      $$AppSettingsTableCreateCompanionBuilder,
      $$AppSettingsTableUpdateCompanionBuilder,
      (
        AppSettingRow,
        BaseReferences<_$AppDatabase, $AppSettingsTable, AppSettingRow>,
      ),
      AppSettingRow,
      PrefetchHooks Function()
    >;
typedef $$AiSessionsTableCreateCompanionBuilder = AiSessionsCompanion Function({
  Value<int> id,
  Value<String> title,
  Value<String> kind,
  Value<String> prompt,
  Value<String> model,
  required int createdAt,
  required int updatedAt,
  Value<int?> deletedAt,
});
typedef $$AiSessionsTableUpdateCompanionBuilder = AiSessionsCompanion Function({
  Value<int> id,
  Value<String> title,
  Value<String> kind,
  Value<String> prompt,
  Value<String> model,
  Value<int> createdAt,
  Value<int> updatedAt,
  Value<int?> deletedAt,
});

final class $$AiSessionsTableReferences
    extends BaseReferences<_$AppDatabase, $AiSessionsTable, AiSessionRow> {
  $$AiSessionsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$AiMessagesTable, List<AiMessageRow>>
  _aiMessagesRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.aiMessages,
    aliasName: 'ai_sessions__id__ai_messages__session_id',
  );

  $$AiMessagesTableProcessedTableManager get aiMessagesRefs {
    final manager = $$AiMessagesTableTableManager(
      $_db,
      $_db.aiMessages,
    ).filter((f) => f.sessionId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_aiMessagesRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$AiSessionsTableFilterComposer
    extends Composer<_$AppDatabase, $AiSessionsTable> {
  $$AiSessionsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get prompt => $composableBuilder(
    column: $table.prompt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get model => $composableBuilder(
    column: $table.model,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> aiMessagesRefs(
    Expression<bool> Function($$AiMessagesTableFilterComposer f) f,
  ) {
    final $$AiMessagesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.aiMessages,
      getReferencedColumn: (t) => t.sessionId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AiMessagesTableFilterComposer(
            $db: $db,
            $table: $db.aiMessages,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$AiSessionsTableOrderingComposer
    extends Composer<_$AppDatabase, $AiSessionsTable> {
  $$AiSessionsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get prompt => $composableBuilder(
    column: $table.prompt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get model => $composableBuilder(
    column: $table.model,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AiSessionsTableAnnotationComposer
    extends Composer<_$AppDatabase, $AiSessionsTable> {
  $$AiSessionsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<String> get prompt =>
      $composableBuilder(column: $table.prompt, builder: (column) => column);

  GeneratedColumn<String> get model =>
      $composableBuilder(column: $table.model, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  Expression<T> aiMessagesRefs<T extends Object>(
    Expression<T> Function($$AiMessagesTableAnnotationComposer a) f,
  ) {
    final $$AiMessagesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.aiMessages,
      getReferencedColumn: (t) => t.sessionId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AiMessagesTableAnnotationComposer(
            $db: $db,
            $table: $db.aiMessages,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$AiSessionsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AiSessionsTable,
          AiSessionRow,
          $$AiSessionsTableFilterComposer,
          $$AiSessionsTableOrderingComposer,
          $$AiSessionsTableAnnotationComposer,
          $$AiSessionsTableCreateCompanionBuilder,
          $$AiSessionsTableUpdateCompanionBuilder,
          (AiSessionRow, $$AiSessionsTableReferences),
          AiSessionRow,
          PrefetchHooks Function({bool aiMessagesRefs})
        > {
  $$AiSessionsTableTableManager(_$AppDatabase db, $AiSessionsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AiSessionsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AiSessionsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AiSessionsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<String> prompt = const Value.absent(),
                Value<String> model = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
              }) => AiSessionsCompanion(
                id: id,
                title: title,
                kind: kind,
                prompt: prompt,
                model: model,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<String> prompt = const Value.absent(),
                Value<String> model = const Value.absent(),
                required int createdAt,
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
              }) => AiSessionsCompanion.insert(
                id: id,
                title: title,
                kind: kind,
                prompt: prompt,
                model: model,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AiSessionsTable, AiSessionRow>(table),
                  $$AiSessionsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({aiMessagesRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [if (aiMessagesRefs) db.aiMessages],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (aiMessagesRefs)
                    await $_getPrefetchedDataByColumns<
                      AiSessionRow,
                      $AiSessionsTable,
                      AiMessageRow,
                      $AiMessagesTable
                    >(
                      currentTable: table,
                      referencedTable: $$AiSessionsTableReferences
                          ._aiMessagesRefsTable(db),
                      managerFromTypedResult: (p0) =>
                          $$AiSessionsTableReferences(
                            db,
                            table,
                            p0,
                          ).aiMessagesRefs,
                      currentColumn: 'id',
                      referencedColumn: 'session_id',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$AiSessionsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AiSessionsTable,
      AiSessionRow,
      $$AiSessionsTableFilterComposer,
      $$AiSessionsTableOrderingComposer,
      $$AiSessionsTableAnnotationComposer,
      $$AiSessionsTableCreateCompanionBuilder,
      $$AiSessionsTableUpdateCompanionBuilder,
      (AiSessionRow, $$AiSessionsTableReferences),
      AiSessionRow,
      PrefetchHooks Function({bool aiMessagesRefs})
    >;
typedef $$AiMessagesTableCreateCompanionBuilder = AiMessagesCompanion Function({
  Value<int> id,
  required int sessionId,
  required String role,
  required String content,
  Value<String> citedCardIds,
  Value<int> trimmed,
  required int createdAt,
});
typedef $$AiMessagesTableUpdateCompanionBuilder = AiMessagesCompanion Function({
  Value<int> id,
  Value<int> sessionId,
  Value<String> role,
  Value<String> content,
  Value<String> citedCardIds,
  Value<int> trimmed,
  Value<int> createdAt,
});

final class $$AiMessagesTableReferences
    extends BaseReferences<_$AppDatabase, $AiMessagesTable, AiMessageRow> {
  $$AiMessagesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $AiSessionsTable _sessionIdTable(_$AppDatabase db) =>
      db.aiSessions.createAlias('ai_messages__session_id__ai_sessions__id');

  $$AiSessionsTableProcessedTableManager get sessionId {
    final $_column = $_itemColumn<int>('session_id')!;

    final manager = $$AiSessionsTableTableManager(
      $_db,
      $_db.aiSessions,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_sessionIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$AiMessagesTableFilterComposer
    extends Composer<_$AppDatabase, $AiMessagesTable> {
  $$AiMessagesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get role => $composableBuilder(
    column: $table.role,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get content => $composableBuilder(
    column: $table.content,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get citedCardIds => $composableBuilder(
    column: $table.citedCardIds,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get trimmed => $composableBuilder(
    column: $table.trimmed,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  $$AiSessionsTableFilterComposer get sessionId {
    final $$AiSessionsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.sessionId,
      referencedTable: $db.aiSessions,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AiSessionsTableFilterComposer(
            $db: $db,
            $table: $db.aiSessions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$AiMessagesTableOrderingComposer
    extends Composer<_$AppDatabase, $AiMessagesTable> {
  $$AiMessagesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get role => $composableBuilder(
    column: $table.role,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get content => $composableBuilder(
    column: $table.content,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get citedCardIds => $composableBuilder(
    column: $table.citedCardIds,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get trimmed => $composableBuilder(
    column: $table.trimmed,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  $$AiSessionsTableOrderingComposer get sessionId {
    final $$AiSessionsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.sessionId,
      referencedTable: $db.aiSessions,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AiSessionsTableOrderingComposer(
            $db: $db,
            $table: $db.aiSessions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$AiMessagesTableAnnotationComposer
    extends Composer<_$AppDatabase, $AiMessagesTable> {
  $$AiMessagesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get role =>
      $composableBuilder(column: $table.role, builder: (column) => column);

  GeneratedColumn<String> get content =>
      $composableBuilder(column: $table.content, builder: (column) => column);

  GeneratedColumn<String> get citedCardIds => $composableBuilder(
    column: $table.citedCardIds,
    builder: (column) => column,
  );

  GeneratedColumn<int> get trimmed =>
      $composableBuilder(column: $table.trimmed, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  $$AiSessionsTableAnnotationComposer get sessionId {
    final $$AiSessionsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.sessionId,
      referencedTable: $db.aiSessions,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AiSessionsTableAnnotationComposer(
            $db: $db,
            $table: $db.aiSessions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$AiMessagesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AiMessagesTable,
          AiMessageRow,
          $$AiMessagesTableFilterComposer,
          $$AiMessagesTableOrderingComposer,
          $$AiMessagesTableAnnotationComposer,
          $$AiMessagesTableCreateCompanionBuilder,
          $$AiMessagesTableUpdateCompanionBuilder,
          (AiMessageRow, $$AiMessagesTableReferences),
          AiMessageRow,
          PrefetchHooks Function({bool sessionId})
        > {
  $$AiMessagesTableTableManager(_$AppDatabase db, $AiMessagesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AiMessagesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AiMessagesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AiMessagesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> sessionId = const Value.absent(),
                Value<String> role = const Value.absent(),
                Value<String> content = const Value.absent(),
                Value<String> citedCardIds = const Value.absent(),
                Value<int> trimmed = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
              }) => AiMessagesCompanion(
                id: id,
                sessionId: sessionId,
                role: role,
                content: content,
                citedCardIds: citedCardIds,
                trimmed: trimmed,
                createdAt: createdAt,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int sessionId,
                required String role,
                required String content,
                Value<String> citedCardIds = const Value.absent(),
                Value<int> trimmed = const Value.absent(),
                required int createdAt,
              }) => AiMessagesCompanion.insert(
                id: id,
                sessionId: sessionId,
                role: role,
                content: content,
                citedCardIds: citedCardIds,
                trimmed: trimmed,
                createdAt: createdAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AiMessagesTable, AiMessageRow>(table),
                  $$AiMessagesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({sessionId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (sessionId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.sessionId,
                        referencedTable: $$AiMessagesTableReferences
                            ._sessionIdTable(db),
                        referencedColumn: $$AiMessagesTableReferences
                            ._sessionIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$AiMessagesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AiMessagesTable,
      AiMessageRow,
      $$AiMessagesTableFilterComposer,
      $$AiMessagesTableOrderingComposer,
      $$AiMessagesTableAnnotationComposer,
      $$AiMessagesTableCreateCompanionBuilder,
      $$AiMessagesTableUpdateCompanionBuilder,
      (AiMessageRow, $$AiMessagesTableReferences),
      AiMessageRow,
      PrefetchHooks Function({bool sessionId})
    >;
typedef $$AiMemoriesTableCreateCompanionBuilder = AiMemoriesCompanion Function({
  Value<int> id,
  required String scope,
  Value<int?> sessionId,
  required String title,
  required String content,
  Value<int> enabled,
  required int createdAt,
  required int updatedAt,
});
typedef $$AiMemoriesTableUpdateCompanionBuilder = AiMemoriesCompanion Function({
  Value<int> id,
  Value<String> scope,
  Value<int?> sessionId,
  Value<String> title,
  Value<String> content,
  Value<int> enabled,
  Value<int> createdAt,
  Value<int> updatedAt,
});

class $$AiMemoriesTableFilterComposer
    extends Composer<_$AppDatabase, $AiMemoriesTable> {
  $$AiMemoriesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get scope => $composableBuilder(
    column: $table.scope,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sessionId => $composableBuilder(
    column: $table.sessionId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get content => $composableBuilder(
    column: $table.content,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get enabled => $composableBuilder(
    column: $table.enabled,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$AiMemoriesTableOrderingComposer
    extends Composer<_$AppDatabase, $AiMemoriesTable> {
  $$AiMemoriesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get scope => $composableBuilder(
    column: $table.scope,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sessionId => $composableBuilder(
    column: $table.sessionId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get content => $composableBuilder(
    column: $table.content,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get enabled => $composableBuilder(
    column: $table.enabled,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AiMemoriesTableAnnotationComposer
    extends Composer<_$AppDatabase, $AiMemoriesTable> {
  $$AiMemoriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get scope =>
      $composableBuilder(column: $table.scope, builder: (column) => column);

  GeneratedColumn<int> get sessionId =>
      $composableBuilder(column: $table.sessionId, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get content =>
      $composableBuilder(column: $table.content, builder: (column) => column);

  GeneratedColumn<int> get enabled =>
      $composableBuilder(column: $table.enabled, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$AiMemoriesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AiMemoriesTable,
          AiMemoryRow,
          $$AiMemoriesTableFilterComposer,
          $$AiMemoriesTableOrderingComposer,
          $$AiMemoriesTableAnnotationComposer,
          $$AiMemoriesTableCreateCompanionBuilder,
          $$AiMemoriesTableUpdateCompanionBuilder,
          (
            AiMemoryRow,
            BaseReferences<_$AppDatabase, $AiMemoriesTable, AiMemoryRow>,
          ),
          AiMemoryRow,
          PrefetchHooks Function()
        > {
  $$AiMemoriesTableTableManager(_$AppDatabase db, $AiMemoriesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AiMemoriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AiMemoriesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AiMemoriesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> scope = const Value.absent(),
                Value<int?> sessionId = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> content = const Value.absent(),
                Value<int> enabled = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
              }) => AiMemoriesCompanion(
                id: id,
                scope: scope,
                sessionId: sessionId,
                title: title,
                content: content,
                enabled: enabled,
                createdAt: createdAt,
                updatedAt: updatedAt,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String scope,
                Value<int?> sessionId = const Value.absent(),
                required String title,
                required String content,
                Value<int> enabled = const Value.absent(),
                required int createdAt,
                required int updatedAt,
              }) => AiMemoriesCompanion.insert(
                id: id,
                scope: scope,
                sessionId: sessionId,
                title: title,
                content: content,
                enabled: enabled,
                createdAt: createdAt,
                updatedAt: updatedAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AiMemoriesTable, AiMemoryRow>(table),
                  BaseReferences<_$AppDatabase, $AiMemoriesTable, AiMemoryRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AiMemoriesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AiMemoriesTable,
      AiMemoryRow,
      $$AiMemoriesTableFilterComposer,
      $$AiMemoriesTableOrderingComposer,
      $$AiMemoriesTableAnnotationComposer,
      $$AiMemoriesTableCreateCompanionBuilder,
      $$AiMemoriesTableUpdateCompanionBuilder,
      (
        AiMemoryRow,
        BaseReferences<_$AppDatabase, $AiMemoriesTable, AiMemoryRow>,
      ),
      AiMemoryRow,
      PrefetchHooks Function()
    >;
typedef $$AiDraftsTableCreateCompanionBuilder = AiDraftsCompanion Function({
  Value<int> id,
  required String front,
  required String back,
  Value<String> tagsJson,
  Value<String> modelType,
  Value<String> fieldsJson,
  Value<int?> sessionId,
  Value<int?> messageId,
  Value<int?> deckId,
  Value<int?> importedCardId,
  required int createdAt,
});
typedef $$AiDraftsTableUpdateCompanionBuilder = AiDraftsCompanion Function({
  Value<int> id,
  Value<String> front,
  Value<String> back,
  Value<String> tagsJson,
  Value<String> modelType,
  Value<String> fieldsJson,
  Value<int?> sessionId,
  Value<int?> messageId,
  Value<int?> deckId,
  Value<int?> importedCardId,
  Value<int> createdAt,
});

class $$AiDraftsTableFilterComposer
    extends Composer<_$AppDatabase, $AiDraftsTable> {
  $$AiDraftsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get front => $composableBuilder(
    column: $table.front,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get back => $composableBuilder(
    column: $table.back,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get tagsJson => $composableBuilder(
    column: $table.tagsJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get modelType => $composableBuilder(
    column: $table.modelType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get fieldsJson => $composableBuilder(
    column: $table.fieldsJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sessionId => $composableBuilder(
    column: $table.sessionId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get messageId => $composableBuilder(
    column: $table.messageId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deckId => $composableBuilder(
    column: $table.deckId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get importedCardId => $composableBuilder(
    column: $table.importedCardId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$AiDraftsTableOrderingComposer
    extends Composer<_$AppDatabase, $AiDraftsTable> {
  $$AiDraftsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get front => $composableBuilder(
    column: $table.front,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get back => $composableBuilder(
    column: $table.back,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get tagsJson => $composableBuilder(
    column: $table.tagsJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get modelType => $composableBuilder(
    column: $table.modelType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get fieldsJson => $composableBuilder(
    column: $table.fieldsJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sessionId => $composableBuilder(
    column: $table.sessionId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get messageId => $composableBuilder(
    column: $table.messageId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deckId => $composableBuilder(
    column: $table.deckId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get importedCardId => $composableBuilder(
    column: $table.importedCardId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AiDraftsTableAnnotationComposer
    extends Composer<_$AppDatabase, $AiDraftsTable> {
  $$AiDraftsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get front =>
      $composableBuilder(column: $table.front, builder: (column) => column);

  GeneratedColumn<String> get back =>
      $composableBuilder(column: $table.back, builder: (column) => column);

  GeneratedColumn<String> get tagsJson =>
      $composableBuilder(column: $table.tagsJson, builder: (column) => column);

  GeneratedColumn<String> get modelType =>
      $composableBuilder(column: $table.modelType, builder: (column) => column);

  GeneratedColumn<String> get fieldsJson => $composableBuilder(
    column: $table.fieldsJson,
    builder: (column) => column,
  );

  GeneratedColumn<int> get sessionId =>
      $composableBuilder(column: $table.sessionId, builder: (column) => column);

  GeneratedColumn<int> get messageId =>
      $composableBuilder(column: $table.messageId, builder: (column) => column);

  GeneratedColumn<int> get deckId =>
      $composableBuilder(column: $table.deckId, builder: (column) => column);

  GeneratedColumn<int> get importedCardId => $composableBuilder(
    column: $table.importedCardId,
    builder: (column) => column,
  );

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);
}

class $$AiDraftsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AiDraftsTable,
          AiDraftRow,
          $$AiDraftsTableFilterComposer,
          $$AiDraftsTableOrderingComposer,
          $$AiDraftsTableAnnotationComposer,
          $$AiDraftsTableCreateCompanionBuilder,
          $$AiDraftsTableUpdateCompanionBuilder,
          (
            AiDraftRow,
            BaseReferences<_$AppDatabase, $AiDraftsTable, AiDraftRow>,
          ),
          AiDraftRow,
          PrefetchHooks Function()
        > {
  $$AiDraftsTableTableManager(_$AppDatabase db, $AiDraftsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AiDraftsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AiDraftsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AiDraftsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> front = const Value.absent(),
                Value<String> back = const Value.absent(),
                Value<String> tagsJson = const Value.absent(),
                Value<String> modelType = const Value.absent(),
                Value<String> fieldsJson = const Value.absent(),
                Value<int?> sessionId = const Value.absent(),
                Value<int?> messageId = const Value.absent(),
                Value<int?> deckId = const Value.absent(),
                Value<int?> importedCardId = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
              }) => AiDraftsCompanion(
                id: id,
                front: front,
                back: back,
                tagsJson: tagsJson,
                modelType: modelType,
                fieldsJson: fieldsJson,
                sessionId: sessionId,
                messageId: messageId,
                deckId: deckId,
                importedCardId: importedCardId,
                createdAt: createdAt,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String front,
                required String back,
                Value<String> tagsJson = const Value.absent(),
                Value<String> modelType = const Value.absent(),
                Value<String> fieldsJson = const Value.absent(),
                Value<int?> sessionId = const Value.absent(),
                Value<int?> messageId = const Value.absent(),
                Value<int?> deckId = const Value.absent(),
                Value<int?> importedCardId = const Value.absent(),
                required int createdAt,
              }) => AiDraftsCompanion.insert(
                id: id,
                front: front,
                back: back,
                tagsJson: tagsJson,
                modelType: modelType,
                fieldsJson: fieldsJson,
                sessionId: sessionId,
                messageId: messageId,
                deckId: deckId,
                importedCardId: importedCardId,
                createdAt: createdAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AiDraftsTable, AiDraftRow>(table),
                  BaseReferences<_$AppDatabase, $AiDraftsTable, AiDraftRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AiDraftsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AiDraftsTable,
      AiDraftRow,
      $$AiDraftsTableFilterComposer,
      $$AiDraftsTableOrderingComposer,
      $$AiDraftsTableAnnotationComposer,
      $$AiDraftsTableCreateCompanionBuilder,
      $$AiDraftsTableUpdateCompanionBuilder,
      (AiDraftRow, BaseReferences<_$AppDatabase, $AiDraftsTable, AiDraftRow>),
      AiDraftRow,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$DecksTableTableManager get decks =>
      $$DecksTableTableManager(_db, _db.decks);
  $$NotesTableTableManager get notes =>
      $$NotesTableTableManager(_db, _db.notes);
  $$CardsTableTableManager get cards =>
      $$CardsTableTableManager(_db, _db.cards);
  $$ReviewLogsTableTableManager get reviewLogs =>
      $$ReviewLogsTableTableManager(_db, _db.reviewLogs);
  $$DailyCountersTableTableManager get dailyCounters =>
      $$DailyCountersTableTableManager(_db, _db.dailyCounters);
  $$ReviewSessionsTableTableManager get reviewSessions =>
      $$ReviewSessionsTableTableManager(_db, _db.reviewSessions);
  $$AppSettingsTableTableManager get appSettings =>
      $$AppSettingsTableTableManager(_db, _db.appSettings);
  $$AiSessionsTableTableManager get aiSessions =>
      $$AiSessionsTableTableManager(_db, _db.aiSessions);
  $$AiMessagesTableTableManager get aiMessages =>
      $$AiMessagesTableTableManager(_db, _db.aiMessages);
  $$AiMemoriesTableTableManager get aiMemories =>
      $$AiMemoriesTableTableManager(_db, _db.aiMemories);
  $$AiDraftsTableTableManager get aiDrafts =>
      $$AiDraftsTableTableManager(_db, _db.aiDrafts);
}
