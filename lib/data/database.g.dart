// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'database.dart';

// ignore_for_file: type=lint
class $NotesTable extends Notes with TableInfo<$NotesTable, NoteRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $NotesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _notebookIdMeta = const VerificationMeta(
    'notebookId',
  );
  @override
  late final GeneratedColumn<String> notebookId = GeneratedColumn<String>(
    'notebook_id',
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
  static const VerificationMeta _bodyMeta = const VerificationMeta('body');
  @override
  late final GeneratedColumn<String> body = GeneratedColumn<String>(
    'body',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _bodyPlainMeta = const VerificationMeta(
    'bodyPlain',
  );
  @override
  late final GeneratedColumn<String> bodyPlain = GeneratedColumn<String>(
    'body_plain',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _mediaMeta = const VerificationMeta('media');
  @override
  late final GeneratedColumn<String> media = GeneratedColumn<String>(
    'media',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  static const VerificationMeta _unknownMeta = const VerificationMeta(
    'unknown',
  );
  @override
  late final GeneratedColumn<bool> unknown = GeneratedColumn<bool>(
    'unknown',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("unknown" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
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
  static const VerificationMeta _contentRevMeta = const VerificationMeta(
    'contentRev',
  );
  @override
  late final GeneratedColumn<String> contentRev = GeneratedColumn<String>(
    'content_rev',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _cloudContentRevMeta = const VerificationMeta(
    'cloudContentRev',
  );
  @override
  late final GeneratedColumn<String> cloudContentRev = GeneratedColumn<String>(
    'cloud_content_rev',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _starredMeta = const VerificationMeta(
    'starred',
  );
  @override
  late final GeneratedColumn<bool> starred = GeneratedColumn<bool>(
    'starred',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("starred" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _tagsMeta = const VerificationMeta('tags');
  @override
  late final GeneratedColumn<String> tags = GeneratedColumn<String>(
    'tags',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  static const VerificationMeta _remindAtMeta = const VerificationMeta(
    'remindAt',
  );
  @override
  late final GeneratedColumn<int> remindAt = GeneratedColumn<int>(
    'remind_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _trashedAtMeta = const VerificationMeta(
    'trashedAt',
  );
  @override
  late final GeneratedColumn<int> trashedAt = GeneratedColumn<int>(
    'trashed_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _deletedMeta = const VerificationMeta(
    'deleted',
  );
  @override
  late final GeneratedColumn<bool> deleted = GeneratedColumn<bool>(
    'deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("deleted" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _metaAtMeta = const VerificationMeta('metaAt');
  @override
  late final GeneratedColumn<int> metaAt = GeneratedColumn<int>(
    'meta_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _metaRevMeta = const VerificationMeta(
    'metaRev',
  );
  @override
  late final GeneratedColumn<String> metaRev = GeneratedColumn<String>(
    'meta_rev',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _cloudMetaRevMeta = const VerificationMeta(
    'cloudMetaRev',
  );
  @override
  late final GeneratedColumn<String> cloudMetaRev = GeneratedColumn<String>(
    'cloud_meta_rev',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    notebookId,
    title,
    body,
    bodyPlain,
    media,
    unknown,
    createdAt,
    updatedAt,
    contentRev,
    cloudContentRev,
    starred,
    tags,
    remindAt,
    trashedAt,
    deleted,
    metaAt,
    metaRev,
    cloudMetaRev,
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
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('notebook_id')) {
      context.handle(
        _notebookIdMeta,
        notebookId.isAcceptableOrUnknown(data['notebook_id']!, _notebookIdMeta),
      );
    } else if (isInserting) {
      context.missing(_notebookIdMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('body')) {
      context.handle(
        _bodyMeta,
        body.isAcceptableOrUnknown(data['body']!, _bodyMeta),
      );
    } else if (isInserting) {
      context.missing(_bodyMeta);
    }
    if (data.containsKey('body_plain')) {
      context.handle(
        _bodyPlainMeta,
        bodyPlain.isAcceptableOrUnknown(data['body_plain']!, _bodyPlainMeta),
      );
    } else if (isInserting) {
      context.missing(_bodyPlainMeta);
    }
    if (data.containsKey('media')) {
      context.handle(
        _mediaMeta,
        media.isAcceptableOrUnknown(data['media']!, _mediaMeta),
      );
    }
    if (data.containsKey('unknown')) {
      context.handle(
        _unknownMeta,
        unknown.isAcceptableOrUnknown(data['unknown']!, _unknownMeta),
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
    if (data.containsKey('content_rev')) {
      context.handle(
        _contentRevMeta,
        contentRev.isAcceptableOrUnknown(data['content_rev']!, _contentRevMeta),
      );
    } else if (isInserting) {
      context.missing(_contentRevMeta);
    }
    if (data.containsKey('cloud_content_rev')) {
      context.handle(
        _cloudContentRevMeta,
        cloudContentRev.isAcceptableOrUnknown(
          data['cloud_content_rev']!,
          _cloudContentRevMeta,
        ),
      );
    }
    if (data.containsKey('starred')) {
      context.handle(
        _starredMeta,
        starred.isAcceptableOrUnknown(data['starred']!, _starredMeta),
      );
    }
    if (data.containsKey('tags')) {
      context.handle(
        _tagsMeta,
        tags.isAcceptableOrUnknown(data['tags']!, _tagsMeta),
      );
    }
    if (data.containsKey('remind_at')) {
      context.handle(
        _remindAtMeta,
        remindAt.isAcceptableOrUnknown(data['remind_at']!, _remindAtMeta),
      );
    }
    if (data.containsKey('trashed_at')) {
      context.handle(
        _trashedAtMeta,
        trashedAt.isAcceptableOrUnknown(data['trashed_at']!, _trashedAtMeta),
      );
    }
    if (data.containsKey('deleted')) {
      context.handle(
        _deletedMeta,
        deleted.isAcceptableOrUnknown(data['deleted']!, _deletedMeta),
      );
    }
    if (data.containsKey('meta_at')) {
      context.handle(
        _metaAtMeta,
        metaAt.isAcceptableOrUnknown(data['meta_at']!, _metaAtMeta),
      );
    } else if (isInserting) {
      context.missing(_metaAtMeta);
    }
    if (data.containsKey('meta_rev')) {
      context.handle(
        _metaRevMeta,
        metaRev.isAcceptableOrUnknown(data['meta_rev']!, _metaRevMeta),
      );
    } else if (isInserting) {
      context.missing(_metaRevMeta);
    }
    if (data.containsKey('cloud_meta_rev')) {
      context.handle(
        _cloudMetaRevMeta,
        cloudMetaRev.isAcceptableOrUnknown(
          data['cloud_meta_rev']!,
          _cloudMetaRevMeta,
        ),
      );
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
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      notebookId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}notebook_id'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      body: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}body'],
      )!,
      bodyPlain: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}body_plain'],
      )!,
      media: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}media'],
      )!,
      unknown: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}unknown'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      contentRev: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}content_rev'],
      )!,
      cloudContentRev: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cloud_content_rev'],
      ),
      starred: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}starred'],
      )!,
      tags: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}tags'],
      )!,
      remindAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}remind_at'],
      ),
      trashedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}trashed_at'],
      ),
      deleted: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}deleted'],
      )!,
      metaAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}meta_at'],
      )!,
      metaRev: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}meta_rev'],
      )!,
      cloudMetaRev: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cloud_meta_rev'],
      ),
    );
  }

  @override
  $NotesTable createAlias(String alias) {
    return $NotesTable(attachedDatabase, alias);
  }
}

class NoteRow extends DataClass implements Insertable<NoteRow> {
  final String id;
  final String notebookId;
  final String title;

  /// The body as a Quill Delta (JSON). Files are embeds that name them (domain/note.dart).
  final String body;

  /// Worked out whenever the body is written (Store), so that lists, search and clean-ups never
  /// parse a body: its plain text, the files it uses (MediaFile.encode), and whether it holds
  /// something this version can't read.
  final String bodyPlain;
  final String media;
  final bool unknown;
  final int createdAt;

  /// When the content last changed; shown to the user.
  final int updatedAt;
  final String contentRev;
  final String? cloudContentRev;
  final bool starred;

  /// A JSON list of the tags' names.
  final String tags;
  final int? remindAt;

  /// When it was put in the trash.
  final int? trashedAt;

  /// Deleted for good. The row stays, emptied, so that another phone can't bring the note back.
  final bool deleted;
  final int metaAt;
  final String metaRev;
  final String? cloudMetaRev;
  const NoteRow({
    required this.id,
    required this.notebookId,
    required this.title,
    required this.body,
    required this.bodyPlain,
    required this.media,
    required this.unknown,
    required this.createdAt,
    required this.updatedAt,
    required this.contentRev,
    this.cloudContentRev,
    required this.starred,
    required this.tags,
    this.remindAt,
    this.trashedAt,
    required this.deleted,
    required this.metaAt,
    required this.metaRev,
    this.cloudMetaRev,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['notebook_id'] = Variable<String>(notebookId);
    map['title'] = Variable<String>(title);
    map['body'] = Variable<String>(body);
    map['body_plain'] = Variable<String>(bodyPlain);
    map['media'] = Variable<String>(media);
    map['unknown'] = Variable<bool>(unknown);
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    map['content_rev'] = Variable<String>(contentRev);
    if (!nullToAbsent || cloudContentRev != null) {
      map['cloud_content_rev'] = Variable<String>(cloudContentRev);
    }
    map['starred'] = Variable<bool>(starred);
    map['tags'] = Variable<String>(tags);
    if (!nullToAbsent || remindAt != null) {
      map['remind_at'] = Variable<int>(remindAt);
    }
    if (!nullToAbsent || trashedAt != null) {
      map['trashed_at'] = Variable<int>(trashedAt);
    }
    map['deleted'] = Variable<bool>(deleted);
    map['meta_at'] = Variable<int>(metaAt);
    map['meta_rev'] = Variable<String>(metaRev);
    if (!nullToAbsent || cloudMetaRev != null) {
      map['cloud_meta_rev'] = Variable<String>(cloudMetaRev);
    }
    return map;
  }

  NotesCompanion toCompanion(bool nullToAbsent) {
    return NotesCompanion(
      id: Value(id),
      notebookId: Value(notebookId),
      title: Value(title),
      body: Value(body),
      bodyPlain: Value(bodyPlain),
      media: Value(media),
      unknown: Value(unknown),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      contentRev: Value(contentRev),
      cloudContentRev: cloudContentRev == null && nullToAbsent
          ? const Value.absent()
          : Value(cloudContentRev),
      starred: Value(starred),
      tags: Value(tags),
      remindAt: remindAt == null && nullToAbsent
          ? const Value.absent()
          : Value(remindAt),
      trashedAt: trashedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(trashedAt),
      deleted: Value(deleted),
      metaAt: Value(metaAt),
      metaRev: Value(metaRev),
      cloudMetaRev: cloudMetaRev == null && nullToAbsent
          ? const Value.absent()
          : Value(cloudMetaRev),
    );
  }

  factory NoteRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return NoteRow(
      id: serializer.fromJson<String>(json['id']),
      notebookId: serializer.fromJson<String>(json['notebookId']),
      title: serializer.fromJson<String>(json['title']),
      body: serializer.fromJson<String>(json['body']),
      bodyPlain: serializer.fromJson<String>(json['bodyPlain']),
      media: serializer.fromJson<String>(json['media']),
      unknown: serializer.fromJson<bool>(json['unknown']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      contentRev: serializer.fromJson<String>(json['contentRev']),
      cloudContentRev: serializer.fromJson<String?>(json['cloudContentRev']),
      starred: serializer.fromJson<bool>(json['starred']),
      tags: serializer.fromJson<String>(json['tags']),
      remindAt: serializer.fromJson<int?>(json['remindAt']),
      trashedAt: serializer.fromJson<int?>(json['trashedAt']),
      deleted: serializer.fromJson<bool>(json['deleted']),
      metaAt: serializer.fromJson<int>(json['metaAt']),
      metaRev: serializer.fromJson<String>(json['metaRev']),
      cloudMetaRev: serializer.fromJson<String?>(json['cloudMetaRev']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'notebookId': serializer.toJson<String>(notebookId),
      'title': serializer.toJson<String>(title),
      'body': serializer.toJson<String>(body),
      'bodyPlain': serializer.toJson<String>(bodyPlain),
      'media': serializer.toJson<String>(media),
      'unknown': serializer.toJson<bool>(unknown),
      'createdAt': serializer.toJson<int>(createdAt),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'contentRev': serializer.toJson<String>(contentRev),
      'cloudContentRev': serializer.toJson<String?>(cloudContentRev),
      'starred': serializer.toJson<bool>(starred),
      'tags': serializer.toJson<String>(tags),
      'remindAt': serializer.toJson<int?>(remindAt),
      'trashedAt': serializer.toJson<int?>(trashedAt),
      'deleted': serializer.toJson<bool>(deleted),
      'metaAt': serializer.toJson<int>(metaAt),
      'metaRev': serializer.toJson<String>(metaRev),
      'cloudMetaRev': serializer.toJson<String?>(cloudMetaRev),
    };
  }

  NoteRow copyWith({
    String? id,
    String? notebookId,
    String? title,
    String? body,
    String? bodyPlain,
    String? media,
    bool? unknown,
    int? createdAt,
    int? updatedAt,
    String? contentRev,
    Value<String?> cloudContentRev = const Value.absent(),
    bool? starred,
    String? tags,
    Value<int?> remindAt = const Value.absent(),
    Value<int?> trashedAt = const Value.absent(),
    bool? deleted,
    int? metaAt,
    String? metaRev,
    Value<String?> cloudMetaRev = const Value.absent(),
  }) => NoteRow(
    id: id ?? this.id,
    notebookId: notebookId ?? this.notebookId,
    title: title ?? this.title,
    body: body ?? this.body,
    bodyPlain: bodyPlain ?? this.bodyPlain,
    media: media ?? this.media,
    unknown: unknown ?? this.unknown,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    contentRev: contentRev ?? this.contentRev,
    cloudContentRev: cloudContentRev.present
        ? cloudContentRev.value
        : this.cloudContentRev,
    starred: starred ?? this.starred,
    tags: tags ?? this.tags,
    remindAt: remindAt.present ? remindAt.value : this.remindAt,
    trashedAt: trashedAt.present ? trashedAt.value : this.trashedAt,
    deleted: deleted ?? this.deleted,
    metaAt: metaAt ?? this.metaAt,
    metaRev: metaRev ?? this.metaRev,
    cloudMetaRev: cloudMetaRev.present ? cloudMetaRev.value : this.cloudMetaRev,
  );
  NoteRow copyWithCompanion(NotesCompanion data) {
    return NoteRow(
      id: data.id.present ? data.id.value : this.id,
      notebookId: data.notebookId.present
          ? data.notebookId.value
          : this.notebookId,
      title: data.title.present ? data.title.value : this.title,
      body: data.body.present ? data.body.value : this.body,
      bodyPlain: data.bodyPlain.present ? data.bodyPlain.value : this.bodyPlain,
      media: data.media.present ? data.media.value : this.media,
      unknown: data.unknown.present ? data.unknown.value : this.unknown,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      contentRev: data.contentRev.present
          ? data.contentRev.value
          : this.contentRev,
      cloudContentRev: data.cloudContentRev.present
          ? data.cloudContentRev.value
          : this.cloudContentRev,
      starred: data.starred.present ? data.starred.value : this.starred,
      tags: data.tags.present ? data.tags.value : this.tags,
      remindAt: data.remindAt.present ? data.remindAt.value : this.remindAt,
      trashedAt: data.trashedAt.present ? data.trashedAt.value : this.trashedAt,
      deleted: data.deleted.present ? data.deleted.value : this.deleted,
      metaAt: data.metaAt.present ? data.metaAt.value : this.metaAt,
      metaRev: data.metaRev.present ? data.metaRev.value : this.metaRev,
      cloudMetaRev: data.cloudMetaRev.present
          ? data.cloudMetaRev.value
          : this.cloudMetaRev,
    );
  }

  @override
  String toString() {
    return (StringBuffer('NoteRow(')
          ..write('id: $id, ')
          ..write('notebookId: $notebookId, ')
          ..write('title: $title, ')
          ..write('body: $body, ')
          ..write('bodyPlain: $bodyPlain, ')
          ..write('media: $media, ')
          ..write('unknown: $unknown, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('contentRev: $contentRev, ')
          ..write('cloudContentRev: $cloudContentRev, ')
          ..write('starred: $starred, ')
          ..write('tags: $tags, ')
          ..write('remindAt: $remindAt, ')
          ..write('trashedAt: $trashedAt, ')
          ..write('deleted: $deleted, ')
          ..write('metaAt: $metaAt, ')
          ..write('metaRev: $metaRev, ')
          ..write('cloudMetaRev: $cloudMetaRev')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    notebookId,
    title,
    body,
    bodyPlain,
    media,
    unknown,
    createdAt,
    updatedAt,
    contentRev,
    cloudContentRev,
    starred,
    tags,
    remindAt,
    trashedAt,
    deleted,
    metaAt,
    metaRev,
    cloudMetaRev,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is NoteRow &&
          other.id == this.id &&
          other.notebookId == this.notebookId &&
          other.title == this.title &&
          other.body == this.body &&
          other.bodyPlain == this.bodyPlain &&
          other.media == this.media &&
          other.unknown == this.unknown &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.contentRev == this.contentRev &&
          other.cloudContentRev == this.cloudContentRev &&
          other.starred == this.starred &&
          other.tags == this.tags &&
          other.remindAt == this.remindAt &&
          other.trashedAt == this.trashedAt &&
          other.deleted == this.deleted &&
          other.metaAt == this.metaAt &&
          other.metaRev == this.metaRev &&
          other.cloudMetaRev == this.cloudMetaRev);
}

class NotesCompanion extends UpdateCompanion<NoteRow> {
  final Value<String> id;
  final Value<String> notebookId;
  final Value<String> title;
  final Value<String> body;
  final Value<String> bodyPlain;
  final Value<String> media;
  final Value<bool> unknown;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<String> contentRev;
  final Value<String?> cloudContentRev;
  final Value<bool> starred;
  final Value<String> tags;
  final Value<int?> remindAt;
  final Value<int?> trashedAt;
  final Value<bool> deleted;
  final Value<int> metaAt;
  final Value<String> metaRev;
  final Value<String?> cloudMetaRev;
  final Value<int> rowid;
  const NotesCompanion({
    this.id = const Value.absent(),
    this.notebookId = const Value.absent(),
    this.title = const Value.absent(),
    this.body = const Value.absent(),
    this.bodyPlain = const Value.absent(),
    this.media = const Value.absent(),
    this.unknown = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.contentRev = const Value.absent(),
    this.cloudContentRev = const Value.absent(),
    this.starred = const Value.absent(),
    this.tags = const Value.absent(),
    this.remindAt = const Value.absent(),
    this.trashedAt = const Value.absent(),
    this.deleted = const Value.absent(),
    this.metaAt = const Value.absent(),
    this.metaRev = const Value.absent(),
    this.cloudMetaRev = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  NotesCompanion.insert({
    required String id,
    required String notebookId,
    required String title,
    required String body,
    required String bodyPlain,
    this.media = const Value.absent(),
    this.unknown = const Value.absent(),
    required int createdAt,
    required int updatedAt,
    required String contentRev,
    this.cloudContentRev = const Value.absent(),
    this.starred = const Value.absent(),
    this.tags = const Value.absent(),
    this.remindAt = const Value.absent(),
    this.trashedAt = const Value.absent(),
    this.deleted = const Value.absent(),
    required int metaAt,
    required String metaRev,
    this.cloudMetaRev = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       notebookId = Value(notebookId),
       title = Value(title),
       body = Value(body),
       bodyPlain = Value(bodyPlain),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt),
       contentRev = Value(contentRev),
       metaAt = Value(metaAt),
       metaRev = Value(metaRev);
  static Insertable<NoteRow> custom({
    Expression<String>? id,
    Expression<String>? notebookId,
    Expression<String>? title,
    Expression<String>? body,
    Expression<String>? bodyPlain,
    Expression<String>? media,
    Expression<bool>? unknown,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<String>? contentRev,
    Expression<String>? cloudContentRev,
    Expression<bool>? starred,
    Expression<String>? tags,
    Expression<int>? remindAt,
    Expression<int>? trashedAt,
    Expression<bool>? deleted,
    Expression<int>? metaAt,
    Expression<String>? metaRev,
    Expression<String>? cloudMetaRev,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (notebookId != null) 'notebook_id': notebookId,
      if (title != null) 'title': title,
      if (body != null) 'body': body,
      if (bodyPlain != null) 'body_plain': bodyPlain,
      if (media != null) 'media': media,
      if (unknown != null) 'unknown': unknown,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (contentRev != null) 'content_rev': contentRev,
      if (cloudContentRev != null) 'cloud_content_rev': cloudContentRev,
      if (starred != null) 'starred': starred,
      if (tags != null) 'tags': tags,
      if (remindAt != null) 'remind_at': remindAt,
      if (trashedAt != null) 'trashed_at': trashedAt,
      if (deleted != null) 'deleted': deleted,
      if (metaAt != null) 'meta_at': metaAt,
      if (metaRev != null) 'meta_rev': metaRev,
      if (cloudMetaRev != null) 'cloud_meta_rev': cloudMetaRev,
      if (rowid != null) 'rowid': rowid,
    });
  }

  NotesCompanion copyWith({
    Value<String>? id,
    Value<String>? notebookId,
    Value<String>? title,
    Value<String>? body,
    Value<String>? bodyPlain,
    Value<String>? media,
    Value<bool>? unknown,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<String>? contentRev,
    Value<String?>? cloudContentRev,
    Value<bool>? starred,
    Value<String>? tags,
    Value<int?>? remindAt,
    Value<int?>? trashedAt,
    Value<bool>? deleted,
    Value<int>? metaAt,
    Value<String>? metaRev,
    Value<String?>? cloudMetaRev,
    Value<int>? rowid,
  }) {
    return NotesCompanion(
      id: id ?? this.id,
      notebookId: notebookId ?? this.notebookId,
      title: title ?? this.title,
      body: body ?? this.body,
      bodyPlain: bodyPlain ?? this.bodyPlain,
      media: media ?? this.media,
      unknown: unknown ?? this.unknown,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      contentRev: contentRev ?? this.contentRev,
      cloudContentRev: cloudContentRev ?? this.cloudContentRev,
      starred: starred ?? this.starred,
      tags: tags ?? this.tags,
      remindAt: remindAt ?? this.remindAt,
      trashedAt: trashedAt ?? this.trashedAt,
      deleted: deleted ?? this.deleted,
      metaAt: metaAt ?? this.metaAt,
      metaRev: metaRev ?? this.metaRev,
      cloudMetaRev: cloudMetaRev ?? this.cloudMetaRev,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (notebookId.present) {
      map['notebook_id'] = Variable<String>(notebookId.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (body.present) {
      map['body'] = Variable<String>(body.value);
    }
    if (bodyPlain.present) {
      map['body_plain'] = Variable<String>(bodyPlain.value);
    }
    if (media.present) {
      map['media'] = Variable<String>(media.value);
    }
    if (unknown.present) {
      map['unknown'] = Variable<bool>(unknown.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (contentRev.present) {
      map['content_rev'] = Variable<String>(contentRev.value);
    }
    if (cloudContentRev.present) {
      map['cloud_content_rev'] = Variable<String>(cloudContentRev.value);
    }
    if (starred.present) {
      map['starred'] = Variable<bool>(starred.value);
    }
    if (tags.present) {
      map['tags'] = Variable<String>(tags.value);
    }
    if (remindAt.present) {
      map['remind_at'] = Variable<int>(remindAt.value);
    }
    if (trashedAt.present) {
      map['trashed_at'] = Variable<int>(trashedAt.value);
    }
    if (deleted.present) {
      map['deleted'] = Variable<bool>(deleted.value);
    }
    if (metaAt.present) {
      map['meta_at'] = Variable<int>(metaAt.value);
    }
    if (metaRev.present) {
      map['meta_rev'] = Variable<String>(metaRev.value);
    }
    if (cloudMetaRev.present) {
      map['cloud_meta_rev'] = Variable<String>(cloudMetaRev.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('NotesCompanion(')
          ..write('id: $id, ')
          ..write('notebookId: $notebookId, ')
          ..write('title: $title, ')
          ..write('body: $body, ')
          ..write('bodyPlain: $bodyPlain, ')
          ..write('media: $media, ')
          ..write('unknown: $unknown, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('contentRev: $contentRev, ')
          ..write('cloudContentRev: $cloudContentRev, ')
          ..write('starred: $starred, ')
          ..write('tags: $tags, ')
          ..write('remindAt: $remindAt, ')
          ..write('trashedAt: $trashedAt, ')
          ..write('deleted: $deleted, ')
          ..write('metaAt: $metaAt, ')
          ..write('metaRev: $metaRev, ')
          ..write('cloudMetaRev: $cloudMetaRev, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $NotebooksTable extends Notebooks
    with TableInfo<$NotebooksTable, NotebookRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $NotebooksTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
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
  static const VerificationMeta _starredMeta = const VerificationMeta(
    'starred',
  );
  @override
  late final GeneratedColumn<bool> starred = GeneratedColumn<bool>(
    'starred',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("starred" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _deletedMeta = const VerificationMeta(
    'deleted',
  );
  @override
  late final GeneratedColumn<bool> deleted = GeneratedColumn<bool>(
    'deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("deleted" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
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
  static const VerificationMeta _changedAtMeta = const VerificationMeta(
    'changedAt',
  );
  @override
  late final GeneratedColumn<int> changedAt = GeneratedColumn<int>(
    'changed_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _revMeta = const VerificationMeta('rev');
  @override
  late final GeneratedColumn<String> rev = GeneratedColumn<String>(
    'rev',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _cloudRevMeta = const VerificationMeta(
    'cloudRev',
  );
  @override
  late final GeneratedColumn<String> cloudRev = GeneratedColumn<String>(
    'cloud_rev',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    starred,
    deleted,
    createdAt,
    changedAt,
    rev,
    cloudRev,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'notebooks';
  @override
  VerificationContext validateIntegrity(
    Insertable<NotebookRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('starred')) {
      context.handle(
        _starredMeta,
        starred.isAcceptableOrUnknown(data['starred']!, _starredMeta),
      );
    }
    if (data.containsKey('deleted')) {
      context.handle(
        _deletedMeta,
        deleted.isAcceptableOrUnknown(data['deleted']!, _deletedMeta),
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
    if (data.containsKey('changed_at')) {
      context.handle(
        _changedAtMeta,
        changedAt.isAcceptableOrUnknown(data['changed_at']!, _changedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_changedAtMeta);
    }
    if (data.containsKey('rev')) {
      context.handle(
        _revMeta,
        rev.isAcceptableOrUnknown(data['rev']!, _revMeta),
      );
    } else if (isInserting) {
      context.missing(_revMeta);
    }
    if (data.containsKey('cloud_rev')) {
      context.handle(
        _cloudRevMeta,
        cloudRev.isAcceptableOrUnknown(data['cloud_rev']!, _cloudRevMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  NotebookRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return NotebookRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      starred: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}starred'],
      )!,
      deleted: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}deleted'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      changedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}changed_at'],
      )!,
      rev: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}rev'],
      )!,
      cloudRev: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cloud_rev'],
      ),
    );
  }

  @override
  $NotebooksTable createAlias(String alias) {
    return $NotebooksTable(attachedDatabase, alias);
  }
}

class NotebookRow extends DataClass implements Insertable<NotebookRow> {
  final String id;
  final String name;
  final bool starred;
  final bool deleted;
  final int createdAt;
  final int changedAt;
  final String rev;
  final String? cloudRev;
  const NotebookRow({
    required this.id,
    required this.name,
    required this.starred,
    required this.deleted,
    required this.createdAt,
    required this.changedAt,
    required this.rev,
    this.cloudRev,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    map['starred'] = Variable<bool>(starred);
    map['deleted'] = Variable<bool>(deleted);
    map['created_at'] = Variable<int>(createdAt);
    map['changed_at'] = Variable<int>(changedAt);
    map['rev'] = Variable<String>(rev);
    if (!nullToAbsent || cloudRev != null) {
      map['cloud_rev'] = Variable<String>(cloudRev);
    }
    return map;
  }

  NotebooksCompanion toCompanion(bool nullToAbsent) {
    return NotebooksCompanion(
      id: Value(id),
      name: Value(name),
      starred: Value(starred),
      deleted: Value(deleted),
      createdAt: Value(createdAt),
      changedAt: Value(changedAt),
      rev: Value(rev),
      cloudRev: cloudRev == null && nullToAbsent
          ? const Value.absent()
          : Value(cloudRev),
    );
  }

  factory NotebookRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return NotebookRow(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      starred: serializer.fromJson<bool>(json['starred']),
      deleted: serializer.fromJson<bool>(json['deleted']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      changedAt: serializer.fromJson<int>(json['changedAt']),
      rev: serializer.fromJson<String>(json['rev']),
      cloudRev: serializer.fromJson<String?>(json['cloudRev']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'starred': serializer.toJson<bool>(starred),
      'deleted': serializer.toJson<bool>(deleted),
      'createdAt': serializer.toJson<int>(createdAt),
      'changedAt': serializer.toJson<int>(changedAt),
      'rev': serializer.toJson<String>(rev),
      'cloudRev': serializer.toJson<String?>(cloudRev),
    };
  }

  NotebookRow copyWith({
    String? id,
    String? name,
    bool? starred,
    bool? deleted,
    int? createdAt,
    int? changedAt,
    String? rev,
    Value<String?> cloudRev = const Value.absent(),
  }) => NotebookRow(
    id: id ?? this.id,
    name: name ?? this.name,
    starred: starred ?? this.starred,
    deleted: deleted ?? this.deleted,
    createdAt: createdAt ?? this.createdAt,
    changedAt: changedAt ?? this.changedAt,
    rev: rev ?? this.rev,
    cloudRev: cloudRev.present ? cloudRev.value : this.cloudRev,
  );
  NotebookRow copyWithCompanion(NotebooksCompanion data) {
    return NotebookRow(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      starred: data.starred.present ? data.starred.value : this.starred,
      deleted: data.deleted.present ? data.deleted.value : this.deleted,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      changedAt: data.changedAt.present ? data.changedAt.value : this.changedAt,
      rev: data.rev.present ? data.rev.value : this.rev,
      cloudRev: data.cloudRev.present ? data.cloudRev.value : this.cloudRev,
    );
  }

  @override
  String toString() {
    return (StringBuffer('NotebookRow(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('starred: $starred, ')
          ..write('deleted: $deleted, ')
          ..write('createdAt: $createdAt, ')
          ..write('changedAt: $changedAt, ')
          ..write('rev: $rev, ')
          ..write('cloudRev: $cloudRev')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    starred,
    deleted,
    createdAt,
    changedAt,
    rev,
    cloudRev,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is NotebookRow &&
          other.id == this.id &&
          other.name == this.name &&
          other.starred == this.starred &&
          other.deleted == this.deleted &&
          other.createdAt == this.createdAt &&
          other.changedAt == this.changedAt &&
          other.rev == this.rev &&
          other.cloudRev == this.cloudRev);
}

class NotebooksCompanion extends UpdateCompanion<NotebookRow> {
  final Value<String> id;
  final Value<String> name;
  final Value<bool> starred;
  final Value<bool> deleted;
  final Value<int> createdAt;
  final Value<int> changedAt;
  final Value<String> rev;
  final Value<String?> cloudRev;
  final Value<int> rowid;
  const NotebooksCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.starred = const Value.absent(),
    this.deleted = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.changedAt = const Value.absent(),
    this.rev = const Value.absent(),
    this.cloudRev = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  NotebooksCompanion.insert({
    required String id,
    required String name,
    this.starred = const Value.absent(),
    this.deleted = const Value.absent(),
    required int createdAt,
    required int changedAt,
    required String rev,
    this.cloudRev = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       createdAt = Value(createdAt),
       changedAt = Value(changedAt),
       rev = Value(rev);
  static Insertable<NotebookRow> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<bool>? starred,
    Expression<bool>? deleted,
    Expression<int>? createdAt,
    Expression<int>? changedAt,
    Expression<String>? rev,
    Expression<String>? cloudRev,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (starred != null) 'starred': starred,
      if (deleted != null) 'deleted': deleted,
      if (createdAt != null) 'created_at': createdAt,
      if (changedAt != null) 'changed_at': changedAt,
      if (rev != null) 'rev': rev,
      if (cloudRev != null) 'cloud_rev': cloudRev,
      if (rowid != null) 'rowid': rowid,
    });
  }

  NotebooksCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<bool>? starred,
    Value<bool>? deleted,
    Value<int>? createdAt,
    Value<int>? changedAt,
    Value<String>? rev,
    Value<String?>? cloudRev,
    Value<int>? rowid,
  }) {
    return NotebooksCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      starred: starred ?? this.starred,
      deleted: deleted ?? this.deleted,
      createdAt: createdAt ?? this.createdAt,
      changedAt: changedAt ?? this.changedAt,
      rev: rev ?? this.rev,
      cloudRev: cloudRev ?? this.cloudRev,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (starred.present) {
      map['starred'] = Variable<bool>(starred.value);
    }
    if (deleted.present) {
      map['deleted'] = Variable<bool>(deleted.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (changedAt.present) {
      map['changed_at'] = Variable<int>(changedAt.value);
    }
    if (rev.present) {
      map['rev'] = Variable<String>(rev.value);
    }
    if (cloudRev.present) {
      map['cloud_rev'] = Variable<String>(cloudRev.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('NotebooksCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('starred: $starred, ')
          ..write('deleted: $deleted, ')
          ..write('createdAt: $createdAt, ')
          ..write('changedAt: $changedAt, ')
          ..write('rev: $rev, ')
          ..write('cloudRev: $cloudRev, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $DraftsTable extends Drafts with TableInfo<$DraftsTable, DraftRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $DraftsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _noteIdMeta = const VerificationMeta('noteId');
  @override
  late final GeneratedColumn<String> noteId = GeneratedColumn<String>(
    'note_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _notebookIdMeta = const VerificationMeta(
    'notebookId',
  );
  @override
  late final GeneratedColumn<String> notebookId = GeneratedColumn<String>(
    'notebook_id',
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
  static const VerificationMeta _bodyMeta = const VerificationMeta('body');
  @override
  late final GeneratedColumn<String> body = GeneratedColumn<String>(
    'body',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _mediaMeta = const VerificationMeta('media');
  @override
  late final GeneratedColumn<String> media = GeneratedColumn<String>(
    'media',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  static const VerificationMeta _baseRevMeta = const VerificationMeta(
    'baseRev',
  );
  @override
  late final GeneratedColumn<String> baseRev = GeneratedColumn<String>(
    'base_rev',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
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
    key,
    noteId,
    notebookId,
    title,
    body,
    media,
    baseRev,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'drafts';
  @override
  VerificationContext validateIntegrity(
    Insertable<DraftRow> instance, {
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
    if (data.containsKey('note_id')) {
      context.handle(
        _noteIdMeta,
        noteId.isAcceptableOrUnknown(data['note_id']!, _noteIdMeta),
      );
    }
    if (data.containsKey('notebook_id')) {
      context.handle(
        _notebookIdMeta,
        notebookId.isAcceptableOrUnknown(data['notebook_id']!, _notebookIdMeta),
      );
    } else if (isInserting) {
      context.missing(_notebookIdMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('body')) {
      context.handle(
        _bodyMeta,
        body.isAcceptableOrUnknown(data['body']!, _bodyMeta),
      );
    } else if (isInserting) {
      context.missing(_bodyMeta);
    }
    if (data.containsKey('media')) {
      context.handle(
        _mediaMeta,
        media.isAcceptableOrUnknown(data['media']!, _mediaMeta),
      );
    }
    if (data.containsKey('base_rev')) {
      context.handle(
        _baseRevMeta,
        baseRev.isAcceptableOrUnknown(data['base_rev']!, _baseRevMeta),
      );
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
  Set<GeneratedColumn> get $primaryKey => {key};
  @override
  DraftRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return DraftRow(
      key: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}key'],
      )!,
      noteId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}note_id'],
      ),
      notebookId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}notebook_id'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      body: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}body'],
      )!,
      media: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}media'],
      )!,
      baseRev: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}base_rev'],
      ),
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $DraftsTable createAlias(String alias) {
    return $DraftsTable(attachedDatabase, alias);
  }
}

class DraftRow extends DataClass implements Insertable<DraftRow> {
  /// 'new:' + a random id for a new note, 'edit:' + the note id for editing an existing one.
  final String key;
  final String? noteId;
  final String notebookId;
  final String title;
  final String body;

  /// The files the body uses, as in [Notes.media].
  final String media;

  /// The version that was being edited (NoteInput.baseRev).
  final String? baseRev;
  final int updatedAt;
  const DraftRow({
    required this.key,
    this.noteId,
    required this.notebookId,
    required this.title,
    required this.body,
    required this.media,
    this.baseRev,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    if (!nullToAbsent || noteId != null) {
      map['note_id'] = Variable<String>(noteId);
    }
    map['notebook_id'] = Variable<String>(notebookId);
    map['title'] = Variable<String>(title);
    map['body'] = Variable<String>(body);
    map['media'] = Variable<String>(media);
    if (!nullToAbsent || baseRev != null) {
      map['base_rev'] = Variable<String>(baseRev);
    }
    map['updated_at'] = Variable<int>(updatedAt);
    return map;
  }

  DraftsCompanion toCompanion(bool nullToAbsent) {
    return DraftsCompanion(
      key: Value(key),
      noteId: noteId == null && nullToAbsent
          ? const Value.absent()
          : Value(noteId),
      notebookId: Value(notebookId),
      title: Value(title),
      body: Value(body),
      media: Value(media),
      baseRev: baseRev == null && nullToAbsent
          ? const Value.absent()
          : Value(baseRev),
      updatedAt: Value(updatedAt),
    );
  }

  factory DraftRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return DraftRow(
      key: serializer.fromJson<String>(json['key']),
      noteId: serializer.fromJson<String?>(json['noteId']),
      notebookId: serializer.fromJson<String>(json['notebookId']),
      title: serializer.fromJson<String>(json['title']),
      body: serializer.fromJson<String>(json['body']),
      media: serializer.fromJson<String>(json['media']),
      baseRev: serializer.fromJson<String?>(json['baseRev']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'key': serializer.toJson<String>(key),
      'noteId': serializer.toJson<String?>(noteId),
      'notebookId': serializer.toJson<String>(notebookId),
      'title': serializer.toJson<String>(title),
      'body': serializer.toJson<String>(body),
      'media': serializer.toJson<String>(media),
      'baseRev': serializer.toJson<String?>(baseRev),
      'updatedAt': serializer.toJson<int>(updatedAt),
    };
  }

  DraftRow copyWith({
    String? key,
    Value<String?> noteId = const Value.absent(),
    String? notebookId,
    String? title,
    String? body,
    String? media,
    Value<String?> baseRev = const Value.absent(),
    int? updatedAt,
  }) => DraftRow(
    key: key ?? this.key,
    noteId: noteId.present ? noteId.value : this.noteId,
    notebookId: notebookId ?? this.notebookId,
    title: title ?? this.title,
    body: body ?? this.body,
    media: media ?? this.media,
    baseRev: baseRev.present ? baseRev.value : this.baseRev,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  DraftRow copyWithCompanion(DraftsCompanion data) {
    return DraftRow(
      key: data.key.present ? data.key.value : this.key,
      noteId: data.noteId.present ? data.noteId.value : this.noteId,
      notebookId: data.notebookId.present
          ? data.notebookId.value
          : this.notebookId,
      title: data.title.present ? data.title.value : this.title,
      body: data.body.present ? data.body.value : this.body,
      media: data.media.present ? data.media.value : this.media,
      baseRev: data.baseRev.present ? data.baseRev.value : this.baseRev,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('DraftRow(')
          ..write('key: $key, ')
          ..write('noteId: $noteId, ')
          ..write('notebookId: $notebookId, ')
          ..write('title: $title, ')
          ..write('body: $body, ')
          ..write('media: $media, ')
          ..write('baseRev: $baseRev, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    key,
    noteId,
    notebookId,
    title,
    body,
    media,
    baseRev,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DraftRow &&
          other.key == this.key &&
          other.noteId == this.noteId &&
          other.notebookId == this.notebookId &&
          other.title == this.title &&
          other.body == this.body &&
          other.media == this.media &&
          other.baseRev == this.baseRev &&
          other.updatedAt == this.updatedAt);
}

class DraftsCompanion extends UpdateCompanion<DraftRow> {
  final Value<String> key;
  final Value<String?> noteId;
  final Value<String> notebookId;
  final Value<String> title;
  final Value<String> body;
  final Value<String> media;
  final Value<String?> baseRev;
  final Value<int> updatedAt;
  final Value<int> rowid;
  const DraftsCompanion({
    this.key = const Value.absent(),
    this.noteId = const Value.absent(),
    this.notebookId = const Value.absent(),
    this.title = const Value.absent(),
    this.body = const Value.absent(),
    this.media = const Value.absent(),
    this.baseRev = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  DraftsCompanion.insert({
    required String key,
    this.noteId = const Value.absent(),
    required String notebookId,
    required String title,
    required String body,
    this.media = const Value.absent(),
    this.baseRev = const Value.absent(),
    required int updatedAt,
    this.rowid = const Value.absent(),
  }) : key = Value(key),
       notebookId = Value(notebookId),
       title = Value(title),
       body = Value(body),
       updatedAt = Value(updatedAt);
  static Insertable<DraftRow> custom({
    Expression<String>? key,
    Expression<String>? noteId,
    Expression<String>? notebookId,
    Expression<String>? title,
    Expression<String>? body,
    Expression<String>? media,
    Expression<String>? baseRev,
    Expression<int>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (key != null) 'key': key,
      if (noteId != null) 'note_id': noteId,
      if (notebookId != null) 'notebook_id': notebookId,
      if (title != null) 'title': title,
      if (body != null) 'body': body,
      if (media != null) 'media': media,
      if (baseRev != null) 'base_rev': baseRev,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  DraftsCompanion copyWith({
    Value<String>? key,
    Value<String?>? noteId,
    Value<String>? notebookId,
    Value<String>? title,
    Value<String>? body,
    Value<String>? media,
    Value<String?>? baseRev,
    Value<int>? updatedAt,
    Value<int>? rowid,
  }) {
    return DraftsCompanion(
      key: key ?? this.key,
      noteId: noteId ?? this.noteId,
      notebookId: notebookId ?? this.notebookId,
      title: title ?? this.title,
      body: body ?? this.body,
      media: media ?? this.media,
      baseRev: baseRev ?? this.baseRev,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (noteId.present) {
      map['note_id'] = Variable<String>(noteId.value);
    }
    if (notebookId.present) {
      map['notebook_id'] = Variable<String>(notebookId.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (body.present) {
      map['body'] = Variable<String>(body.value);
    }
    if (media.present) {
      map['media'] = Variable<String>(media.value);
    }
    if (baseRev.present) {
      map['base_rev'] = Variable<String>(baseRev.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('DraftsCompanion(')
          ..write('key: $key, ')
          ..write('noteId: $noteId, ')
          ..write('notebookId: $notebookId, ')
          ..write('title: $title, ')
          ..write('body: $body, ')
          ..write('media: $media, ')
          ..write('baseRev: $baseRev, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $MediaTable extends Media with TableInfo<$MediaTable, MediaRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MediaTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _extMeta = const VerificationMeta('ext');
  @override
  late final GeneratedColumn<String> ext = GeneratedColumn<String>(
    'ext',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _hasLocalMeta = const VerificationMeta(
    'hasLocal',
  );
  @override
  late final GeneratedColumn<bool> hasLocal = GeneratedColumn<bool>(
    'has_local',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("has_local" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  static const VerificationMeta _cloudFileIdMeta = const VerificationMeta(
    'cloudFileId',
  );
  @override
  late final GeneratedColumn<String> cloudFileId = GeneratedColumn<String>(
    'cloud_file_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _cloudMd5Meta = const VerificationMeta(
    'cloudMd5',
  );
  @override
  late final GeneratedColumn<String> cloudMd5 = GeneratedColumn<String>(
    'cloud_md5',
    aliasedName,
    true,
    type: DriftSqlType.string,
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
  static const VerificationMeta _namedMeta = const VerificationMeta('named');
  @override
  late final GeneratedColumn<bool> named = GeneratedColumn<bool>(
    'named',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("named" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _unusedAtMeta = const VerificationMeta(
    'unusedAt',
  );
  @override
  late final GeneratedColumn<int> unusedAt = GeneratedColumn<int>(
    'unused_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    kind,
    ext,
    hasLocal,
    cloudFileId,
    cloudMd5,
    createdAt,
    named,
    unusedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'media';
  @override
  VerificationContext validateIntegrity(
    Insertable<MediaRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('ext')) {
      context.handle(
        _extMeta,
        ext.isAcceptableOrUnknown(data['ext']!, _extMeta),
      );
    } else if (isInserting) {
      context.missing(_extMeta);
    }
    if (data.containsKey('has_local')) {
      context.handle(
        _hasLocalMeta,
        hasLocal.isAcceptableOrUnknown(data['has_local']!, _hasLocalMeta),
      );
    }
    if (data.containsKey('cloud_file_id')) {
      context.handle(
        _cloudFileIdMeta,
        cloudFileId.isAcceptableOrUnknown(
          data['cloud_file_id']!,
          _cloudFileIdMeta,
        ),
      );
    }
    if (data.containsKey('cloud_md5')) {
      context.handle(
        _cloudMd5Meta,
        cloudMd5.isAcceptableOrUnknown(data['cloud_md5']!, _cloudMd5Meta),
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
    if (data.containsKey('named')) {
      context.handle(
        _namedMeta,
        named.isAcceptableOrUnknown(data['named']!, _namedMeta),
      );
    }
    if (data.containsKey('unused_at')) {
      context.handle(
        _unusedAtMeta,
        unusedAt.isAcceptableOrUnknown(data['unused_at']!, _unusedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  MediaRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MediaRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      ext: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}ext'],
      )!,
      hasLocal: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}has_local'],
      )!,
      cloudFileId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cloud_file_id'],
      ),
      cloudMd5: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cloud_md5'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      named: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}named'],
      )!,
      unusedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}unused_at'],
      ),
    );
  }

  @override
  $MediaTable createAlias(String alias) {
    return $MediaTable(attachedDatabase, alias);
  }
}

class MediaRow extends DataClass implements Insertable<MediaRow> {
  final String id;

  /// MediaKind.code.
  final String kind;
  final String ext;
  final bool hasLocal;
  final String? cloudFileId;
  final String? cloudMd5;
  final int createdAt;

  /// A text that names the file went to the cloud, before the file itself did or not.
  final bool named;

  /// Since when such a file, never uploaded, has no use here (Store.cleanupMedia).
  final int? unusedAt;
  const MediaRow({
    required this.id,
    required this.kind,
    required this.ext,
    required this.hasLocal,
    this.cloudFileId,
    this.cloudMd5,
    required this.createdAt,
    required this.named,
    this.unusedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['kind'] = Variable<String>(kind);
    map['ext'] = Variable<String>(ext);
    map['has_local'] = Variable<bool>(hasLocal);
    if (!nullToAbsent || cloudFileId != null) {
      map['cloud_file_id'] = Variable<String>(cloudFileId);
    }
    if (!nullToAbsent || cloudMd5 != null) {
      map['cloud_md5'] = Variable<String>(cloudMd5);
    }
    map['created_at'] = Variable<int>(createdAt);
    map['named'] = Variable<bool>(named);
    if (!nullToAbsent || unusedAt != null) {
      map['unused_at'] = Variable<int>(unusedAt);
    }
    return map;
  }

  MediaCompanion toCompanion(bool nullToAbsent) {
    return MediaCompanion(
      id: Value(id),
      kind: Value(kind),
      ext: Value(ext),
      hasLocal: Value(hasLocal),
      cloudFileId: cloudFileId == null && nullToAbsent
          ? const Value.absent()
          : Value(cloudFileId),
      cloudMd5: cloudMd5 == null && nullToAbsent
          ? const Value.absent()
          : Value(cloudMd5),
      createdAt: Value(createdAt),
      named: Value(named),
      unusedAt: unusedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(unusedAt),
    );
  }

  factory MediaRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MediaRow(
      id: serializer.fromJson<String>(json['id']),
      kind: serializer.fromJson<String>(json['kind']),
      ext: serializer.fromJson<String>(json['ext']),
      hasLocal: serializer.fromJson<bool>(json['hasLocal']),
      cloudFileId: serializer.fromJson<String?>(json['cloudFileId']),
      cloudMd5: serializer.fromJson<String?>(json['cloudMd5']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      named: serializer.fromJson<bool>(json['named']),
      unusedAt: serializer.fromJson<int?>(json['unusedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'kind': serializer.toJson<String>(kind),
      'ext': serializer.toJson<String>(ext),
      'hasLocal': serializer.toJson<bool>(hasLocal),
      'cloudFileId': serializer.toJson<String?>(cloudFileId),
      'cloudMd5': serializer.toJson<String?>(cloudMd5),
      'createdAt': serializer.toJson<int>(createdAt),
      'named': serializer.toJson<bool>(named),
      'unusedAt': serializer.toJson<int?>(unusedAt),
    };
  }

  MediaRow copyWith({
    String? id,
    String? kind,
    String? ext,
    bool? hasLocal,
    Value<String?> cloudFileId = const Value.absent(),
    Value<String?> cloudMd5 = const Value.absent(),
    int? createdAt,
    bool? named,
    Value<int?> unusedAt = const Value.absent(),
  }) => MediaRow(
    id: id ?? this.id,
    kind: kind ?? this.kind,
    ext: ext ?? this.ext,
    hasLocal: hasLocal ?? this.hasLocal,
    cloudFileId: cloudFileId.present ? cloudFileId.value : this.cloudFileId,
    cloudMd5: cloudMd5.present ? cloudMd5.value : this.cloudMd5,
    createdAt: createdAt ?? this.createdAt,
    named: named ?? this.named,
    unusedAt: unusedAt.present ? unusedAt.value : this.unusedAt,
  );
  MediaRow copyWithCompanion(MediaCompanion data) {
    return MediaRow(
      id: data.id.present ? data.id.value : this.id,
      kind: data.kind.present ? data.kind.value : this.kind,
      ext: data.ext.present ? data.ext.value : this.ext,
      hasLocal: data.hasLocal.present ? data.hasLocal.value : this.hasLocal,
      cloudFileId: data.cloudFileId.present
          ? data.cloudFileId.value
          : this.cloudFileId,
      cloudMd5: data.cloudMd5.present ? data.cloudMd5.value : this.cloudMd5,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      named: data.named.present ? data.named.value : this.named,
      unusedAt: data.unusedAt.present ? data.unusedAt.value : this.unusedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MediaRow(')
          ..write('id: $id, ')
          ..write('kind: $kind, ')
          ..write('ext: $ext, ')
          ..write('hasLocal: $hasLocal, ')
          ..write('cloudFileId: $cloudFileId, ')
          ..write('cloudMd5: $cloudMd5, ')
          ..write('createdAt: $createdAt, ')
          ..write('named: $named, ')
          ..write('unusedAt: $unusedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    kind,
    ext,
    hasLocal,
    cloudFileId,
    cloudMd5,
    createdAt,
    named,
    unusedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MediaRow &&
          other.id == this.id &&
          other.kind == this.kind &&
          other.ext == this.ext &&
          other.hasLocal == this.hasLocal &&
          other.cloudFileId == this.cloudFileId &&
          other.cloudMd5 == this.cloudMd5 &&
          other.createdAt == this.createdAt &&
          other.named == this.named &&
          other.unusedAt == this.unusedAt);
}

class MediaCompanion extends UpdateCompanion<MediaRow> {
  final Value<String> id;
  final Value<String> kind;
  final Value<String> ext;
  final Value<bool> hasLocal;
  final Value<String?> cloudFileId;
  final Value<String?> cloudMd5;
  final Value<int> createdAt;
  final Value<bool> named;
  final Value<int?> unusedAt;
  final Value<int> rowid;
  const MediaCompanion({
    this.id = const Value.absent(),
    this.kind = const Value.absent(),
    this.ext = const Value.absent(),
    this.hasLocal = const Value.absent(),
    this.cloudFileId = const Value.absent(),
    this.cloudMd5 = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.named = const Value.absent(),
    this.unusedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  MediaCompanion.insert({
    required String id,
    required String kind,
    required String ext,
    this.hasLocal = const Value.absent(),
    this.cloudFileId = const Value.absent(),
    this.cloudMd5 = const Value.absent(),
    required int createdAt,
    this.named = const Value.absent(),
    this.unusedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       kind = Value(kind),
       ext = Value(ext),
       createdAt = Value(createdAt);
  static Insertable<MediaRow> custom({
    Expression<String>? id,
    Expression<String>? kind,
    Expression<String>? ext,
    Expression<bool>? hasLocal,
    Expression<String>? cloudFileId,
    Expression<String>? cloudMd5,
    Expression<int>? createdAt,
    Expression<bool>? named,
    Expression<int>? unusedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (kind != null) 'kind': kind,
      if (ext != null) 'ext': ext,
      if (hasLocal != null) 'has_local': hasLocal,
      if (cloudFileId != null) 'cloud_file_id': cloudFileId,
      if (cloudMd5 != null) 'cloud_md5': cloudMd5,
      if (createdAt != null) 'created_at': createdAt,
      if (named != null) 'named': named,
      if (unusedAt != null) 'unused_at': unusedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  MediaCompanion copyWith({
    Value<String>? id,
    Value<String>? kind,
    Value<String>? ext,
    Value<bool>? hasLocal,
    Value<String?>? cloudFileId,
    Value<String?>? cloudMd5,
    Value<int>? createdAt,
    Value<bool>? named,
    Value<int?>? unusedAt,
    Value<int>? rowid,
  }) {
    return MediaCompanion(
      id: id ?? this.id,
      kind: kind ?? this.kind,
      ext: ext ?? this.ext,
      hasLocal: hasLocal ?? this.hasLocal,
      cloudFileId: cloudFileId ?? this.cloudFileId,
      cloudMd5: cloudMd5 ?? this.cloudMd5,
      createdAt: createdAt ?? this.createdAt,
      named: named ?? this.named,
      unusedAt: unusedAt ?? this.unusedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (ext.present) {
      map['ext'] = Variable<String>(ext.value);
    }
    if (hasLocal.present) {
      map['has_local'] = Variable<bool>(hasLocal.value);
    }
    if (cloudFileId.present) {
      map['cloud_file_id'] = Variable<String>(cloudFileId.value);
    }
    if (cloudMd5.present) {
      map['cloud_md5'] = Variable<String>(cloudMd5.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (named.present) {
      map['named'] = Variable<bool>(named.value);
    }
    if (unusedAt.present) {
      map['unused_at'] = Variable<int>(unusedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MediaCompanion(')
          ..write('id: $id, ')
          ..write('kind: $kind, ')
          ..write('ext: $ext, ')
          ..write('hasLocal: $hasLocal, ')
          ..write('cloudFileId: $cloudFileId, ')
          ..write('cloudMd5: $cloudMd5, ')
          ..write('createdAt: $createdAt, ')
          ..write('named: $named, ')
          ..write('unusedAt: $unusedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SettingsTable extends Settings
    with TableInfo<$SettingsTable, SettingRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SettingsTable(this.attachedDatabase, [this._alias]);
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
  static const String $name = 'settings';
  @override
  VerificationContext validateIntegrity(
    Insertable<SettingRow> instance, {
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
  SettingRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SettingRow(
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
  $SettingsTable createAlias(String alias) {
    return $SettingsTable(attachedDatabase, alias);
  }
}

class SettingRow extends DataClass implements Insertable<SettingRow> {
  final String key;
  final String value;
  const SettingRow({required this.key, required this.value});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    map['value'] = Variable<String>(value);
    return map;
  }

  SettingsCompanion toCompanion(bool nullToAbsent) {
    return SettingsCompanion(key: Value(key), value: Value(value));
  }

  factory SettingRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SettingRow(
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

  SettingRow copyWith({String? key, String? value}) =>
      SettingRow(key: key ?? this.key, value: value ?? this.value);
  SettingRow copyWithCompanion(SettingsCompanion data) {
    return SettingRow(
      key: data.key.present ? data.key.value : this.key,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SettingRow(')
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
      (other is SettingRow &&
          other.key == this.key &&
          other.value == this.value);
}

class SettingsCompanion extends UpdateCompanion<SettingRow> {
  final Value<String> key;
  final Value<String> value;
  final Value<int> rowid;
  const SettingsCompanion({
    this.key = const Value.absent(),
    this.value = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SettingsCompanion.insert({
    required String key,
    required String value,
    this.rowid = const Value.absent(),
  }) : key = Value(key),
       value = Value(value);
  static Insertable<SettingRow> custom({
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

  SettingsCompanion copyWith({
    Value<String>? key,
    Value<String>? value,
    Value<int>? rowid,
  }) {
    return SettingsCompanion(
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
    return (StringBuffer('SettingsCompanion(')
          ..write('key: $key, ')
          ..write('value: $value, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDb extends GeneratedDatabase {
  _$AppDb(QueryExecutor e) : super(e);
  $AppDbManager get managers => $AppDbManager(this);
  late final $NotesTable notes = $NotesTable(this);
  late final $NotebooksTable notebooks = $NotebooksTable(this);
  late final $DraftsTable drafts = $DraftsTable(this);
  late final $MediaTable media = $MediaTable(this);
  late final $SettingsTable settings = $SettingsTable(this);
  late final Index notesUpdated = Index(
    'notes_updated',
    'CREATE INDEX notes_updated ON notes (updated_at)',
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    notes,
    notebooks,
    drafts,
    media,
    settings,
    notesUpdated,
  ];
}

typedef $$NotesTableCreateCompanionBuilder = NotesCompanion Function({
  required String id,
  required String notebookId,
  required String title,
  required String body,
  required String bodyPlain,
  Value<String> media,
  Value<bool> unknown,
  required int createdAt,
  required int updatedAt,
  required String contentRev,
  Value<String?> cloudContentRev,
  Value<bool> starred,
  Value<String> tags,
  Value<int?> remindAt,
  Value<int?> trashedAt,
  Value<bool> deleted,
  required int metaAt,
  required String metaRev,
  Value<String?> cloudMetaRev,
  Value<int> rowid,
});
typedef $$NotesTableUpdateCompanionBuilder = NotesCompanion Function({
  Value<String> id,
  Value<String> notebookId,
  Value<String> title,
  Value<String> body,
  Value<String> bodyPlain,
  Value<String> media,
  Value<bool> unknown,
  Value<int> createdAt,
  Value<int> updatedAt,
  Value<String> contentRev,
  Value<String?> cloudContentRev,
  Value<bool> starred,
  Value<String> tags,
  Value<int?> remindAt,
  Value<int?> trashedAt,
  Value<bool> deleted,
  Value<int> metaAt,
  Value<String> metaRev,
  Value<String?> cloudMetaRev,
  Value<int> rowid,
});

class $$NotesTableFilterComposer extends Composer<_$AppDb, $NotesTable> {
  $$NotesTableFilterComposer({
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

  ColumnFilters<String> get notebookId => $composableBuilder(
    column: $table.notebookId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get body => $composableBuilder(
    column: $table.body,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get bodyPlain => $composableBuilder(
    column: $table.bodyPlain,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get media => $composableBuilder(
    column: $table.media,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get unknown => $composableBuilder(
    column: $table.unknown,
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

  ColumnFilters<String> get contentRev => $composableBuilder(
    column: $table.contentRev,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get cloudContentRev => $composableBuilder(
    column: $table.cloudContentRev,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get starred => $composableBuilder(
    column: $table.starred,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get tags => $composableBuilder(
    column: $table.tags,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get remindAt => $composableBuilder(
    column: $table.remindAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get trashedAt => $composableBuilder(
    column: $table.trashedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get deleted => $composableBuilder(
    column: $table.deleted,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get metaAt => $composableBuilder(
    column: $table.metaAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get metaRev => $composableBuilder(
    column: $table.metaRev,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get cloudMetaRev => $composableBuilder(
    column: $table.cloudMetaRev,
    builder: (column) => ColumnFilters(column),
  );
}

class $$NotesTableOrderingComposer extends Composer<_$AppDb, $NotesTable> {
  $$NotesTableOrderingComposer({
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

  ColumnOrderings<String> get notebookId => $composableBuilder(
    column: $table.notebookId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get body => $composableBuilder(
    column: $table.body,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get bodyPlain => $composableBuilder(
    column: $table.bodyPlain,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get media => $composableBuilder(
    column: $table.media,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get unknown => $composableBuilder(
    column: $table.unknown,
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

  ColumnOrderings<String> get contentRev => $composableBuilder(
    column: $table.contentRev,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get cloudContentRev => $composableBuilder(
    column: $table.cloudContentRev,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get starred => $composableBuilder(
    column: $table.starred,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get tags => $composableBuilder(
    column: $table.tags,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get remindAt => $composableBuilder(
    column: $table.remindAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get trashedAt => $composableBuilder(
    column: $table.trashedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get deleted => $composableBuilder(
    column: $table.deleted,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get metaAt => $composableBuilder(
    column: $table.metaAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get metaRev => $composableBuilder(
    column: $table.metaRev,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get cloudMetaRev => $composableBuilder(
    column: $table.cloudMetaRev,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$NotesTableAnnotationComposer extends Composer<_$AppDb, $NotesTable> {
  $$NotesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get notebookId => $composableBuilder(
    column: $table.notebookId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get body =>
      $composableBuilder(column: $table.body, builder: (column) => column);

  GeneratedColumn<String> get bodyPlain =>
      $composableBuilder(column: $table.bodyPlain, builder: (column) => column);

  GeneratedColumn<String> get media =>
      $composableBuilder(column: $table.media, builder: (column) => column);

  GeneratedColumn<bool> get unknown =>
      $composableBuilder(column: $table.unknown, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<String> get contentRev => $composableBuilder(
    column: $table.contentRev,
    builder: (column) => column,
  );

  GeneratedColumn<String> get cloudContentRev => $composableBuilder(
    column: $table.cloudContentRev,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get starred =>
      $composableBuilder(column: $table.starred, builder: (column) => column);

  GeneratedColumn<String> get tags =>
      $composableBuilder(column: $table.tags, builder: (column) => column);

  GeneratedColumn<int> get remindAt =>
      $composableBuilder(column: $table.remindAt, builder: (column) => column);

  GeneratedColumn<int> get trashedAt =>
      $composableBuilder(column: $table.trashedAt, builder: (column) => column);

  GeneratedColumn<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => column);

  GeneratedColumn<int> get metaAt =>
      $composableBuilder(column: $table.metaAt, builder: (column) => column);

  GeneratedColumn<String> get metaRev =>
      $composableBuilder(column: $table.metaRev, builder: (column) => column);

  GeneratedColumn<String> get cloudMetaRev => $composableBuilder(
    column: $table.cloudMetaRev,
    builder: (column) => column,
  );
}

class $$NotesTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $NotesTable,
          NoteRow,
          $$NotesTableFilterComposer,
          $$NotesTableOrderingComposer,
          $$NotesTableAnnotationComposer,
          $$NotesTableCreateCompanionBuilder,
          $$NotesTableUpdateCompanionBuilder,
          (NoteRow, BaseReferences<_$AppDb, $NotesTable, NoteRow>),
          NoteRow,
          PrefetchHooks Function()
        > {
  $$NotesTableTableManager(_$AppDb db, $NotesTable table)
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
                Value<String> id = const Value.absent(),
                Value<String> notebookId = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> body = const Value.absent(),
                Value<String> bodyPlain = const Value.absent(),
                Value<String> media = const Value.absent(),
                Value<bool> unknown = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<String> contentRev = const Value.absent(),
                Value<String?> cloudContentRev = const Value.absent(),
                Value<bool> starred = const Value.absent(),
                Value<String> tags = const Value.absent(),
                Value<int?> remindAt = const Value.absent(),
                Value<int?> trashedAt = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                Value<int> metaAt = const Value.absent(),
                Value<String> metaRev = const Value.absent(),
                Value<String?> cloudMetaRev = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => NotesCompanion(
                id: id,
                notebookId: notebookId,
                title: title,
                body: body,
                bodyPlain: bodyPlain,
                media: media,
                unknown: unknown,
                createdAt: createdAt,
                updatedAt: updatedAt,
                contentRev: contentRev,
                cloudContentRev: cloudContentRev,
                starred: starred,
                tags: tags,
                remindAt: remindAt,
                trashedAt: trashedAt,
                deleted: deleted,
                metaAt: metaAt,
                metaRev: metaRev,
                cloudMetaRev: cloudMetaRev,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String notebookId,
                required String title,
                required String body,
                required String bodyPlain,
                Value<String> media = const Value.absent(),
                Value<bool> unknown = const Value.absent(),
                required int createdAt,
                required int updatedAt,
                required String contentRev,
                Value<String?> cloudContentRev = const Value.absent(),
                Value<bool> starred = const Value.absent(),
                Value<String> tags = const Value.absent(),
                Value<int?> remindAt = const Value.absent(),
                Value<int?> trashedAt = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                required int metaAt,
                required String metaRev,
                Value<String?> cloudMetaRev = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => NotesCompanion.insert(
                id: id,
                notebookId: notebookId,
                title: title,
                body: body,
                bodyPlain: bodyPlain,
                media: media,
                unknown: unknown,
                createdAt: createdAt,
                updatedAt: updatedAt,
                contentRev: contentRev,
                cloudContentRev: cloudContentRev,
                starred: starred,
                tags: tags,
                remindAt: remindAt,
                trashedAt: trashedAt,
                deleted: deleted,
                metaAt: metaAt,
                metaRev: metaRev,
                cloudMetaRev: cloudMetaRev,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$NotesTable, NoteRow>(table),
                  BaseReferences<_$AppDb, $NotesTable, NoteRow>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$NotesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $NotesTable,
      NoteRow,
      $$NotesTableFilterComposer,
      $$NotesTableOrderingComposer,
      $$NotesTableAnnotationComposer,
      $$NotesTableCreateCompanionBuilder,
      $$NotesTableUpdateCompanionBuilder,
      (NoteRow, BaseReferences<_$AppDb, $NotesTable, NoteRow>),
      NoteRow,
      PrefetchHooks Function()
    >;
typedef $$NotebooksTableCreateCompanionBuilder = NotebooksCompanion Function({
  required String id,
  required String name,
  Value<bool> starred,
  Value<bool> deleted,
  required int createdAt,
  required int changedAt,
  required String rev,
  Value<String?> cloudRev,
  Value<int> rowid,
});
typedef $$NotebooksTableUpdateCompanionBuilder = NotebooksCompanion Function({
  Value<String> id,
  Value<String> name,
  Value<bool> starred,
  Value<bool> deleted,
  Value<int> createdAt,
  Value<int> changedAt,
  Value<String> rev,
  Value<String?> cloudRev,
  Value<int> rowid,
});

class $$NotebooksTableFilterComposer
    extends Composer<_$AppDb, $NotebooksTable> {
  $$NotebooksTableFilterComposer({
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

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get starred => $composableBuilder(
    column: $table.starred,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get deleted => $composableBuilder(
    column: $table.deleted,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get changedAt => $composableBuilder(
    column: $table.changedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get rev => $composableBuilder(
    column: $table.rev,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get cloudRev => $composableBuilder(
    column: $table.cloudRev,
    builder: (column) => ColumnFilters(column),
  );
}

class $$NotebooksTableOrderingComposer
    extends Composer<_$AppDb, $NotebooksTable> {
  $$NotebooksTableOrderingComposer({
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

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get starred => $composableBuilder(
    column: $table.starred,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get deleted => $composableBuilder(
    column: $table.deleted,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get changedAt => $composableBuilder(
    column: $table.changedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get rev => $composableBuilder(
    column: $table.rev,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get cloudRev => $composableBuilder(
    column: $table.cloudRev,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$NotebooksTableAnnotationComposer
    extends Composer<_$AppDb, $NotebooksTable> {
  $$NotebooksTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<bool> get starred =>
      $composableBuilder(column: $table.starred, builder: (column) => column);

  GeneratedColumn<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get changedAt =>
      $composableBuilder(column: $table.changedAt, builder: (column) => column);

  GeneratedColumn<String> get rev =>
      $composableBuilder(column: $table.rev, builder: (column) => column);

  GeneratedColumn<String> get cloudRev =>
      $composableBuilder(column: $table.cloudRev, builder: (column) => column);
}

class $$NotebooksTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $NotebooksTable,
          NotebookRow,
          $$NotebooksTableFilterComposer,
          $$NotebooksTableOrderingComposer,
          $$NotebooksTableAnnotationComposer,
          $$NotebooksTableCreateCompanionBuilder,
          $$NotebooksTableUpdateCompanionBuilder,
          (NotebookRow, BaseReferences<_$AppDb, $NotebooksTable, NotebookRow>),
          NotebookRow,
          PrefetchHooks Function()
        > {
  $$NotebooksTableTableManager(_$AppDb db, $NotebooksTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$NotebooksTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$NotebooksTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$NotebooksTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<bool> starred = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> changedAt = const Value.absent(),
                Value<String> rev = const Value.absent(),
                Value<String?> cloudRev = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => NotebooksCompanion(
                id: id,
                name: name,
                starred: starred,
                deleted: deleted,
                createdAt: createdAt,
                changedAt: changedAt,
                rev: rev,
                cloudRev: cloudRev,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                Value<bool> starred = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                required int createdAt,
                required int changedAt,
                required String rev,
                Value<String?> cloudRev = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => NotebooksCompanion.insert(
                id: id,
                name: name,
                starred: starred,
                deleted: deleted,
                createdAt: createdAt,
                changedAt: changedAt,
                rev: rev,
                cloudRev: cloudRev,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$NotebooksTable, NotebookRow>(table),
                  BaseReferences<_$AppDb, $NotebooksTable, NotebookRow>(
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

typedef $$NotebooksTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $NotebooksTable,
      NotebookRow,
      $$NotebooksTableFilterComposer,
      $$NotebooksTableOrderingComposer,
      $$NotebooksTableAnnotationComposer,
      $$NotebooksTableCreateCompanionBuilder,
      $$NotebooksTableUpdateCompanionBuilder,
      (NotebookRow, BaseReferences<_$AppDb, $NotebooksTable, NotebookRow>),
      NotebookRow,
      PrefetchHooks Function()
    >;
typedef $$DraftsTableCreateCompanionBuilder = DraftsCompanion Function({
  required String key,
  Value<String?> noteId,
  required String notebookId,
  required String title,
  required String body,
  Value<String> media,
  Value<String?> baseRev,
  required int updatedAt,
  Value<int> rowid,
});
typedef $$DraftsTableUpdateCompanionBuilder = DraftsCompanion Function({
  Value<String> key,
  Value<String?> noteId,
  Value<String> notebookId,
  Value<String> title,
  Value<String> body,
  Value<String> media,
  Value<String?> baseRev,
  Value<int> updatedAt,
  Value<int> rowid,
});

class $$DraftsTableFilterComposer extends Composer<_$AppDb, $DraftsTable> {
  $$DraftsTableFilterComposer({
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

  ColumnFilters<String> get noteId => $composableBuilder(
    column: $table.noteId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get notebookId => $composableBuilder(
    column: $table.notebookId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get body => $composableBuilder(
    column: $table.body,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get media => $composableBuilder(
    column: $table.media,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get baseRev => $composableBuilder(
    column: $table.baseRev,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$DraftsTableOrderingComposer extends Composer<_$AppDb, $DraftsTable> {
  $$DraftsTableOrderingComposer({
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

  ColumnOrderings<String> get noteId => $composableBuilder(
    column: $table.noteId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get notebookId => $composableBuilder(
    column: $table.notebookId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get body => $composableBuilder(
    column: $table.body,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get media => $composableBuilder(
    column: $table.media,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get baseRev => $composableBuilder(
    column: $table.baseRev,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$DraftsTableAnnotationComposer extends Composer<_$AppDb, $DraftsTable> {
  $$DraftsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<String> get noteId =>
      $composableBuilder(column: $table.noteId, builder: (column) => column);

  GeneratedColumn<String> get notebookId => $composableBuilder(
    column: $table.notebookId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get body =>
      $composableBuilder(column: $table.body, builder: (column) => column);

  GeneratedColumn<String> get media =>
      $composableBuilder(column: $table.media, builder: (column) => column);

  GeneratedColumn<String> get baseRev =>
      $composableBuilder(column: $table.baseRev, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$DraftsTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $DraftsTable,
          DraftRow,
          $$DraftsTableFilterComposer,
          $$DraftsTableOrderingComposer,
          $$DraftsTableAnnotationComposer,
          $$DraftsTableCreateCompanionBuilder,
          $$DraftsTableUpdateCompanionBuilder,
          (DraftRow, BaseReferences<_$AppDb, $DraftsTable, DraftRow>),
          DraftRow,
          PrefetchHooks Function()
        > {
  $$DraftsTableTableManager(_$AppDb db, $DraftsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$DraftsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$DraftsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$DraftsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> key = const Value.absent(),
                Value<String?> noteId = const Value.absent(),
                Value<String> notebookId = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> body = const Value.absent(),
                Value<String> media = const Value.absent(),
                Value<String?> baseRev = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => DraftsCompanion(
                key: key,
                noteId: noteId,
                notebookId: notebookId,
                title: title,
                body: body,
                media: media,
                baseRev: baseRev,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String key,
                Value<String?> noteId = const Value.absent(),
                required String notebookId,
                required String title,
                required String body,
                Value<String> media = const Value.absent(),
                Value<String?> baseRev = const Value.absent(),
                required int updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => DraftsCompanion.insert(
                key: key,
                noteId: noteId,
                notebookId: notebookId,
                title: title,
                body: body,
                media: media,
                baseRev: baseRev,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$DraftsTable, DraftRow>(table),
                  BaseReferences<_$AppDb, $DraftsTable, DraftRow>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$DraftsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $DraftsTable,
      DraftRow,
      $$DraftsTableFilterComposer,
      $$DraftsTableOrderingComposer,
      $$DraftsTableAnnotationComposer,
      $$DraftsTableCreateCompanionBuilder,
      $$DraftsTableUpdateCompanionBuilder,
      (DraftRow, BaseReferences<_$AppDb, $DraftsTable, DraftRow>),
      DraftRow,
      PrefetchHooks Function()
    >;
typedef $$MediaTableCreateCompanionBuilder = MediaCompanion Function({
  required String id,
  required String kind,
  required String ext,
  Value<bool> hasLocal,
  Value<String?> cloudFileId,
  Value<String?> cloudMd5,
  required int createdAt,
  Value<bool> named,
  Value<int?> unusedAt,
  Value<int> rowid,
});
typedef $$MediaTableUpdateCompanionBuilder = MediaCompanion Function({
  Value<String> id,
  Value<String> kind,
  Value<String> ext,
  Value<bool> hasLocal,
  Value<String?> cloudFileId,
  Value<String?> cloudMd5,
  Value<int> createdAt,
  Value<bool> named,
  Value<int?> unusedAt,
  Value<int> rowid,
});

class $$MediaTableFilterComposer extends Composer<_$AppDb, $MediaTable> {
  $$MediaTableFilterComposer({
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

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ext => $composableBuilder(
    column: $table.ext,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get hasLocal => $composableBuilder(
    column: $table.hasLocal,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get cloudFileId => $composableBuilder(
    column: $table.cloudFileId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get cloudMd5 => $composableBuilder(
    column: $table.cloudMd5,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get named => $composableBuilder(
    column: $table.named,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get unusedAt => $composableBuilder(
    column: $table.unusedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$MediaTableOrderingComposer extends Composer<_$AppDb, $MediaTable> {
  $$MediaTableOrderingComposer({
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

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ext => $composableBuilder(
    column: $table.ext,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get hasLocal => $composableBuilder(
    column: $table.hasLocal,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get cloudFileId => $composableBuilder(
    column: $table.cloudFileId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get cloudMd5 => $composableBuilder(
    column: $table.cloudMd5,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get named => $composableBuilder(
    column: $table.named,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get unusedAt => $composableBuilder(
    column: $table.unusedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$MediaTableAnnotationComposer extends Composer<_$AppDb, $MediaTable> {
  $$MediaTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<String> get ext =>
      $composableBuilder(column: $table.ext, builder: (column) => column);

  GeneratedColumn<bool> get hasLocal =>
      $composableBuilder(column: $table.hasLocal, builder: (column) => column);

  GeneratedColumn<String> get cloudFileId => $composableBuilder(
    column: $table.cloudFileId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get cloudMd5 =>
      $composableBuilder(column: $table.cloudMd5, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<bool> get named =>
      $composableBuilder(column: $table.named, builder: (column) => column);

  GeneratedColumn<int> get unusedAt =>
      $composableBuilder(column: $table.unusedAt, builder: (column) => column);
}

class $$MediaTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $MediaTable,
          MediaRow,
          $$MediaTableFilterComposer,
          $$MediaTableOrderingComposer,
          $$MediaTableAnnotationComposer,
          $$MediaTableCreateCompanionBuilder,
          $$MediaTableUpdateCompanionBuilder,
          (MediaRow, BaseReferences<_$AppDb, $MediaTable, MediaRow>),
          MediaRow,
          PrefetchHooks Function()
        > {
  $$MediaTableTableManager(_$AppDb db, $MediaTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MediaTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MediaTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MediaTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<String> ext = const Value.absent(),
                Value<bool> hasLocal = const Value.absent(),
                Value<String?> cloudFileId = const Value.absent(),
                Value<String?> cloudMd5 = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<bool> named = const Value.absent(),
                Value<int?> unusedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MediaCompanion(
                id: id,
                kind: kind,
                ext: ext,
                hasLocal: hasLocal,
                cloudFileId: cloudFileId,
                cloudMd5: cloudMd5,
                createdAt: createdAt,
                named: named,
                unusedAt: unusedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String kind,
                required String ext,
                Value<bool> hasLocal = const Value.absent(),
                Value<String?> cloudFileId = const Value.absent(),
                Value<String?> cloudMd5 = const Value.absent(),
                required int createdAt,
                Value<bool> named = const Value.absent(),
                Value<int?> unusedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MediaCompanion.insert(
                id: id,
                kind: kind,
                ext: ext,
                hasLocal: hasLocal,
                cloudFileId: cloudFileId,
                cloudMd5: cloudMd5,
                createdAt: createdAt,
                named: named,
                unusedAt: unusedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$MediaTable, MediaRow>(table),
                  BaseReferences<_$AppDb, $MediaTable, MediaRow>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$MediaTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $MediaTable,
      MediaRow,
      $$MediaTableFilterComposer,
      $$MediaTableOrderingComposer,
      $$MediaTableAnnotationComposer,
      $$MediaTableCreateCompanionBuilder,
      $$MediaTableUpdateCompanionBuilder,
      (MediaRow, BaseReferences<_$AppDb, $MediaTable, MediaRow>),
      MediaRow,
      PrefetchHooks Function()
    >;
typedef $$SettingsTableCreateCompanionBuilder = SettingsCompanion Function({
  required String key,
  required String value,
  Value<int> rowid,
});
typedef $$SettingsTableUpdateCompanionBuilder = SettingsCompanion Function({
  Value<String> key,
  Value<String> value,
  Value<int> rowid,
});

class $$SettingsTableFilterComposer extends Composer<_$AppDb, $SettingsTable> {
  $$SettingsTableFilterComposer({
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

class $$SettingsTableOrderingComposer
    extends Composer<_$AppDb, $SettingsTable> {
  $$SettingsTableOrderingComposer({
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

class $$SettingsTableAnnotationComposer
    extends Composer<_$AppDb, $SettingsTable> {
  $$SettingsTableAnnotationComposer({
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

class $$SettingsTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $SettingsTable,
          SettingRow,
          $$SettingsTableFilterComposer,
          $$SettingsTableOrderingComposer,
          $$SettingsTableAnnotationComposer,
          $$SettingsTableCreateCompanionBuilder,
          $$SettingsTableUpdateCompanionBuilder,
          (SettingRow, BaseReferences<_$AppDb, $SettingsTable, SettingRow>),
          SettingRow,
          PrefetchHooks Function()
        > {
  $$SettingsTableTableManager(_$AppDb db, $SettingsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SettingsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SettingsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SettingsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> key = const Value.absent(),
            Value<String> value = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) => SettingsCompanion(key: key, value: value, rowid: rowid),
          createCompanionCallback: ({
            required String key,
            required String value,
            Value<int> rowid = const Value.absent(),
          }) => SettingsCompanion.insert(key: key, value: value, rowid: rowid),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SettingsTable, SettingRow>(table),
                  BaseReferences<_$AppDb, $SettingsTable, SettingRow>(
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

typedef $$SettingsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $SettingsTable,
      SettingRow,
      $$SettingsTableFilterComposer,
      $$SettingsTableOrderingComposer,
      $$SettingsTableAnnotationComposer,
      $$SettingsTableCreateCompanionBuilder,
      $$SettingsTableUpdateCompanionBuilder,
      (SettingRow, BaseReferences<_$AppDb, $SettingsTable, SettingRow>),
      SettingRow,
      PrefetchHooks Function()
    >;

class $AppDbManager {
  final _$AppDb _db;
  $AppDbManager(this._db);
  $$NotesTableTableManager get notes =>
      $$NotesTableTableManager(_db, _db.notes);
  $$NotebooksTableTableManager get notebooks =>
      $$NotebooksTableTableManager(_db, _db.notebooks);
  $$DraftsTableTableManager get drafts =>
      $$DraftsTableTableManager(_db, _db.drafts);
  $$MediaTableTableManager get media =>
      $$MediaTableTableManager(_db, _db.media);
  $$SettingsTableTableManager get settings =>
      $$SettingsTableTableManager(_db, _db.settings);
}
