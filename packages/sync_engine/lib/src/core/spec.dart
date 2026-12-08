import 'errors.dart';

/// Las tres políticas de §2. Toda entidad de la DB local tiene exactamente una.
enum SyncPolicy {
  /// cloud → local. Réplica de solo lectura; la app nunca escribe estas tablas.
  pull,

  /// local → cloud. La app escribe y *stagea*; el motor encola y sube por lotes.
  push,

  /// Jamás sale del dispositivo por sync. Solo backup E2E (ADR-003).
  local,
}

/// La declaración de una entidad: qué política tiene y con qué opciones (§3).
class SyncSpec {
  const SyncSpec._(
    this.entity,
    this.policy, {
    this.realtime = false,
    this.alsoPull = false,
    this.critical = false,
    this.pk = 'id',
    this.columnasQueNoSeFunden = const [],
  });

  /// Réplica de solo lectura. Con [realtime], además se suscribe a cambios y
  /// baja el delta al instante (§5.6).
  factory SyncSpec.pull(String entity, {bool realtime = false}) =>
      SyncSpec._(entity, SyncPolicy.pull, realtime: realtime);

  /// Sube local → cloud.
  ///
  /// [critical] dispara el trigger de escritura crítica (§5.2): una venta o un
  /// cobro no espera al próximo trigger. [alsoPull] la hace bidireccional, con
  /// LWW por `sync_version`.
  ///
  /// [pk] es la columna del payload que identifica la fila: la misma que
  /// `sync.entidad.columna_pk` en el backend. Casi siempre `id`; `house_status`
  /// usa `ubicacion_id`. El motor la necesita para reconocer una fila que el
  /// servidor no tiene (§2.2, «en espera»).
  ///
  /// [columnasQueNoSeFunden] son grupos de columnas que el servidor valida
  /// **cada una por su lado**: un `update` que trae columnas de un grupo no se
  /// funde en la escritura pendiente de la misma fila que trae columnas de otro
  /// (se encola aparte, detrás, y suben en orden). Ver
  /// [SyncSpec.columnasQueNoSeFunden].
  factory SyncSpec.push(
    String entity, {
    bool critical = false,
    bool alsoPull = false,
    String pk = 'id',
    List<Set<String>> columnasQueNoSeFunden = const [],
  }) =>
      SyncSpec._(entity, SyncPolicy.push,
          critical: critical,
          alsoPull: alsoPull,
          pk: pk,
          columnasQueNoSeFunden: columnasQueNoSeFunden);

  /// Nunca sale por sync. Intentar stagearla lanza [LocalOnlyViolationError].
  factory SyncSpec.local(String entity) => SyncSpec._(entity, SyncPolicy.local);

  final String entity;
  final SyncPolicy policy;
  final bool realtime;
  final bool alsoPull;
  final bool critical;

  /// La columna del payload que identifica la fila. Ver [SyncSpec.push].
  final String pk;

  /// Grupos de columnas que no se mezclan en una misma escritura de la fila.
  ///
  /// La compactación de §2.2 y el fundido de un `update` en el `PENDING` de la
  /// misma fila juntan los payloads en un solo job. Cuando el servidor rechaza
  /// un `update` que cambia a la vez columnas de dos de estos grupos (la
  /// primera recepción de una línea de pedido y, después, lo que llegó tarde),
  /// juntarlos rompería las dos: cada grupo sube en su propio job, en el orden
  /// en que se escribieron. Dentro de un mismo grupo, o con una escritura que
  /// no trae columnas de ningún grupo, se funde como siempre.
  final List<Set<String>> columnasQueNoSeFunden;

  /// Los grupos de [columnasQueNoSeFunden] que [payload] toca.
  Set<int> gruposQueToca(Map<String, Object?> payload) => {
    for (var i = 0; i < columnasQueNoSeFunden.length; i++)
      if (columnasQueNoSeFunden[i].any(payload.containsKey)) i,
  };

  /// Si dos escrituras de la misma fila pueden viajar en un solo job: sí,
  /// salvo que cada una toque grupos distintos de [columnasQueNoSeFunden].
  bool seFunden(Map<String, Object?> a, Map<String, Object?> b) {
    if (columnasQueNoSeFunden.isEmpty) return true;
    final ga = gruposQueToca(a);
    final gb = gruposQueToca(b);
    if (ga.isEmpty || gb.isEmpty) return true;
    return ga.length == gb.length && ga.containsAll(gb);
  }

  /// Si el motor baja delta de esta entidad: las `pull`, y las `push` con
  /// [alsoPull].
  bool get pullable => policy == SyncPolicy.pull || alsoPull;

  @override
  String toString() => 'SyncSpec($entity, ${policy.name}'
      '${realtime ? ", realtime" : ""}${alsoPull ? ", alsoPull" : ""}'
      '${critical ? ", critical" : ""})';
}

/// El registro de políticas, validado al arrancar.
///
/// Recibe [allEntities] —todas las tablas de la DB local— y no solo las
/// declaradas: es la única forma de detectar la tabla nueva que nadie registró.
/// Sin ese cruce, olvidarse de declarar una tabla con datos personales sería
/// exactamente igual de silencioso que declararla mal.
class SpecRegistry {
  factory SpecRegistry(List<SyncSpec> specs,
      {required Set<String> allEntities}) {
    final porEntidad = <String, SyncSpec>{};
    for (final spec in specs) {
      if (porEntidad.containsKey(spec.entity)) {
        throw DuplicateSpecError(spec.entity);
      }
      porEntidad[spec.entity] = spec;
    }

    final sinDeclarar = allEntities.difference(porEntidad.keys.toSet());
    if (sinDeclarar.isNotEmpty) {
      throw UnregisteredEntityError(sinDeclarar.toList()..sort());
    }

    return SpecRegistry._(porEntidad);
  }

  const SpecRegistry._(this._specs);

  final Map<String, SyncSpec> _specs;

  Iterable<SyncSpec> get all => _specs.values;

  SyncSpec of(String entity) =>
      _specs[entity] ?? (throw UnregisteredEntityError([entity]));

  SyncPolicy policyOf(String entity) => of(entity).policy;

  List<String> get pushable => [
        for (final s in all)
          if (s.policy == SyncPolicy.push) s.entity,
      ];

  /// Las que bajan delta: `pull` puras más las `push` con `alsoPull` (§7 fase 3).
  List<String> get pullable => [
        for (final s in all)
          if (s.pullable) s.entity,
      ];

  /// Solo los catálogos: política `pull` pura, sin las `alsoPull`.
  ///
  /// Es lo que pide la fase 4 de §7. Las `alsoPull` ya vinieron en la fase 3,
  /// desde el watermark del backup; volver a pedirlas desde cero las traería
  /// dos veces y además reviviría filas anteriores al backup que la DB
  /// restaurada ya tenía.
  List<String> get replicaOnly => [
        for (final s in all)
          if (s.policy == SyncPolicy.pull) s.entity,
      ];

  List<String> get realtime => [
        for (final s in all)
          if (s.realtime) s.entity,
      ];

  /// Lanza si [entity] no puede recibir un `stage()` (§2).
  void assertStageable(String entity) {
    switch (of(entity).policy) {
      case SyncPolicy.local:
        throw LocalOnlyViolationError(entity);
      case SyncPolicy.pull:
        throw ReadOnlyEntityError(entity);
      case SyncPolicy.push:
        return;
    }
  }
}
