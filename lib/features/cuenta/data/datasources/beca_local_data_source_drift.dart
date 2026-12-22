import 'package:drift/drift.dart';

import '../../../../core/database/app_database.dart';
import '../../../../datos/drift_sync_meta.dart';
import '../../domain/entities/beca.dart';

/// Arma la beca del colportor (HU-BEC-003) con las réplicas locales `campania`, `campania_colportor`,
/// `beca_inscripcion` y `parametro_global`: sin red.
///
/// - **Campañas**: las de las inscripciones vigentes del colportor, las más nuevas primero.
/// - **Situación**: sin fila en `beca_inscripcion` (todavía no bajó) o con un tipo que esta versión no
///   conoce, [BecaSinDatos]; sin `compra_ces` (campaña permanente), [CampaniaSinBecas]; si no, la
///   [Beca] tal como la calculó el servidor. El teléfono no la recalcula.
final class BecaLocalDataSourceDrift {
  BecaLocalDataSourceDrift(this._db);

  /// El parámetro global con el valor del combo a precio de compra, en centavos (backend-supabase 0227).
  static const claveValorDelCombo = 'valor_combo_beca';

  final AppDatabase _db;

  Set<ResultSetImplementation<dynamic, dynamic>> get _tablas => {
    _db.campanias,
    _db.campaniasColportor,
    _db.becasDeInscripcion,
    _db.parametrosGlobales,
    _db.syncMetas,
  };

  /// La beca de ahora, de nuevo cada vez que cambia algo que la afecta.
  Stream<BecasDelColportor> observar(String colportorId) => _db
      .customSelect('SELECT 1 AS cambio_de_la_beca', readsFrom: _tablas)
      .watch()
      .asyncMap((_) => leer(colportorId))
      .distinct();

  /// La beca de ahora.
  Future<BecasDelColportor> leer(String colportorId) async {
    final filas = await _db
        .customSelect(
          'SELECT c.id AS campania_id, c.nombre AS nombre, b.inscripcion_id AS beca, '
          'b.tipo_beca AS tipo, b.meta_monto_ces AS meta, b.compra_ces AS compra, '
          'b.libros_faltantes AS faltantes, b.libros_de_la_compra AS de_la_compra, '
          'b.beca_alcanzada_tipo AS alcanzada FROM campania_colportor cc '
          'JOIN campania c ON c.id = cc.campania_id '
          'LEFT JOIN beca_inscripcion b ON b.inscripcion_id = cc.id '
          'WHERE cc.usuario_id = ? AND cc.deleted_at IS NULL AND c.deleted_at IS NULL '
          'ORDER BY c.fecha_inicio DESC, c.id',
          variables: [Variable<String>(colportorId)],
          readsFrom: _tablas,
        )
        .get();
    return BecasDelColportor(
      campanias: [
        for (final f in filas)
          BecaDeCampania(
            campaniaId: f.read<String>('campania_id'),
            campania: f.read<String>('nombre'),
            situacion: _situacion(f),
          ),
      ],
      bajadoEn: (await DriftSyncMeta(_db).read()).lastPullAt,
      valorDelComboCentavos: await _valorDelCombo(),
    );
  }

  static SituacionDeBeca _situacion(QueryRow f) {
    if (f.readNullable<String>('beca') == null) return const BecaSinDatos();
    final compra = f.readNullable<int>('compra');
    if (compra == null) return const CampaniaSinBecas();
    final codigo = f.readNullable<String>('tipo');
    final tipo = TipoDeBeca.desdeCodigo(codigo);
    if (codigo != null && tipo == null) return const BecaSinDatos();
    return Beca(
      tipo: tipo,
      metaMontoCentavos: f.readNullable<int>('meta'),
      compraCentavos: compra,
      librosFaltantes: f.readNullable<int>('faltantes'),
      librosDeLaCompra: f.readNullable<int>('de_la_compra'),
      tipoAlcanzado: TipoDeBeca.desdeCodigo(f.readNullable<String>('alcanzada')),
    );
  }

  Future<int?> _valorDelCombo() async {
    final filas = await (_db.select(
      _db.parametrosGlobales,
    )..where((p) => p.clave.equals(claveValorDelCombo) & p.deletedAt.isNull())).get();
    return filas.isEmpty ? null : filas.first.valor;
  }
}
