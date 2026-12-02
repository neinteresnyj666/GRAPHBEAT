// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'project_database.dart';

// ignore_for_file: type=lint
class $ProjectsTable extends Projects with TableInfo<$ProjectsTable, Project> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ProjectsTable(this.attachedDatabase, [this._alias]);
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
  static const VerificationMeta _tempoMeta = const VerificationMeta('tempo');
  @override
  late final GeneratedColumn<int> tempo = GeneratedColumn<int>(
    'tempo',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _gridMeta = const VerificationMeta('grid');
  @override
  late final GeneratedColumn<String> grid = GeneratedColumn<String>(
    'grid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('sixteenth'),
  );
  static const VerificationMeta _tempoRegionsMeta = const VerificationMeta(
    'tempoRegions',
  );
  @override
  late final GeneratedColumn<String> tempoRegions = GeneratedColumn<String>(
    'tempo_regions',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  static const VerificationMeta _kitMeta = const VerificationMeta('kit');
  @override
  late final GeneratedColumn<String> kit = GeneratedColumn<String>(
    'kit',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  static const VerificationMeta _mixMeta = const VerificationMeta('mix');
  @override
  late final GeneratedColumn<String> mix = GeneratedColumn<String>(
    'mix',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('{}'),
  );
  static const VerificationMeta _samplesMeta = const VerificationMeta(
    'samples',
  );
  @override
  late final GeneratedColumn<String> samples = GeneratedColumn<String>(
    'samples',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('{}'),
  );
  static const VerificationMeta _variationsMeta = const VerificationMeta(
    'variations',
  );
  @override
  late final GeneratedColumn<String> variations = GeneratedColumn<String>(
    'variations',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  static const VerificationMeta _favoriteMeta = const VerificationMeta(
    'favorite',
  );
  @override
  late final GeneratedColumn<bool> favorite = GeneratedColumn<bool>(
    'favorite',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("favorite" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _collectionMeta = const VerificationMeta(
    'collection',
  );
  @override
  late final GeneratedColumn<String> collection = GeneratedColumn<String>(
    'collection',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _styleMeta = const VerificationMeta('style');
  @override
  late final GeneratedColumn<String> style = GeneratedColumn<String>(
    'style',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _difficultyMeta = const VerificationMeta(
    'difficulty',
  );
  @override
  late final GeneratedColumn<int> difficulty = GeneratedColumn<int>(
    'difficulty',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdMeta = const VerificationMeta(
    'created',
  );
  @override
  late final GeneratedColumn<DateTime> created = GeneratedColumn<DateTime>(
    'created',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _modifiedMeta = const VerificationMeta(
    'modified',
  );
  @override
  late final GeneratedColumn<DateTime> modified = GeneratedColumn<DateTime>(
    'modified',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _revisionMeta = const VerificationMeta(
    'revision',
  );
  @override
  late final GeneratedColumn<int> revision = GeneratedColumn<int>(
    'revision',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    tempo,
    grid,
    tempoRegions,
    kit,
    mix,
    samples,
    variations,
    favorite,
    collection,
    style,
    difficulty,
    created,
    modified,
    revision,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'projects';
  @override
  VerificationContext validateIntegrity(
    Insertable<Project> instance, {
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
    if (data.containsKey('tempo')) {
      context.handle(
        _tempoMeta,
        tempo.isAcceptableOrUnknown(data['tempo']!, _tempoMeta),
      );
    } else if (isInserting) {
      context.missing(_tempoMeta);
    }
    if (data.containsKey('grid')) {
      context.handle(
        _gridMeta,
        grid.isAcceptableOrUnknown(data['grid']!, _gridMeta),
      );
    }
    if (data.containsKey('tempo_regions')) {
      context.handle(
        _tempoRegionsMeta,
        tempoRegions.isAcceptableOrUnknown(
          data['tempo_regions']!,
          _tempoRegionsMeta,
        ),
      );
    }
    if (data.containsKey('kit')) {
      context.handle(
        _kitMeta,
        kit.isAcceptableOrUnknown(data['kit']!, _kitMeta),
      );
    }
    if (data.containsKey('mix')) {
      context.handle(
        _mixMeta,
        mix.isAcceptableOrUnknown(data['mix']!, _mixMeta),
      );
    }
    if (data.containsKey('samples')) {
      context.handle(
        _samplesMeta,
        samples.isAcceptableOrUnknown(data['samples']!, _samplesMeta),
      );
    }
    if (data.containsKey('variations')) {
      context.handle(
        _variationsMeta,
        variations.isAcceptableOrUnknown(data['variations']!, _variationsMeta),
      );
    }
    if (data.containsKey('favorite')) {
      context.handle(
        _favoriteMeta,
        favorite.isAcceptableOrUnknown(data['favorite']!, _favoriteMeta),
      );
    }
    if (data.containsKey('collection')) {
      context.handle(
        _collectionMeta,
        collection.isAcceptableOrUnknown(data['collection']!, _collectionMeta),
      );
    }
    if (data.containsKey('style')) {
      context.handle(
        _styleMeta,
        style.isAcceptableOrUnknown(data['style']!, _styleMeta),
      );
    }
    if (data.containsKey('difficulty')) {
      context.handle(
        _difficultyMeta,
        difficulty.isAcceptableOrUnknown(data['difficulty']!, _difficultyMeta),
      );
    }
    if (data.containsKey('created')) {
      context.handle(
        _createdMeta,
        created.isAcceptableOrUnknown(data['created']!, _createdMeta),
      );
    } else if (isInserting) {
      context.missing(_createdMeta);
    }
    if (data.containsKey('modified')) {
      context.handle(
        _modifiedMeta,
        modified.isAcceptableOrUnknown(data['modified']!, _modifiedMeta),
      );
    } else if (isInserting) {
      context.missing(_modifiedMeta);
    }
    if (data.containsKey('revision')) {
      context.handle(
        _revisionMeta,
        revision.isAcceptableOrUnknown(data['revision']!, _revisionMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Project map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Project(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      tempo: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}tempo'],
      )!,
      grid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}grid'],
      )!,
      tempoRegions: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}tempo_regions'],
      )!,
      kit: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kit'],
      )!,
      mix: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}mix'],
      )!,
      samples: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}samples'],
      )!,
      variations: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}variations'],
      )!,
      favorite: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}favorite'],
      )!,
      collection: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}collection'],
      ),
      style: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}style'],
      ),
      difficulty: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}difficulty'],
      ),
      created: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created'],
      )!,
      modified: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}modified'],
      )!,
      revision: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}revision'],
      )!,
    );
  }

  @override
  $ProjectsTable createAlias(String alias) {
    return $ProjectsTable(attachedDatabase, alias);
  }
}

class Project extends DataClass implements Insertable<Project> {
  final String id;
  final String name;
  final int tempo;
  final String grid;
  final String tempoRegions;
  final String kit;
  final String mix;
  final String samples;
  final String variations;
  final bool favorite;
  final String? collection;
  final String? style;
  final int? difficulty;
  final DateTime created;
  final DateTime modified;
  final int revision;
  const Project({
    required this.id,
    required this.name,
    required this.tempo,
    required this.grid,
    required this.tempoRegions,
    required this.kit,
    required this.mix,
    required this.samples,
    required this.variations,
    required this.favorite,
    this.collection,
    this.style,
    this.difficulty,
    required this.created,
    required this.modified,
    required this.revision,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    map['tempo'] = Variable<int>(tempo);
    map['grid'] = Variable<String>(grid);
    map['tempo_regions'] = Variable<String>(tempoRegions);
    map['kit'] = Variable<String>(kit);
    map['mix'] = Variable<String>(mix);
    map['samples'] = Variable<String>(samples);
    map['variations'] = Variable<String>(variations);
    map['favorite'] = Variable<bool>(favorite);
    if (!nullToAbsent || collection != null) {
      map['collection'] = Variable<String>(collection);
    }
    if (!nullToAbsent || style != null) {
      map['style'] = Variable<String>(style);
    }
    if (!nullToAbsent || difficulty != null) {
      map['difficulty'] = Variable<int>(difficulty);
    }
    map['created'] = Variable<DateTime>(created);
    map['modified'] = Variable<DateTime>(modified);
    map['revision'] = Variable<int>(revision);
    return map;
  }

  ProjectsCompanion toCompanion(bool nullToAbsent) {
    return ProjectsCompanion(
      id: Value(id),
      name: Value(name),
      tempo: Value(tempo),
      grid: Value(grid),
      tempoRegions: Value(tempoRegions),
      kit: Value(kit),
      mix: Value(mix),
      samples: Value(samples),
      variations: Value(variations),
      favorite: Value(favorite),
      collection: collection == null && nullToAbsent
          ? const Value.absent()
          : Value(collection),
      style: style == null && nullToAbsent
          ? const Value.absent()
          : Value(style),
      difficulty: difficulty == null && nullToAbsent
          ? const Value.absent()
          : Value(difficulty),
      created: Value(created),
      modified: Value(modified),
      revision: Value(revision),
    );
  }

  factory Project.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Project(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      tempo: serializer.fromJson<int>(json['tempo']),
      grid: serializer.fromJson<String>(json['grid']),
      tempoRegions: serializer.fromJson<String>(json['tempoRegions']),
      kit: serializer.fromJson<String>(json['kit']),
      mix: serializer.fromJson<String>(json['mix']),
      samples: serializer.fromJson<String>(json['samples']),
      variations: serializer.fromJson<String>(json['variations']),
      favorite: serializer.fromJson<bool>(json['favorite']),
      collection: serializer.fromJson<String?>(json['collection']),
      style: serializer.fromJson<String?>(json['style']),
      difficulty: serializer.fromJson<int?>(json['difficulty']),
      created: serializer.fromJson<DateTime>(json['created']),
      modified: serializer.fromJson<DateTime>(json['modified']),
      revision: serializer.fromJson<int>(json['revision']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'tempo': serializer.toJson<int>(tempo),
      'grid': serializer.toJson<String>(grid),
      'tempoRegions': serializer.toJson<String>(tempoRegions),
      'kit': serializer.toJson<String>(kit),
      'mix': serializer.toJson<String>(mix),
      'samples': serializer.toJson<String>(samples),
      'variations': serializer.toJson<String>(variations),
      'favorite': serializer.toJson<bool>(favorite),
      'collection': serializer.toJson<String?>(collection),
      'style': serializer.toJson<String?>(style),
      'difficulty': serializer.toJson<int?>(difficulty),
      'created': serializer.toJson<DateTime>(created),
      'modified': serializer.toJson<DateTime>(modified),
      'revision': serializer.toJson<int>(revision),
    };
  }

  Project copyWith({
    String? id,
    String? name,
    int? tempo,
    String? grid,
    String? tempoRegions,
    String? kit,
    String? mix,
    String? samples,
    String? variations,
    bool? favorite,
    Value<String?> collection = const Value.absent(),
    Value<String?> style = const Value.absent(),
    Value<int?> difficulty = const Value.absent(),
    DateTime? created,
    DateTime? modified,
    int? revision,
  }) => Project(
    id: id ?? this.id,
    name: name ?? this.name,
    tempo: tempo ?? this.tempo,
    grid: grid ?? this.grid,
    tempoRegions: tempoRegions ?? this.tempoRegions,
    kit: kit ?? this.kit,
    mix: mix ?? this.mix,
    samples: samples ?? this.samples,
    variations: variations ?? this.variations,
    favorite: favorite ?? this.favorite,
    collection: collection.present ? collection.value : this.collection,
    style: style.present ? style.value : this.style,
    difficulty: difficulty.present ? difficulty.value : this.difficulty,
    created: created ?? this.created,
    modified: modified ?? this.modified,
    revision: revision ?? this.revision,
  );
  Project copyWithCompanion(ProjectsCompanion data) {
    return Project(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      tempo: data.tempo.present ? data.tempo.value : this.tempo,
      grid: data.grid.present ? data.grid.value : this.grid,
      tempoRegions: data.tempoRegions.present
          ? data.tempoRegions.value
          : this.tempoRegions,
      kit: data.kit.present ? data.kit.value : this.kit,
      mix: data.mix.present ? data.mix.value : this.mix,
      samples: data.samples.present ? data.samples.value : this.samples,
      variations: data.variations.present
          ? data.variations.value
          : this.variations,
      favorite: data.favorite.present ? data.favorite.value : this.favorite,
      collection: data.collection.present
          ? data.collection.value
          : this.collection,
      style: data.style.present ? data.style.value : this.style,
      difficulty: data.difficulty.present
          ? data.difficulty.value
          : this.difficulty,
      created: data.created.present ? data.created.value : this.created,
      modified: data.modified.present ? data.modified.value : this.modified,
      revision: data.revision.present ? data.revision.value : this.revision,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Project(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('tempo: $tempo, ')
          ..write('grid: $grid, ')
          ..write('tempoRegions: $tempoRegions, ')
          ..write('kit: $kit, ')
          ..write('mix: $mix, ')
          ..write('samples: $samples, ')
          ..write('variations: $variations, ')
          ..write('favorite: $favorite, ')
          ..write('collection: $collection, ')
          ..write('style: $style, ')
          ..write('difficulty: $difficulty, ')
          ..write('created: $created, ')
          ..write('modified: $modified, ')
          ..write('revision: $revision')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    tempo,
    grid,
    tempoRegions,
    kit,
    mix,
    samples,
    variations,
    favorite,
    collection,
    style,
    difficulty,
    created,
    modified,
    revision,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Project &&
          other.id == this.id &&
          other.name == this.name &&
          other.tempo == this.tempo &&
          other.grid == this.grid &&
          other.tempoRegions == this.tempoRegions &&
          other.kit == this.kit &&
          other.mix == this.mix &&
          other.samples == this.samples &&
          other.variations == this.variations &&
          other.favorite == this.favorite &&
          other.collection == this.collection &&
          other.style == this.style &&
          other.difficulty == this.difficulty &&
          other.created == this.created &&
          other.modified == this.modified &&
          other.revision == this.revision);
}

class ProjectsCompanion extends UpdateCompanion<Project> {
  final Value<String> id;
  final Value<String> name;
  final Value<int> tempo;
  final Value<String> grid;
  final Value<String> tempoRegions;
  final Value<String> kit;
  final Value<String> mix;
  final Value<String> samples;
  final Value<String> variations;
  final Value<bool> favorite;
  final Value<String?> collection;
  final Value<String?> style;
  final Value<int?> difficulty;
  final Value<DateTime> created;
  final Value<DateTime> modified;
  final Value<int> revision;
  final Value<int> rowid;
  const ProjectsCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.tempo = const Value.absent(),
    this.grid = const Value.absent(),
    this.tempoRegions = const Value.absent(),
    this.kit = const Value.absent(),
    this.mix = const Value.absent(),
    this.samples = const Value.absent(),
    this.variations = const Value.absent(),
    this.favorite = const Value.absent(),
    this.collection = const Value.absent(),
    this.style = const Value.absent(),
    this.difficulty = const Value.absent(),
    this.created = const Value.absent(),
    this.modified = const Value.absent(),
    this.revision = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ProjectsCompanion.insert({
    required String id,
    required String name,
    required int tempo,
    this.grid = const Value.absent(),
    this.tempoRegions = const Value.absent(),
    this.kit = const Value.absent(),
    this.mix = const Value.absent(),
    this.samples = const Value.absent(),
    this.variations = const Value.absent(),
    this.favorite = const Value.absent(),
    this.collection = const Value.absent(),
    this.style = const Value.absent(),
    this.difficulty = const Value.absent(),
    required DateTime created,
    required DateTime modified,
    this.revision = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       tempo = Value(tempo),
       created = Value(created),
       modified = Value(modified);
  static Insertable<Project> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<int>? tempo,
    Expression<String>? grid,
    Expression<String>? tempoRegions,
    Expression<String>? kit,
    Expression<String>? mix,
    Expression<String>? samples,
    Expression<String>? variations,
    Expression<bool>? favorite,
    Expression<String>? collection,
    Expression<String>? style,
    Expression<int>? difficulty,
    Expression<DateTime>? created,
    Expression<DateTime>? modified,
    Expression<int>? revision,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (tempo != null) 'tempo': tempo,
      if (grid != null) 'grid': grid,
      if (tempoRegions != null) 'tempo_regions': tempoRegions,
      if (kit != null) 'kit': kit,
      if (mix != null) 'mix': mix,
      if (samples != null) 'samples': samples,
      if (variations != null) 'variations': variations,
      if (favorite != null) 'favorite': favorite,
      if (collection != null) 'collection': collection,
      if (style != null) 'style': style,
      if (difficulty != null) 'difficulty': difficulty,
      if (created != null) 'created': created,
      if (modified != null) 'modified': modified,
      if (revision != null) 'revision': revision,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ProjectsCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<int>? tempo,
    Value<String>? grid,
    Value<String>? tempoRegions,
    Value<String>? kit,
    Value<String>? mix,
    Value<String>? samples,
    Value<String>? variations,
    Value<bool>? favorite,
    Value<String?>? collection,
    Value<String?>? style,
    Value<int?>? difficulty,
    Value<DateTime>? created,
    Value<DateTime>? modified,
    Value<int>? revision,
    Value<int>? rowid,
  }) {
    return ProjectsCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      tempo: tempo ?? this.tempo,
      grid: grid ?? this.grid,
      tempoRegions: tempoRegions ?? this.tempoRegions,
      kit: kit ?? this.kit,
      mix: mix ?? this.mix,
      samples: samples ?? this.samples,
      variations: variations ?? this.variations,
      favorite: favorite ?? this.favorite,
      collection: collection ?? this.collection,
      style: style ?? this.style,
      difficulty: difficulty ?? this.difficulty,
      created: created ?? this.created,
      modified: modified ?? this.modified,
      revision: revision ?? this.revision,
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
    if (tempo.present) {
      map['tempo'] = Variable<int>(tempo.value);
    }
    if (grid.present) {
      map['grid'] = Variable<String>(grid.value);
    }
    if (tempoRegions.present) {
      map['tempo_regions'] = Variable<String>(tempoRegions.value);
    }
    if (kit.present) {
      map['kit'] = Variable<String>(kit.value);
    }
    if (mix.present) {
      map['mix'] = Variable<String>(mix.value);
    }
    if (samples.present) {
      map['samples'] = Variable<String>(samples.value);
    }
    if (variations.present) {
      map['variations'] = Variable<String>(variations.value);
    }
    if (favorite.present) {
      map['favorite'] = Variable<bool>(favorite.value);
    }
    if (collection.present) {
      map['collection'] = Variable<String>(collection.value);
    }
    if (style.present) {
      map['style'] = Variable<String>(style.value);
    }
    if (difficulty.present) {
      map['difficulty'] = Variable<int>(difficulty.value);
    }
    if (created.present) {
      map['created'] = Variable<DateTime>(created.value);
    }
    if (modified.present) {
      map['modified'] = Variable<DateTime>(modified.value);
    }
    if (revision.present) {
      map['revision'] = Variable<int>(revision.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ProjectsCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('tempo: $tempo, ')
          ..write('grid: $grid, ')
          ..write('tempoRegions: $tempoRegions, ')
          ..write('kit: $kit, ')
          ..write('mix: $mix, ')
          ..write('samples: $samples, ')
          ..write('variations: $variations, ')
          ..write('favorite: $favorite, ')
          ..write('collection: $collection, ')
          ..write('style: $style, ')
          ..write('difficulty: $difficulty, ')
          ..write('created: $created, ')
          ..write('modified: $modified, ')
          ..write('revision: $revision, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $BarsTable extends Bars with TableInfo<$BarsTable, Bar> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $BarsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _notationMeta = const VerificationMeta(
    'notation',
  );
  @override
  late final GeneratedColumn<String> notation = GeneratedColumn<String>(
    'notation',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('{}'),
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
  static const VerificationMeta _projectIdMeta = const VerificationMeta(
    'projectId',
  );
  @override
  late final GeneratedColumn<String> projectId = GeneratedColumn<String>(
    'project_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES projects (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _positionMeta = const VerificationMeta(
    'position',
  );
  @override
  late final GeneratedColumn<int> position = GeneratedColumn<int>(
    'position',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _numeratorMeta = const VerificationMeta(
    'numerator',
  );
  @override
  late final GeneratedColumn<int> numerator = GeneratedColumn<int>(
    'numerator',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _denominatorMeta = const VerificationMeta(
    'denominator',
  );
  @override
  late final GeneratedColumn<int> denominator = GeneratedColumn<int>(
    'denominator',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sectionNameMeta = const VerificationMeta(
    'sectionName',
  );
  @override
  late final GeneratedColumn<String> sectionName = GeneratedColumn<String>(
    'section_name',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _teacherNoteMeta = const VerificationMeta(
    'teacherNote',
  );
  @override
  late final GeneratedColumn<String> teacherNote = GeneratedColumn<String>(
    'teacher_note',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    notation,
    id,
    projectId,
    position,
    numerator,
    denominator,
    sectionName,
    teacherNote,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'bars';
  @override
  VerificationContext validateIntegrity(
    Insertable<Bar> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('notation')) {
      context.handle(
        _notationMeta,
        notation.isAcceptableOrUnknown(data['notation']!, _notationMeta),
      );
    }
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('project_id')) {
      context.handle(
        _projectIdMeta,
        projectId.isAcceptableOrUnknown(data['project_id']!, _projectIdMeta),
      );
    } else if (isInserting) {
      context.missing(_projectIdMeta);
    }
    if (data.containsKey('position')) {
      context.handle(
        _positionMeta,
        position.isAcceptableOrUnknown(data['position']!, _positionMeta),
      );
    } else if (isInserting) {
      context.missing(_positionMeta);
    }
    if (data.containsKey('numerator')) {
      context.handle(
        _numeratorMeta,
        numerator.isAcceptableOrUnknown(data['numerator']!, _numeratorMeta),
      );
    } else if (isInserting) {
      context.missing(_numeratorMeta);
    }
    if (data.containsKey('denominator')) {
      context.handle(
        _denominatorMeta,
        denominator.isAcceptableOrUnknown(
          data['denominator']!,
          _denominatorMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_denominatorMeta);
    }
    if (data.containsKey('section_name')) {
      context.handle(
        _sectionNameMeta,
        sectionName.isAcceptableOrUnknown(
          data['section_name']!,
          _sectionNameMeta,
        ),
      );
    }
    if (data.containsKey('teacher_note')) {
      context.handle(
        _teacherNoteMeta,
        teacherNote.isAcceptableOrUnknown(
          data['teacher_note']!,
          _teacherNoteMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Bar map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Bar(
      notation: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}notation'],
      )!,
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      projectId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}project_id'],
      )!,
      position: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}position'],
      )!,
      numerator: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}numerator'],
      )!,
      denominator: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}denominator'],
      )!,
      sectionName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}section_name'],
      ),
      teacherNote: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}teacher_note'],
      ),
    );
  }

  @override
  $BarsTable createAlias(String alias) {
    return $BarsTable(attachedDatabase, alias);
  }
}

class Bar extends DataClass implements Insertable<Bar> {
  final String notation;
  final String id;
  final String projectId;
  final int position;
  final int numerator;
  final int denominator;
  final String? sectionName;
  final String? teacherNote;
  const Bar({
    required this.notation,
    required this.id,
    required this.projectId,
    required this.position,
    required this.numerator,
    required this.denominator,
    this.sectionName,
    this.teacherNote,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['notation'] = Variable<String>(notation);
    map['id'] = Variable<String>(id);
    map['project_id'] = Variable<String>(projectId);
    map['position'] = Variable<int>(position);
    map['numerator'] = Variable<int>(numerator);
    map['denominator'] = Variable<int>(denominator);
    if (!nullToAbsent || sectionName != null) {
      map['section_name'] = Variable<String>(sectionName);
    }
    if (!nullToAbsent || teacherNote != null) {
      map['teacher_note'] = Variable<String>(teacherNote);
    }
    return map;
  }

  BarsCompanion toCompanion(bool nullToAbsent) {
    return BarsCompanion(
      notation: Value(notation),
      id: Value(id),
      projectId: Value(projectId),
      position: Value(position),
      numerator: Value(numerator),
      denominator: Value(denominator),
      sectionName: sectionName == null && nullToAbsent
          ? const Value.absent()
          : Value(sectionName),
      teacherNote: teacherNote == null && nullToAbsent
          ? const Value.absent()
          : Value(teacherNote),
    );
  }

  factory Bar.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Bar(
      notation: serializer.fromJson<String>(json['notation']),
      id: serializer.fromJson<String>(json['id']),
      projectId: serializer.fromJson<String>(json['projectId']),
      position: serializer.fromJson<int>(json['position']),
      numerator: serializer.fromJson<int>(json['numerator']),
      denominator: serializer.fromJson<int>(json['denominator']),
      sectionName: serializer.fromJson<String?>(json['sectionName']),
      teacherNote: serializer.fromJson<String?>(json['teacherNote']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'notation': serializer.toJson<String>(notation),
      'id': serializer.toJson<String>(id),
      'projectId': serializer.toJson<String>(projectId),
      'position': serializer.toJson<int>(position),
      'numerator': serializer.toJson<int>(numerator),
      'denominator': serializer.toJson<int>(denominator),
      'sectionName': serializer.toJson<String?>(sectionName),
      'teacherNote': serializer.toJson<String?>(teacherNote),
    };
  }

  Bar copyWith({
    String? notation,
    String? id,
    String? projectId,
    int? position,
    int? numerator,
    int? denominator,
    Value<String?> sectionName = const Value.absent(),
    Value<String?> teacherNote = const Value.absent(),
  }) => Bar(
    notation: notation ?? this.notation,
    id: id ?? this.id,
    projectId: projectId ?? this.projectId,
    position: position ?? this.position,
    numerator: numerator ?? this.numerator,
    denominator: denominator ?? this.denominator,
    sectionName: sectionName.present ? sectionName.value : this.sectionName,
    teacherNote: teacherNote.present ? teacherNote.value : this.teacherNote,
  );
  Bar copyWithCompanion(BarsCompanion data) {
    return Bar(
      notation: data.notation.present ? data.notation.value : this.notation,
      id: data.id.present ? data.id.value : this.id,
      projectId: data.projectId.present ? data.projectId.value : this.projectId,
      position: data.position.present ? data.position.value : this.position,
      numerator: data.numerator.present ? data.numerator.value : this.numerator,
      denominator: data.denominator.present
          ? data.denominator.value
          : this.denominator,
      sectionName: data.sectionName.present
          ? data.sectionName.value
          : this.sectionName,
      teacherNote: data.teacherNote.present
          ? data.teacherNote.value
          : this.teacherNote,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Bar(')
          ..write('notation: $notation, ')
          ..write('id: $id, ')
          ..write('projectId: $projectId, ')
          ..write('position: $position, ')
          ..write('numerator: $numerator, ')
          ..write('denominator: $denominator, ')
          ..write('sectionName: $sectionName, ')
          ..write('teacherNote: $teacherNote')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    notation,
    id,
    projectId,
    position,
    numerator,
    denominator,
    sectionName,
    teacherNote,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Bar &&
          other.notation == this.notation &&
          other.id == this.id &&
          other.projectId == this.projectId &&
          other.position == this.position &&
          other.numerator == this.numerator &&
          other.denominator == this.denominator &&
          other.sectionName == this.sectionName &&
          other.teacherNote == this.teacherNote);
}

class BarsCompanion extends UpdateCompanion<Bar> {
  final Value<String> notation;
  final Value<String> id;
  final Value<String> projectId;
  final Value<int> position;
  final Value<int> numerator;
  final Value<int> denominator;
  final Value<String?> sectionName;
  final Value<String?> teacherNote;
  final Value<int> rowid;
  const BarsCompanion({
    this.notation = const Value.absent(),
    this.id = const Value.absent(),
    this.projectId = const Value.absent(),
    this.position = const Value.absent(),
    this.numerator = const Value.absent(),
    this.denominator = const Value.absent(),
    this.sectionName = const Value.absent(),
    this.teacherNote = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  BarsCompanion.insert({
    this.notation = const Value.absent(),
    required String id,
    required String projectId,
    required int position,
    required int numerator,
    required int denominator,
    this.sectionName = const Value.absent(),
    this.teacherNote = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       projectId = Value(projectId),
       position = Value(position),
       numerator = Value(numerator),
       denominator = Value(denominator);
  static Insertable<Bar> custom({
    Expression<String>? notation,
    Expression<String>? id,
    Expression<String>? projectId,
    Expression<int>? position,
    Expression<int>? numerator,
    Expression<int>? denominator,
    Expression<String>? sectionName,
    Expression<String>? teacherNote,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (notation != null) 'notation': notation,
      if (id != null) 'id': id,
      if (projectId != null) 'project_id': projectId,
      if (position != null) 'position': position,
      if (numerator != null) 'numerator': numerator,
      if (denominator != null) 'denominator': denominator,
      if (sectionName != null) 'section_name': sectionName,
      if (teacherNote != null) 'teacher_note': teacherNote,
      if (rowid != null) 'rowid': rowid,
    });
  }

  BarsCompanion copyWith({
    Value<String>? notation,
    Value<String>? id,
    Value<String>? projectId,
    Value<int>? position,
    Value<int>? numerator,
    Value<int>? denominator,
    Value<String?>? sectionName,
    Value<String?>? teacherNote,
    Value<int>? rowid,
  }) {
    return BarsCompanion(
      notation: notation ?? this.notation,
      id: id ?? this.id,
      projectId: projectId ?? this.projectId,
      position: position ?? this.position,
      numerator: numerator ?? this.numerator,
      denominator: denominator ?? this.denominator,
      sectionName: sectionName ?? this.sectionName,
      teacherNote: teacherNote ?? this.teacherNote,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (notation.present) {
      map['notation'] = Variable<String>(notation.value);
    }
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (projectId.present) {
      map['project_id'] = Variable<String>(projectId.value);
    }
    if (position.present) {
      map['position'] = Variable<int>(position.value);
    }
    if (numerator.present) {
      map['numerator'] = Variable<int>(numerator.value);
    }
    if (denominator.present) {
      map['denominator'] = Variable<int>(denominator.value);
    }
    if (sectionName.present) {
      map['section_name'] = Variable<String>(sectionName.value);
    }
    if (teacherNote.present) {
      map['teacher_note'] = Variable<String>(teacherNote.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('BarsCompanion(')
          ..write('notation: $notation, ')
          ..write('id: $id, ')
          ..write('projectId: $projectId, ')
          ..write('position: $position, ')
          ..write('numerator: $numerator, ')
          ..write('denominator: $denominator, ')
          ..write('sectionName: $sectionName, ')
          ..write('teacherNote: $teacherNote, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $HitsTable extends Hits with TableInfo<$HitsTable, Hit> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $HitsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _barIdMeta = const VerificationMeta('barId');
  @override
  late final GeneratedColumn<String> barId = GeneratedColumn<String>(
    'bar_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES bars (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _instrumentMeta = const VerificationMeta(
    'instrument',
  );
  @override
  late final GeneratedColumn<String> instrument = GeneratedColumn<String>(
    'instrument',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _tickMeta = const VerificationMeta('tick');
  @override
  late final GeneratedColumn<int> tick = GeneratedColumn<int>(
    'tick',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _durationMeta = const VerificationMeta(
    'duration',
  );
  @override
  late final GeneratedColumn<int> duration = GeneratedColumn<int>(
    'duration',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _velocityMeta = const VerificationMeta(
    'velocity',
  );
  @override
  late final GeneratedColumn<int> velocity = GeneratedColumn<int>(
    'velocity',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _articulationMeta = const VerificationMeta(
    'articulation',
  );
  @override
  late final GeneratedColumn<String> articulation = GeneratedColumn<String>(
    'articulation',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _techniqueMeta = const VerificationMeta(
    'technique',
  );
  @override
  late final GeneratedColumn<String> technique = GeneratedColumn<String>(
    'technique',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('standard'),
  );
  static const VerificationMeta _graceGroupMeta = const VerificationMeta(
    'graceGroup',
  );
  @override
  late final GeneratedColumn<String> graceGroup = GeneratedColumn<String>(
    'grace_group',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _rollSpecMeta = const VerificationMeta(
    'rollSpec',
  );
  @override
  late final GeneratedColumn<String> rollSpec = GeneratedColumn<String>(
    'roll_spec',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _stickingMeta = const VerificationMeta(
    'sticking',
  );
  @override
  late final GeneratedColumn<String> sticking = GeneratedColumn<String>(
    'sticking',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _beamDirectiveMeta = const VerificationMeta(
    'beamDirective',
  );
  @override
  late final GeneratedColumn<String> beamDirective = GeneratedColumn<String>(
    'beam_directive',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('automatic'),
  );
  static const VerificationMeta _dynamicMarkMeta = const VerificationMeta(
    'dynamicMark',
  );
  @override
  late final GeneratedColumn<String> dynamicMark = GeneratedColumn<String>(
    'dynamic_mark',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _dynamicGroupIdMeta = const VerificationMeta(
    'dynamicGroupId',
  );
  @override
  late final GeneratedColumn<String> dynamicGroupId = GeneratedColumn<String>(
    'dynamic_group_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _dynamicBaseVelocityMeta =
      const VerificationMeta('dynamicBaseVelocity');
  @override
  late final GeneratedColumn<int> dynamicBaseVelocity = GeneratedColumn<int>(
    'dynamic_base_velocity',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _articulationBaseVelocityMeta =
      const VerificationMeta('articulationBaseVelocity');
  @override
  late final GeneratedColumn<int> articulationBaseVelocity =
      GeneratedColumn<int>(
        'articulation_base_velocity',
        aliasedName,
        true,
        type: DriftSqlType.int,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _articulationBaseArticulationMeta =
      const VerificationMeta('articulationBaseArticulation');
  @override
  late final GeneratedColumn<String> articulationBaseArticulation =
      GeneratedColumn<String>(
        'articulation_base_articulation',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _stemDirectionMeta = const VerificationMeta(
    'stemDirection',
  );
  @override
  late final GeneratedColumn<String> stemDirection = GeneratedColumn<String>(
    'stem_direction',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _importedVoiceMeta = const VerificationMeta(
    'importedVoice',
  );
  @override
  late final GeneratedColumn<int> importedVoice = GeneratedColumn<int>(
    'imported_voice',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _importedStaffPositionMeta =
      const VerificationMeta('importedStaffPosition');
  @override
  late final GeneratedColumn<int> importedStaffPosition = GeneratedColumn<int>(
    'imported_staff_position',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _linearStemDirectionMeta =
      const VerificationMeta('linearStemDirection');
  @override
  late final GeneratedColumn<String> linearStemDirection =
      GeneratedColumn<String>(
        'linear_stem_direction',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _tieToNextMeta = const VerificationMeta(
    'tieToNext',
  );
  @override
  late final GeneratedColumn<bool> tieToNext = GeneratedColumn<bool>(
    'tie_to_next',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("tie_to_next" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _teacherCommentMeta = const VerificationMeta(
    'teacherComment',
  );
  @override
  late final GeneratedColumn<String> teacherComment = GeneratedColumn<String>(
    'teacher_comment',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _exactTimeMeta = const VerificationMeta(
    'exactTime',
  );
  @override
  late final GeneratedColumn<String> exactTime = GeneratedColumn<String>(
    'exact_time',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _durationIsExplicitMeta =
      const VerificationMeta('durationIsExplicit');
  @override
  late final GeneratedColumn<bool> durationIsExplicit = GeneratedColumn<bool>(
    'duration_is_explicit',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("duration_is_explicit" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    barId,
    instrument,
    tick,
    duration,
    velocity,
    articulation,
    technique,
    graceGroup,
    rollSpec,
    sticking,
    beamDirective,
    dynamicMark,
    dynamicGroupId,
    dynamicBaseVelocity,
    articulationBaseVelocity,
    articulationBaseArticulation,
    stemDirection,
    importedVoice,
    importedStaffPosition,
    linearStemDirection,
    tieToNext,
    teacherComment,
    exactTime,
    durationIsExplicit,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'hits';
  @override
  VerificationContext validateIntegrity(
    Insertable<Hit> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('bar_id')) {
      context.handle(
        _barIdMeta,
        barId.isAcceptableOrUnknown(data['bar_id']!, _barIdMeta),
      );
    } else if (isInserting) {
      context.missing(_barIdMeta);
    }
    if (data.containsKey('instrument')) {
      context.handle(
        _instrumentMeta,
        instrument.isAcceptableOrUnknown(data['instrument']!, _instrumentMeta),
      );
    } else if (isInserting) {
      context.missing(_instrumentMeta);
    }
    if (data.containsKey('tick')) {
      context.handle(
        _tickMeta,
        tick.isAcceptableOrUnknown(data['tick']!, _tickMeta),
      );
    } else if (isInserting) {
      context.missing(_tickMeta);
    }
    if (data.containsKey('duration')) {
      context.handle(
        _durationMeta,
        duration.isAcceptableOrUnknown(data['duration']!, _durationMeta),
      );
    } else if (isInserting) {
      context.missing(_durationMeta);
    }
    if (data.containsKey('velocity')) {
      context.handle(
        _velocityMeta,
        velocity.isAcceptableOrUnknown(data['velocity']!, _velocityMeta),
      );
    } else if (isInserting) {
      context.missing(_velocityMeta);
    }
    if (data.containsKey('articulation')) {
      context.handle(
        _articulationMeta,
        articulation.isAcceptableOrUnknown(
          data['articulation']!,
          _articulationMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_articulationMeta);
    }
    if (data.containsKey('technique')) {
      context.handle(
        _techniqueMeta,
        technique.isAcceptableOrUnknown(data['technique']!, _techniqueMeta),
      );
    }
    if (data.containsKey('grace_group')) {
      context.handle(
        _graceGroupMeta,
        graceGroup.isAcceptableOrUnknown(data['grace_group']!, _graceGroupMeta),
      );
    }
    if (data.containsKey('roll_spec')) {
      context.handle(
        _rollSpecMeta,
        rollSpec.isAcceptableOrUnknown(data['roll_spec']!, _rollSpecMeta),
      );
    }
    if (data.containsKey('sticking')) {
      context.handle(
        _stickingMeta,
        sticking.isAcceptableOrUnknown(data['sticking']!, _stickingMeta),
      );
    }
    if (data.containsKey('beam_directive')) {
      context.handle(
        _beamDirectiveMeta,
        beamDirective.isAcceptableOrUnknown(
          data['beam_directive']!,
          _beamDirectiveMeta,
        ),
      );
    }
    if (data.containsKey('dynamic_mark')) {
      context.handle(
        _dynamicMarkMeta,
        dynamicMark.isAcceptableOrUnknown(
          data['dynamic_mark']!,
          _dynamicMarkMeta,
        ),
      );
    }
    if (data.containsKey('dynamic_group_id')) {
      context.handle(
        _dynamicGroupIdMeta,
        dynamicGroupId.isAcceptableOrUnknown(
          data['dynamic_group_id']!,
          _dynamicGroupIdMeta,
        ),
      );
    }
    if (data.containsKey('dynamic_base_velocity')) {
      context.handle(
        _dynamicBaseVelocityMeta,
        dynamicBaseVelocity.isAcceptableOrUnknown(
          data['dynamic_base_velocity']!,
          _dynamicBaseVelocityMeta,
        ),
      );
    }
    if (data.containsKey('articulation_base_velocity')) {
      context.handle(
        _articulationBaseVelocityMeta,
        articulationBaseVelocity.isAcceptableOrUnknown(
          data['articulation_base_velocity']!,
          _articulationBaseVelocityMeta,
        ),
      );
    }
    if (data.containsKey('articulation_base_articulation')) {
      context.handle(
        _articulationBaseArticulationMeta,
        articulationBaseArticulation.isAcceptableOrUnknown(
          data['articulation_base_articulation']!,
          _articulationBaseArticulationMeta,
        ),
      );
    }
    if (data.containsKey('stem_direction')) {
      context.handle(
        _stemDirectionMeta,
        stemDirection.isAcceptableOrUnknown(
          data['stem_direction']!,
          _stemDirectionMeta,
        ),
      );
    }
    if (data.containsKey('imported_voice')) {
      context.handle(
        _importedVoiceMeta,
        importedVoice.isAcceptableOrUnknown(
          data['imported_voice']!,
          _importedVoiceMeta,
        ),
      );
    }
    if (data.containsKey('imported_staff_position')) {
      context.handle(
        _importedStaffPositionMeta,
        importedStaffPosition.isAcceptableOrUnknown(
          data['imported_staff_position']!,
          _importedStaffPositionMeta,
        ),
      );
    }
    if (data.containsKey('linear_stem_direction')) {
      context.handle(
        _linearStemDirectionMeta,
        linearStemDirection.isAcceptableOrUnknown(
          data['linear_stem_direction']!,
          _linearStemDirectionMeta,
        ),
      );
    }
    if (data.containsKey('tie_to_next')) {
      context.handle(
        _tieToNextMeta,
        tieToNext.isAcceptableOrUnknown(data['tie_to_next']!, _tieToNextMeta),
      );
    }
    if (data.containsKey('teacher_comment')) {
      context.handle(
        _teacherCommentMeta,
        teacherComment.isAcceptableOrUnknown(
          data['teacher_comment']!,
          _teacherCommentMeta,
        ),
      );
    }
    if (data.containsKey('exact_time')) {
      context.handle(
        _exactTimeMeta,
        exactTime.isAcceptableOrUnknown(data['exact_time']!, _exactTimeMeta),
      );
    }
    if (data.containsKey('duration_is_explicit')) {
      context.handle(
        _durationIsExplicitMeta,
        durationIsExplicit.isAcceptableOrUnknown(
          data['duration_is_explicit']!,
          _durationIsExplicitMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Hit map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Hit(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      barId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}bar_id'],
      )!,
      instrument: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}instrument'],
      )!,
      tick: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}tick'],
      )!,
      duration: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}duration'],
      )!,
      velocity: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}velocity'],
      )!,
      articulation: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}articulation'],
      )!,
      technique: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}technique'],
      )!,
      graceGroup: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}grace_group'],
      ),
      rollSpec: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}roll_spec'],
      ),
      sticking: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sticking'],
      ),
      beamDirective: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}beam_directive'],
      )!,
      dynamicMark: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}dynamic_mark'],
      ),
      dynamicGroupId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}dynamic_group_id'],
      ),
      dynamicBaseVelocity: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}dynamic_base_velocity'],
      ),
      articulationBaseVelocity: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}articulation_base_velocity'],
      ),
      articulationBaseArticulation: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}articulation_base_articulation'],
      ),
      stemDirection: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}stem_direction'],
      ),
      importedVoice: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}imported_voice'],
      ),
      importedStaffPosition: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}imported_staff_position'],
      ),
      linearStemDirection: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}linear_stem_direction'],
      ),
      tieToNext: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}tie_to_next'],
      )!,
      teacherComment: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}teacher_comment'],
      ),
      exactTime: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}exact_time'],
      ),
      durationIsExplicit: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}duration_is_explicit'],
      )!,
    );
  }

  @override
  $HitsTable createAlias(String alias) {
    return $HitsTable(attachedDatabase, alias);
  }
}

class Hit extends DataClass implements Insertable<Hit> {
  final String id;
  final String barId;
  final String instrument;
  final int tick;
  final int duration;
  final int velocity;
  final String articulation;
  final String technique;
  final String? graceGroup;
  final String? rollSpec;
  final String? sticking;
  final String beamDirective;
  final String? dynamicMark;
  final String? dynamicGroupId;
  final int? dynamicBaseVelocity;
  final int? articulationBaseVelocity;
  final String? articulationBaseArticulation;
  final String? stemDirection;
  final int? importedVoice;
  final int? importedStaffPosition;
  final String? linearStemDirection;
  final bool tieToNext;
  final String? teacherComment;
  final String? exactTime;
  final bool durationIsExplicit;
  const Hit({
    required this.id,
    required this.barId,
    required this.instrument,
    required this.tick,
    required this.duration,
    required this.velocity,
    required this.articulation,
    required this.technique,
    this.graceGroup,
    this.rollSpec,
    this.sticking,
    required this.beamDirective,
    this.dynamicMark,
    this.dynamicGroupId,
    this.dynamicBaseVelocity,
    this.articulationBaseVelocity,
    this.articulationBaseArticulation,
    this.stemDirection,
    this.importedVoice,
    this.importedStaffPosition,
    this.linearStemDirection,
    required this.tieToNext,
    this.teacherComment,
    this.exactTime,
    required this.durationIsExplicit,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['bar_id'] = Variable<String>(barId);
    map['instrument'] = Variable<String>(instrument);
    map['tick'] = Variable<int>(tick);
    map['duration'] = Variable<int>(duration);
    map['velocity'] = Variable<int>(velocity);
    map['articulation'] = Variable<String>(articulation);
    map['technique'] = Variable<String>(technique);
    if (!nullToAbsent || graceGroup != null) {
      map['grace_group'] = Variable<String>(graceGroup);
    }
    if (!nullToAbsent || rollSpec != null) {
      map['roll_spec'] = Variable<String>(rollSpec);
    }
    if (!nullToAbsent || sticking != null) {
      map['sticking'] = Variable<String>(sticking);
    }
    map['beam_directive'] = Variable<String>(beamDirective);
    if (!nullToAbsent || dynamicMark != null) {
      map['dynamic_mark'] = Variable<String>(dynamicMark);
    }
    if (!nullToAbsent || dynamicGroupId != null) {
      map['dynamic_group_id'] = Variable<String>(dynamicGroupId);
    }
    if (!nullToAbsent || dynamicBaseVelocity != null) {
      map['dynamic_base_velocity'] = Variable<int>(dynamicBaseVelocity);
    }
    if (!nullToAbsent || articulationBaseVelocity != null) {
      map['articulation_base_velocity'] = Variable<int>(
        articulationBaseVelocity,
      );
    }
    if (!nullToAbsent || articulationBaseArticulation != null) {
      map['articulation_base_articulation'] = Variable<String>(
        articulationBaseArticulation,
      );
    }
    if (!nullToAbsent || stemDirection != null) {
      map['stem_direction'] = Variable<String>(stemDirection);
    }
    if (!nullToAbsent || importedVoice != null) {
      map['imported_voice'] = Variable<int>(importedVoice);
    }
    if (!nullToAbsent || importedStaffPosition != null) {
      map['imported_staff_position'] = Variable<int>(importedStaffPosition);
    }
    if (!nullToAbsent || linearStemDirection != null) {
      map['linear_stem_direction'] = Variable<String>(linearStemDirection);
    }
    map['tie_to_next'] = Variable<bool>(tieToNext);
    if (!nullToAbsent || teacherComment != null) {
      map['teacher_comment'] = Variable<String>(teacherComment);
    }
    if (!nullToAbsent || exactTime != null) {
      map['exact_time'] = Variable<String>(exactTime);
    }
    map['duration_is_explicit'] = Variable<bool>(durationIsExplicit);
    return map;
  }

  HitsCompanion toCompanion(bool nullToAbsent) {
    return HitsCompanion(
      id: Value(id),
      barId: Value(barId),
      instrument: Value(instrument),
      tick: Value(tick),
      duration: Value(duration),
      velocity: Value(velocity),
      articulation: Value(articulation),
      technique: Value(technique),
      graceGroup: graceGroup == null && nullToAbsent
          ? const Value.absent()
          : Value(graceGroup),
      rollSpec: rollSpec == null && nullToAbsent
          ? const Value.absent()
          : Value(rollSpec),
      sticking: sticking == null && nullToAbsent
          ? const Value.absent()
          : Value(sticking),
      beamDirective: Value(beamDirective),
      dynamicMark: dynamicMark == null && nullToAbsent
          ? const Value.absent()
          : Value(dynamicMark),
      dynamicGroupId: dynamicGroupId == null && nullToAbsent
          ? const Value.absent()
          : Value(dynamicGroupId),
      dynamicBaseVelocity: dynamicBaseVelocity == null && nullToAbsent
          ? const Value.absent()
          : Value(dynamicBaseVelocity),
      articulationBaseVelocity: articulationBaseVelocity == null && nullToAbsent
          ? const Value.absent()
          : Value(articulationBaseVelocity),
      articulationBaseArticulation:
          articulationBaseArticulation == null && nullToAbsent
          ? const Value.absent()
          : Value(articulationBaseArticulation),
      stemDirection: stemDirection == null && nullToAbsent
          ? const Value.absent()
          : Value(stemDirection),
      importedVoice: importedVoice == null && nullToAbsent
          ? const Value.absent()
          : Value(importedVoice),
      importedStaffPosition: importedStaffPosition == null && nullToAbsent
          ? const Value.absent()
          : Value(importedStaffPosition),
      linearStemDirection: linearStemDirection == null && nullToAbsent
          ? const Value.absent()
          : Value(linearStemDirection),
      tieToNext: Value(tieToNext),
      teacherComment: teacherComment == null && nullToAbsent
          ? const Value.absent()
          : Value(teacherComment),
      exactTime: exactTime == null && nullToAbsent
          ? const Value.absent()
          : Value(exactTime),
      durationIsExplicit: Value(durationIsExplicit),
    );
  }

  factory Hit.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Hit(
      id: serializer.fromJson<String>(json['id']),
      barId: serializer.fromJson<String>(json['barId']),
      instrument: serializer.fromJson<String>(json['instrument']),
      tick: serializer.fromJson<int>(json['tick']),
      duration: serializer.fromJson<int>(json['duration']),
      velocity: serializer.fromJson<int>(json['velocity']),
      articulation: serializer.fromJson<String>(json['articulation']),
      technique: serializer.fromJson<String>(json['technique']),
      graceGroup: serializer.fromJson<String?>(json['graceGroup']),
      rollSpec: serializer.fromJson<String?>(json['rollSpec']),
      sticking: serializer.fromJson<String?>(json['sticking']),
      beamDirective: serializer.fromJson<String>(json['beamDirective']),
      dynamicMark: serializer.fromJson<String?>(json['dynamicMark']),
      dynamicGroupId: serializer.fromJson<String?>(json['dynamicGroupId']),
      dynamicBaseVelocity: serializer.fromJson<int?>(
        json['dynamicBaseVelocity'],
      ),
      articulationBaseVelocity: serializer.fromJson<int?>(
        json['articulationBaseVelocity'],
      ),
      articulationBaseArticulation: serializer.fromJson<String?>(
        json['articulationBaseArticulation'],
      ),
      stemDirection: serializer.fromJson<String?>(json['stemDirection']),
      importedVoice: serializer.fromJson<int?>(json['importedVoice']),
      importedStaffPosition: serializer.fromJson<int?>(
        json['importedStaffPosition'],
      ),
      linearStemDirection: serializer.fromJson<String?>(
        json['linearStemDirection'],
      ),
      tieToNext: serializer.fromJson<bool>(json['tieToNext']),
      teacherComment: serializer.fromJson<String?>(json['teacherComment']),
      exactTime: serializer.fromJson<String?>(json['exactTime']),
      durationIsExplicit: serializer.fromJson<bool>(json['durationIsExplicit']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'barId': serializer.toJson<String>(barId),
      'instrument': serializer.toJson<String>(instrument),
      'tick': serializer.toJson<int>(tick),
      'duration': serializer.toJson<int>(duration),
      'velocity': serializer.toJson<int>(velocity),
      'articulation': serializer.toJson<String>(articulation),
      'technique': serializer.toJson<String>(technique),
      'graceGroup': serializer.toJson<String?>(graceGroup),
      'rollSpec': serializer.toJson<String?>(rollSpec),
      'sticking': serializer.toJson<String?>(sticking),
      'beamDirective': serializer.toJson<String>(beamDirective),
      'dynamicMark': serializer.toJson<String?>(dynamicMark),
      'dynamicGroupId': serializer.toJson<String?>(dynamicGroupId),
      'dynamicBaseVelocity': serializer.toJson<int?>(dynamicBaseVelocity),
      'articulationBaseVelocity': serializer.toJson<int?>(
        articulationBaseVelocity,
      ),
      'articulationBaseArticulation': serializer.toJson<String?>(
        articulationBaseArticulation,
      ),
      'stemDirection': serializer.toJson<String?>(stemDirection),
      'importedVoice': serializer.toJson<int?>(importedVoice),
      'importedStaffPosition': serializer.toJson<int?>(importedStaffPosition),
      'linearStemDirection': serializer.toJson<String?>(linearStemDirection),
      'tieToNext': serializer.toJson<bool>(tieToNext),
      'teacherComment': serializer.toJson<String?>(teacherComment),
      'exactTime': serializer.toJson<String?>(exactTime),
      'durationIsExplicit': serializer.toJson<bool>(durationIsExplicit),
    };
  }

  Hit copyWith({
    String? id,
    String? barId,
    String? instrument,
    int? tick,
    int? duration,
    int? velocity,
    String? articulation,
    String? technique,
    Value<String?> graceGroup = const Value.absent(),
    Value<String?> rollSpec = const Value.absent(),
    Value<String?> sticking = const Value.absent(),
    String? beamDirective,
    Value<String?> dynamicMark = const Value.absent(),
    Value<String?> dynamicGroupId = const Value.absent(),
    Value<int?> dynamicBaseVelocity = const Value.absent(),
    Value<int?> articulationBaseVelocity = const Value.absent(),
    Value<String?> articulationBaseArticulation = const Value.absent(),
    Value<String?> stemDirection = const Value.absent(),
    Value<int?> importedVoice = const Value.absent(),
    Value<int?> importedStaffPosition = const Value.absent(),
    Value<String?> linearStemDirection = const Value.absent(),
    bool? tieToNext,
    Value<String?> teacherComment = const Value.absent(),
    Value<String?> exactTime = const Value.absent(),
    bool? durationIsExplicit,
  }) => Hit(
    id: id ?? this.id,
    barId: barId ?? this.barId,
    instrument: instrument ?? this.instrument,
    tick: tick ?? this.tick,
    duration: duration ?? this.duration,
    velocity: velocity ?? this.velocity,
    articulation: articulation ?? this.articulation,
    technique: technique ?? this.technique,
    graceGroup: graceGroup.present ? graceGroup.value : this.graceGroup,
    rollSpec: rollSpec.present ? rollSpec.value : this.rollSpec,
    sticking: sticking.present ? sticking.value : this.sticking,
    beamDirective: beamDirective ?? this.beamDirective,
    dynamicMark: dynamicMark.present ? dynamicMark.value : this.dynamicMark,
    dynamicGroupId: dynamicGroupId.present
        ? dynamicGroupId.value
        : this.dynamicGroupId,
    dynamicBaseVelocity: dynamicBaseVelocity.present
        ? dynamicBaseVelocity.value
        : this.dynamicBaseVelocity,
    articulationBaseVelocity: articulationBaseVelocity.present
        ? articulationBaseVelocity.value
        : this.articulationBaseVelocity,
    articulationBaseArticulation: articulationBaseArticulation.present
        ? articulationBaseArticulation.value
        : this.articulationBaseArticulation,
    stemDirection: stemDirection.present
        ? stemDirection.value
        : this.stemDirection,
    importedVoice: importedVoice.present
        ? importedVoice.value
        : this.importedVoice,
    importedStaffPosition: importedStaffPosition.present
        ? importedStaffPosition.value
        : this.importedStaffPosition,
    linearStemDirection: linearStemDirection.present
        ? linearStemDirection.value
        : this.linearStemDirection,
    tieToNext: tieToNext ?? this.tieToNext,
    teacherComment: teacherComment.present
        ? teacherComment.value
        : this.teacherComment,
    exactTime: exactTime.present ? exactTime.value : this.exactTime,
    durationIsExplicit: durationIsExplicit ?? this.durationIsExplicit,
  );
  Hit copyWithCompanion(HitsCompanion data) {
    return Hit(
      id: data.id.present ? data.id.value : this.id,
      barId: data.barId.present ? data.barId.value : this.barId,
      instrument: data.instrument.present
          ? data.instrument.value
          : this.instrument,
      tick: data.tick.present ? data.tick.value : this.tick,
      duration: data.duration.present ? data.duration.value : this.duration,
      velocity: data.velocity.present ? data.velocity.value : this.velocity,
      articulation: data.articulation.present
          ? data.articulation.value
          : this.articulation,
      technique: data.technique.present ? data.technique.value : this.technique,
      graceGroup: data.graceGroup.present
          ? data.graceGroup.value
          : this.graceGroup,
      rollSpec: data.rollSpec.present ? data.rollSpec.value : this.rollSpec,
      sticking: data.sticking.present ? data.sticking.value : this.sticking,
      beamDirective: data.beamDirective.present
          ? data.beamDirective.value
          : this.beamDirective,
      dynamicMark: data.dynamicMark.present
          ? data.dynamicMark.value
          : this.dynamicMark,
      dynamicGroupId: data.dynamicGroupId.present
          ? data.dynamicGroupId.value
          : this.dynamicGroupId,
      dynamicBaseVelocity: data.dynamicBaseVelocity.present
          ? data.dynamicBaseVelocity.value
          : this.dynamicBaseVelocity,
      articulationBaseVelocity: data.articulationBaseVelocity.present
          ? data.articulationBaseVelocity.value
          : this.articulationBaseVelocity,
      articulationBaseArticulation: data.articulationBaseArticulation.present
          ? data.articulationBaseArticulation.value
          : this.articulationBaseArticulation,
      stemDirection: data.stemDirection.present
          ? data.stemDirection.value
          : this.stemDirection,
      importedVoice: data.importedVoice.present
          ? data.importedVoice.value
          : this.importedVoice,
      importedStaffPosition: data.importedStaffPosition.present
          ? data.importedStaffPosition.value
          : this.importedStaffPosition,
      linearStemDirection: data.linearStemDirection.present
          ? data.linearStemDirection.value
          : this.linearStemDirection,
      tieToNext: data.tieToNext.present ? data.tieToNext.value : this.tieToNext,
      teacherComment: data.teacherComment.present
          ? data.teacherComment.value
          : this.teacherComment,
      exactTime: data.exactTime.present ? data.exactTime.value : this.exactTime,
      durationIsExplicit: data.durationIsExplicit.present
          ? data.durationIsExplicit.value
          : this.durationIsExplicit,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Hit(')
          ..write('id: $id, ')
          ..write('barId: $barId, ')
          ..write('instrument: $instrument, ')
          ..write('tick: $tick, ')
          ..write('duration: $duration, ')
          ..write('velocity: $velocity, ')
          ..write('articulation: $articulation, ')
          ..write('technique: $technique, ')
          ..write('graceGroup: $graceGroup, ')
          ..write('rollSpec: $rollSpec, ')
          ..write('sticking: $sticking, ')
          ..write('beamDirective: $beamDirective, ')
          ..write('dynamicMark: $dynamicMark, ')
          ..write('dynamicGroupId: $dynamicGroupId, ')
          ..write('dynamicBaseVelocity: $dynamicBaseVelocity, ')
          ..write('articulationBaseVelocity: $articulationBaseVelocity, ')
          ..write(
            'articulationBaseArticulation: $articulationBaseArticulation, ',
          )
          ..write('stemDirection: $stemDirection, ')
          ..write('importedVoice: $importedVoice, ')
          ..write('importedStaffPosition: $importedStaffPosition, ')
          ..write('linearStemDirection: $linearStemDirection, ')
          ..write('tieToNext: $tieToNext, ')
          ..write('teacherComment: $teacherComment, ')
          ..write('exactTime: $exactTime, ')
          ..write('durationIsExplicit: $durationIsExplicit')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hashAll([
    id,
    barId,
    instrument,
    tick,
    duration,
    velocity,
    articulation,
    technique,
    graceGroup,
    rollSpec,
    sticking,
    beamDirective,
    dynamicMark,
    dynamicGroupId,
    dynamicBaseVelocity,
    articulationBaseVelocity,
    articulationBaseArticulation,
    stemDirection,
    importedVoice,
    importedStaffPosition,
    linearStemDirection,
    tieToNext,
    teacherComment,
    exactTime,
    durationIsExplicit,
  ]);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Hit &&
          other.id == this.id &&
          other.barId == this.barId &&
          other.instrument == this.instrument &&
          other.tick == this.tick &&
          other.duration == this.duration &&
          other.velocity == this.velocity &&
          other.articulation == this.articulation &&
          other.technique == this.technique &&
          other.graceGroup == this.graceGroup &&
          other.rollSpec == this.rollSpec &&
          other.sticking == this.sticking &&
          other.beamDirective == this.beamDirective &&
          other.dynamicMark == this.dynamicMark &&
          other.dynamicGroupId == this.dynamicGroupId &&
          other.dynamicBaseVelocity == this.dynamicBaseVelocity &&
          other.articulationBaseVelocity == this.articulationBaseVelocity &&
          other.articulationBaseArticulation ==
              this.articulationBaseArticulation &&
          other.stemDirection == this.stemDirection &&
          other.importedVoice == this.importedVoice &&
          other.importedStaffPosition == this.importedStaffPosition &&
          other.linearStemDirection == this.linearStemDirection &&
          other.tieToNext == this.tieToNext &&
          other.teacherComment == this.teacherComment &&
          other.exactTime == this.exactTime &&
          other.durationIsExplicit == this.durationIsExplicit);
}

class HitsCompanion extends UpdateCompanion<Hit> {
  final Value<String> id;
  final Value<String> barId;
  final Value<String> instrument;
  final Value<int> tick;
  final Value<int> duration;
  final Value<int> velocity;
  final Value<String> articulation;
  final Value<String> technique;
  final Value<String?> graceGroup;
  final Value<String?> rollSpec;
  final Value<String?> sticking;
  final Value<String> beamDirective;
  final Value<String?> dynamicMark;
  final Value<String?> dynamicGroupId;
  final Value<int?> dynamicBaseVelocity;
  final Value<int?> articulationBaseVelocity;
  final Value<String?> articulationBaseArticulation;
  final Value<String?> stemDirection;
  final Value<int?> importedVoice;
  final Value<int?> importedStaffPosition;
  final Value<String?> linearStemDirection;
  final Value<bool> tieToNext;
  final Value<String?> teacherComment;
  final Value<String?> exactTime;
  final Value<bool> durationIsExplicit;
  final Value<int> rowid;
  const HitsCompanion({
    this.id = const Value.absent(),
    this.barId = const Value.absent(),
    this.instrument = const Value.absent(),
    this.tick = const Value.absent(),
    this.duration = const Value.absent(),
    this.velocity = const Value.absent(),
    this.articulation = const Value.absent(),
    this.technique = const Value.absent(),
    this.graceGroup = const Value.absent(),
    this.rollSpec = const Value.absent(),
    this.sticking = const Value.absent(),
    this.beamDirective = const Value.absent(),
    this.dynamicMark = const Value.absent(),
    this.dynamicGroupId = const Value.absent(),
    this.dynamicBaseVelocity = const Value.absent(),
    this.articulationBaseVelocity = const Value.absent(),
    this.articulationBaseArticulation = const Value.absent(),
    this.stemDirection = const Value.absent(),
    this.importedVoice = const Value.absent(),
    this.importedStaffPosition = const Value.absent(),
    this.linearStemDirection = const Value.absent(),
    this.tieToNext = const Value.absent(),
    this.teacherComment = const Value.absent(),
    this.exactTime = const Value.absent(),
    this.durationIsExplicit = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  HitsCompanion.insert({
    required String id,
    required String barId,
    required String instrument,
    required int tick,
    required int duration,
    required int velocity,
    required String articulation,
    this.technique = const Value.absent(),
    this.graceGroup = const Value.absent(),
    this.rollSpec = const Value.absent(),
    this.sticking = const Value.absent(),
    this.beamDirective = const Value.absent(),
    this.dynamicMark = const Value.absent(),
    this.dynamicGroupId = const Value.absent(),
    this.dynamicBaseVelocity = const Value.absent(),
    this.articulationBaseVelocity = const Value.absent(),
    this.articulationBaseArticulation = const Value.absent(),
    this.stemDirection = const Value.absent(),
    this.importedVoice = const Value.absent(),
    this.importedStaffPosition = const Value.absent(),
    this.linearStemDirection = const Value.absent(),
    this.tieToNext = const Value.absent(),
    this.teacherComment = const Value.absent(),
    this.exactTime = const Value.absent(),
    this.durationIsExplicit = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       barId = Value(barId),
       instrument = Value(instrument),
       tick = Value(tick),
       duration = Value(duration),
       velocity = Value(velocity),
       articulation = Value(articulation);
  static Insertable<Hit> custom({
    Expression<String>? id,
    Expression<String>? barId,
    Expression<String>? instrument,
    Expression<int>? tick,
    Expression<int>? duration,
    Expression<int>? velocity,
    Expression<String>? articulation,
    Expression<String>? technique,
    Expression<String>? graceGroup,
    Expression<String>? rollSpec,
    Expression<String>? sticking,
    Expression<String>? beamDirective,
    Expression<String>? dynamicMark,
    Expression<String>? dynamicGroupId,
    Expression<int>? dynamicBaseVelocity,
    Expression<int>? articulationBaseVelocity,
    Expression<String>? articulationBaseArticulation,
    Expression<String>? stemDirection,
    Expression<int>? importedVoice,
    Expression<int>? importedStaffPosition,
    Expression<String>? linearStemDirection,
    Expression<bool>? tieToNext,
    Expression<String>? teacherComment,
    Expression<String>? exactTime,
    Expression<bool>? durationIsExplicit,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (barId != null) 'bar_id': barId,
      if (instrument != null) 'instrument': instrument,
      if (tick != null) 'tick': tick,
      if (duration != null) 'duration': duration,
      if (velocity != null) 'velocity': velocity,
      if (articulation != null) 'articulation': articulation,
      if (technique != null) 'technique': technique,
      if (graceGroup != null) 'grace_group': graceGroup,
      if (rollSpec != null) 'roll_spec': rollSpec,
      if (sticking != null) 'sticking': sticking,
      if (beamDirective != null) 'beam_directive': beamDirective,
      if (dynamicMark != null) 'dynamic_mark': dynamicMark,
      if (dynamicGroupId != null) 'dynamic_group_id': dynamicGroupId,
      if (dynamicBaseVelocity != null)
        'dynamic_base_velocity': dynamicBaseVelocity,
      if (articulationBaseVelocity != null)
        'articulation_base_velocity': articulationBaseVelocity,
      if (articulationBaseArticulation != null)
        'articulation_base_articulation': articulationBaseArticulation,
      if (stemDirection != null) 'stem_direction': stemDirection,
      if (importedVoice != null) 'imported_voice': importedVoice,
      if (importedStaffPosition != null)
        'imported_staff_position': importedStaffPosition,
      if (linearStemDirection != null)
        'linear_stem_direction': linearStemDirection,
      if (tieToNext != null) 'tie_to_next': tieToNext,
      if (teacherComment != null) 'teacher_comment': teacherComment,
      if (exactTime != null) 'exact_time': exactTime,
      if (durationIsExplicit != null)
        'duration_is_explicit': durationIsExplicit,
      if (rowid != null) 'rowid': rowid,
    });
  }

  HitsCompanion copyWith({
    Value<String>? id,
    Value<String>? barId,
    Value<String>? instrument,
    Value<int>? tick,
    Value<int>? duration,
    Value<int>? velocity,
    Value<String>? articulation,
    Value<String>? technique,
    Value<String?>? graceGroup,
    Value<String?>? rollSpec,
    Value<String?>? sticking,
    Value<String>? beamDirective,
    Value<String?>? dynamicMark,
    Value<String?>? dynamicGroupId,
    Value<int?>? dynamicBaseVelocity,
    Value<int?>? articulationBaseVelocity,
    Value<String?>? articulationBaseArticulation,
    Value<String?>? stemDirection,
    Value<int?>? importedVoice,
    Value<int?>? importedStaffPosition,
    Value<String?>? linearStemDirection,
    Value<bool>? tieToNext,
    Value<String?>? teacherComment,
    Value<String?>? exactTime,
    Value<bool>? durationIsExplicit,
    Value<int>? rowid,
  }) {
    return HitsCompanion(
      id: id ?? this.id,
      barId: barId ?? this.barId,
      instrument: instrument ?? this.instrument,
      tick: tick ?? this.tick,
      duration: duration ?? this.duration,
      velocity: velocity ?? this.velocity,
      articulation: articulation ?? this.articulation,
      technique: technique ?? this.technique,
      graceGroup: graceGroup ?? this.graceGroup,
      rollSpec: rollSpec ?? this.rollSpec,
      sticking: sticking ?? this.sticking,
      beamDirective: beamDirective ?? this.beamDirective,
      dynamicMark: dynamicMark ?? this.dynamicMark,
      dynamicGroupId: dynamicGroupId ?? this.dynamicGroupId,
      dynamicBaseVelocity: dynamicBaseVelocity ?? this.dynamicBaseVelocity,
      articulationBaseVelocity:
          articulationBaseVelocity ?? this.articulationBaseVelocity,
      articulationBaseArticulation:
          articulationBaseArticulation ?? this.articulationBaseArticulation,
      stemDirection: stemDirection ?? this.stemDirection,
      importedVoice: importedVoice ?? this.importedVoice,
      importedStaffPosition:
          importedStaffPosition ?? this.importedStaffPosition,
      linearStemDirection: linearStemDirection ?? this.linearStemDirection,
      tieToNext: tieToNext ?? this.tieToNext,
      teacherComment: teacherComment ?? this.teacherComment,
      exactTime: exactTime ?? this.exactTime,
      durationIsExplicit: durationIsExplicit ?? this.durationIsExplicit,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (barId.present) {
      map['bar_id'] = Variable<String>(barId.value);
    }
    if (instrument.present) {
      map['instrument'] = Variable<String>(instrument.value);
    }
    if (tick.present) {
      map['tick'] = Variable<int>(tick.value);
    }
    if (duration.present) {
      map['duration'] = Variable<int>(duration.value);
    }
    if (velocity.present) {
      map['velocity'] = Variable<int>(velocity.value);
    }
    if (articulation.present) {
      map['articulation'] = Variable<String>(articulation.value);
    }
    if (technique.present) {
      map['technique'] = Variable<String>(technique.value);
    }
    if (graceGroup.present) {
      map['grace_group'] = Variable<String>(graceGroup.value);
    }
    if (rollSpec.present) {
      map['roll_spec'] = Variable<String>(rollSpec.value);
    }
    if (sticking.present) {
      map['sticking'] = Variable<String>(sticking.value);
    }
    if (beamDirective.present) {
      map['beam_directive'] = Variable<String>(beamDirective.value);
    }
    if (dynamicMark.present) {
      map['dynamic_mark'] = Variable<String>(dynamicMark.value);
    }
    if (dynamicGroupId.present) {
      map['dynamic_group_id'] = Variable<String>(dynamicGroupId.value);
    }
    if (dynamicBaseVelocity.present) {
      map['dynamic_base_velocity'] = Variable<int>(dynamicBaseVelocity.value);
    }
    if (articulationBaseVelocity.present) {
      map['articulation_base_velocity'] = Variable<int>(
        articulationBaseVelocity.value,
      );
    }
    if (articulationBaseArticulation.present) {
      map['articulation_base_articulation'] = Variable<String>(
        articulationBaseArticulation.value,
      );
    }
    if (stemDirection.present) {
      map['stem_direction'] = Variable<String>(stemDirection.value);
    }
    if (importedVoice.present) {
      map['imported_voice'] = Variable<int>(importedVoice.value);
    }
    if (importedStaffPosition.present) {
      map['imported_staff_position'] = Variable<int>(
        importedStaffPosition.value,
      );
    }
    if (linearStemDirection.present) {
      map['linear_stem_direction'] = Variable<String>(
        linearStemDirection.value,
      );
    }
    if (tieToNext.present) {
      map['tie_to_next'] = Variable<bool>(tieToNext.value);
    }
    if (teacherComment.present) {
      map['teacher_comment'] = Variable<String>(teacherComment.value);
    }
    if (exactTime.present) {
      map['exact_time'] = Variable<String>(exactTime.value);
    }
    if (durationIsExplicit.present) {
      map['duration_is_explicit'] = Variable<bool>(durationIsExplicit.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('HitsCompanion(')
          ..write('id: $id, ')
          ..write('barId: $barId, ')
          ..write('instrument: $instrument, ')
          ..write('tick: $tick, ')
          ..write('duration: $duration, ')
          ..write('velocity: $velocity, ')
          ..write('articulation: $articulation, ')
          ..write('technique: $technique, ')
          ..write('graceGroup: $graceGroup, ')
          ..write('rollSpec: $rollSpec, ')
          ..write('sticking: $sticking, ')
          ..write('beamDirective: $beamDirective, ')
          ..write('dynamicMark: $dynamicMark, ')
          ..write('dynamicGroupId: $dynamicGroupId, ')
          ..write('dynamicBaseVelocity: $dynamicBaseVelocity, ')
          ..write('articulationBaseVelocity: $articulationBaseVelocity, ')
          ..write(
            'articulationBaseArticulation: $articulationBaseArticulation, ',
          )
          ..write('stemDirection: $stemDirection, ')
          ..write('importedVoice: $importedVoice, ')
          ..write('importedStaffPosition: $importedStaffPosition, ')
          ..write('linearStemDirection: $linearStemDirection, ')
          ..write('tieToNext: $tieToNext, ')
          ..write('teacherComment: $teacherComment, ')
          ..write('exactTime: $exactTime, ')
          ..write('durationIsExplicit: $durationIsExplicit, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $RestEventsTable extends RestEvents
    with TableInfo<$RestEventsTable, RestEvent> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $RestEventsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _barIdMeta = const VerificationMeta('barId');
  @override
  late final GeneratedColumn<String> barId = GeneratedColumn<String>(
    'bar_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES bars (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _instrumentMeta = const VerificationMeta(
    'instrument',
  );
  @override
  late final GeneratedColumn<String> instrument = GeneratedColumn<String>(
    'instrument',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _tickMeta = const VerificationMeta('tick');
  @override
  late final GeneratedColumn<int> tick = GeneratedColumn<int>(
    'tick',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _durationMeta = const VerificationMeta(
    'duration',
  );
  @override
  late final GeneratedColumn<int> duration = GeneratedColumn<int>(
    'duration',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, barId, instrument, tick, duration];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'rest_events';
  @override
  VerificationContext validateIntegrity(
    Insertable<RestEvent> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('bar_id')) {
      context.handle(
        _barIdMeta,
        barId.isAcceptableOrUnknown(data['bar_id']!, _barIdMeta),
      );
    } else if (isInserting) {
      context.missing(_barIdMeta);
    }
    if (data.containsKey('instrument')) {
      context.handle(
        _instrumentMeta,
        instrument.isAcceptableOrUnknown(data['instrument']!, _instrumentMeta),
      );
    } else if (isInserting) {
      context.missing(_instrumentMeta);
    }
    if (data.containsKey('tick')) {
      context.handle(
        _tickMeta,
        tick.isAcceptableOrUnknown(data['tick']!, _tickMeta),
      );
    } else if (isInserting) {
      context.missing(_tickMeta);
    }
    if (data.containsKey('duration')) {
      context.handle(
        _durationMeta,
        duration.isAcceptableOrUnknown(data['duration']!, _durationMeta),
      );
    } else if (isInserting) {
      context.missing(_durationMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  RestEvent map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return RestEvent(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      barId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}bar_id'],
      )!,
      instrument: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}instrument'],
      )!,
      tick: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}tick'],
      )!,
      duration: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}duration'],
      )!,
    );
  }

  @override
  $RestEventsTable createAlias(String alias) {
    return $RestEventsTable(attachedDatabase, alias);
  }
}

class RestEvent extends DataClass implements Insertable<RestEvent> {
  final String id;
  final String barId;
  final String instrument;
  final int tick;
  final int duration;
  const RestEvent({
    required this.id,
    required this.barId,
    required this.instrument,
    required this.tick,
    required this.duration,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['bar_id'] = Variable<String>(barId);
    map['instrument'] = Variable<String>(instrument);
    map['tick'] = Variable<int>(tick);
    map['duration'] = Variable<int>(duration);
    return map;
  }

  RestEventsCompanion toCompanion(bool nullToAbsent) {
    return RestEventsCompanion(
      id: Value(id),
      barId: Value(barId),
      instrument: Value(instrument),
      tick: Value(tick),
      duration: Value(duration),
    );
  }

  factory RestEvent.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return RestEvent(
      id: serializer.fromJson<String>(json['id']),
      barId: serializer.fromJson<String>(json['barId']),
      instrument: serializer.fromJson<String>(json['instrument']),
      tick: serializer.fromJson<int>(json['tick']),
      duration: serializer.fromJson<int>(json['duration']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'barId': serializer.toJson<String>(barId),
      'instrument': serializer.toJson<String>(instrument),
      'tick': serializer.toJson<int>(tick),
      'duration': serializer.toJson<int>(duration),
    };
  }

  RestEvent copyWith({
    String? id,
    String? barId,
    String? instrument,
    int? tick,
    int? duration,
  }) => RestEvent(
    id: id ?? this.id,
    barId: barId ?? this.barId,
    instrument: instrument ?? this.instrument,
    tick: tick ?? this.tick,
    duration: duration ?? this.duration,
  );
  RestEvent copyWithCompanion(RestEventsCompanion data) {
    return RestEvent(
      id: data.id.present ? data.id.value : this.id,
      barId: data.barId.present ? data.barId.value : this.barId,
      instrument: data.instrument.present
          ? data.instrument.value
          : this.instrument,
      tick: data.tick.present ? data.tick.value : this.tick,
      duration: data.duration.present ? data.duration.value : this.duration,
    );
  }

  @override
  String toString() {
    return (StringBuffer('RestEvent(')
          ..write('id: $id, ')
          ..write('barId: $barId, ')
          ..write('instrument: $instrument, ')
          ..write('tick: $tick, ')
          ..write('duration: $duration')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, barId, instrument, tick, duration);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RestEvent &&
          other.id == this.id &&
          other.barId == this.barId &&
          other.instrument == this.instrument &&
          other.tick == this.tick &&
          other.duration == this.duration);
}

class RestEventsCompanion extends UpdateCompanion<RestEvent> {
  final Value<String> id;
  final Value<String> barId;
  final Value<String> instrument;
  final Value<int> tick;
  final Value<int> duration;
  final Value<int> rowid;
  const RestEventsCompanion({
    this.id = const Value.absent(),
    this.barId = const Value.absent(),
    this.instrument = const Value.absent(),
    this.tick = const Value.absent(),
    this.duration = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  RestEventsCompanion.insert({
    required String id,
    required String barId,
    required String instrument,
    required int tick,
    required int duration,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       barId = Value(barId),
       instrument = Value(instrument),
       tick = Value(tick),
       duration = Value(duration);
  static Insertable<RestEvent> custom({
    Expression<String>? id,
    Expression<String>? barId,
    Expression<String>? instrument,
    Expression<int>? tick,
    Expression<int>? duration,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (barId != null) 'bar_id': barId,
      if (instrument != null) 'instrument': instrument,
      if (tick != null) 'tick': tick,
      if (duration != null) 'duration': duration,
      if (rowid != null) 'rowid': rowid,
    });
  }

  RestEventsCompanion copyWith({
    Value<String>? id,
    Value<String>? barId,
    Value<String>? instrument,
    Value<int>? tick,
    Value<int>? duration,
    Value<int>? rowid,
  }) {
    return RestEventsCompanion(
      id: id ?? this.id,
      barId: barId ?? this.barId,
      instrument: instrument ?? this.instrument,
      tick: tick ?? this.tick,
      duration: duration ?? this.duration,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (barId.present) {
      map['bar_id'] = Variable<String>(barId.value);
    }
    if (instrument.present) {
      map['instrument'] = Variable<String>(instrument.value);
    }
    if (tick.present) {
      map['tick'] = Variable<int>(tick.value);
    }
    if (duration.present) {
      map['duration'] = Variable<int>(duration.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('RestEventsCompanion(')
          ..write('id: $id, ')
          ..write('barId: $barId, ')
          ..write('instrument: $instrument, ')
          ..write('tick: $tick, ')
          ..write('duration: $duration, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $DictationSessionsTable extends DictationSessions
    with TableInfo<$DictationSessionsTable, DictationSession> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $DictationSessionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _completedAtMeta = const VerificationMeta(
    'completedAt',
  );
  @override
  late final GeneratedColumn<DateTime> completedAt = GeneratedColumn<DateTime>(
    'completed_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _tempoMeta = const VerificationMeta('tempo');
  @override
  late final GeneratedColumn<int> tempo = GeneratedColumn<int>(
    'tempo',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _numeratorMeta = const VerificationMeta(
    'numerator',
  );
  @override
  late final GeneratedColumn<int> numerator = GeneratedColumn<int>(
    'numerator',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _denominatorMeta = const VerificationMeta(
    'denominator',
  );
  @override
  late final GeneratedColumn<int> denominator = GeneratedColumn<int>(
    'denominator',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _barsMeta = const VerificationMeta('bars');
  @override
  late final GeneratedColumn<int> bars = GeneratedColumn<int>(
    'bars',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _repeatsMeta = const VerificationMeta(
    'repeats',
  );
  @override
  late final GeneratedColumn<int> repeats = GeneratedColumn<int>(
    'repeats',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _scorePercentMeta = const VerificationMeta(
    'scorePercent',
  );
  @override
  late final GeneratedColumn<int> scorePercent = GeneratedColumn<int>(
    'score_percent',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _correctHitsMeta = const VerificationMeta(
    'correctHits',
  );
  @override
  late final GeneratedColumn<int> correctHits = GeneratedColumn<int>(
    'correct_hits',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _expectedHitsMeta = const VerificationMeta(
    'expectedHits',
  );
  @override
  late final GeneratedColumn<int> expectedHits = GeneratedColumn<int>(
    'expected_hits',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _earlyCountMeta = const VerificationMeta(
    'earlyCount',
  );
  @override
  late final GeneratedColumn<int> earlyCount = GeneratedColumn<int>(
    'early_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _lateCountMeta = const VerificationMeta(
    'lateCount',
  );
  @override
  late final GeneratedColumn<int> lateCount = GeneratedColumn<int>(
    'late_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _missedCountMeta = const VerificationMeta(
    'missedCount',
  );
  @override
  late final GeneratedColumn<int> missedCount = GeneratedColumn<int>(
    'missed_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _extraCountMeta = const VerificationMeta(
    'extraCount',
  );
  @override
  late final GeneratedColumn<int> extraCount = GeneratedColumn<int>(
    'extra_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _toleranceMillisecondsMeta =
      const VerificationMeta('toleranceMilliseconds');
  @override
  late final GeneratedColumn<double> toleranceMilliseconds =
      GeneratedColumn<double>(
        'tolerance_milliseconds',
        aliasedName,
        false,
        type: DriftSqlType.double,
        requiredDuringInsert: true,
      );
  static const VerificationMeta _durationsMeta = const VerificationMeta(
    'durations',
  );
  @override
  late final GeneratedColumn<String> durations = GeneratedColumn<String>(
    'durations',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _includeRestsMeta = const VerificationMeta(
    'includeRests',
  );
  @override
  late final GeneratedColumn<bool> includeRests = GeneratedColumn<bool>(
    'include_rests',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("include_rests" IN (0, 1))',
    ),
  );
  static const VerificationMeta _accentsAndSyncopationMeta =
      const VerificationMeta('accentsAndSyncopation');
  @override
  late final GeneratedColumn<bool> accentsAndSyncopation =
      GeneratedColumn<bool>(
        'accents_and_syncopation',
        aliasedName,
        false,
        type: DriftSqlType.bool,
        requiredDuringInsert: true,
        defaultConstraints: GeneratedColumn.constraintIsAlways(
          'CHECK ("accents_and_syncopation" IN (0, 1))',
        ),
      );
  static const VerificationMeta _densityMeta = const VerificationMeta(
    'density',
  );
  @override
  late final GeneratedColumn<double> density = GeneratedColumn<double>(
    'density',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _targetOnsetsMeta = const VerificationMeta(
    'targetOnsets',
  );
  @override
  late final GeneratedColumn<String> targetOnsets = GeneratedColumn<String>(
    'target_onsets',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _responseOnsetsMeta = const VerificationMeta(
    'responseOnsets',
  );
  @override
  late final GeneratedColumn<String> responseOnsets = GeneratedColumn<String>(
    'response_onsets',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    completedAt,
    tempo,
    numerator,
    denominator,
    bars,
    repeats,
    scorePercent,
    correctHits,
    expectedHits,
    earlyCount,
    lateCount,
    missedCount,
    extraCount,
    toleranceMilliseconds,
    durations,
    includeRests,
    accentsAndSyncopation,
    density,
    targetOnsets,
    responseOnsets,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'dictation_sessions';
  @override
  VerificationContext validateIntegrity(
    Insertable<DictationSession> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('completed_at')) {
      context.handle(
        _completedAtMeta,
        completedAt.isAcceptableOrUnknown(
          data['completed_at']!,
          _completedAtMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_completedAtMeta);
    }
    if (data.containsKey('tempo')) {
      context.handle(
        _tempoMeta,
        tempo.isAcceptableOrUnknown(data['tempo']!, _tempoMeta),
      );
    } else if (isInserting) {
      context.missing(_tempoMeta);
    }
    if (data.containsKey('numerator')) {
      context.handle(
        _numeratorMeta,
        numerator.isAcceptableOrUnknown(data['numerator']!, _numeratorMeta),
      );
    } else if (isInserting) {
      context.missing(_numeratorMeta);
    }
    if (data.containsKey('denominator')) {
      context.handle(
        _denominatorMeta,
        denominator.isAcceptableOrUnknown(
          data['denominator']!,
          _denominatorMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_denominatorMeta);
    }
    if (data.containsKey('bars')) {
      context.handle(
        _barsMeta,
        bars.isAcceptableOrUnknown(data['bars']!, _barsMeta),
      );
    } else if (isInserting) {
      context.missing(_barsMeta);
    }
    if (data.containsKey('repeats')) {
      context.handle(
        _repeatsMeta,
        repeats.isAcceptableOrUnknown(data['repeats']!, _repeatsMeta),
      );
    } else if (isInserting) {
      context.missing(_repeatsMeta);
    }
    if (data.containsKey('score_percent')) {
      context.handle(
        _scorePercentMeta,
        scorePercent.isAcceptableOrUnknown(
          data['score_percent']!,
          _scorePercentMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_scorePercentMeta);
    }
    if (data.containsKey('correct_hits')) {
      context.handle(
        _correctHitsMeta,
        correctHits.isAcceptableOrUnknown(
          data['correct_hits']!,
          _correctHitsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_correctHitsMeta);
    }
    if (data.containsKey('expected_hits')) {
      context.handle(
        _expectedHitsMeta,
        expectedHits.isAcceptableOrUnknown(
          data['expected_hits']!,
          _expectedHitsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_expectedHitsMeta);
    }
    if (data.containsKey('early_count')) {
      context.handle(
        _earlyCountMeta,
        earlyCount.isAcceptableOrUnknown(data['early_count']!, _earlyCountMeta),
      );
    } else if (isInserting) {
      context.missing(_earlyCountMeta);
    }
    if (data.containsKey('late_count')) {
      context.handle(
        _lateCountMeta,
        lateCount.isAcceptableOrUnknown(data['late_count']!, _lateCountMeta),
      );
    } else if (isInserting) {
      context.missing(_lateCountMeta);
    }
    if (data.containsKey('missed_count')) {
      context.handle(
        _missedCountMeta,
        missedCount.isAcceptableOrUnknown(
          data['missed_count']!,
          _missedCountMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_missedCountMeta);
    }
    if (data.containsKey('extra_count')) {
      context.handle(
        _extraCountMeta,
        extraCount.isAcceptableOrUnknown(data['extra_count']!, _extraCountMeta),
      );
    } else if (isInserting) {
      context.missing(_extraCountMeta);
    }
    if (data.containsKey('tolerance_milliseconds')) {
      context.handle(
        _toleranceMillisecondsMeta,
        toleranceMilliseconds.isAcceptableOrUnknown(
          data['tolerance_milliseconds']!,
          _toleranceMillisecondsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_toleranceMillisecondsMeta);
    }
    if (data.containsKey('durations')) {
      context.handle(
        _durationsMeta,
        durations.isAcceptableOrUnknown(data['durations']!, _durationsMeta),
      );
    } else if (isInserting) {
      context.missing(_durationsMeta);
    }
    if (data.containsKey('include_rests')) {
      context.handle(
        _includeRestsMeta,
        includeRests.isAcceptableOrUnknown(
          data['include_rests']!,
          _includeRestsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_includeRestsMeta);
    }
    if (data.containsKey('accents_and_syncopation')) {
      context.handle(
        _accentsAndSyncopationMeta,
        accentsAndSyncopation.isAcceptableOrUnknown(
          data['accents_and_syncopation']!,
          _accentsAndSyncopationMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_accentsAndSyncopationMeta);
    }
    if (data.containsKey('density')) {
      context.handle(
        _densityMeta,
        density.isAcceptableOrUnknown(data['density']!, _densityMeta),
      );
    } else if (isInserting) {
      context.missing(_densityMeta);
    }
    if (data.containsKey('target_onsets')) {
      context.handle(
        _targetOnsetsMeta,
        targetOnsets.isAcceptableOrUnknown(
          data['target_onsets']!,
          _targetOnsetsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_targetOnsetsMeta);
    }
    if (data.containsKey('response_onsets')) {
      context.handle(
        _responseOnsetsMeta,
        responseOnsets.isAcceptableOrUnknown(
          data['response_onsets']!,
          _responseOnsetsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_responseOnsetsMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  DictationSession map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return DictationSession(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      completedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}completed_at'],
      )!,
      tempo: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}tempo'],
      )!,
      numerator: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}numerator'],
      )!,
      denominator: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}denominator'],
      )!,
      bars: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}bars'],
      )!,
      repeats: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}repeats'],
      )!,
      scorePercent: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}score_percent'],
      )!,
      correctHits: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}correct_hits'],
      )!,
      expectedHits: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}expected_hits'],
      )!,
      earlyCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}early_count'],
      )!,
      lateCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}late_count'],
      )!,
      missedCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}missed_count'],
      )!,
      extraCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}extra_count'],
      )!,
      toleranceMilliseconds: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}tolerance_milliseconds'],
      )!,
      durations: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}durations'],
      )!,
      includeRests: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}include_rests'],
      )!,
      accentsAndSyncopation: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}accents_and_syncopation'],
      )!,
      density: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}density'],
      )!,
      targetOnsets: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}target_onsets'],
      )!,
      responseOnsets: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}response_onsets'],
      )!,
    );
  }

  @override
  $DictationSessionsTable createAlias(String alias) {
    return $DictationSessionsTable(attachedDatabase, alias);
  }
}

class DictationSession extends DataClass
    implements Insertable<DictationSession> {
  final String id;
  final DateTime completedAt;
  final int tempo;
  final int numerator;
  final int denominator;
  final int bars;
  final int repeats;
  final int scorePercent;
  final int correctHits;
  final int expectedHits;
  final int earlyCount;
  final int lateCount;
  final int missedCount;
  final int extraCount;
  final double toleranceMilliseconds;
  final String durations;
  final bool includeRests;
  final bool accentsAndSyncopation;
  final double density;
  final String targetOnsets;
  final String responseOnsets;
  const DictationSession({
    required this.id,
    required this.completedAt,
    required this.tempo,
    required this.numerator,
    required this.denominator,
    required this.bars,
    required this.repeats,
    required this.scorePercent,
    required this.correctHits,
    required this.expectedHits,
    required this.earlyCount,
    required this.lateCount,
    required this.missedCount,
    required this.extraCount,
    required this.toleranceMilliseconds,
    required this.durations,
    required this.includeRests,
    required this.accentsAndSyncopation,
    required this.density,
    required this.targetOnsets,
    required this.responseOnsets,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['completed_at'] = Variable<DateTime>(completedAt);
    map['tempo'] = Variable<int>(tempo);
    map['numerator'] = Variable<int>(numerator);
    map['denominator'] = Variable<int>(denominator);
    map['bars'] = Variable<int>(bars);
    map['repeats'] = Variable<int>(repeats);
    map['score_percent'] = Variable<int>(scorePercent);
    map['correct_hits'] = Variable<int>(correctHits);
    map['expected_hits'] = Variable<int>(expectedHits);
    map['early_count'] = Variable<int>(earlyCount);
    map['late_count'] = Variable<int>(lateCount);
    map['missed_count'] = Variable<int>(missedCount);
    map['extra_count'] = Variable<int>(extraCount);
    map['tolerance_milliseconds'] = Variable<double>(toleranceMilliseconds);
    map['durations'] = Variable<String>(durations);
    map['include_rests'] = Variable<bool>(includeRests);
    map['accents_and_syncopation'] = Variable<bool>(accentsAndSyncopation);
    map['density'] = Variable<double>(density);
    map['target_onsets'] = Variable<String>(targetOnsets);
    map['response_onsets'] = Variable<String>(responseOnsets);
    return map;
  }

  DictationSessionsCompanion toCompanion(bool nullToAbsent) {
    return DictationSessionsCompanion(
      id: Value(id),
      completedAt: Value(completedAt),
      tempo: Value(tempo),
      numerator: Value(numerator),
      denominator: Value(denominator),
      bars: Value(bars),
      repeats: Value(repeats),
      scorePercent: Value(scorePercent),
      correctHits: Value(correctHits),
      expectedHits: Value(expectedHits),
      earlyCount: Value(earlyCount),
      lateCount: Value(lateCount),
      missedCount: Value(missedCount),
      extraCount: Value(extraCount),
      toleranceMilliseconds: Value(toleranceMilliseconds),
      durations: Value(durations),
      includeRests: Value(includeRests),
      accentsAndSyncopation: Value(accentsAndSyncopation),
      density: Value(density),
      targetOnsets: Value(targetOnsets),
      responseOnsets: Value(responseOnsets),
    );
  }

  factory DictationSession.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return DictationSession(
      id: serializer.fromJson<String>(json['id']),
      completedAt: serializer.fromJson<DateTime>(json['completedAt']),
      tempo: serializer.fromJson<int>(json['tempo']),
      numerator: serializer.fromJson<int>(json['numerator']),
      denominator: serializer.fromJson<int>(json['denominator']),
      bars: serializer.fromJson<int>(json['bars']),
      repeats: serializer.fromJson<int>(json['repeats']),
      scorePercent: serializer.fromJson<int>(json['scorePercent']),
      correctHits: serializer.fromJson<int>(json['correctHits']),
      expectedHits: serializer.fromJson<int>(json['expectedHits']),
      earlyCount: serializer.fromJson<int>(json['earlyCount']),
      lateCount: serializer.fromJson<int>(json['lateCount']),
      missedCount: serializer.fromJson<int>(json['missedCount']),
      extraCount: serializer.fromJson<int>(json['extraCount']),
      toleranceMilliseconds: serializer.fromJson<double>(
        json['toleranceMilliseconds'],
      ),
      durations: serializer.fromJson<String>(json['durations']),
      includeRests: serializer.fromJson<bool>(json['includeRests']),
      accentsAndSyncopation: serializer.fromJson<bool>(
        json['accentsAndSyncopation'],
      ),
      density: serializer.fromJson<double>(json['density']),
      targetOnsets: serializer.fromJson<String>(json['targetOnsets']),
      responseOnsets: serializer.fromJson<String>(json['responseOnsets']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'completedAt': serializer.toJson<DateTime>(completedAt),
      'tempo': serializer.toJson<int>(tempo),
      'numerator': serializer.toJson<int>(numerator),
      'denominator': serializer.toJson<int>(denominator),
      'bars': serializer.toJson<int>(bars),
      'repeats': serializer.toJson<int>(repeats),
      'scorePercent': serializer.toJson<int>(scorePercent),
      'correctHits': serializer.toJson<int>(correctHits),
      'expectedHits': serializer.toJson<int>(expectedHits),
      'earlyCount': serializer.toJson<int>(earlyCount),
      'lateCount': serializer.toJson<int>(lateCount),
      'missedCount': serializer.toJson<int>(missedCount),
      'extraCount': serializer.toJson<int>(extraCount),
      'toleranceMilliseconds': serializer.toJson<double>(toleranceMilliseconds),
      'durations': serializer.toJson<String>(durations),
      'includeRests': serializer.toJson<bool>(includeRests),
      'accentsAndSyncopation': serializer.toJson<bool>(accentsAndSyncopation),
      'density': serializer.toJson<double>(density),
      'targetOnsets': serializer.toJson<String>(targetOnsets),
      'responseOnsets': serializer.toJson<String>(responseOnsets),
    };
  }

  DictationSession copyWith({
    String? id,
    DateTime? completedAt,
    int? tempo,
    int? numerator,
    int? denominator,
    int? bars,
    int? repeats,
    int? scorePercent,
    int? correctHits,
    int? expectedHits,
    int? earlyCount,
    int? lateCount,
    int? missedCount,
    int? extraCount,
    double? toleranceMilliseconds,
    String? durations,
    bool? includeRests,
    bool? accentsAndSyncopation,
    double? density,
    String? targetOnsets,
    String? responseOnsets,
  }) => DictationSession(
    id: id ?? this.id,
    completedAt: completedAt ?? this.completedAt,
    tempo: tempo ?? this.tempo,
    numerator: numerator ?? this.numerator,
    denominator: denominator ?? this.denominator,
    bars: bars ?? this.bars,
    repeats: repeats ?? this.repeats,
    scorePercent: scorePercent ?? this.scorePercent,
    correctHits: correctHits ?? this.correctHits,
    expectedHits: expectedHits ?? this.expectedHits,
    earlyCount: earlyCount ?? this.earlyCount,
    lateCount: lateCount ?? this.lateCount,
    missedCount: missedCount ?? this.missedCount,
    extraCount: extraCount ?? this.extraCount,
    toleranceMilliseconds: toleranceMilliseconds ?? this.toleranceMilliseconds,
    durations: durations ?? this.durations,
    includeRests: includeRests ?? this.includeRests,
    accentsAndSyncopation: accentsAndSyncopation ?? this.accentsAndSyncopation,
    density: density ?? this.density,
    targetOnsets: targetOnsets ?? this.targetOnsets,
    responseOnsets: responseOnsets ?? this.responseOnsets,
  );
  DictationSession copyWithCompanion(DictationSessionsCompanion data) {
    return DictationSession(
      id: data.id.present ? data.id.value : this.id,
      completedAt: data.completedAt.present
          ? data.completedAt.value
          : this.completedAt,
      tempo: data.tempo.present ? data.tempo.value : this.tempo,
      numerator: data.numerator.present ? data.numerator.value : this.numerator,
      denominator: data.denominator.present
          ? data.denominator.value
          : this.denominator,
      bars: data.bars.present ? data.bars.value : this.bars,
      repeats: data.repeats.present ? data.repeats.value : this.repeats,
      scorePercent: data.scorePercent.present
          ? data.scorePercent.value
          : this.scorePercent,
      correctHits: data.correctHits.present
          ? data.correctHits.value
          : this.correctHits,
      expectedHits: data.expectedHits.present
          ? data.expectedHits.value
          : this.expectedHits,
      earlyCount: data.earlyCount.present
          ? data.earlyCount.value
          : this.earlyCount,
      lateCount: data.lateCount.present ? data.lateCount.value : this.lateCount,
      missedCount: data.missedCount.present
          ? data.missedCount.value
          : this.missedCount,
      extraCount: data.extraCount.present
          ? data.extraCount.value
          : this.extraCount,
      toleranceMilliseconds: data.toleranceMilliseconds.present
          ? data.toleranceMilliseconds.value
          : this.toleranceMilliseconds,
      durations: data.durations.present ? data.durations.value : this.durations,
      includeRests: data.includeRests.present
          ? data.includeRests.value
          : this.includeRests,
      accentsAndSyncopation: data.accentsAndSyncopation.present
          ? data.accentsAndSyncopation.value
          : this.accentsAndSyncopation,
      density: data.density.present ? data.density.value : this.density,
      targetOnsets: data.targetOnsets.present
          ? data.targetOnsets.value
          : this.targetOnsets,
      responseOnsets: data.responseOnsets.present
          ? data.responseOnsets.value
          : this.responseOnsets,
    );
  }

  @override
  String toString() {
    return (StringBuffer('DictationSession(')
          ..write('id: $id, ')
          ..write('completedAt: $completedAt, ')
          ..write('tempo: $tempo, ')
          ..write('numerator: $numerator, ')
          ..write('denominator: $denominator, ')
          ..write('bars: $bars, ')
          ..write('repeats: $repeats, ')
          ..write('scorePercent: $scorePercent, ')
          ..write('correctHits: $correctHits, ')
          ..write('expectedHits: $expectedHits, ')
          ..write('earlyCount: $earlyCount, ')
          ..write('lateCount: $lateCount, ')
          ..write('missedCount: $missedCount, ')
          ..write('extraCount: $extraCount, ')
          ..write('toleranceMilliseconds: $toleranceMilliseconds, ')
          ..write('durations: $durations, ')
          ..write('includeRests: $includeRests, ')
          ..write('accentsAndSyncopation: $accentsAndSyncopation, ')
          ..write('density: $density, ')
          ..write('targetOnsets: $targetOnsets, ')
          ..write('responseOnsets: $responseOnsets')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hashAll([
    id,
    completedAt,
    tempo,
    numerator,
    denominator,
    bars,
    repeats,
    scorePercent,
    correctHits,
    expectedHits,
    earlyCount,
    lateCount,
    missedCount,
    extraCount,
    toleranceMilliseconds,
    durations,
    includeRests,
    accentsAndSyncopation,
    density,
    targetOnsets,
    responseOnsets,
  ]);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DictationSession &&
          other.id == this.id &&
          other.completedAt == this.completedAt &&
          other.tempo == this.tempo &&
          other.numerator == this.numerator &&
          other.denominator == this.denominator &&
          other.bars == this.bars &&
          other.repeats == this.repeats &&
          other.scorePercent == this.scorePercent &&
          other.correctHits == this.correctHits &&
          other.expectedHits == this.expectedHits &&
          other.earlyCount == this.earlyCount &&
          other.lateCount == this.lateCount &&
          other.missedCount == this.missedCount &&
          other.extraCount == this.extraCount &&
          other.toleranceMilliseconds == this.toleranceMilliseconds &&
          other.durations == this.durations &&
          other.includeRests == this.includeRests &&
          other.accentsAndSyncopation == this.accentsAndSyncopation &&
          other.density == this.density &&
          other.targetOnsets == this.targetOnsets &&
          other.responseOnsets == this.responseOnsets);
}

class DictationSessionsCompanion extends UpdateCompanion<DictationSession> {
  final Value<String> id;
  final Value<DateTime> completedAt;
  final Value<int> tempo;
  final Value<int> numerator;
  final Value<int> denominator;
  final Value<int> bars;
  final Value<int> repeats;
  final Value<int> scorePercent;
  final Value<int> correctHits;
  final Value<int> expectedHits;
  final Value<int> earlyCount;
  final Value<int> lateCount;
  final Value<int> missedCount;
  final Value<int> extraCount;
  final Value<double> toleranceMilliseconds;
  final Value<String> durations;
  final Value<bool> includeRests;
  final Value<bool> accentsAndSyncopation;
  final Value<double> density;
  final Value<String> targetOnsets;
  final Value<String> responseOnsets;
  final Value<int> rowid;
  const DictationSessionsCompanion({
    this.id = const Value.absent(),
    this.completedAt = const Value.absent(),
    this.tempo = const Value.absent(),
    this.numerator = const Value.absent(),
    this.denominator = const Value.absent(),
    this.bars = const Value.absent(),
    this.repeats = const Value.absent(),
    this.scorePercent = const Value.absent(),
    this.correctHits = const Value.absent(),
    this.expectedHits = const Value.absent(),
    this.earlyCount = const Value.absent(),
    this.lateCount = const Value.absent(),
    this.missedCount = const Value.absent(),
    this.extraCount = const Value.absent(),
    this.toleranceMilliseconds = const Value.absent(),
    this.durations = const Value.absent(),
    this.includeRests = const Value.absent(),
    this.accentsAndSyncopation = const Value.absent(),
    this.density = const Value.absent(),
    this.targetOnsets = const Value.absent(),
    this.responseOnsets = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  DictationSessionsCompanion.insert({
    required String id,
    required DateTime completedAt,
    required int tempo,
    required int numerator,
    required int denominator,
    required int bars,
    required int repeats,
    required int scorePercent,
    required int correctHits,
    required int expectedHits,
    required int earlyCount,
    required int lateCount,
    required int missedCount,
    required int extraCount,
    required double toleranceMilliseconds,
    required String durations,
    required bool includeRests,
    required bool accentsAndSyncopation,
    required double density,
    required String targetOnsets,
    required String responseOnsets,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       completedAt = Value(completedAt),
       tempo = Value(tempo),
       numerator = Value(numerator),
       denominator = Value(denominator),
       bars = Value(bars),
       repeats = Value(repeats),
       scorePercent = Value(scorePercent),
       correctHits = Value(correctHits),
       expectedHits = Value(expectedHits),
       earlyCount = Value(earlyCount),
       lateCount = Value(lateCount),
       missedCount = Value(missedCount),
       extraCount = Value(extraCount),
       toleranceMilliseconds = Value(toleranceMilliseconds),
       durations = Value(durations),
       includeRests = Value(includeRests),
       accentsAndSyncopation = Value(accentsAndSyncopation),
       density = Value(density),
       targetOnsets = Value(targetOnsets),
       responseOnsets = Value(responseOnsets);
  static Insertable<DictationSession> custom({
    Expression<String>? id,
    Expression<DateTime>? completedAt,
    Expression<int>? tempo,
    Expression<int>? numerator,
    Expression<int>? denominator,
    Expression<int>? bars,
    Expression<int>? repeats,
    Expression<int>? scorePercent,
    Expression<int>? correctHits,
    Expression<int>? expectedHits,
    Expression<int>? earlyCount,
    Expression<int>? lateCount,
    Expression<int>? missedCount,
    Expression<int>? extraCount,
    Expression<double>? toleranceMilliseconds,
    Expression<String>? durations,
    Expression<bool>? includeRests,
    Expression<bool>? accentsAndSyncopation,
    Expression<double>? density,
    Expression<String>? targetOnsets,
    Expression<String>? responseOnsets,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (completedAt != null) 'completed_at': completedAt,
      if (tempo != null) 'tempo': tempo,
      if (numerator != null) 'numerator': numerator,
      if (denominator != null) 'denominator': denominator,
      if (bars != null) 'bars': bars,
      if (repeats != null) 'repeats': repeats,
      if (scorePercent != null) 'score_percent': scorePercent,
      if (correctHits != null) 'correct_hits': correctHits,
      if (expectedHits != null) 'expected_hits': expectedHits,
      if (earlyCount != null) 'early_count': earlyCount,
      if (lateCount != null) 'late_count': lateCount,
      if (missedCount != null) 'missed_count': missedCount,
      if (extraCount != null) 'extra_count': extraCount,
      if (toleranceMilliseconds != null)
        'tolerance_milliseconds': toleranceMilliseconds,
      if (durations != null) 'durations': durations,
      if (includeRests != null) 'include_rests': includeRests,
      if (accentsAndSyncopation != null)
        'accents_and_syncopation': accentsAndSyncopation,
      if (density != null) 'density': density,
      if (targetOnsets != null) 'target_onsets': targetOnsets,
      if (responseOnsets != null) 'response_onsets': responseOnsets,
      if (rowid != null) 'rowid': rowid,
    });
  }

  DictationSessionsCompanion copyWith({
    Value<String>? id,
    Value<DateTime>? completedAt,
    Value<int>? tempo,
    Value<int>? numerator,
    Value<int>? denominator,
    Value<int>? bars,
    Value<int>? repeats,
    Value<int>? scorePercent,
    Value<int>? correctHits,
    Value<int>? expectedHits,
    Value<int>? earlyCount,
    Value<int>? lateCount,
    Value<int>? missedCount,
    Value<int>? extraCount,
    Value<double>? toleranceMilliseconds,
    Value<String>? durations,
    Value<bool>? includeRests,
    Value<bool>? accentsAndSyncopation,
    Value<double>? density,
    Value<String>? targetOnsets,
    Value<String>? responseOnsets,
    Value<int>? rowid,
  }) {
    return DictationSessionsCompanion(
      id: id ?? this.id,
      completedAt: completedAt ?? this.completedAt,
      tempo: tempo ?? this.tempo,
      numerator: numerator ?? this.numerator,
      denominator: denominator ?? this.denominator,
      bars: bars ?? this.bars,
      repeats: repeats ?? this.repeats,
      scorePercent: scorePercent ?? this.scorePercent,
      correctHits: correctHits ?? this.correctHits,
      expectedHits: expectedHits ?? this.expectedHits,
      earlyCount: earlyCount ?? this.earlyCount,
      lateCount: lateCount ?? this.lateCount,
      missedCount: missedCount ?? this.missedCount,
      extraCount: extraCount ?? this.extraCount,
      toleranceMilliseconds:
          toleranceMilliseconds ?? this.toleranceMilliseconds,
      durations: durations ?? this.durations,
      includeRests: includeRests ?? this.includeRests,
      accentsAndSyncopation:
          accentsAndSyncopation ?? this.accentsAndSyncopation,
      density: density ?? this.density,
      targetOnsets: targetOnsets ?? this.targetOnsets,
      responseOnsets: responseOnsets ?? this.responseOnsets,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (completedAt.present) {
      map['completed_at'] = Variable<DateTime>(completedAt.value);
    }
    if (tempo.present) {
      map['tempo'] = Variable<int>(tempo.value);
    }
    if (numerator.present) {
      map['numerator'] = Variable<int>(numerator.value);
    }
    if (denominator.present) {
      map['denominator'] = Variable<int>(denominator.value);
    }
    if (bars.present) {
      map['bars'] = Variable<int>(bars.value);
    }
    if (repeats.present) {
      map['repeats'] = Variable<int>(repeats.value);
    }
    if (scorePercent.present) {
      map['score_percent'] = Variable<int>(scorePercent.value);
    }
    if (correctHits.present) {
      map['correct_hits'] = Variable<int>(correctHits.value);
    }
    if (expectedHits.present) {
      map['expected_hits'] = Variable<int>(expectedHits.value);
    }
    if (earlyCount.present) {
      map['early_count'] = Variable<int>(earlyCount.value);
    }
    if (lateCount.present) {
      map['late_count'] = Variable<int>(lateCount.value);
    }
    if (missedCount.present) {
      map['missed_count'] = Variable<int>(missedCount.value);
    }
    if (extraCount.present) {
      map['extra_count'] = Variable<int>(extraCount.value);
    }
    if (toleranceMilliseconds.present) {
      map['tolerance_milliseconds'] = Variable<double>(
        toleranceMilliseconds.value,
      );
    }
    if (durations.present) {
      map['durations'] = Variable<String>(durations.value);
    }
    if (includeRests.present) {
      map['include_rests'] = Variable<bool>(includeRests.value);
    }
    if (accentsAndSyncopation.present) {
      map['accents_and_syncopation'] = Variable<bool>(
        accentsAndSyncopation.value,
      );
    }
    if (density.present) {
      map['density'] = Variable<double>(density.value);
    }
    if (targetOnsets.present) {
      map['target_onsets'] = Variable<String>(targetOnsets.value);
    }
    if (responseOnsets.present) {
      map['response_onsets'] = Variable<String>(responseOnsets.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('DictationSessionsCompanion(')
          ..write('id: $id, ')
          ..write('completedAt: $completedAt, ')
          ..write('tempo: $tempo, ')
          ..write('numerator: $numerator, ')
          ..write('denominator: $denominator, ')
          ..write('bars: $bars, ')
          ..write('repeats: $repeats, ')
          ..write('scorePercent: $scorePercent, ')
          ..write('correctHits: $correctHits, ')
          ..write('expectedHits: $expectedHits, ')
          ..write('earlyCount: $earlyCount, ')
          ..write('lateCount: $lateCount, ')
          ..write('missedCount: $missedCount, ')
          ..write('extraCount: $extraCount, ')
          ..write('toleranceMilliseconds: $toleranceMilliseconds, ')
          ..write('durations: $durations, ')
          ..write('includeRests: $includeRests, ')
          ..write('accentsAndSyncopation: $accentsAndSyncopation, ')
          ..write('density: $density, ')
          ..write('targetOnsets: $targetOnsets, ')
          ..write('responseOnsets: $responseOnsets, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PracticeSessionsTable extends PracticeSessions
    with TableInfo<$PracticeSessionsTable, PracticeSession> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PracticeSessionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _completedAtMeta = const VerificationMeta(
    'completedAt',
  );
  @override
  late final GeneratedColumn<DateTime> completedAt = GeneratedColumn<DateTime>(
    'completed_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _projectNameMeta = const VerificationMeta(
    'projectName',
  );
  @override
  late final GeneratedColumn<String> projectName = GeneratedColumn<String>(
    'project_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _firstMeasureMeta = const VerificationMeta(
    'firstMeasure',
  );
  @override
  late final GeneratedColumn<int> firstMeasure = GeneratedColumn<int>(
    'first_measure',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _lastMeasureMeta = const VerificationMeta(
    'lastMeasure',
  );
  @override
  late final GeneratedColumn<int> lastMeasure = GeneratedColumn<int>(
    'last_measure',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _startingTempoMeta = const VerificationMeta(
    'startingTempo',
  );
  @override
  late final GeneratedColumn<int> startingTempo = GeneratedColumn<int>(
    'starting_tempo',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _endingTempoMeta = const VerificationMeta(
    'endingTempo',
  );
  @override
  late final GeneratedColumn<int> endingTempo = GeneratedColumn<int>(
    'ending_tempo',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _cleanSetsMeta = const VerificationMeta(
    'cleanSets',
  );
  @override
  late final GeneratedColumn<int> cleanSets = GeneratedColumn<int>(
    'clean_sets',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _repeatsPerSetMeta = const VerificationMeta(
    'repeatsPerSet',
  );
  @override
  late final GeneratedColumn<int> repeatsPerSet = GeneratedColumn<int>(
    'repeats_per_set',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _durationSecondsMeta = const VerificationMeta(
    'durationSeconds',
  );
  @override
  late final GeneratedColumn<int> durationSeconds = GeneratedColumn<int>(
    'duration_seconds',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _mutedInstrumentsMeta = const VerificationMeta(
    'mutedInstruments',
  );
  @override
  late final GeneratedColumn<String> mutedInstruments = GeneratedColumn<String>(
    'muted_instruments',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _progressiveRevealMeta = const VerificationMeta(
    'progressiveReveal',
  );
  @override
  late final GeneratedColumn<bool> progressiveReveal = GeneratedColumn<bool>(
    'progressive_reveal',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("progressive_reveal" IN (0, 1))',
    ),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    completedAt,
    projectName,
    firstMeasure,
    lastMeasure,
    startingTempo,
    endingTempo,
    cleanSets,
    repeatsPerSet,
    durationSeconds,
    mutedInstruments,
    progressiveReveal,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'practice_sessions';
  @override
  VerificationContext validateIntegrity(
    Insertable<PracticeSession> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('completed_at')) {
      context.handle(
        _completedAtMeta,
        completedAt.isAcceptableOrUnknown(
          data['completed_at']!,
          _completedAtMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_completedAtMeta);
    }
    if (data.containsKey('project_name')) {
      context.handle(
        _projectNameMeta,
        projectName.isAcceptableOrUnknown(
          data['project_name']!,
          _projectNameMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_projectNameMeta);
    }
    if (data.containsKey('first_measure')) {
      context.handle(
        _firstMeasureMeta,
        firstMeasure.isAcceptableOrUnknown(
          data['first_measure']!,
          _firstMeasureMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_firstMeasureMeta);
    }
    if (data.containsKey('last_measure')) {
      context.handle(
        _lastMeasureMeta,
        lastMeasure.isAcceptableOrUnknown(
          data['last_measure']!,
          _lastMeasureMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_lastMeasureMeta);
    }
    if (data.containsKey('starting_tempo')) {
      context.handle(
        _startingTempoMeta,
        startingTempo.isAcceptableOrUnknown(
          data['starting_tempo']!,
          _startingTempoMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_startingTempoMeta);
    }
    if (data.containsKey('ending_tempo')) {
      context.handle(
        _endingTempoMeta,
        endingTempo.isAcceptableOrUnknown(
          data['ending_tempo']!,
          _endingTempoMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_endingTempoMeta);
    }
    if (data.containsKey('clean_sets')) {
      context.handle(
        _cleanSetsMeta,
        cleanSets.isAcceptableOrUnknown(data['clean_sets']!, _cleanSetsMeta),
      );
    } else if (isInserting) {
      context.missing(_cleanSetsMeta);
    }
    if (data.containsKey('repeats_per_set')) {
      context.handle(
        _repeatsPerSetMeta,
        repeatsPerSet.isAcceptableOrUnknown(
          data['repeats_per_set']!,
          _repeatsPerSetMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_repeatsPerSetMeta);
    }
    if (data.containsKey('duration_seconds')) {
      context.handle(
        _durationSecondsMeta,
        durationSeconds.isAcceptableOrUnknown(
          data['duration_seconds']!,
          _durationSecondsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_durationSecondsMeta);
    }
    if (data.containsKey('muted_instruments')) {
      context.handle(
        _mutedInstrumentsMeta,
        mutedInstruments.isAcceptableOrUnknown(
          data['muted_instruments']!,
          _mutedInstrumentsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_mutedInstrumentsMeta);
    }
    if (data.containsKey('progressive_reveal')) {
      context.handle(
        _progressiveRevealMeta,
        progressiveReveal.isAcceptableOrUnknown(
          data['progressive_reveal']!,
          _progressiveRevealMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_progressiveRevealMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  PracticeSession map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PracticeSession(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      completedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}completed_at'],
      )!,
      projectName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}project_name'],
      )!,
      firstMeasure: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}first_measure'],
      )!,
      lastMeasure: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_measure'],
      )!,
      startingTempo: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}starting_tempo'],
      )!,
      endingTempo: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}ending_tempo'],
      )!,
      cleanSets: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}clean_sets'],
      )!,
      repeatsPerSet: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}repeats_per_set'],
      )!,
      durationSeconds: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}duration_seconds'],
      )!,
      mutedInstruments: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}muted_instruments'],
      )!,
      progressiveReveal: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}progressive_reveal'],
      )!,
    );
  }

  @override
  $PracticeSessionsTable createAlias(String alias) {
    return $PracticeSessionsTable(attachedDatabase, alias);
  }
}

class PracticeSession extends DataClass implements Insertable<PracticeSession> {
  final String id;
  final DateTime completedAt;
  final String projectName;
  final int firstMeasure;
  final int lastMeasure;
  final int startingTempo;
  final int endingTempo;
  final int cleanSets;
  final int repeatsPerSet;
  final int durationSeconds;
  final String mutedInstruments;
  final bool progressiveReveal;
  const PracticeSession({
    required this.id,
    required this.completedAt,
    required this.projectName,
    required this.firstMeasure,
    required this.lastMeasure,
    required this.startingTempo,
    required this.endingTempo,
    required this.cleanSets,
    required this.repeatsPerSet,
    required this.durationSeconds,
    required this.mutedInstruments,
    required this.progressiveReveal,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['completed_at'] = Variable<DateTime>(completedAt);
    map['project_name'] = Variable<String>(projectName);
    map['first_measure'] = Variable<int>(firstMeasure);
    map['last_measure'] = Variable<int>(lastMeasure);
    map['starting_tempo'] = Variable<int>(startingTempo);
    map['ending_tempo'] = Variable<int>(endingTempo);
    map['clean_sets'] = Variable<int>(cleanSets);
    map['repeats_per_set'] = Variable<int>(repeatsPerSet);
    map['duration_seconds'] = Variable<int>(durationSeconds);
    map['muted_instruments'] = Variable<String>(mutedInstruments);
    map['progressive_reveal'] = Variable<bool>(progressiveReveal);
    return map;
  }

  PracticeSessionsCompanion toCompanion(bool nullToAbsent) {
    return PracticeSessionsCompanion(
      id: Value(id),
      completedAt: Value(completedAt),
      projectName: Value(projectName),
      firstMeasure: Value(firstMeasure),
      lastMeasure: Value(lastMeasure),
      startingTempo: Value(startingTempo),
      endingTempo: Value(endingTempo),
      cleanSets: Value(cleanSets),
      repeatsPerSet: Value(repeatsPerSet),
      durationSeconds: Value(durationSeconds),
      mutedInstruments: Value(mutedInstruments),
      progressiveReveal: Value(progressiveReveal),
    );
  }

  factory PracticeSession.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PracticeSession(
      id: serializer.fromJson<String>(json['id']),
      completedAt: serializer.fromJson<DateTime>(json['completedAt']),
      projectName: serializer.fromJson<String>(json['projectName']),
      firstMeasure: serializer.fromJson<int>(json['firstMeasure']),
      lastMeasure: serializer.fromJson<int>(json['lastMeasure']),
      startingTempo: serializer.fromJson<int>(json['startingTempo']),
      endingTempo: serializer.fromJson<int>(json['endingTempo']),
      cleanSets: serializer.fromJson<int>(json['cleanSets']),
      repeatsPerSet: serializer.fromJson<int>(json['repeatsPerSet']),
      durationSeconds: serializer.fromJson<int>(json['durationSeconds']),
      mutedInstruments: serializer.fromJson<String>(json['mutedInstruments']),
      progressiveReveal: serializer.fromJson<bool>(json['progressiveReveal']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'completedAt': serializer.toJson<DateTime>(completedAt),
      'projectName': serializer.toJson<String>(projectName),
      'firstMeasure': serializer.toJson<int>(firstMeasure),
      'lastMeasure': serializer.toJson<int>(lastMeasure),
      'startingTempo': serializer.toJson<int>(startingTempo),
      'endingTempo': serializer.toJson<int>(endingTempo),
      'cleanSets': serializer.toJson<int>(cleanSets),
      'repeatsPerSet': serializer.toJson<int>(repeatsPerSet),
      'durationSeconds': serializer.toJson<int>(durationSeconds),
      'mutedInstruments': serializer.toJson<String>(mutedInstruments),
      'progressiveReveal': serializer.toJson<bool>(progressiveReveal),
    };
  }

  PracticeSession copyWith({
    String? id,
    DateTime? completedAt,
    String? projectName,
    int? firstMeasure,
    int? lastMeasure,
    int? startingTempo,
    int? endingTempo,
    int? cleanSets,
    int? repeatsPerSet,
    int? durationSeconds,
    String? mutedInstruments,
    bool? progressiveReveal,
  }) => PracticeSession(
    id: id ?? this.id,
    completedAt: completedAt ?? this.completedAt,
    projectName: projectName ?? this.projectName,
    firstMeasure: firstMeasure ?? this.firstMeasure,
    lastMeasure: lastMeasure ?? this.lastMeasure,
    startingTempo: startingTempo ?? this.startingTempo,
    endingTempo: endingTempo ?? this.endingTempo,
    cleanSets: cleanSets ?? this.cleanSets,
    repeatsPerSet: repeatsPerSet ?? this.repeatsPerSet,
    durationSeconds: durationSeconds ?? this.durationSeconds,
    mutedInstruments: mutedInstruments ?? this.mutedInstruments,
    progressiveReveal: progressiveReveal ?? this.progressiveReveal,
  );
  PracticeSession copyWithCompanion(PracticeSessionsCompanion data) {
    return PracticeSession(
      id: data.id.present ? data.id.value : this.id,
      completedAt: data.completedAt.present
          ? data.completedAt.value
          : this.completedAt,
      projectName: data.projectName.present
          ? data.projectName.value
          : this.projectName,
      firstMeasure: data.firstMeasure.present
          ? data.firstMeasure.value
          : this.firstMeasure,
      lastMeasure: data.lastMeasure.present
          ? data.lastMeasure.value
          : this.lastMeasure,
      startingTempo: data.startingTempo.present
          ? data.startingTempo.value
          : this.startingTempo,
      endingTempo: data.endingTempo.present
          ? data.endingTempo.value
          : this.endingTempo,
      cleanSets: data.cleanSets.present ? data.cleanSets.value : this.cleanSets,
      repeatsPerSet: data.repeatsPerSet.present
          ? data.repeatsPerSet.value
          : this.repeatsPerSet,
      durationSeconds: data.durationSeconds.present
          ? data.durationSeconds.value
          : this.durationSeconds,
      mutedInstruments: data.mutedInstruments.present
          ? data.mutedInstruments.value
          : this.mutedInstruments,
      progressiveReveal: data.progressiveReveal.present
          ? data.progressiveReveal.value
          : this.progressiveReveal,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PracticeSession(')
          ..write('id: $id, ')
          ..write('completedAt: $completedAt, ')
          ..write('projectName: $projectName, ')
          ..write('firstMeasure: $firstMeasure, ')
          ..write('lastMeasure: $lastMeasure, ')
          ..write('startingTempo: $startingTempo, ')
          ..write('endingTempo: $endingTempo, ')
          ..write('cleanSets: $cleanSets, ')
          ..write('repeatsPerSet: $repeatsPerSet, ')
          ..write('durationSeconds: $durationSeconds, ')
          ..write('mutedInstruments: $mutedInstruments, ')
          ..write('progressiveReveal: $progressiveReveal')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    completedAt,
    projectName,
    firstMeasure,
    lastMeasure,
    startingTempo,
    endingTempo,
    cleanSets,
    repeatsPerSet,
    durationSeconds,
    mutedInstruments,
    progressiveReveal,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PracticeSession &&
          other.id == this.id &&
          other.completedAt == this.completedAt &&
          other.projectName == this.projectName &&
          other.firstMeasure == this.firstMeasure &&
          other.lastMeasure == this.lastMeasure &&
          other.startingTempo == this.startingTempo &&
          other.endingTempo == this.endingTempo &&
          other.cleanSets == this.cleanSets &&
          other.repeatsPerSet == this.repeatsPerSet &&
          other.durationSeconds == this.durationSeconds &&
          other.mutedInstruments == this.mutedInstruments &&
          other.progressiveReveal == this.progressiveReveal);
}

class PracticeSessionsCompanion extends UpdateCompanion<PracticeSession> {
  final Value<String> id;
  final Value<DateTime> completedAt;
  final Value<String> projectName;
  final Value<int> firstMeasure;
  final Value<int> lastMeasure;
  final Value<int> startingTempo;
  final Value<int> endingTempo;
  final Value<int> cleanSets;
  final Value<int> repeatsPerSet;
  final Value<int> durationSeconds;
  final Value<String> mutedInstruments;
  final Value<bool> progressiveReveal;
  final Value<int> rowid;
  const PracticeSessionsCompanion({
    this.id = const Value.absent(),
    this.completedAt = const Value.absent(),
    this.projectName = const Value.absent(),
    this.firstMeasure = const Value.absent(),
    this.lastMeasure = const Value.absent(),
    this.startingTempo = const Value.absent(),
    this.endingTempo = const Value.absent(),
    this.cleanSets = const Value.absent(),
    this.repeatsPerSet = const Value.absent(),
    this.durationSeconds = const Value.absent(),
    this.mutedInstruments = const Value.absent(),
    this.progressiveReveal = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PracticeSessionsCompanion.insert({
    required String id,
    required DateTime completedAt,
    required String projectName,
    required int firstMeasure,
    required int lastMeasure,
    required int startingTempo,
    required int endingTempo,
    required int cleanSets,
    required int repeatsPerSet,
    required int durationSeconds,
    required String mutedInstruments,
    required bool progressiveReveal,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       completedAt = Value(completedAt),
       projectName = Value(projectName),
       firstMeasure = Value(firstMeasure),
       lastMeasure = Value(lastMeasure),
       startingTempo = Value(startingTempo),
       endingTempo = Value(endingTempo),
       cleanSets = Value(cleanSets),
       repeatsPerSet = Value(repeatsPerSet),
       durationSeconds = Value(durationSeconds),
       mutedInstruments = Value(mutedInstruments),
       progressiveReveal = Value(progressiveReveal);
  static Insertable<PracticeSession> custom({
    Expression<String>? id,
    Expression<DateTime>? completedAt,
    Expression<String>? projectName,
    Expression<int>? firstMeasure,
    Expression<int>? lastMeasure,
    Expression<int>? startingTempo,
    Expression<int>? endingTempo,
    Expression<int>? cleanSets,
    Expression<int>? repeatsPerSet,
    Expression<int>? durationSeconds,
    Expression<String>? mutedInstruments,
    Expression<bool>? progressiveReveal,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (completedAt != null) 'completed_at': completedAt,
      if (projectName != null) 'project_name': projectName,
      if (firstMeasure != null) 'first_measure': firstMeasure,
      if (lastMeasure != null) 'last_measure': lastMeasure,
      if (startingTempo != null) 'starting_tempo': startingTempo,
      if (endingTempo != null) 'ending_tempo': endingTempo,
      if (cleanSets != null) 'clean_sets': cleanSets,
      if (repeatsPerSet != null) 'repeats_per_set': repeatsPerSet,
      if (durationSeconds != null) 'duration_seconds': durationSeconds,
      if (mutedInstruments != null) 'muted_instruments': mutedInstruments,
      if (progressiveReveal != null) 'progressive_reveal': progressiveReveal,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PracticeSessionsCompanion copyWith({
    Value<String>? id,
    Value<DateTime>? completedAt,
    Value<String>? projectName,
    Value<int>? firstMeasure,
    Value<int>? lastMeasure,
    Value<int>? startingTempo,
    Value<int>? endingTempo,
    Value<int>? cleanSets,
    Value<int>? repeatsPerSet,
    Value<int>? durationSeconds,
    Value<String>? mutedInstruments,
    Value<bool>? progressiveReveal,
    Value<int>? rowid,
  }) {
    return PracticeSessionsCompanion(
      id: id ?? this.id,
      completedAt: completedAt ?? this.completedAt,
      projectName: projectName ?? this.projectName,
      firstMeasure: firstMeasure ?? this.firstMeasure,
      lastMeasure: lastMeasure ?? this.lastMeasure,
      startingTempo: startingTempo ?? this.startingTempo,
      endingTempo: endingTempo ?? this.endingTempo,
      cleanSets: cleanSets ?? this.cleanSets,
      repeatsPerSet: repeatsPerSet ?? this.repeatsPerSet,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      mutedInstruments: mutedInstruments ?? this.mutedInstruments,
      progressiveReveal: progressiveReveal ?? this.progressiveReveal,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (completedAt.present) {
      map['completed_at'] = Variable<DateTime>(completedAt.value);
    }
    if (projectName.present) {
      map['project_name'] = Variable<String>(projectName.value);
    }
    if (firstMeasure.present) {
      map['first_measure'] = Variable<int>(firstMeasure.value);
    }
    if (lastMeasure.present) {
      map['last_measure'] = Variable<int>(lastMeasure.value);
    }
    if (startingTempo.present) {
      map['starting_tempo'] = Variable<int>(startingTempo.value);
    }
    if (endingTempo.present) {
      map['ending_tempo'] = Variable<int>(endingTempo.value);
    }
    if (cleanSets.present) {
      map['clean_sets'] = Variable<int>(cleanSets.value);
    }
    if (repeatsPerSet.present) {
      map['repeats_per_set'] = Variable<int>(repeatsPerSet.value);
    }
    if (durationSeconds.present) {
      map['duration_seconds'] = Variable<int>(durationSeconds.value);
    }
    if (mutedInstruments.present) {
      map['muted_instruments'] = Variable<String>(mutedInstruments.value);
    }
    if (progressiveReveal.present) {
      map['progressive_reveal'] = Variable<bool>(progressiveReveal.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PracticeSessionsCompanion(')
          ..write('id: $id, ')
          ..write('completedAt: $completedAt, ')
          ..write('projectName: $projectName, ')
          ..write('firstMeasure: $firstMeasure, ')
          ..write('lastMeasure: $lastMeasure, ')
          ..write('startingTempo: $startingTempo, ')
          ..write('endingTempo: $endingTempo, ')
          ..write('cleanSets: $cleanSets, ')
          ..write('repeatsPerSet: $repeatsPerSet, ')
          ..write('durationSeconds: $durationSeconds, ')
          ..write('mutedInstruments: $mutedInstruments, ')
          ..write('progressiveReveal: $progressiveReveal, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$ProjectDatabase extends GeneratedDatabase {
  _$ProjectDatabase(QueryExecutor e) : super(e);
  $ProjectDatabaseManager get managers => $ProjectDatabaseManager(this);
  late final $ProjectsTable projects = $ProjectsTable(this);
  late final $BarsTable bars = $BarsTable(this);
  late final $HitsTable hits = $HitsTable(this);
  late final $RestEventsTable restEvents = $RestEventsTable(this);
  late final $DictationSessionsTable dictationSessions =
      $DictationSessionsTable(this);
  late final $PracticeSessionsTable practiceSessions = $PracticeSessionsTable(
    this,
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    projects,
    bars,
    hits,
    restEvents,
    dictationSessions,
    practiceSessions,
  ];
  @override
  StreamQueryUpdateRules get streamUpdateRules => const StreamQueryUpdateRules([
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'projects',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('bars', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'bars',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('hits', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'bars',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('rest_events', kind: UpdateKind.delete)],
    ),
  ]);
}

typedef $$ProjectsTableCreateCompanionBuilder = ProjectsCompanion Function({
  required String id,
  required String name,
  required int tempo,
  Value<String> grid,
  Value<String> tempoRegions,
  Value<String> kit,
  Value<String> mix,
  Value<String> samples,
  Value<String> variations,
  Value<bool> favorite,
  Value<String?> collection,
  Value<String?> style,
  Value<int?> difficulty,
  required DateTime created,
  required DateTime modified,
  Value<int> revision,
  Value<int> rowid,
});
typedef $$ProjectsTableUpdateCompanionBuilder = ProjectsCompanion Function({
  Value<String> id,
  Value<String> name,
  Value<int> tempo,
  Value<String> grid,
  Value<String> tempoRegions,
  Value<String> kit,
  Value<String> mix,
  Value<String> samples,
  Value<String> variations,
  Value<bool> favorite,
  Value<String?> collection,
  Value<String?> style,
  Value<int?> difficulty,
  Value<DateTime> created,
  Value<DateTime> modified,
  Value<int> revision,
  Value<int> rowid,
});

final class $$ProjectsTableReferences
    extends BaseReferences<_$ProjectDatabase, $ProjectsTable, Project> {
  $$ProjectsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$BarsTable, List<Bar>> _barsRefsTable(
    _$ProjectDatabase db,
  ) => MultiTypedResultKey.fromTable(
    db.bars,
    aliasName: 'projects__id__bars__project_id',
  );

  $$BarsTableProcessedTableManager get barsRefs {
    final manager = $$BarsTableTableManager(
      $_db,
      $_db.bars,
    ).filter((f) => f.projectId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_barsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$ProjectsTableFilterComposer
    extends Composer<_$ProjectDatabase, $ProjectsTable> {
  $$ProjectsTableFilterComposer({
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

  ColumnFilters<int> get tempo => $composableBuilder(
    column: $table.tempo,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get grid => $composableBuilder(
    column: $table.grid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get tempoRegions => $composableBuilder(
    column: $table.tempoRegions,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kit => $composableBuilder(
    column: $table.kit,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get mix => $composableBuilder(
    column: $table.mix,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get samples => $composableBuilder(
    column: $table.samples,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get variations => $composableBuilder(
    column: $table.variations,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get favorite => $composableBuilder(
    column: $table.favorite,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get collection => $composableBuilder(
    column: $table.collection,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get style => $composableBuilder(
    column: $table.style,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get difficulty => $composableBuilder(
    column: $table.difficulty,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get created => $composableBuilder(
    column: $table.created,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get modified => $composableBuilder(
    column: $table.modified,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get revision => $composableBuilder(
    column: $table.revision,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> barsRefs(
    Expression<bool> Function($$BarsTableFilterComposer f) f,
  ) {
    final $$BarsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.bars,
      getReferencedColumn: (t) => t.projectId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$BarsTableFilterComposer(
            $db: $db,
            $table: $db.bars,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$ProjectsTableOrderingComposer
    extends Composer<_$ProjectDatabase, $ProjectsTable> {
  $$ProjectsTableOrderingComposer({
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

  ColumnOrderings<int> get tempo => $composableBuilder(
    column: $table.tempo,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get grid => $composableBuilder(
    column: $table.grid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get tempoRegions => $composableBuilder(
    column: $table.tempoRegions,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kit => $composableBuilder(
    column: $table.kit,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mix => $composableBuilder(
    column: $table.mix,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get samples => $composableBuilder(
    column: $table.samples,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get variations => $composableBuilder(
    column: $table.variations,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get favorite => $composableBuilder(
    column: $table.favorite,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get collection => $composableBuilder(
    column: $table.collection,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get style => $composableBuilder(
    column: $table.style,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get difficulty => $composableBuilder(
    column: $table.difficulty,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get created => $composableBuilder(
    column: $table.created,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get modified => $composableBuilder(
    column: $table.modified,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get revision => $composableBuilder(
    column: $table.revision,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ProjectsTableAnnotationComposer
    extends Composer<_$ProjectDatabase, $ProjectsTable> {
  $$ProjectsTableAnnotationComposer({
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

  GeneratedColumn<int> get tempo =>
      $composableBuilder(column: $table.tempo, builder: (column) => column);

  GeneratedColumn<String> get grid =>
      $composableBuilder(column: $table.grid, builder: (column) => column);

  GeneratedColumn<String> get tempoRegions => $composableBuilder(
    column: $table.tempoRegions,
    builder: (column) => column,
  );

  GeneratedColumn<String> get kit =>
      $composableBuilder(column: $table.kit, builder: (column) => column);

  GeneratedColumn<String> get mix =>
      $composableBuilder(column: $table.mix, builder: (column) => column);

  GeneratedColumn<String> get samples =>
      $composableBuilder(column: $table.samples, builder: (column) => column);

  GeneratedColumn<String> get variations => $composableBuilder(
    column: $table.variations,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get favorite =>
      $composableBuilder(column: $table.favorite, builder: (column) => column);

  GeneratedColumn<String> get collection => $composableBuilder(
    column: $table.collection,
    builder: (column) => column,
  );

  GeneratedColumn<String> get style =>
      $composableBuilder(column: $table.style, builder: (column) => column);

  GeneratedColumn<int> get difficulty => $composableBuilder(
    column: $table.difficulty,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get created =>
      $composableBuilder(column: $table.created, builder: (column) => column);

  GeneratedColumn<DateTime> get modified =>
      $composableBuilder(column: $table.modified, builder: (column) => column);

  GeneratedColumn<int> get revision =>
      $composableBuilder(column: $table.revision, builder: (column) => column);

  Expression<T> barsRefs<T extends Object>(
    Expression<T> Function($$BarsTableAnnotationComposer a) f,
  ) {
    final $$BarsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.bars,
      getReferencedColumn: (t) => t.projectId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$BarsTableAnnotationComposer(
            $db: $db,
            $table: $db.bars,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$ProjectsTableTableManager
    extends
        RootTableManager<
          _$ProjectDatabase,
          $ProjectsTable,
          Project,
          $$ProjectsTableFilterComposer,
          $$ProjectsTableOrderingComposer,
          $$ProjectsTableAnnotationComposer,
          $$ProjectsTableCreateCompanionBuilder,
          $$ProjectsTableUpdateCompanionBuilder,
          (Project, $$ProjectsTableReferences),
          Project,
          PrefetchHooks Function({bool barsRefs})
        > {
  $$ProjectsTableTableManager(_$ProjectDatabase db, $ProjectsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ProjectsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ProjectsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ProjectsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<int> tempo = const Value.absent(),
                Value<String> grid = const Value.absent(),
                Value<String> tempoRegions = const Value.absent(),
                Value<String> kit = const Value.absent(),
                Value<String> mix = const Value.absent(),
                Value<String> samples = const Value.absent(),
                Value<String> variations = const Value.absent(),
                Value<bool> favorite = const Value.absent(),
                Value<String?> collection = const Value.absent(),
                Value<String?> style = const Value.absent(),
                Value<int?> difficulty = const Value.absent(),
                Value<DateTime> created = const Value.absent(),
                Value<DateTime> modified = const Value.absent(),
                Value<int> revision = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ProjectsCompanion(
                id: id,
                name: name,
                tempo: tempo,
                grid: grid,
                tempoRegions: tempoRegions,
                kit: kit,
                mix: mix,
                samples: samples,
                variations: variations,
                favorite: favorite,
                collection: collection,
                style: style,
                difficulty: difficulty,
                created: created,
                modified: modified,
                revision: revision,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                required int tempo,
                Value<String> grid = const Value.absent(),
                Value<String> tempoRegions = const Value.absent(),
                Value<String> kit = const Value.absent(),
                Value<String> mix = const Value.absent(),
                Value<String> samples = const Value.absent(),
                Value<String> variations = const Value.absent(),
                Value<bool> favorite = const Value.absent(),
                Value<String?> collection = const Value.absent(),
                Value<String?> style = const Value.absent(),
                Value<int?> difficulty = const Value.absent(),
                required DateTime created,
                required DateTime modified,
                Value<int> revision = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ProjectsCompanion.insert(
                id: id,
                name: name,
                tempo: tempo,
                grid: grid,
                tempoRegions: tempoRegions,
                kit: kit,
                mix: mix,
                samples: samples,
                variations: variations,
                favorite: favorite,
                collection: collection,
                style: style,
                difficulty: difficulty,
                created: created,
                modified: modified,
                revision: revision,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ProjectsTable, Project>(table),
                  $$ProjectsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({barsRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [if (barsRefs) db.bars],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (barsRefs)
                    await $_getPrefetchedDataByColumns<
                      Project,
                      $ProjectsTable,
                      Bar,
                      $BarsTable
                    >(
                      currentTable: table,
                      referencedTable: $$ProjectsTableReferences._barsRefsTable(
                        db,
                      ),
                      managerFromTypedResult: (p0) =>
                          $$ProjectsTableReferences(db, table, p0).barsRefs,
                      currentColumn: 'id',
                      referencedColumn: 'project_id',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$ProjectsTableProcessedTableManager =
    ProcessedTableManager<
      _$ProjectDatabase,
      $ProjectsTable,
      Project,
      $$ProjectsTableFilterComposer,
      $$ProjectsTableOrderingComposer,
      $$ProjectsTableAnnotationComposer,
      $$ProjectsTableCreateCompanionBuilder,
      $$ProjectsTableUpdateCompanionBuilder,
      (Project, $$ProjectsTableReferences),
      Project,
      PrefetchHooks Function({bool barsRefs})
    >;
typedef $$BarsTableCreateCompanionBuilder = BarsCompanion Function({
  Value<String> notation,
  required String id,
  required String projectId,
  required int position,
  required int numerator,
  required int denominator,
  Value<String?> sectionName,
  Value<String?> teacherNote,
  Value<int> rowid,
});
typedef $$BarsTableUpdateCompanionBuilder = BarsCompanion Function({
  Value<String> notation,
  Value<String> id,
  Value<String> projectId,
  Value<int> position,
  Value<int> numerator,
  Value<int> denominator,
  Value<String?> sectionName,
  Value<String?> teacherNote,
  Value<int> rowid,
});

final class $$BarsTableReferences
    extends BaseReferences<_$ProjectDatabase, $BarsTable, Bar> {
  $$BarsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $ProjectsTable _projectIdTable(_$ProjectDatabase db) =>
      db.projects.createAlias('bars__project_id__projects__id');

  $$ProjectsTableProcessedTableManager get projectId {
    final $_column = $_itemColumn<String>('project_id')!;

    final manager = $$ProjectsTableTableManager(
      $_db,
      $_db.projects,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_projectIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static MultiTypedResultKey<$HitsTable, List<Hit>> _hitsRefsTable(
    _$ProjectDatabase db,
  ) => MultiTypedResultKey.fromTable(
    db.hits,
    aliasName: 'bars__id__hits__bar_id',
  );

  $$HitsTableProcessedTableManager get hitsRefs {
    final manager = $$HitsTableTableManager(
      $_db,
      $_db.hits,
    ).filter((f) => f.barId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_hitsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$RestEventsTable, List<RestEvent>>
  _restEventsRefsTable(_$ProjectDatabase db) => MultiTypedResultKey.fromTable(
    db.restEvents,
    aliasName: 'bars__id__rest_events__bar_id',
  );

  $$RestEventsTableProcessedTableManager get restEventsRefs {
    final manager = $$RestEventsTableTableManager(
      $_db,
      $_db.restEvents,
    ).filter((f) => f.barId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_restEventsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$BarsTableFilterComposer
    extends Composer<_$ProjectDatabase, $BarsTable> {
  $$BarsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get notation => $composableBuilder(
    column: $table.notation,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get numerator => $composableBuilder(
    column: $table.numerator,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get denominator => $composableBuilder(
    column: $table.denominator,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sectionName => $composableBuilder(
    column: $table.sectionName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get teacherNote => $composableBuilder(
    column: $table.teacherNote,
    builder: (column) => ColumnFilters(column),
  );

  $$ProjectsTableFilterComposer get projectId {
    final $$ProjectsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.projectId,
      referencedTable: $db.projects,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ProjectsTableFilterComposer(
            $db: $db,
            $table: $db.projects,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> hitsRefs(
    Expression<bool> Function($$HitsTableFilterComposer f) f,
  ) {
    final $$HitsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.hits,
      getReferencedColumn: (t) => t.barId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$HitsTableFilterComposer(
            $db: $db,
            $table: $db.hits,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> restEventsRefs(
    Expression<bool> Function($$RestEventsTableFilterComposer f) f,
  ) {
    final $$RestEventsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.restEvents,
      getReferencedColumn: (t) => t.barId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$RestEventsTableFilterComposer(
            $db: $db,
            $table: $db.restEvents,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$BarsTableOrderingComposer
    extends Composer<_$ProjectDatabase, $BarsTable> {
  $$BarsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get notation => $composableBuilder(
    column: $table.notation,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get numerator => $composableBuilder(
    column: $table.numerator,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get denominator => $composableBuilder(
    column: $table.denominator,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sectionName => $composableBuilder(
    column: $table.sectionName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get teacherNote => $composableBuilder(
    column: $table.teacherNote,
    builder: (column) => ColumnOrderings(column),
  );

  $$ProjectsTableOrderingComposer get projectId {
    final $$ProjectsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.projectId,
      referencedTable: $db.projects,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ProjectsTableOrderingComposer(
            $db: $db,
            $table: $db.projects,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$BarsTableAnnotationComposer
    extends Composer<_$ProjectDatabase, $BarsTable> {
  $$BarsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get notation =>
      $composableBuilder(column: $table.notation, builder: (column) => column);

  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get position =>
      $composableBuilder(column: $table.position, builder: (column) => column);

  GeneratedColumn<int> get numerator =>
      $composableBuilder(column: $table.numerator, builder: (column) => column);

  GeneratedColumn<int> get denominator => $composableBuilder(
    column: $table.denominator,
    builder: (column) => column,
  );

  GeneratedColumn<String> get sectionName => $composableBuilder(
    column: $table.sectionName,
    builder: (column) => column,
  );

  GeneratedColumn<String> get teacherNote => $composableBuilder(
    column: $table.teacherNote,
    builder: (column) => column,
  );

  $$ProjectsTableAnnotationComposer get projectId {
    final $$ProjectsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.projectId,
      referencedTable: $db.projects,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ProjectsTableAnnotationComposer(
            $db: $db,
            $table: $db.projects,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> hitsRefs<T extends Object>(
    Expression<T> Function($$HitsTableAnnotationComposer a) f,
  ) {
    final $$HitsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.hits,
      getReferencedColumn: (t) => t.barId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$HitsTableAnnotationComposer(
            $db: $db,
            $table: $db.hits,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> restEventsRefs<T extends Object>(
    Expression<T> Function($$RestEventsTableAnnotationComposer a) f,
  ) {
    final $$RestEventsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.restEvents,
      getReferencedColumn: (t) => t.barId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$RestEventsTableAnnotationComposer(
            $db: $db,
            $table: $db.restEvents,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$BarsTableTableManager
    extends
        RootTableManager<
          _$ProjectDatabase,
          $BarsTable,
          Bar,
          $$BarsTableFilterComposer,
          $$BarsTableOrderingComposer,
          $$BarsTableAnnotationComposer,
          $$BarsTableCreateCompanionBuilder,
          $$BarsTableUpdateCompanionBuilder,
          (Bar, $$BarsTableReferences),
          Bar,
          PrefetchHooks Function({
            bool projectId,
            bool hitsRefs,
            bool restEventsRefs,
          })
        > {
  $$BarsTableTableManager(_$ProjectDatabase db, $BarsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$BarsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$BarsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$BarsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> notation = const Value.absent(),
                Value<String> id = const Value.absent(),
                Value<String> projectId = const Value.absent(),
                Value<int> position = const Value.absent(),
                Value<int> numerator = const Value.absent(),
                Value<int> denominator = const Value.absent(),
                Value<String?> sectionName = const Value.absent(),
                Value<String?> teacherNote = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => BarsCompanion(
                notation: notation,
                id: id,
                projectId: projectId,
                position: position,
                numerator: numerator,
                denominator: denominator,
                sectionName: sectionName,
                teacherNote: teacherNote,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                Value<String> notation = const Value.absent(),
                required String id,
                required String projectId,
                required int position,
                required int numerator,
                required int denominator,
                Value<String?> sectionName = const Value.absent(),
                Value<String?> teacherNote = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => BarsCompanion.insert(
                notation: notation,
                id: id,
                projectId: projectId,
                position: position,
                numerator: numerator,
                denominator: denominator,
                sectionName: sectionName,
                teacherNote: teacherNote,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$BarsTable, Bar>(table),
                  $$BarsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({projectId = false, hitsRefs = false, restEventsRefs = false}) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (hitsRefs) db.hits,
                    if (restEventsRefs) db.restEvents,
                  ],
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
                        if (projectId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.projectId,
                            referencedTable: $$BarsTableReferences
                                ._projectIdTable(db),
                            referencedColumn: $$BarsTableReferences
                                ._projectIdTable(db)
                                .id,
                          ) as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (hitsRefs)
                        await $_getPrefetchedDataByColumns<
                          Bar,
                          $BarsTable,
                          Hit,
                          $HitsTable
                        >(
                          currentTable: table,
                          referencedTable: $$BarsTableReferences._hitsRefsTable(
                            db,
                          ),
                          managerFromTypedResult: (p0) =>
                              $$BarsTableReferences(db, table, p0).hitsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'bar_id',
                          typedResults: items,
                        ),
                      if (restEventsRefs)
                        await $_getPrefetchedDataByColumns<
                          Bar,
                          $BarsTable,
                          RestEvent,
                          $RestEventsTable
                        >(
                          currentTable: table,
                          referencedTable: $$BarsTableReferences
                              ._restEventsRefsTable(db),
                          managerFromTypedResult: (p0) => $$BarsTableReferences(
                            db,
                            table,
                            p0,
                          ).restEventsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'bar_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$BarsTableProcessedTableManager =
    ProcessedTableManager<
      _$ProjectDatabase,
      $BarsTable,
      Bar,
      $$BarsTableFilterComposer,
      $$BarsTableOrderingComposer,
      $$BarsTableAnnotationComposer,
      $$BarsTableCreateCompanionBuilder,
      $$BarsTableUpdateCompanionBuilder,
      (Bar, $$BarsTableReferences),
      Bar,
      PrefetchHooks Function({
        bool projectId,
        bool hitsRefs,
        bool restEventsRefs,
      })
    >;
typedef $$HitsTableCreateCompanionBuilder = HitsCompanion Function({
  required String id,
  required String barId,
  required String instrument,
  required int tick,
  required int duration,
  required int velocity,
  required String articulation,
  Value<String> technique,
  Value<String?> graceGroup,
  Value<String?> rollSpec,
  Value<String?> sticking,
  Value<String> beamDirective,
  Value<String?> dynamicMark,
  Value<String?> dynamicGroupId,
  Value<int?> dynamicBaseVelocity,
  Value<int?> articulationBaseVelocity,
  Value<String?> articulationBaseArticulation,
  Value<String?> stemDirection,
  Value<int?> importedVoice,
  Value<int?> importedStaffPosition,
  Value<String?> linearStemDirection,
  Value<bool> tieToNext,
  Value<String?> teacherComment,
  Value<String?> exactTime,
  Value<bool> durationIsExplicit,
  Value<int> rowid,
});
typedef $$HitsTableUpdateCompanionBuilder = HitsCompanion Function({
  Value<String> id,
  Value<String> barId,
  Value<String> instrument,
  Value<int> tick,
  Value<int> duration,
  Value<int> velocity,
  Value<String> articulation,
  Value<String> technique,
  Value<String?> graceGroup,
  Value<String?> rollSpec,
  Value<String?> sticking,
  Value<String> beamDirective,
  Value<String?> dynamicMark,
  Value<String?> dynamicGroupId,
  Value<int?> dynamicBaseVelocity,
  Value<int?> articulationBaseVelocity,
  Value<String?> articulationBaseArticulation,
  Value<String?> stemDirection,
  Value<int?> importedVoice,
  Value<int?> importedStaffPosition,
  Value<String?> linearStemDirection,
  Value<bool> tieToNext,
  Value<String?> teacherComment,
  Value<String?> exactTime,
  Value<bool> durationIsExplicit,
  Value<int> rowid,
});

final class $$HitsTableReferences
    extends BaseReferences<_$ProjectDatabase, $HitsTable, Hit> {
  $$HitsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $BarsTable _barIdTable(_$ProjectDatabase db) =>
      db.bars.createAlias('hits__bar_id__bars__id');

  $$BarsTableProcessedTableManager get barId {
    final $_column = $_itemColumn<String>('bar_id')!;

    final manager = $$BarsTableTableManager(
      $_db,
      $_db.bars,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_barIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$HitsTableFilterComposer
    extends Composer<_$ProjectDatabase, $HitsTable> {
  $$HitsTableFilterComposer({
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

  ColumnFilters<String> get instrument => $composableBuilder(
    column: $table.instrument,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get tick => $composableBuilder(
    column: $table.tick,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get duration => $composableBuilder(
    column: $table.duration,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get velocity => $composableBuilder(
    column: $table.velocity,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get articulation => $composableBuilder(
    column: $table.articulation,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get technique => $composableBuilder(
    column: $table.technique,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get graceGroup => $composableBuilder(
    column: $table.graceGroup,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get rollSpec => $composableBuilder(
    column: $table.rollSpec,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sticking => $composableBuilder(
    column: $table.sticking,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get beamDirective => $composableBuilder(
    column: $table.beamDirective,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get dynamicMark => $composableBuilder(
    column: $table.dynamicMark,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get dynamicGroupId => $composableBuilder(
    column: $table.dynamicGroupId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get dynamicBaseVelocity => $composableBuilder(
    column: $table.dynamicBaseVelocity,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get articulationBaseVelocity => $composableBuilder(
    column: $table.articulationBaseVelocity,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get articulationBaseArticulation => $composableBuilder(
    column: $table.articulationBaseArticulation,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get stemDirection => $composableBuilder(
    column: $table.stemDirection,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get importedVoice => $composableBuilder(
    column: $table.importedVoice,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get importedStaffPosition => $composableBuilder(
    column: $table.importedStaffPosition,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get linearStemDirection => $composableBuilder(
    column: $table.linearStemDirection,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get tieToNext => $composableBuilder(
    column: $table.tieToNext,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get teacherComment => $composableBuilder(
    column: $table.teacherComment,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get exactTime => $composableBuilder(
    column: $table.exactTime,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get durationIsExplicit => $composableBuilder(
    column: $table.durationIsExplicit,
    builder: (column) => ColumnFilters(column),
  );

  $$BarsTableFilterComposer get barId {
    final $$BarsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.barId,
      referencedTable: $db.bars,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$BarsTableFilterComposer(
            $db: $db,
            $table: $db.bars,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$HitsTableOrderingComposer
    extends Composer<_$ProjectDatabase, $HitsTable> {
  $$HitsTableOrderingComposer({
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

  ColumnOrderings<String> get instrument => $composableBuilder(
    column: $table.instrument,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get tick => $composableBuilder(
    column: $table.tick,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get duration => $composableBuilder(
    column: $table.duration,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get velocity => $composableBuilder(
    column: $table.velocity,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get articulation => $composableBuilder(
    column: $table.articulation,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get technique => $composableBuilder(
    column: $table.technique,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get graceGroup => $composableBuilder(
    column: $table.graceGroup,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get rollSpec => $composableBuilder(
    column: $table.rollSpec,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sticking => $composableBuilder(
    column: $table.sticking,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get beamDirective => $composableBuilder(
    column: $table.beamDirective,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get dynamicMark => $composableBuilder(
    column: $table.dynamicMark,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get dynamicGroupId => $composableBuilder(
    column: $table.dynamicGroupId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get dynamicBaseVelocity => $composableBuilder(
    column: $table.dynamicBaseVelocity,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get articulationBaseVelocity => $composableBuilder(
    column: $table.articulationBaseVelocity,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get articulationBaseArticulation =>
      $composableBuilder(
        column: $table.articulationBaseArticulation,
        builder: (column) => ColumnOrderings(column),
      );

  ColumnOrderings<String> get stemDirection => $composableBuilder(
    column: $table.stemDirection,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get importedVoice => $composableBuilder(
    column: $table.importedVoice,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get importedStaffPosition => $composableBuilder(
    column: $table.importedStaffPosition,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get linearStemDirection => $composableBuilder(
    column: $table.linearStemDirection,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get tieToNext => $composableBuilder(
    column: $table.tieToNext,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get teacherComment => $composableBuilder(
    column: $table.teacherComment,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get exactTime => $composableBuilder(
    column: $table.exactTime,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get durationIsExplicit => $composableBuilder(
    column: $table.durationIsExplicit,
    builder: (column) => ColumnOrderings(column),
  );

  $$BarsTableOrderingComposer get barId {
    final $$BarsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.barId,
      referencedTable: $db.bars,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$BarsTableOrderingComposer(
            $db: $db,
            $table: $db.bars,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$HitsTableAnnotationComposer
    extends Composer<_$ProjectDatabase, $HitsTable> {
  $$HitsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get instrument => $composableBuilder(
    column: $table.instrument,
    builder: (column) => column,
  );

  GeneratedColumn<int> get tick =>
      $composableBuilder(column: $table.tick, builder: (column) => column);

  GeneratedColumn<int> get duration =>
      $composableBuilder(column: $table.duration, builder: (column) => column);

  GeneratedColumn<int> get velocity =>
      $composableBuilder(column: $table.velocity, builder: (column) => column);

  GeneratedColumn<String> get articulation => $composableBuilder(
    column: $table.articulation,
    builder: (column) => column,
  );

  GeneratedColumn<String> get technique =>
      $composableBuilder(column: $table.technique, builder: (column) => column);

  GeneratedColumn<String> get graceGroup => $composableBuilder(
    column: $table.graceGroup,
    builder: (column) => column,
  );

  GeneratedColumn<String> get rollSpec =>
      $composableBuilder(column: $table.rollSpec, builder: (column) => column);

  GeneratedColumn<String> get sticking =>
      $composableBuilder(column: $table.sticking, builder: (column) => column);

  GeneratedColumn<String> get beamDirective => $composableBuilder(
    column: $table.beamDirective,
    builder: (column) => column,
  );

  GeneratedColumn<String> get dynamicMark => $composableBuilder(
    column: $table.dynamicMark,
    builder: (column) => column,
  );

  GeneratedColumn<String> get dynamicGroupId => $composableBuilder(
    column: $table.dynamicGroupId,
    builder: (column) => column,
  );

  GeneratedColumn<int> get dynamicBaseVelocity => $composableBuilder(
    column: $table.dynamicBaseVelocity,
    builder: (column) => column,
  );

  GeneratedColumn<int> get articulationBaseVelocity => $composableBuilder(
    column: $table.articulationBaseVelocity,
    builder: (column) => column,
  );

  GeneratedColumn<String> get articulationBaseArticulation =>
      $composableBuilder(
        column: $table.articulationBaseArticulation,
        builder: (column) => column,
      );

  GeneratedColumn<String> get stemDirection => $composableBuilder(
    column: $table.stemDirection,
    builder: (column) => column,
  );

  GeneratedColumn<int> get importedVoice => $composableBuilder(
    column: $table.importedVoice,
    builder: (column) => column,
  );

  GeneratedColumn<int> get importedStaffPosition => $composableBuilder(
    column: $table.importedStaffPosition,
    builder: (column) => column,
  );

  GeneratedColumn<String> get linearStemDirection => $composableBuilder(
    column: $table.linearStemDirection,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get tieToNext =>
      $composableBuilder(column: $table.tieToNext, builder: (column) => column);

  GeneratedColumn<String> get teacherComment => $composableBuilder(
    column: $table.teacherComment,
    builder: (column) => column,
  );

  GeneratedColumn<String> get exactTime =>
      $composableBuilder(column: $table.exactTime, builder: (column) => column);

  GeneratedColumn<bool> get durationIsExplicit => $composableBuilder(
    column: $table.durationIsExplicit,
    builder: (column) => column,
  );

  $$BarsTableAnnotationComposer get barId {
    final $$BarsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.barId,
      referencedTable: $db.bars,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$BarsTableAnnotationComposer(
            $db: $db,
            $table: $db.bars,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$HitsTableTableManager
    extends
        RootTableManager<
          _$ProjectDatabase,
          $HitsTable,
          Hit,
          $$HitsTableFilterComposer,
          $$HitsTableOrderingComposer,
          $$HitsTableAnnotationComposer,
          $$HitsTableCreateCompanionBuilder,
          $$HitsTableUpdateCompanionBuilder,
          (Hit, $$HitsTableReferences),
          Hit,
          PrefetchHooks Function({bool barId})
        > {
  $$HitsTableTableManager(_$ProjectDatabase db, $HitsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$HitsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$HitsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$HitsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> barId = const Value.absent(),
                Value<String> instrument = const Value.absent(),
                Value<int> tick = const Value.absent(),
                Value<int> duration = const Value.absent(),
                Value<int> velocity = const Value.absent(),
                Value<String> articulation = const Value.absent(),
                Value<String> technique = const Value.absent(),
                Value<String?> graceGroup = const Value.absent(),
                Value<String?> rollSpec = const Value.absent(),
                Value<String?> sticking = const Value.absent(),
                Value<String> beamDirective = const Value.absent(),
                Value<String?> dynamicMark = const Value.absent(),
                Value<String?> dynamicGroupId = const Value.absent(),
                Value<int?> dynamicBaseVelocity = const Value.absent(),
                Value<int?> articulationBaseVelocity = const Value.absent(),
                Value<String?> articulationBaseArticulation =
                    const Value.absent(),
                Value<String?> stemDirection = const Value.absent(),
                Value<int?> importedVoice = const Value.absent(),
                Value<int?> importedStaffPosition = const Value.absent(),
                Value<String?> linearStemDirection = const Value.absent(),
                Value<bool> tieToNext = const Value.absent(),
                Value<String?> teacherComment = const Value.absent(),
                Value<String?> exactTime = const Value.absent(),
                Value<bool> durationIsExplicit = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => HitsCompanion(
                id: id,
                barId: barId,
                instrument: instrument,
                tick: tick,
                duration: duration,
                velocity: velocity,
                articulation: articulation,
                technique: technique,
                graceGroup: graceGroup,
                rollSpec: rollSpec,
                sticking: sticking,
                beamDirective: beamDirective,
                dynamicMark: dynamicMark,
                dynamicGroupId: dynamicGroupId,
                dynamicBaseVelocity: dynamicBaseVelocity,
                articulationBaseVelocity: articulationBaseVelocity,
                articulationBaseArticulation: articulationBaseArticulation,
                stemDirection: stemDirection,
                importedVoice: importedVoice,
                importedStaffPosition: importedStaffPosition,
                linearStemDirection: linearStemDirection,
                tieToNext: tieToNext,
                teacherComment: teacherComment,
                exactTime: exactTime,
                durationIsExplicit: durationIsExplicit,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String barId,
                required String instrument,
                required int tick,
                required int duration,
                required int velocity,
                required String articulation,
                Value<String> technique = const Value.absent(),
                Value<String?> graceGroup = const Value.absent(),
                Value<String?> rollSpec = const Value.absent(),
                Value<String?> sticking = const Value.absent(),
                Value<String> beamDirective = const Value.absent(),
                Value<String?> dynamicMark = const Value.absent(),
                Value<String?> dynamicGroupId = const Value.absent(),
                Value<int?> dynamicBaseVelocity = const Value.absent(),
                Value<int?> articulationBaseVelocity = const Value.absent(),
                Value<String?> articulationBaseArticulation =
                    const Value.absent(),
                Value<String?> stemDirection = const Value.absent(),
                Value<int?> importedVoice = const Value.absent(),
                Value<int?> importedStaffPosition = const Value.absent(),
                Value<String?> linearStemDirection = const Value.absent(),
                Value<bool> tieToNext = const Value.absent(),
                Value<String?> teacherComment = const Value.absent(),
                Value<String?> exactTime = const Value.absent(),
                Value<bool> durationIsExplicit = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => HitsCompanion.insert(
                id: id,
                barId: barId,
                instrument: instrument,
                tick: tick,
                duration: duration,
                velocity: velocity,
                articulation: articulation,
                technique: technique,
                graceGroup: graceGroup,
                rollSpec: rollSpec,
                sticking: sticking,
                beamDirective: beamDirective,
                dynamicMark: dynamicMark,
                dynamicGroupId: dynamicGroupId,
                dynamicBaseVelocity: dynamicBaseVelocity,
                articulationBaseVelocity: articulationBaseVelocity,
                articulationBaseArticulation: articulationBaseArticulation,
                stemDirection: stemDirection,
                importedVoice: importedVoice,
                importedStaffPosition: importedStaffPosition,
                linearStemDirection: linearStemDirection,
                tieToNext: tieToNext,
                teacherComment: teacherComment,
                exactTime: exactTime,
                durationIsExplicit: durationIsExplicit,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$HitsTable, Hit>(table),
                  $$HitsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({barId = false}) {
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
                    if (barId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.barId,
                        referencedTable: $$HitsTableReferences._barIdTable(db),
                        referencedColumn: $$HitsTableReferences
                            ._barIdTable(db)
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

typedef $$HitsTableProcessedTableManager =
    ProcessedTableManager<
      _$ProjectDatabase,
      $HitsTable,
      Hit,
      $$HitsTableFilterComposer,
      $$HitsTableOrderingComposer,
      $$HitsTableAnnotationComposer,
      $$HitsTableCreateCompanionBuilder,
      $$HitsTableUpdateCompanionBuilder,
      (Hit, $$HitsTableReferences),
      Hit,
      PrefetchHooks Function({bool barId})
    >;
typedef $$RestEventsTableCreateCompanionBuilder = RestEventsCompanion Function({
  required String id,
  required String barId,
  required String instrument,
  required int tick,
  required int duration,
  Value<int> rowid,
});
typedef $$RestEventsTableUpdateCompanionBuilder = RestEventsCompanion Function({
  Value<String> id,
  Value<String> barId,
  Value<String> instrument,
  Value<int> tick,
  Value<int> duration,
  Value<int> rowid,
});

final class $$RestEventsTableReferences
    extends BaseReferences<_$ProjectDatabase, $RestEventsTable, RestEvent> {
  $$RestEventsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $BarsTable _barIdTable(_$ProjectDatabase db) =>
      db.bars.createAlias('rest_events__bar_id__bars__id');

  $$BarsTableProcessedTableManager get barId {
    final $_column = $_itemColumn<String>('bar_id')!;

    final manager = $$BarsTableTableManager(
      $_db,
      $_db.bars,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_barIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$RestEventsTableFilterComposer
    extends Composer<_$ProjectDatabase, $RestEventsTable> {
  $$RestEventsTableFilterComposer({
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

  ColumnFilters<String> get instrument => $composableBuilder(
    column: $table.instrument,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get tick => $composableBuilder(
    column: $table.tick,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get duration => $composableBuilder(
    column: $table.duration,
    builder: (column) => ColumnFilters(column),
  );

  $$BarsTableFilterComposer get barId {
    final $$BarsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.barId,
      referencedTable: $db.bars,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$BarsTableFilterComposer(
            $db: $db,
            $table: $db.bars,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$RestEventsTableOrderingComposer
    extends Composer<_$ProjectDatabase, $RestEventsTable> {
  $$RestEventsTableOrderingComposer({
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

  ColumnOrderings<String> get instrument => $composableBuilder(
    column: $table.instrument,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get tick => $composableBuilder(
    column: $table.tick,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get duration => $composableBuilder(
    column: $table.duration,
    builder: (column) => ColumnOrderings(column),
  );

  $$BarsTableOrderingComposer get barId {
    final $$BarsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.barId,
      referencedTable: $db.bars,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$BarsTableOrderingComposer(
            $db: $db,
            $table: $db.bars,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$RestEventsTableAnnotationComposer
    extends Composer<_$ProjectDatabase, $RestEventsTable> {
  $$RestEventsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get instrument => $composableBuilder(
    column: $table.instrument,
    builder: (column) => column,
  );

  GeneratedColumn<int> get tick =>
      $composableBuilder(column: $table.tick, builder: (column) => column);

  GeneratedColumn<int> get duration =>
      $composableBuilder(column: $table.duration, builder: (column) => column);

  $$BarsTableAnnotationComposer get barId {
    final $$BarsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.barId,
      referencedTable: $db.bars,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$BarsTableAnnotationComposer(
            $db: $db,
            $table: $db.bars,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$RestEventsTableTableManager
    extends
        RootTableManager<
          _$ProjectDatabase,
          $RestEventsTable,
          RestEvent,
          $$RestEventsTableFilterComposer,
          $$RestEventsTableOrderingComposer,
          $$RestEventsTableAnnotationComposer,
          $$RestEventsTableCreateCompanionBuilder,
          $$RestEventsTableUpdateCompanionBuilder,
          (RestEvent, $$RestEventsTableReferences),
          RestEvent,
          PrefetchHooks Function({bool barId})
        > {
  $$RestEventsTableTableManager(_$ProjectDatabase db, $RestEventsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$RestEventsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$RestEventsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$RestEventsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> barId = const Value.absent(),
                Value<String> instrument = const Value.absent(),
                Value<int> tick = const Value.absent(),
                Value<int> duration = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => RestEventsCompanion(
                id: id,
                barId: barId,
                instrument: instrument,
                tick: tick,
                duration: duration,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String barId,
                required String instrument,
                required int tick,
                required int duration,
                Value<int> rowid = const Value.absent(),
              }) => RestEventsCompanion.insert(
                id: id,
                barId: barId,
                instrument: instrument,
                tick: tick,
                duration: duration,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$RestEventsTable, RestEvent>(table),
                  $$RestEventsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({barId = false}) {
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
                    if (barId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.barId,
                        referencedTable: $$RestEventsTableReferences
                            ._barIdTable(db),
                        referencedColumn: $$RestEventsTableReferences
                            ._barIdTable(db)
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

typedef $$RestEventsTableProcessedTableManager =
    ProcessedTableManager<
      _$ProjectDatabase,
      $RestEventsTable,
      RestEvent,
      $$RestEventsTableFilterComposer,
      $$RestEventsTableOrderingComposer,
      $$RestEventsTableAnnotationComposer,
      $$RestEventsTableCreateCompanionBuilder,
      $$RestEventsTableUpdateCompanionBuilder,
      (RestEvent, $$RestEventsTableReferences),
      RestEvent,
      PrefetchHooks Function({bool barId})
    >;
typedef $$DictationSessionsTableCreateCompanionBuilder =
    DictationSessionsCompanion Function({
      required String id,
      required DateTime completedAt,
      required int tempo,
      required int numerator,
      required int denominator,
      required int bars,
      required int repeats,
      required int scorePercent,
      required int correctHits,
      required int expectedHits,
      required int earlyCount,
      required int lateCount,
      required int missedCount,
      required int extraCount,
      required double toleranceMilliseconds,
      required String durations,
      required bool includeRests,
      required bool accentsAndSyncopation,
      required double density,
      required String targetOnsets,
      required String responseOnsets,
      Value<int> rowid,
    });
typedef $$DictationSessionsTableUpdateCompanionBuilder =
    DictationSessionsCompanion Function({
      Value<String> id,
      Value<DateTime> completedAt,
      Value<int> tempo,
      Value<int> numerator,
      Value<int> denominator,
      Value<int> bars,
      Value<int> repeats,
      Value<int> scorePercent,
      Value<int> correctHits,
      Value<int> expectedHits,
      Value<int> earlyCount,
      Value<int> lateCount,
      Value<int> missedCount,
      Value<int> extraCount,
      Value<double> toleranceMilliseconds,
      Value<String> durations,
      Value<bool> includeRests,
      Value<bool> accentsAndSyncopation,
      Value<double> density,
      Value<String> targetOnsets,
      Value<String> responseOnsets,
      Value<int> rowid,
    });

class $$DictationSessionsTableFilterComposer
    extends Composer<_$ProjectDatabase, $DictationSessionsTable> {
  $$DictationSessionsTableFilterComposer({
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

  ColumnFilters<DateTime> get completedAt => $composableBuilder(
    column: $table.completedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get tempo => $composableBuilder(
    column: $table.tempo,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get numerator => $composableBuilder(
    column: $table.numerator,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get denominator => $composableBuilder(
    column: $table.denominator,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get bars => $composableBuilder(
    column: $table.bars,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get repeats => $composableBuilder(
    column: $table.repeats,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get scorePercent => $composableBuilder(
    column: $table.scorePercent,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get correctHits => $composableBuilder(
    column: $table.correctHits,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get expectedHits => $composableBuilder(
    column: $table.expectedHits,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get earlyCount => $composableBuilder(
    column: $table.earlyCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lateCount => $composableBuilder(
    column: $table.lateCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get missedCount => $composableBuilder(
    column: $table.missedCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get extraCount => $composableBuilder(
    column: $table.extraCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get toleranceMilliseconds => $composableBuilder(
    column: $table.toleranceMilliseconds,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get durations => $composableBuilder(
    column: $table.durations,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get includeRests => $composableBuilder(
    column: $table.includeRests,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get accentsAndSyncopation => $composableBuilder(
    column: $table.accentsAndSyncopation,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get density => $composableBuilder(
    column: $table.density,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get targetOnsets => $composableBuilder(
    column: $table.targetOnsets,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get responseOnsets => $composableBuilder(
    column: $table.responseOnsets,
    builder: (column) => ColumnFilters(column),
  );
}

class $$DictationSessionsTableOrderingComposer
    extends Composer<_$ProjectDatabase, $DictationSessionsTable> {
  $$DictationSessionsTableOrderingComposer({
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

  ColumnOrderings<DateTime> get completedAt => $composableBuilder(
    column: $table.completedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get tempo => $composableBuilder(
    column: $table.tempo,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get numerator => $composableBuilder(
    column: $table.numerator,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get denominator => $composableBuilder(
    column: $table.denominator,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get bars => $composableBuilder(
    column: $table.bars,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get repeats => $composableBuilder(
    column: $table.repeats,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get scorePercent => $composableBuilder(
    column: $table.scorePercent,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get correctHits => $composableBuilder(
    column: $table.correctHits,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get expectedHits => $composableBuilder(
    column: $table.expectedHits,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get earlyCount => $composableBuilder(
    column: $table.earlyCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lateCount => $composableBuilder(
    column: $table.lateCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get missedCount => $composableBuilder(
    column: $table.missedCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get extraCount => $composableBuilder(
    column: $table.extraCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get toleranceMilliseconds => $composableBuilder(
    column: $table.toleranceMilliseconds,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get durations => $composableBuilder(
    column: $table.durations,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get includeRests => $composableBuilder(
    column: $table.includeRests,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get accentsAndSyncopation => $composableBuilder(
    column: $table.accentsAndSyncopation,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get density => $composableBuilder(
    column: $table.density,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get targetOnsets => $composableBuilder(
    column: $table.targetOnsets,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get responseOnsets => $composableBuilder(
    column: $table.responseOnsets,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$DictationSessionsTableAnnotationComposer
    extends Composer<_$ProjectDatabase, $DictationSessionsTable> {
  $$DictationSessionsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<DateTime> get completedAt => $composableBuilder(
    column: $table.completedAt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get tempo =>
      $composableBuilder(column: $table.tempo, builder: (column) => column);

  GeneratedColumn<int> get numerator =>
      $composableBuilder(column: $table.numerator, builder: (column) => column);

  GeneratedColumn<int> get denominator => $composableBuilder(
    column: $table.denominator,
    builder: (column) => column,
  );

  GeneratedColumn<int> get bars =>
      $composableBuilder(column: $table.bars, builder: (column) => column);

  GeneratedColumn<int> get repeats =>
      $composableBuilder(column: $table.repeats, builder: (column) => column);

  GeneratedColumn<int> get scorePercent => $composableBuilder(
    column: $table.scorePercent,
    builder: (column) => column,
  );

  GeneratedColumn<int> get correctHits => $composableBuilder(
    column: $table.correctHits,
    builder: (column) => column,
  );

  GeneratedColumn<int> get expectedHits => $composableBuilder(
    column: $table.expectedHits,
    builder: (column) => column,
  );

  GeneratedColumn<int> get earlyCount => $composableBuilder(
    column: $table.earlyCount,
    builder: (column) => column,
  );

  GeneratedColumn<int> get lateCount =>
      $composableBuilder(column: $table.lateCount, builder: (column) => column);

  GeneratedColumn<int> get missedCount => $composableBuilder(
    column: $table.missedCount,
    builder: (column) => column,
  );

  GeneratedColumn<int> get extraCount => $composableBuilder(
    column: $table.extraCount,
    builder: (column) => column,
  );

  GeneratedColumn<double> get toleranceMilliseconds => $composableBuilder(
    column: $table.toleranceMilliseconds,
    builder: (column) => column,
  );

  GeneratedColumn<String> get durations =>
      $composableBuilder(column: $table.durations, builder: (column) => column);

  GeneratedColumn<bool> get includeRests => $composableBuilder(
    column: $table.includeRests,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get accentsAndSyncopation => $composableBuilder(
    column: $table.accentsAndSyncopation,
    builder: (column) => column,
  );

  GeneratedColumn<double> get density =>
      $composableBuilder(column: $table.density, builder: (column) => column);

  GeneratedColumn<String> get targetOnsets => $composableBuilder(
    column: $table.targetOnsets,
    builder: (column) => column,
  );

  GeneratedColumn<String> get responseOnsets => $composableBuilder(
    column: $table.responseOnsets,
    builder: (column) => column,
  );
}

class $$DictationSessionsTableTableManager
    extends
        RootTableManager<
          _$ProjectDatabase,
          $DictationSessionsTable,
          DictationSession,
          $$DictationSessionsTableFilterComposer,
          $$DictationSessionsTableOrderingComposer,
          $$DictationSessionsTableAnnotationComposer,
          $$DictationSessionsTableCreateCompanionBuilder,
          $$DictationSessionsTableUpdateCompanionBuilder,
          (
            DictationSession,
            BaseReferences<
              _$ProjectDatabase,
              $DictationSessionsTable,
              DictationSession
            >,
          ),
          DictationSession,
          PrefetchHooks Function()
        > {
  $$DictationSessionsTableTableManager(
    _$ProjectDatabase db,
    $DictationSessionsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$DictationSessionsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$DictationSessionsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$DictationSessionsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<DateTime> completedAt = const Value.absent(),
                Value<int> tempo = const Value.absent(),
                Value<int> numerator = const Value.absent(),
                Value<int> denominator = const Value.absent(),
                Value<int> bars = const Value.absent(),
                Value<int> repeats = const Value.absent(),
                Value<int> scorePercent = const Value.absent(),
                Value<int> correctHits = const Value.absent(),
                Value<int> expectedHits = const Value.absent(),
                Value<int> earlyCount = const Value.absent(),
                Value<int> lateCount = const Value.absent(),
                Value<int> missedCount = const Value.absent(),
                Value<int> extraCount = const Value.absent(),
                Value<double> toleranceMilliseconds = const Value.absent(),
                Value<String> durations = const Value.absent(),
                Value<bool> includeRests = const Value.absent(),
                Value<bool> accentsAndSyncopation = const Value.absent(),
                Value<double> density = const Value.absent(),
                Value<String> targetOnsets = const Value.absent(),
                Value<String> responseOnsets = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => DictationSessionsCompanion(
                id: id,
                completedAt: completedAt,
                tempo: tempo,
                numerator: numerator,
                denominator: denominator,
                bars: bars,
                repeats: repeats,
                scorePercent: scorePercent,
                correctHits: correctHits,
                expectedHits: expectedHits,
                earlyCount: earlyCount,
                lateCount: lateCount,
                missedCount: missedCount,
                extraCount: extraCount,
                toleranceMilliseconds: toleranceMilliseconds,
                durations: durations,
                includeRests: includeRests,
                accentsAndSyncopation: accentsAndSyncopation,
                density: density,
                targetOnsets: targetOnsets,
                responseOnsets: responseOnsets,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required DateTime completedAt,
                required int tempo,
                required int numerator,
                required int denominator,
                required int bars,
                required int repeats,
                required int scorePercent,
                required int correctHits,
                required int expectedHits,
                required int earlyCount,
                required int lateCount,
                required int missedCount,
                required int extraCount,
                required double toleranceMilliseconds,
                required String durations,
                required bool includeRests,
                required bool accentsAndSyncopation,
                required double density,
                required String targetOnsets,
                required String responseOnsets,
                Value<int> rowid = const Value.absent(),
              }) => DictationSessionsCompanion.insert(
                id: id,
                completedAt: completedAt,
                tempo: tempo,
                numerator: numerator,
                denominator: denominator,
                bars: bars,
                repeats: repeats,
                scorePercent: scorePercent,
                correctHits: correctHits,
                expectedHits: expectedHits,
                earlyCount: earlyCount,
                lateCount: lateCount,
                missedCount: missedCount,
                extraCount: extraCount,
                toleranceMilliseconds: toleranceMilliseconds,
                durations: durations,
                includeRests: includeRests,
                accentsAndSyncopation: accentsAndSyncopation,
                density: density,
                targetOnsets: targetOnsets,
                responseOnsets: responseOnsets,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$DictationSessionsTable, DictationSession>(table),
                  BaseReferences<
                    _$ProjectDatabase,
                    $DictationSessionsTable,
                    DictationSession
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$DictationSessionsTableProcessedTableManager =
    ProcessedTableManager<
      _$ProjectDatabase,
      $DictationSessionsTable,
      DictationSession,
      $$DictationSessionsTableFilterComposer,
      $$DictationSessionsTableOrderingComposer,
      $$DictationSessionsTableAnnotationComposer,
      $$DictationSessionsTableCreateCompanionBuilder,
      $$DictationSessionsTableUpdateCompanionBuilder,
      (
        DictationSession,
        BaseReferences<
          _$ProjectDatabase,
          $DictationSessionsTable,
          DictationSession
        >,
      ),
      DictationSession,
      PrefetchHooks Function()
    >;
typedef $$PracticeSessionsTableCreateCompanionBuilder =
    PracticeSessionsCompanion Function({
      required String id,
      required DateTime completedAt,
      required String projectName,
      required int firstMeasure,
      required int lastMeasure,
      required int startingTempo,
      required int endingTempo,
      required int cleanSets,
      required int repeatsPerSet,
      required int durationSeconds,
      required String mutedInstruments,
      required bool progressiveReveal,
      Value<int> rowid,
    });
typedef $$PracticeSessionsTableUpdateCompanionBuilder =
    PracticeSessionsCompanion Function({
      Value<String> id,
      Value<DateTime> completedAt,
      Value<String> projectName,
      Value<int> firstMeasure,
      Value<int> lastMeasure,
      Value<int> startingTempo,
      Value<int> endingTempo,
      Value<int> cleanSets,
      Value<int> repeatsPerSet,
      Value<int> durationSeconds,
      Value<String> mutedInstruments,
      Value<bool> progressiveReveal,
      Value<int> rowid,
    });

class $$PracticeSessionsTableFilterComposer
    extends Composer<_$ProjectDatabase, $PracticeSessionsTable> {
  $$PracticeSessionsTableFilterComposer({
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

  ColumnFilters<DateTime> get completedAt => $composableBuilder(
    column: $table.completedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get projectName => $composableBuilder(
    column: $table.projectName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get firstMeasure => $composableBuilder(
    column: $table.firstMeasure,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lastMeasure => $composableBuilder(
    column: $table.lastMeasure,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get startingTempo => $composableBuilder(
    column: $table.startingTempo,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get endingTempo => $composableBuilder(
    column: $table.endingTempo,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get cleanSets => $composableBuilder(
    column: $table.cleanSets,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get repeatsPerSet => $composableBuilder(
    column: $table.repeatsPerSet,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get durationSeconds => $composableBuilder(
    column: $table.durationSeconds,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get mutedInstruments => $composableBuilder(
    column: $table.mutedInstruments,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get progressiveReveal => $composableBuilder(
    column: $table.progressiveReveal,
    builder: (column) => ColumnFilters(column),
  );
}

class $$PracticeSessionsTableOrderingComposer
    extends Composer<_$ProjectDatabase, $PracticeSessionsTable> {
  $$PracticeSessionsTableOrderingComposer({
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

  ColumnOrderings<DateTime> get completedAt => $composableBuilder(
    column: $table.completedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get projectName => $composableBuilder(
    column: $table.projectName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get firstMeasure => $composableBuilder(
    column: $table.firstMeasure,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastMeasure => $composableBuilder(
    column: $table.lastMeasure,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get startingTempo => $composableBuilder(
    column: $table.startingTempo,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get endingTempo => $composableBuilder(
    column: $table.endingTempo,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get cleanSets => $composableBuilder(
    column: $table.cleanSets,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get repeatsPerSet => $composableBuilder(
    column: $table.repeatsPerSet,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get durationSeconds => $composableBuilder(
    column: $table.durationSeconds,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mutedInstruments => $composableBuilder(
    column: $table.mutedInstruments,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get progressiveReveal => $composableBuilder(
    column: $table.progressiveReveal,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$PracticeSessionsTableAnnotationComposer
    extends Composer<_$ProjectDatabase, $PracticeSessionsTable> {
  $$PracticeSessionsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<DateTime> get completedAt => $composableBuilder(
    column: $table.completedAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get projectName => $composableBuilder(
    column: $table.projectName,
    builder: (column) => column,
  );

  GeneratedColumn<int> get firstMeasure => $composableBuilder(
    column: $table.firstMeasure,
    builder: (column) => column,
  );

  GeneratedColumn<int> get lastMeasure => $composableBuilder(
    column: $table.lastMeasure,
    builder: (column) => column,
  );

  GeneratedColumn<int> get startingTempo => $composableBuilder(
    column: $table.startingTempo,
    builder: (column) => column,
  );

  GeneratedColumn<int> get endingTempo => $composableBuilder(
    column: $table.endingTempo,
    builder: (column) => column,
  );

  GeneratedColumn<int> get cleanSets =>
      $composableBuilder(column: $table.cleanSets, builder: (column) => column);

  GeneratedColumn<int> get repeatsPerSet => $composableBuilder(
    column: $table.repeatsPerSet,
    builder: (column) => column,
  );

  GeneratedColumn<int> get durationSeconds => $composableBuilder(
    column: $table.durationSeconds,
    builder: (column) => column,
  );

  GeneratedColumn<String> get mutedInstruments => $composableBuilder(
    column: $table.mutedInstruments,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get progressiveReveal => $composableBuilder(
    column: $table.progressiveReveal,
    builder: (column) => column,
  );
}

class $$PracticeSessionsTableTableManager
    extends
        RootTableManager<
          _$ProjectDatabase,
          $PracticeSessionsTable,
          PracticeSession,
          $$PracticeSessionsTableFilterComposer,
          $$PracticeSessionsTableOrderingComposer,
          $$PracticeSessionsTableAnnotationComposer,
          $$PracticeSessionsTableCreateCompanionBuilder,
          $$PracticeSessionsTableUpdateCompanionBuilder,
          (
            PracticeSession,
            BaseReferences<
              _$ProjectDatabase,
              $PracticeSessionsTable,
              PracticeSession
            >,
          ),
          PracticeSession,
          PrefetchHooks Function()
        > {
  $$PracticeSessionsTableTableManager(
    _$ProjectDatabase db,
    $PracticeSessionsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PracticeSessionsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PracticeSessionsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PracticeSessionsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<DateTime> completedAt = const Value.absent(),
                Value<String> projectName = const Value.absent(),
                Value<int> firstMeasure = const Value.absent(),
                Value<int> lastMeasure = const Value.absent(),
                Value<int> startingTempo = const Value.absent(),
                Value<int> endingTempo = const Value.absent(),
                Value<int> cleanSets = const Value.absent(),
                Value<int> repeatsPerSet = const Value.absent(),
                Value<int> durationSeconds = const Value.absent(),
                Value<String> mutedInstruments = const Value.absent(),
                Value<bool> progressiveReveal = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PracticeSessionsCompanion(
                id: id,
                completedAt: completedAt,
                projectName: projectName,
                firstMeasure: firstMeasure,
                lastMeasure: lastMeasure,
                startingTempo: startingTempo,
                endingTempo: endingTempo,
                cleanSets: cleanSets,
                repeatsPerSet: repeatsPerSet,
                durationSeconds: durationSeconds,
                mutedInstruments: mutedInstruments,
                progressiveReveal: progressiveReveal,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required DateTime completedAt,
                required String projectName,
                required int firstMeasure,
                required int lastMeasure,
                required int startingTempo,
                required int endingTempo,
                required int cleanSets,
                required int repeatsPerSet,
                required int durationSeconds,
                required String mutedInstruments,
                required bool progressiveReveal,
                Value<int> rowid = const Value.absent(),
              }) => PracticeSessionsCompanion.insert(
                id: id,
                completedAt: completedAt,
                projectName: projectName,
                firstMeasure: firstMeasure,
                lastMeasure: lastMeasure,
                startingTempo: startingTempo,
                endingTempo: endingTempo,
                cleanSets: cleanSets,
                repeatsPerSet: repeatsPerSet,
                durationSeconds: durationSeconds,
                mutedInstruments: mutedInstruments,
                progressiveReveal: progressiveReveal,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$PracticeSessionsTable, PracticeSession>(table),
                  BaseReferences<
                    _$ProjectDatabase,
                    $PracticeSessionsTable,
                    PracticeSession
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$PracticeSessionsTableProcessedTableManager =
    ProcessedTableManager<
      _$ProjectDatabase,
      $PracticeSessionsTable,
      PracticeSession,
      $$PracticeSessionsTableFilterComposer,
      $$PracticeSessionsTableOrderingComposer,
      $$PracticeSessionsTableAnnotationComposer,
      $$PracticeSessionsTableCreateCompanionBuilder,
      $$PracticeSessionsTableUpdateCompanionBuilder,
      (
        PracticeSession,
        BaseReferences<
          _$ProjectDatabase,
          $PracticeSessionsTable,
          PracticeSession
        >,
      ),
      PracticeSession,
      PrefetchHooks Function()
    >;

class $ProjectDatabaseManager {
  final _$ProjectDatabase _db;
  $ProjectDatabaseManager(this._db);
  $$ProjectsTableTableManager get projects =>
      $$ProjectsTableTableManager(_db, _db.projects);
  $$BarsTableTableManager get bars => $$BarsTableTableManager(_db, _db.bars);
  $$HitsTableTableManager get hits => $$HitsTableTableManager(_db, _db.hits);
  $$RestEventsTableTableManager get restEvents =>
      $$RestEventsTableTableManager(_db, _db.restEvents);
  $$DictationSessionsTableTableManager get dictationSessions =>
      $$DictationSessionsTableTableManager(_db, _db.dictationSessions);
  $$PracticeSessionsTableTableManager get practiceSessions =>
      $$PracticeSessionsTableTableManager(_db, _db.practiceSessions);
}
