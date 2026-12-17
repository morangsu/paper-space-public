// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'practice_database.dart';

// ignore_for_file: type=lint
class $PracticeBankRowsTable extends PracticeBankRows
    with TableInfo<$PracticeBankRowsTable, PracticeBankRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PracticeBankRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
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
  static const VerificationMeta _sourceMeta = const VerificationMeta('source');
  @override
  late final GeneratedColumn<String> source = GeneratedColumn<String>(
    'source',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _ordMeta = const VerificationMeta('ord');
  @override
  late final GeneratedColumn<int> ord = GeneratedColumn<int>(
    'ord',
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
    source,
    ord,
    createdAt,
    updatedAt,
    deletedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'practice_bank_rows';
  @override
  VerificationContext validateIntegrity(
    Insertable<PracticeBankRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('source')) {
      context.handle(
        _sourceMeta,
        source.isAcceptableOrUnknown(data['source']!, _sourceMeta),
      );
    }
    if (data.containsKey('ord')) {
      context.handle(
        _ordMeta,
        ord.isAcceptableOrUnknown(data['ord']!, _ordMeta),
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
  PracticeBankRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PracticeBankRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      source: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source'],
      )!,
      ord: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}ord'],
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
  $PracticeBankRowsTable createAlias(String alias) {
    return $PracticeBankRowsTable(attachedDatabase, alias);
  }
}

class PracticeBankRow extends DataClass implements Insertable<PracticeBankRow> {
  final String id;
  final String title;
  final String source;
  final int ord;
  final int createdAt;
  final int updatedAt;
  final int? deletedAt;
  const PracticeBankRow({
    required this.id,
    required this.title,
    required this.source,
    required this.ord,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['title'] = Variable<String>(title);
    map['source'] = Variable<String>(source);
    map['ord'] = Variable<int>(ord);
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    return map;
  }

  PracticeBankRowsCompanion toCompanion(bool nullToAbsent) {
    return PracticeBankRowsCompanion(
      id: Value(id),
      title: Value(title),
      source: Value(source),
      ord: Value(ord),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
    );
  }

  factory PracticeBankRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PracticeBankRow(
      id: serializer.fromJson<String>(json['id']),
      title: serializer.fromJson<String>(json['title']),
      source: serializer.fromJson<String>(json['source']),
      ord: serializer.fromJson<int>(json['ord']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      deletedAt: serializer.fromJson<int?>(json['deletedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'title': serializer.toJson<String>(title),
      'source': serializer.toJson<String>(source),
      'ord': serializer.toJson<int>(ord),
      'createdAt': serializer.toJson<int>(createdAt),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'deletedAt': serializer.toJson<int?>(deletedAt),
    };
  }

  PracticeBankRow copyWith({
    String? id,
    String? title,
    String? source,
    int? ord,
    int? createdAt,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
  }) => PracticeBankRow(
    id: id ?? this.id,
    title: title ?? this.title,
    source: source ?? this.source,
    ord: ord ?? this.ord,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
  );
  PracticeBankRow copyWithCompanion(PracticeBankRowsCompanion data) {
    return PracticeBankRow(
      id: data.id.present ? data.id.value : this.id,
      title: data.title.present ? data.title.value : this.title,
      source: data.source.present ? data.source.value : this.source,
      ord: data.ord.present ? data.ord.value : this.ord,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PracticeBankRow(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('source: $source, ')
          ..write('ord: $ord, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, title, source, ord, createdAt, updatedAt, deletedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PracticeBankRow &&
          other.id == this.id &&
          other.title == this.title &&
          other.source == this.source &&
          other.ord == this.ord &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt);
}

class PracticeBankRowsCompanion extends UpdateCompanion<PracticeBankRow> {
  final Value<String> id;
  final Value<String> title;
  final Value<String> source;
  final Value<int> ord;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<int> rowid;
  const PracticeBankRowsCompanion({
    this.id = const Value.absent(),
    this.title = const Value.absent(),
    this.source = const Value.absent(),
    this.ord = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PracticeBankRowsCompanion.insert({
    required String id,
    required String title,
    this.source = const Value.absent(),
    this.ord = const Value.absent(),
    required int createdAt,
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       title = Value(title),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<PracticeBankRow> custom({
    Expression<String>? id,
    Expression<String>? title,
    Expression<String>? source,
    Expression<int>? ord,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (title != null) 'title': title,
      if (source != null) 'source': source,
      if (ord != null) 'ord': ord,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PracticeBankRowsCompanion copyWith({
    Value<String>? id,
    Value<String>? title,
    Value<String>? source,
    Value<int>? ord,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<int>? rowid,
  }) {
    return PracticeBankRowsCompanion(
      id: id ?? this.id,
      title: title ?? this.title,
      source: source ?? this.source,
      ord: ord ?? this.ord,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (source.present) {
      map['source'] = Variable<String>(source.value);
    }
    if (ord.present) {
      map['ord'] = Variable<int>(ord.value);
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
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PracticeBankRowsCompanion(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('source: $source, ')
          ..write('ord: $ord, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PracticeQuestionRowsTable extends PracticeQuestionRows
    with TableInfo<$PracticeQuestionRowsTable, PracticeQuestionRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PracticeQuestionRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _bankIdMeta = const VerificationMeta('bankId');
  @override
  late final GeneratedColumn<String> bankId = GeneratedColumn<String>(
    'bank_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ordMeta = const VerificationMeta('ord');
  @override
  late final GeneratedColumn<int> ord = GeneratedColumn<int>(
    'ord',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _payloadJsonMeta = const VerificationMeta(
    'payloadJson',
  );
  @override
  late final GeneratedColumn<String> payloadJson = GeneratedColumn<String>(
    'payload_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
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
    bankId,
    id,
    ord,
    payloadJson,
    updatedAt,
    deletedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'practice_question_rows';
  @override
  VerificationContext validateIntegrity(
    Insertable<PracticeQuestionRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('bank_id')) {
      context.handle(
        _bankIdMeta,
        bankId.isAcceptableOrUnknown(data['bank_id']!, _bankIdMeta),
      );
    } else if (isInserting) {
      context.missing(_bankIdMeta);
    }
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('ord')) {
      context.handle(
        _ordMeta,
        ord.isAcceptableOrUnknown(data['ord']!, _ordMeta),
      );
    }
    if (data.containsKey('payload_json')) {
      context.handle(
        _payloadJsonMeta,
        payloadJson.isAcceptableOrUnknown(
          data['payload_json']!,
          _payloadJsonMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_payloadJsonMeta);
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
  Set<GeneratedColumn> get $primaryKey => {bankId, id};
  @override
  PracticeQuestionRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PracticeQuestionRow(
      bankId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}bank_id'],
      )!,
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      ord: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}ord'],
      )!,
      payloadJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload_json'],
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
  $PracticeQuestionRowsTable createAlias(String alias) {
    return $PracticeQuestionRowsTable(attachedDatabase, alias);
  }
}

class PracticeQuestionRow extends DataClass
    implements Insertable<PracticeQuestionRow> {
  final String bankId;
  final String id;
  final int ord;

  /// `PracticeQuestion.toJson()` 的结果。题干/选项/答案/图片都在里面。
  final String payloadJson;
  final int updatedAt;
  final int? deletedAt;
  const PracticeQuestionRow({
    required this.bankId,
    required this.id,
    required this.ord,
    required this.payloadJson,
    required this.updatedAt,
    this.deletedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['bank_id'] = Variable<String>(bankId);
    map['id'] = Variable<String>(id);
    map['ord'] = Variable<int>(ord);
    map['payload_json'] = Variable<String>(payloadJson);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    return map;
  }

  PracticeQuestionRowsCompanion toCompanion(bool nullToAbsent) {
    return PracticeQuestionRowsCompanion(
      bankId: Value(bankId),
      id: Value(id),
      ord: Value(ord),
      payloadJson: Value(payloadJson),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
    );
  }

  factory PracticeQuestionRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PracticeQuestionRow(
      bankId: serializer.fromJson<String>(json['bankId']),
      id: serializer.fromJson<String>(json['id']),
      ord: serializer.fromJson<int>(json['ord']),
      payloadJson: serializer.fromJson<String>(json['payloadJson']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      deletedAt: serializer.fromJson<int?>(json['deletedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'bankId': serializer.toJson<String>(bankId),
      'id': serializer.toJson<String>(id),
      'ord': serializer.toJson<int>(ord),
      'payloadJson': serializer.toJson<String>(payloadJson),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'deletedAt': serializer.toJson<int?>(deletedAt),
    };
  }

  PracticeQuestionRow copyWith({
    String? bankId,
    String? id,
    int? ord,
    String? payloadJson,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
  }) => PracticeQuestionRow(
    bankId: bankId ?? this.bankId,
    id: id ?? this.id,
    ord: ord ?? this.ord,
    payloadJson: payloadJson ?? this.payloadJson,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
  );
  PracticeQuestionRow copyWithCompanion(PracticeQuestionRowsCompanion data) {
    return PracticeQuestionRow(
      bankId: data.bankId.present ? data.bankId.value : this.bankId,
      id: data.id.present ? data.id.value : this.id,
      ord: data.ord.present ? data.ord.value : this.ord,
      payloadJson: data.payloadJson.present
          ? data.payloadJson.value
          : this.payloadJson,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PracticeQuestionRow(')
          ..write('bankId: $bankId, ')
          ..write('id: $id, ')
          ..write('ord: $ord, ')
          ..write('payloadJson: $payloadJson, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(bankId, id, ord, payloadJson, updatedAt, deletedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PracticeQuestionRow &&
          other.bankId == this.bankId &&
          other.id == this.id &&
          other.ord == this.ord &&
          other.payloadJson == this.payloadJson &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt);
}

class PracticeQuestionRowsCompanion
    extends UpdateCompanion<PracticeQuestionRow> {
  final Value<String> bankId;
  final Value<String> id;
  final Value<int> ord;
  final Value<String> payloadJson;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<int> rowid;
  const PracticeQuestionRowsCompanion({
    this.bankId = const Value.absent(),
    this.id = const Value.absent(),
    this.ord = const Value.absent(),
    this.payloadJson = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PracticeQuestionRowsCompanion.insert({
    required String bankId,
    required String id,
    this.ord = const Value.absent(),
    required String payloadJson,
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : bankId = Value(bankId),
       id = Value(id),
       payloadJson = Value(payloadJson),
       updatedAt = Value(updatedAt);
  static Insertable<PracticeQuestionRow> custom({
    Expression<String>? bankId,
    Expression<String>? id,
    Expression<int>? ord,
    Expression<String>? payloadJson,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (bankId != null) 'bank_id': bankId,
      if (id != null) 'id': id,
      if (ord != null) 'ord': ord,
      if (payloadJson != null) 'payload_json': payloadJson,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PracticeQuestionRowsCompanion copyWith({
    Value<String>? bankId,
    Value<String>? id,
    Value<int>? ord,
    Value<String>? payloadJson,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<int>? rowid,
  }) {
    return PracticeQuestionRowsCompanion(
      bankId: bankId ?? this.bankId,
      id: id ?? this.id,
      ord: ord ?? this.ord,
      payloadJson: payloadJson ?? this.payloadJson,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (bankId.present) {
      map['bank_id'] = Variable<String>(bankId.value);
    }
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (ord.present) {
      map['ord'] = Variable<int>(ord.value);
    }
    if (payloadJson.present) {
      map['payload_json'] = Variable<String>(payloadJson.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PracticeQuestionRowsCompanion(')
          ..write('bankId: $bankId, ')
          ..write('id: $id, ')
          ..write('ord: $ord, ')
          ..write('payloadJson: $payloadJson, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PracticeStatRowsTable extends PracticeStatRows
    with TableInfo<$PracticeStatRowsTable, PracticeStatRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PracticeStatRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _bankIdMeta = const VerificationMeta('bankId');
  @override
  late final GeneratedColumn<String> bankId = GeneratedColumn<String>(
    'bank_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _questionIdMeta = const VerificationMeta(
    'questionId',
  );
  @override
  late final GeneratedColumn<String> questionId = GeneratedColumn<String>(
    'question_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _payloadJsonMeta = const VerificationMeta(
    'payloadJson',
  );
  @override
  late final GeneratedColumn<String> payloadJson = GeneratedColumn<String>(
    'payload_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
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
    bankId,
    questionId,
    payloadJson,
    updatedAt,
    deletedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'practice_stat_rows';
  @override
  VerificationContext validateIntegrity(
    Insertable<PracticeStatRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('bank_id')) {
      context.handle(
        _bankIdMeta,
        bankId.isAcceptableOrUnknown(data['bank_id']!, _bankIdMeta),
      );
    } else if (isInserting) {
      context.missing(_bankIdMeta);
    }
    if (data.containsKey('question_id')) {
      context.handle(
        _questionIdMeta,
        questionId.isAcceptableOrUnknown(data['question_id']!, _questionIdMeta),
      );
    } else if (isInserting) {
      context.missing(_questionIdMeta);
    }
    if (data.containsKey('payload_json')) {
      context.handle(
        _payloadJsonMeta,
        payloadJson.isAcceptableOrUnknown(
          data['payload_json']!,
          _payloadJsonMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_payloadJsonMeta);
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
  Set<GeneratedColumn> get $primaryKey => {bankId, questionId};
  @override
  PracticeStatRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PracticeStatRow(
      bankId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}bank_id'],
      )!,
      questionId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}question_id'],
      )!,
      payloadJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload_json'],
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
  $PracticeStatRowsTable createAlias(String alias) {
    return $PracticeStatRowsTable(attachedDatabase, alias);
  }
}

class PracticeStatRow extends DataClass implements Insertable<PracticeStatRow> {
  final String bankId;
  final String questionId;

  /// `PracticeQuestionStats.toJson()` 的结果。
  final String payloadJson;
  final int updatedAt;
  final int? deletedAt;
  const PracticeStatRow({
    required this.bankId,
    required this.questionId,
    required this.payloadJson,
    required this.updatedAt,
    this.deletedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['bank_id'] = Variable<String>(bankId);
    map['question_id'] = Variable<String>(questionId);
    map['payload_json'] = Variable<String>(payloadJson);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    return map;
  }

  PracticeStatRowsCompanion toCompanion(bool nullToAbsent) {
    return PracticeStatRowsCompanion(
      bankId: Value(bankId),
      questionId: Value(questionId),
      payloadJson: Value(payloadJson),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
    );
  }

  factory PracticeStatRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PracticeStatRow(
      bankId: serializer.fromJson<String>(json['bankId']),
      questionId: serializer.fromJson<String>(json['questionId']),
      payloadJson: serializer.fromJson<String>(json['payloadJson']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      deletedAt: serializer.fromJson<int?>(json['deletedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'bankId': serializer.toJson<String>(bankId),
      'questionId': serializer.toJson<String>(questionId),
      'payloadJson': serializer.toJson<String>(payloadJson),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'deletedAt': serializer.toJson<int?>(deletedAt),
    };
  }

  PracticeStatRow copyWith({
    String? bankId,
    String? questionId,
    String? payloadJson,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
  }) => PracticeStatRow(
    bankId: bankId ?? this.bankId,
    questionId: questionId ?? this.questionId,
    payloadJson: payloadJson ?? this.payloadJson,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
  );
  PracticeStatRow copyWithCompanion(PracticeStatRowsCompanion data) {
    return PracticeStatRow(
      bankId: data.bankId.present ? data.bankId.value : this.bankId,
      questionId: data.questionId.present
          ? data.questionId.value
          : this.questionId,
      payloadJson: data.payloadJson.present
          ? data.payloadJson.value
          : this.payloadJson,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PracticeStatRow(')
          ..write('bankId: $bankId, ')
          ..write('questionId: $questionId, ')
          ..write('payloadJson: $payloadJson, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(bankId, questionId, payloadJson, updatedAt, deletedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PracticeStatRow &&
          other.bankId == this.bankId &&
          other.questionId == this.questionId &&
          other.payloadJson == this.payloadJson &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt);
}

class PracticeStatRowsCompanion extends UpdateCompanion<PracticeStatRow> {
  final Value<String> bankId;
  final Value<String> questionId;
  final Value<String> payloadJson;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<int> rowid;
  const PracticeStatRowsCompanion({
    this.bankId = const Value.absent(),
    this.questionId = const Value.absent(),
    this.payloadJson = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PracticeStatRowsCompanion.insert({
    required String bankId,
    required String questionId,
    required String payloadJson,
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : bankId = Value(bankId),
       questionId = Value(questionId),
       payloadJson = Value(payloadJson),
       updatedAt = Value(updatedAt);
  static Insertable<PracticeStatRow> custom({
    Expression<String>? bankId,
    Expression<String>? questionId,
    Expression<String>? payloadJson,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (bankId != null) 'bank_id': bankId,
      if (questionId != null) 'question_id': questionId,
      if (payloadJson != null) 'payload_json': payloadJson,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PracticeStatRowsCompanion copyWith({
    Value<String>? bankId,
    Value<String>? questionId,
    Value<String>? payloadJson,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<int>? rowid,
  }) {
    return PracticeStatRowsCompanion(
      bankId: bankId ?? this.bankId,
      questionId: questionId ?? this.questionId,
      payloadJson: payloadJson ?? this.payloadJson,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (bankId.present) {
      map['bank_id'] = Variable<String>(bankId.value);
    }
    if (questionId.present) {
      map['question_id'] = Variable<String>(questionId.value);
    }
    if (payloadJson.present) {
      map['payload_json'] = Variable<String>(payloadJson.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PracticeStatRowsCompanion(')
          ..write('bankId: $bankId, ')
          ..write('questionId: $questionId, ')
          ..write('payloadJson: $payloadJson, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PracticeMetaRowsTable extends PracticeMetaRows
    with TableInfo<$PracticeMetaRowsTable, PracticeMetaRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PracticeMetaRowsTable(this.attachedDatabase, [this._alias]);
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
  static const String $name = 'practice_meta_rows';
  @override
  VerificationContext validateIntegrity(
    Insertable<PracticeMetaRow> instance, {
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
  PracticeMetaRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PracticeMetaRow(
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
  $PracticeMetaRowsTable createAlias(String alias) {
    return $PracticeMetaRowsTable(attachedDatabase, alias);
  }
}

class PracticeMetaRow extends DataClass implements Insertable<PracticeMetaRow> {
  final String key;
  final String value;
  const PracticeMetaRow({required this.key, required this.value});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    map['value'] = Variable<String>(value);
    return map;
  }

  PracticeMetaRowsCompanion toCompanion(bool nullToAbsent) {
    return PracticeMetaRowsCompanion(key: Value(key), value: Value(value));
  }

  factory PracticeMetaRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PracticeMetaRow(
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

  PracticeMetaRow copyWith({String? key, String? value}) =>
      PracticeMetaRow(key: key ?? this.key, value: value ?? this.value);
  PracticeMetaRow copyWithCompanion(PracticeMetaRowsCompanion data) {
    return PracticeMetaRow(
      key: data.key.present ? data.key.value : this.key,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PracticeMetaRow(')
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
      (other is PracticeMetaRow &&
          other.key == this.key &&
          other.value == this.value);
}

class PracticeMetaRowsCompanion extends UpdateCompanion<PracticeMetaRow> {
  final Value<String> key;
  final Value<String> value;
  final Value<int> rowid;
  const PracticeMetaRowsCompanion({
    this.key = const Value.absent(),
    this.value = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PracticeMetaRowsCompanion.insert({
    required String key,
    required String value,
    this.rowid = const Value.absent(),
  }) : key = Value(key),
       value = Value(value);
  static Insertable<PracticeMetaRow> custom({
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

  PracticeMetaRowsCompanion copyWith({
    Value<String>? key,
    Value<String>? value,
    Value<int>? rowid,
  }) {
    return PracticeMetaRowsCompanion(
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
    return (StringBuffer('PracticeMetaRowsCompanion(')
          ..write('key: $key, ')
          ..write('value: $value, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$PracticeDatabase extends GeneratedDatabase {
  _$PracticeDatabase(QueryExecutor e) : super(e);
  $PracticeDatabaseManager get managers => $PracticeDatabaseManager(this);
  late final $PracticeBankRowsTable practiceBankRows = $PracticeBankRowsTable(
    this,
  );
  late final $PracticeQuestionRowsTable practiceQuestionRows =
      $PracticeQuestionRowsTable(this);
  late final $PracticeStatRowsTable practiceStatRows = $PracticeStatRowsTable(
    this,
  );
  late final $PracticeMetaRowsTable practiceMetaRows = $PracticeMetaRowsTable(
    this,
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    practiceBankRows,
    practiceQuestionRows,
    practiceStatRows,
    practiceMetaRows,
  ];
}

typedef $$PracticeBankRowsTableCreateCompanionBuilder =
    PracticeBankRowsCompanion Function({
      required String id,
      required String title,
      Value<String> source,
      Value<int> ord,
      required int createdAt,
      required int updatedAt,
      Value<int?> deletedAt,
      Value<int> rowid,
    });
typedef $$PracticeBankRowsTableUpdateCompanionBuilder =
    PracticeBankRowsCompanion Function({
      Value<String> id,
      Value<String> title,
      Value<String> source,
      Value<int> ord,
      Value<int> createdAt,
      Value<int> updatedAt,
      Value<int?> deletedAt,
      Value<int> rowid,
    });

class $$PracticeBankRowsTableFilterComposer
    extends Composer<_$PracticeDatabase, $PracticeBankRowsTable> {
  $$PracticeBankRowsTableFilterComposer({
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

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get ord => $composableBuilder(
    column: $table.ord,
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
}

class $$PracticeBankRowsTableOrderingComposer
    extends Composer<_$PracticeDatabase, $PracticeBankRowsTable> {
  $$PracticeBankRowsTableOrderingComposer({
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

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get ord => $composableBuilder(
    column: $table.ord,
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

class $$PracticeBankRowsTableAnnotationComposer
    extends Composer<_$PracticeDatabase, $PracticeBankRowsTable> {
  $$PracticeBankRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => column);

  GeneratedColumn<int> get ord =>
      $composableBuilder(column: $table.ord, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);
}

class $$PracticeBankRowsTableTableManager
    extends
        RootTableManager<
          _$PracticeDatabase,
          $PracticeBankRowsTable,
          PracticeBankRow,
          $$PracticeBankRowsTableFilterComposer,
          $$PracticeBankRowsTableOrderingComposer,
          $$PracticeBankRowsTableAnnotationComposer,
          $$PracticeBankRowsTableCreateCompanionBuilder,
          $$PracticeBankRowsTableUpdateCompanionBuilder,
          (
            PracticeBankRow,
            BaseReferences<
              _$PracticeDatabase,
              $PracticeBankRowsTable,
              PracticeBankRow
            >,
          ),
          PracticeBankRow,
          PrefetchHooks Function()
        > {
  $$PracticeBankRowsTableTableManager(
    _$PracticeDatabase db,
    $PracticeBankRowsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PracticeBankRowsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PracticeBankRowsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PracticeBankRowsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> source = const Value.absent(),
                Value<int> ord = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PracticeBankRowsCompanion(
                id: id,
                title: title,
                source: source,
                ord: ord,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String title,
                Value<String> source = const Value.absent(),
                Value<int> ord = const Value.absent(),
                required int createdAt,
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PracticeBankRowsCompanion.insert(
                id: id,
                title: title,
                source: source,
                ord: ord,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$PracticeBankRowsTable, PracticeBankRow>(table),
                  BaseReferences<
                    _$PracticeDatabase,
                    $PracticeBankRowsTable,
                    PracticeBankRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$PracticeBankRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$PracticeDatabase,
      $PracticeBankRowsTable,
      PracticeBankRow,
      $$PracticeBankRowsTableFilterComposer,
      $$PracticeBankRowsTableOrderingComposer,
      $$PracticeBankRowsTableAnnotationComposer,
      $$PracticeBankRowsTableCreateCompanionBuilder,
      $$PracticeBankRowsTableUpdateCompanionBuilder,
      (
        PracticeBankRow,
        BaseReferences<
          _$PracticeDatabase,
          $PracticeBankRowsTable,
          PracticeBankRow
        >,
      ),
      PracticeBankRow,
      PrefetchHooks Function()
    >;
typedef $$PracticeQuestionRowsTableCreateCompanionBuilder =
    PracticeQuestionRowsCompanion Function({
      required String bankId,
      required String id,
      Value<int> ord,
      required String payloadJson,
      required int updatedAt,
      Value<int?> deletedAt,
      Value<int> rowid,
    });
typedef $$PracticeQuestionRowsTableUpdateCompanionBuilder =
    PracticeQuestionRowsCompanion Function({
      Value<String> bankId,
      Value<String> id,
      Value<int> ord,
      Value<String> payloadJson,
      Value<int> updatedAt,
      Value<int?> deletedAt,
      Value<int> rowid,
    });

class $$PracticeQuestionRowsTableFilterComposer
    extends Composer<_$PracticeDatabase, $PracticeQuestionRowsTable> {
  $$PracticeQuestionRowsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get bankId => $composableBuilder(
    column: $table.bankId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get ord => $composableBuilder(
    column: $table.ord,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payloadJson => $composableBuilder(
    column: $table.payloadJson,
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
}

class $$PracticeQuestionRowsTableOrderingComposer
    extends Composer<_$PracticeDatabase, $PracticeQuestionRowsTable> {
  $$PracticeQuestionRowsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get bankId => $composableBuilder(
    column: $table.bankId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get ord => $composableBuilder(
    column: $table.ord,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payloadJson => $composableBuilder(
    column: $table.payloadJson,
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

class $$PracticeQuestionRowsTableAnnotationComposer
    extends Composer<_$PracticeDatabase, $PracticeQuestionRowsTable> {
  $$PracticeQuestionRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get bankId =>
      $composableBuilder(column: $table.bankId, builder: (column) => column);

  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get ord =>
      $composableBuilder(column: $table.ord, builder: (column) => column);

  GeneratedColumn<String> get payloadJson => $composableBuilder(
    column: $table.payloadJson,
    builder: (column) => column,
  );

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);
}

class $$PracticeQuestionRowsTableTableManager
    extends
        RootTableManager<
          _$PracticeDatabase,
          $PracticeQuestionRowsTable,
          PracticeQuestionRow,
          $$PracticeQuestionRowsTableFilterComposer,
          $$PracticeQuestionRowsTableOrderingComposer,
          $$PracticeQuestionRowsTableAnnotationComposer,
          $$PracticeQuestionRowsTableCreateCompanionBuilder,
          $$PracticeQuestionRowsTableUpdateCompanionBuilder,
          (
            PracticeQuestionRow,
            BaseReferences<
              _$PracticeDatabase,
              $PracticeQuestionRowsTable,
              PracticeQuestionRow
            >,
          ),
          PracticeQuestionRow,
          PrefetchHooks Function()
        > {
  $$PracticeQuestionRowsTableTableManager(
    _$PracticeDatabase db,
    $PracticeQuestionRowsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PracticeQuestionRowsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PracticeQuestionRowsTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$PracticeQuestionRowsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> bankId = const Value.absent(),
                Value<String> id = const Value.absent(),
                Value<int> ord = const Value.absent(),
                Value<String> payloadJson = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PracticeQuestionRowsCompanion(
                bankId: bankId,
                id: id,
                ord: ord,
                payloadJson: payloadJson,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String bankId,
                required String id,
                Value<int> ord = const Value.absent(),
                required String payloadJson,
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PracticeQuestionRowsCompanion.insert(
                bankId: bankId,
                id: id,
                ord: ord,
                payloadJson: payloadJson,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$PracticeQuestionRowsTable, PracticeQuestionRow>(
                    table,
                  ),
                  BaseReferences<
                    _$PracticeDatabase,
                    $PracticeQuestionRowsTable,
                    PracticeQuestionRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$PracticeQuestionRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$PracticeDatabase,
      $PracticeQuestionRowsTable,
      PracticeQuestionRow,
      $$PracticeQuestionRowsTableFilterComposer,
      $$PracticeQuestionRowsTableOrderingComposer,
      $$PracticeQuestionRowsTableAnnotationComposer,
      $$PracticeQuestionRowsTableCreateCompanionBuilder,
      $$PracticeQuestionRowsTableUpdateCompanionBuilder,
      (
        PracticeQuestionRow,
        BaseReferences<
          _$PracticeDatabase,
          $PracticeQuestionRowsTable,
          PracticeQuestionRow
        >,
      ),
      PracticeQuestionRow,
      PrefetchHooks Function()
    >;
typedef $$PracticeStatRowsTableCreateCompanionBuilder =
    PracticeStatRowsCompanion Function({
      required String bankId,
      required String questionId,
      required String payloadJson,
      required int updatedAt,
      Value<int?> deletedAt,
      Value<int> rowid,
    });
typedef $$PracticeStatRowsTableUpdateCompanionBuilder =
    PracticeStatRowsCompanion Function({
      Value<String> bankId,
      Value<String> questionId,
      Value<String> payloadJson,
      Value<int> updatedAt,
      Value<int?> deletedAt,
      Value<int> rowid,
    });

class $$PracticeStatRowsTableFilterComposer
    extends Composer<_$PracticeDatabase, $PracticeStatRowsTable> {
  $$PracticeStatRowsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get bankId => $composableBuilder(
    column: $table.bankId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get questionId => $composableBuilder(
    column: $table.questionId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payloadJson => $composableBuilder(
    column: $table.payloadJson,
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
}

class $$PracticeStatRowsTableOrderingComposer
    extends Composer<_$PracticeDatabase, $PracticeStatRowsTable> {
  $$PracticeStatRowsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get bankId => $composableBuilder(
    column: $table.bankId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get questionId => $composableBuilder(
    column: $table.questionId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payloadJson => $composableBuilder(
    column: $table.payloadJson,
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

class $$PracticeStatRowsTableAnnotationComposer
    extends Composer<_$PracticeDatabase, $PracticeStatRowsTable> {
  $$PracticeStatRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get bankId =>
      $composableBuilder(column: $table.bankId, builder: (column) => column);

  GeneratedColumn<String> get questionId => $composableBuilder(
    column: $table.questionId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get payloadJson => $composableBuilder(
    column: $table.payloadJson,
    builder: (column) => column,
  );

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);
}

class $$PracticeStatRowsTableTableManager
    extends
        RootTableManager<
          _$PracticeDatabase,
          $PracticeStatRowsTable,
          PracticeStatRow,
          $$PracticeStatRowsTableFilterComposer,
          $$PracticeStatRowsTableOrderingComposer,
          $$PracticeStatRowsTableAnnotationComposer,
          $$PracticeStatRowsTableCreateCompanionBuilder,
          $$PracticeStatRowsTableUpdateCompanionBuilder,
          (
            PracticeStatRow,
            BaseReferences<
              _$PracticeDatabase,
              $PracticeStatRowsTable,
              PracticeStatRow
            >,
          ),
          PracticeStatRow,
          PrefetchHooks Function()
        > {
  $$PracticeStatRowsTableTableManager(
    _$PracticeDatabase db,
    $PracticeStatRowsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PracticeStatRowsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PracticeStatRowsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PracticeStatRowsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> bankId = const Value.absent(),
                Value<String> questionId = const Value.absent(),
                Value<String> payloadJson = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PracticeStatRowsCompanion(
                bankId: bankId,
                questionId: questionId,
                payloadJson: payloadJson,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String bankId,
                required String questionId,
                required String payloadJson,
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PracticeStatRowsCompanion.insert(
                bankId: bankId,
                questionId: questionId,
                payloadJson: payloadJson,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$PracticeStatRowsTable, PracticeStatRow>(table),
                  BaseReferences<
                    _$PracticeDatabase,
                    $PracticeStatRowsTable,
                    PracticeStatRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$PracticeStatRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$PracticeDatabase,
      $PracticeStatRowsTable,
      PracticeStatRow,
      $$PracticeStatRowsTableFilterComposer,
      $$PracticeStatRowsTableOrderingComposer,
      $$PracticeStatRowsTableAnnotationComposer,
      $$PracticeStatRowsTableCreateCompanionBuilder,
      $$PracticeStatRowsTableUpdateCompanionBuilder,
      (
        PracticeStatRow,
        BaseReferences<
          _$PracticeDatabase,
          $PracticeStatRowsTable,
          PracticeStatRow
        >,
      ),
      PracticeStatRow,
      PrefetchHooks Function()
    >;
typedef $$PracticeMetaRowsTableCreateCompanionBuilder =
    PracticeMetaRowsCompanion Function({
      required String key,
      required String value,
      Value<int> rowid,
    });
typedef $$PracticeMetaRowsTableUpdateCompanionBuilder =
    PracticeMetaRowsCompanion Function({
      Value<String> key,
      Value<String> value,
      Value<int> rowid,
    });

class $$PracticeMetaRowsTableFilterComposer
    extends Composer<_$PracticeDatabase, $PracticeMetaRowsTable> {
  $$PracticeMetaRowsTableFilterComposer({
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

class $$PracticeMetaRowsTableOrderingComposer
    extends Composer<_$PracticeDatabase, $PracticeMetaRowsTable> {
  $$PracticeMetaRowsTableOrderingComposer({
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

class $$PracticeMetaRowsTableAnnotationComposer
    extends Composer<_$PracticeDatabase, $PracticeMetaRowsTable> {
  $$PracticeMetaRowsTableAnnotationComposer({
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

class $$PracticeMetaRowsTableTableManager
    extends
        RootTableManager<
          _$PracticeDatabase,
          $PracticeMetaRowsTable,
          PracticeMetaRow,
          $$PracticeMetaRowsTableFilterComposer,
          $$PracticeMetaRowsTableOrderingComposer,
          $$PracticeMetaRowsTableAnnotationComposer,
          $$PracticeMetaRowsTableCreateCompanionBuilder,
          $$PracticeMetaRowsTableUpdateCompanionBuilder,
          (
            PracticeMetaRow,
            BaseReferences<
              _$PracticeDatabase,
              $PracticeMetaRowsTable,
              PracticeMetaRow
            >,
          ),
          PracticeMetaRow,
          PrefetchHooks Function()
        > {
  $$PracticeMetaRowsTableTableManager(
    _$PracticeDatabase db,
    $PracticeMetaRowsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PracticeMetaRowsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PracticeMetaRowsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PracticeMetaRowsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> key = const Value.absent(),
            Value<String> value = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) => PracticeMetaRowsCompanion(key: key, value: value, rowid: rowid),
          createCompanionCallback:
              ({
                required String key,
                required String value,
                Value<int> rowid = const Value.absent(),
              }) => PracticeMetaRowsCompanion.insert(
                key: key,
                value: value,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$PracticeMetaRowsTable, PracticeMetaRow>(table),
                  BaseReferences<
                    _$PracticeDatabase,
                    $PracticeMetaRowsTable,
                    PracticeMetaRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$PracticeMetaRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$PracticeDatabase,
      $PracticeMetaRowsTable,
      PracticeMetaRow,
      $$PracticeMetaRowsTableFilterComposer,
      $$PracticeMetaRowsTableOrderingComposer,
      $$PracticeMetaRowsTableAnnotationComposer,
      $$PracticeMetaRowsTableCreateCompanionBuilder,
      $$PracticeMetaRowsTableUpdateCompanionBuilder,
      (
        PracticeMetaRow,
        BaseReferences<
          _$PracticeDatabase,
          $PracticeMetaRowsTable,
          PracticeMetaRow
        >,
      ),
      PracticeMetaRow,
      PrefetchHooks Function()
    >;

class $PracticeDatabaseManager {
  final _$PracticeDatabase _db;
  $PracticeDatabaseManager(this._db);
  $$PracticeBankRowsTableTableManager get practiceBankRows =>
      $$PracticeBankRowsTableTableManager(_db, _db.practiceBankRows);
  $$PracticeQuestionRowsTableTableManager get practiceQuestionRows =>
      $$PracticeQuestionRowsTableTableManager(_db, _db.practiceQuestionRows);
  $$PracticeStatRowsTableTableManager get practiceStatRows =>
      $$PracticeStatRowsTableTableManager(_db, _db.practiceStatRows);
  $$PracticeMetaRowsTableTableManager get practiceMetaRows =>
      $$PracticeMetaRowsTableTableManager(_db, _db.practiceMetaRows);
}
