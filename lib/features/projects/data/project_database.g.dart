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
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    tempo,
    grid,
    tempoRegions,
    created,
    modified,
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
      created: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created'],
      )!,
      modified: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}modified'],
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
  final DateTime created;
  final DateTime modified;
  const Project({
    required this.id,
    required this.name,
    required this.tempo,
    required this.grid,
    required this.tempoRegions,
    required this.created,
    required this.modified,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    map['tempo'] = Variable<int>(tempo);
    map['grid'] = Variable<String>(grid);
    map['tempo_regions'] = Variable<String>(tempoRegions);
    map['created'] = Variable<DateTime>(created);
    map['modified'] = Variable<DateTime>(modified);
    return map;
  }

  ProjectsCompanion toCompanion(bool nullToAbsent) {
    return ProjectsCompanion(
      id: Value(id),
      name: Value(name),
      tempo: Value(tempo),
      grid: Value(grid),
      tempoRegions: Value(tempoRegions),
      created: Value(created),
      modified: Value(modified),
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
      created: serializer.fromJson<DateTime>(json['created']),
      modified: serializer.fromJson<DateTime>(json['modified']),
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
      'created': serializer.toJson<DateTime>(created),
      'modified': serializer.toJson<DateTime>(modified),
    };
  }

  Project copyWith({
    String? id,
    String? name,
    int? tempo,
    String? grid,
    String? tempoRegions,
    DateTime? created,
    DateTime? modified,
  }) => Project(
    id: id ?? this.id,
    name: name ?? this.name,
    tempo: tempo ?? this.tempo,
    grid: grid ?? this.grid,
    tempoRegions: tempoRegions ?? this.tempoRegions,
    created: created ?? this.created,
    modified: modified ?? this.modified,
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
      created: data.created.present ? data.created.value : this.created,
      modified: data.modified.present ? data.modified.value : this.modified,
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
          ..write('created: $created, ')
          ..write('modified: $modified')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, name, tempo, grid, tempoRegions, created, modified);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Project &&
          other.id == this.id &&
          other.name == this.name &&
          other.tempo == this.tempo &&
          other.grid == this.grid &&
          other.tempoRegions == this.tempoRegions &&
          other.created == this.created &&
          other.modified == this.modified);
}

class ProjectsCompanion extends UpdateCompanion<Project> {
  final Value<String> id;
  final Value<String> name;
  final Value<int> tempo;
  final Value<String> grid;
  final Value<String> tempoRegions;
  final Value<DateTime> created;
  final Value<DateTime> modified;
  final Value<int> rowid;
  const ProjectsCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.tempo = const Value.absent(),
    this.grid = const Value.absent(),
    this.tempoRegions = const Value.absent(),
    this.created = const Value.absent(),
    this.modified = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ProjectsCompanion.insert({
    required String id,
    required String name,
    required int tempo,
    this.grid = const Value.absent(),
    this.tempoRegions = const Value.absent(),
    required DateTime created,
    required DateTime modified,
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
    Expression<DateTime>? created,
    Expression<DateTime>? modified,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (tempo != null) 'tempo': tempo,
      if (grid != null) 'grid': grid,
      if (tempoRegions != null) 'tempo_regions': tempoRegions,
      if (created != null) 'created': created,
      if (modified != null) 'modified': modified,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ProjectsCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<int>? tempo,
    Value<String>? grid,
    Value<String>? tempoRegions,
    Value<DateTime>? created,
    Value<DateTime>? modified,
    Value<int>? rowid,
  }) {
    return ProjectsCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      tempo: tempo ?? this.tempo,
      grid: grid ?? this.grid,
      tempoRegions: tempoRegions ?? this.tempoRegions,
      created: created ?? this.created,
      modified: modified ?? this.modified,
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
    if (created.present) {
      map['created'] = Variable<DateTime>(created.value);
    }
    if (modified.present) {
      map['modified'] = Variable<DateTime>(modified.value);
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
          ..write('created: $created, ')
          ..write('modified: $modified, ')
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
  @override
  List<GeneratedColumn> get $columns => [
    id,
    projectId,
    position,
    numerator,
    denominator,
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
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Bar map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Bar(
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
    );
  }

  @override
  $BarsTable createAlias(String alias) {
    return $BarsTable(attachedDatabase, alias);
  }
}

class Bar extends DataClass implements Insertable<Bar> {
  final String id;
  final String projectId;
  final int position;
  final int numerator;
  final int denominator;
  const Bar({
    required this.id,
    required this.projectId,
    required this.position,
    required this.numerator,
    required this.denominator,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['project_id'] = Variable<String>(projectId);
    map['position'] = Variable<int>(position);
    map['numerator'] = Variable<int>(numerator);
    map['denominator'] = Variable<int>(denominator);
    return map;
  }

  BarsCompanion toCompanion(bool nullToAbsent) {
    return BarsCompanion(
      id: Value(id),
      projectId: Value(projectId),
      position: Value(position),
      numerator: Value(numerator),
      denominator: Value(denominator),
    );
  }

  factory Bar.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Bar(
      id: serializer.fromJson<String>(json['id']),
      projectId: serializer.fromJson<String>(json['projectId']),
      position: serializer.fromJson<int>(json['position']),
      numerator: serializer.fromJson<int>(json['numerator']),
      denominator: serializer.fromJson<int>(json['denominator']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'projectId': serializer.toJson<String>(projectId),
      'position': serializer.toJson<int>(position),
      'numerator': serializer.toJson<int>(numerator),
      'denominator': serializer.toJson<int>(denominator),
    };
  }

  Bar copyWith({
    String? id,
    String? projectId,
    int? position,
    int? numerator,
    int? denominator,
  }) => Bar(
    id: id ?? this.id,
    projectId: projectId ?? this.projectId,
    position: position ?? this.position,
    numerator: numerator ?? this.numerator,
    denominator: denominator ?? this.denominator,
  );
  Bar copyWithCompanion(BarsCompanion data) {
    return Bar(
      id: data.id.present ? data.id.value : this.id,
      projectId: data.projectId.present ? data.projectId.value : this.projectId,
      position: data.position.present ? data.position.value : this.position,
      numerator: data.numerator.present ? data.numerator.value : this.numerator,
      denominator: data.denominator.present
          ? data.denominator.value
          : this.denominator,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Bar(')
          ..write('id: $id, ')
          ..write('projectId: $projectId, ')
          ..write('position: $position, ')
          ..write('numerator: $numerator, ')
          ..write('denominator: $denominator')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, projectId, position, numerator, denominator);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Bar &&
          other.id == this.id &&
          other.projectId == this.projectId &&
          other.position == this.position &&
          other.numerator == this.numerator &&
          other.denominator == this.denominator);
}

class BarsCompanion extends UpdateCompanion<Bar> {
  final Value<String> id;
  final Value<String> projectId;
  final Value<int> position;
  final Value<int> numerator;
  final Value<int> denominator;
  final Value<int> rowid;
  const BarsCompanion({
    this.id = const Value.absent(),
    this.projectId = const Value.absent(),
    this.position = const Value.absent(),
    this.numerator = const Value.absent(),
    this.denominator = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  BarsCompanion.insert({
    required String id,
    required String projectId,
    required int position,
    required int numerator,
    required int denominator,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       projectId = Value(projectId),
       position = Value(position),
       numerator = Value(numerator),
       denominator = Value(denominator);
  static Insertable<Bar> custom({
    Expression<String>? id,
    Expression<String>? projectId,
    Expression<int>? position,
    Expression<int>? numerator,
    Expression<int>? denominator,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (projectId != null) 'project_id': projectId,
      if (position != null) 'position': position,
      if (numerator != null) 'numerator': numerator,
      if (denominator != null) 'denominator': denominator,
      if (rowid != null) 'rowid': rowid,
    });
  }

  BarsCompanion copyWith({
    Value<String>? id,
    Value<String>? projectId,
    Value<int>? position,
    Value<int>? numerator,
    Value<int>? denominator,
    Value<int>? rowid,
  }) {
    return BarsCompanion(
      id: id ?? this.id,
      projectId: projectId ?? this.projectId,
      position: position ?? this.position,
      numerator: numerator ?? this.numerator,
      denominator: denominator ?? this.denominator,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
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
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('BarsCompanion(')
          ..write('id: $id, ')
          ..write('projectId: $projectId, ')
          ..write('position: $position, ')
          ..write('numerator: $numerator, ')
          ..write('denominator: $denominator, ')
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
  @override
  List<GeneratedColumn> get $columns => [
    id,
    barId,
    instrument,
    tick,
    duration,
    velocity,
    articulation,
    beamDirective,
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
    if (data.containsKey('beam_directive')) {
      context.handle(
        _beamDirectiveMeta,
        beamDirective.isAcceptableOrUnknown(
          data['beam_directive']!,
          _beamDirectiveMeta,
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
      beamDirective: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}beam_directive'],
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
  final String beamDirective;
  const Hit({
    required this.id,
    required this.barId,
    required this.instrument,
    required this.tick,
    required this.duration,
    required this.velocity,
    required this.articulation,
    required this.beamDirective,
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
    map['beam_directive'] = Variable<String>(beamDirective);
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
      beamDirective: Value(beamDirective),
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
      beamDirective: serializer.fromJson<String>(json['beamDirective']),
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
      'beamDirective': serializer.toJson<String>(beamDirective),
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
    String? beamDirective,
  }) => Hit(
    id: id ?? this.id,
    barId: barId ?? this.barId,
    instrument: instrument ?? this.instrument,
    tick: tick ?? this.tick,
    duration: duration ?? this.duration,
    velocity: velocity ?? this.velocity,
    articulation: articulation ?? this.articulation,
    beamDirective: beamDirective ?? this.beamDirective,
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
      beamDirective: data.beamDirective.present
          ? data.beamDirective.value
          : this.beamDirective,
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
          ..write('beamDirective: $beamDirective')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    barId,
    instrument,
    tick,
    duration,
    velocity,
    articulation,
    beamDirective,
  );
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
          other.beamDirective == this.beamDirective);
}

class HitsCompanion extends UpdateCompanion<Hit> {
  final Value<String> id;
  final Value<String> barId;
  final Value<String> instrument;
  final Value<int> tick;
  final Value<int> duration;
  final Value<int> velocity;
  final Value<String> articulation;
  final Value<String> beamDirective;
  final Value<int> rowid;
  const HitsCompanion({
    this.id = const Value.absent(),
    this.barId = const Value.absent(),
    this.instrument = const Value.absent(),
    this.tick = const Value.absent(),
    this.duration = const Value.absent(),
    this.velocity = const Value.absent(),
    this.articulation = const Value.absent(),
    this.beamDirective = const Value.absent(),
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
    this.beamDirective = const Value.absent(),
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
    Expression<String>? beamDirective,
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
      if (beamDirective != null) 'beam_directive': beamDirective,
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
    Value<String>? beamDirective,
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
      beamDirective: beamDirective ?? this.beamDirective,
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
    if (beamDirective.present) {
      map['beam_directive'] = Variable<String>(beamDirective.value);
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
          ..write('beamDirective: $beamDirective, ')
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
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [projects, bars, hits];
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
  ]);
}

typedef $$ProjectsTableCreateCompanionBuilder = ProjectsCompanion Function({
  required String id,
  required String name,
  required int tempo,
  Value<String> grid,
  Value<String> tempoRegions,
  required DateTime created,
  required DateTime modified,
  Value<int> rowid,
});
typedef $$ProjectsTableUpdateCompanionBuilder = ProjectsCompanion Function({
  Value<String> id,
  Value<String> name,
  Value<int> tempo,
  Value<String> grid,
  Value<String> tempoRegions,
  Value<DateTime> created,
  Value<DateTime> modified,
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

  ColumnFilters<DateTime> get created => $composableBuilder(
    column: $table.created,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get modified => $composableBuilder(
    column: $table.modified,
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

  ColumnOrderings<DateTime> get created => $composableBuilder(
    column: $table.created,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get modified => $composableBuilder(
    column: $table.modified,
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

  GeneratedColumn<DateTime> get created =>
      $composableBuilder(column: $table.created, builder: (column) => column);

  GeneratedColumn<DateTime> get modified =>
      $composableBuilder(column: $table.modified, builder: (column) => column);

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
                Value<DateTime> created = const Value.absent(),
                Value<DateTime> modified = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ProjectsCompanion(
                id: id,
                name: name,
                tempo: tempo,
                grid: grid,
                tempoRegions: tempoRegions,
                created: created,
                modified: modified,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                required int tempo,
                Value<String> grid = const Value.absent(),
                Value<String> tempoRegions = const Value.absent(),
                required DateTime created,
                required DateTime modified,
                Value<int> rowid = const Value.absent(),
              }) => ProjectsCompanion.insert(
                id: id,
                name: name,
                tempo: tempo,
                grid: grid,
                tempoRegions: tempoRegions,
                created: created,
                modified: modified,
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
  required String id,
  required String projectId,
  required int position,
  required int numerator,
  required int denominator,
  Value<int> rowid,
});
typedef $$BarsTableUpdateCompanionBuilder = BarsCompanion Function({
  Value<String> id,
  Value<String> projectId,
  Value<int> position,
  Value<int> numerator,
  Value<int> denominator,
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
          PrefetchHooks Function({bool projectId, bool hitsRefs})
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
                Value<String> id = const Value.absent(),
                Value<String> projectId = const Value.absent(),
                Value<int> position = const Value.absent(),
                Value<int> numerator = const Value.absent(),
                Value<int> denominator = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => BarsCompanion(
                id: id,
                projectId: projectId,
                position: position,
                numerator: numerator,
                denominator: denominator,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String projectId,
                required int position,
                required int numerator,
                required int denominator,
                Value<int> rowid = const Value.absent(),
              }) => BarsCompanion.insert(
                id: id,
                projectId: projectId,
                position: position,
                numerator: numerator,
                denominator: denominator,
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
          prefetchHooksCallback: ({projectId = false, hitsRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [if (hitsRefs) db.hits],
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
                        referencedTable: $$BarsTableReferences._projectIdTable(
                          db,
                        ),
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
                      referencedTable: $$BarsTableReferences._hitsRefsTable(db),
                      managerFromTypedResult: (p0) =>
                          $$BarsTableReferences(db, table, p0).hitsRefs,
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
      PrefetchHooks Function({bool projectId, bool hitsRefs})
    >;
typedef $$HitsTableCreateCompanionBuilder = HitsCompanion Function({
  required String id,
  required String barId,
  required String instrument,
  required int tick,
  required int duration,
  required int velocity,
  required String articulation,
  Value<String> beamDirective,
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
  Value<String> beamDirective,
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

  ColumnFilters<String> get beamDirective => $composableBuilder(
    column: $table.beamDirective,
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

  ColumnOrderings<String> get beamDirective => $composableBuilder(
    column: $table.beamDirective,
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

  GeneratedColumn<String> get beamDirective => $composableBuilder(
    column: $table.beamDirective,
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
                Value<String> beamDirective = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => HitsCompanion(
                id: id,
                barId: barId,
                instrument: instrument,
                tick: tick,
                duration: duration,
                velocity: velocity,
                articulation: articulation,
                beamDirective: beamDirective,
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
                Value<String> beamDirective = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => HitsCompanion.insert(
                id: id,
                barId: barId,
                instrument: instrument,
                tick: tick,
                duration: duration,
                velocity: velocity,
                articulation: articulation,
                beamDirective: beamDirective,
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

class $ProjectDatabaseManager {
  final _$ProjectDatabase _db;
  $ProjectDatabaseManager(this._db);
  $$ProjectsTableTableManager get projects =>
      $$ProjectsTableTableManager(_db, _db.projects);
  $$BarsTableTableManager get bars => $$BarsTableTableManager(_db, _db.bars);
  $$HitsTableTableManager get hits => $$HitsTableTableManager(_db, _db.hits);
}
