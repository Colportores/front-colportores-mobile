import 'dart:async';

import 'package:flutter/material.dart';

import '../logging/app_logger.dart';
import '../marca/logo_colportores.dart';
import '../theme/tema_colportaje.dart';

/// El paso del arranque que falló: de acá sale el motivo corto que lee la persona.
enum PasoDeArranque {
  /// El cliente de Supabase Auth y la sesión guardada (HU-AUTH-003).
  sesion('No pudimos preparar el inicio de sesión.'),

  /// Las carpetas de la app en el teléfono (la base, las fotos de los tickets, los mapas).
  almacenamiento('No pudimos acceder al almacenamiento de la app en el teléfono.'),

  /// Cualquier otra cosa: no se afirma una causa que no se sabe.
  otro('Algo falló al preparar la app.');

  const PasoDeArranque(this.motivo);

  /// Qué pasó, en una línea, sin datos de nadie.
  final String motivo;
}

/// El arranque no pudo seguir: [paso] dice dónde. Lo que no es indispensable (push, recordatorios,
/// respaldo de la noche, mapas offline) no lanza esto: falla sin tumbar la app.
class FallaDeArranque implements Exception {
  const FallaDeArranque(this.paso, {this.causa});

  final PasoDeArranque paso;

  /// Solo para el log (su tipo): nunca se muestra.
  final Object? causa;

  @override
  String toString() => 'FallaDeArranque(${paso.name})';
}

/// Textos del arranque (#780). No hay canvas: siguen la regla de los avisos del proyecto (qué pasa y
/// qué hacer, con la acción a mano) y repiten la frase de la pantalla de inicio de sesión sobre lo
/// guardado en el teléfono.
abstract final class TextosArranque {
  static const preparando = 'Preparando la app…';
  static const demora =
      'Está tardando más de lo normal. Esperá un momento; si no avanza, cerrá la app y volvé a '
      'abrirla.';
  static const titulo = 'No pudimos abrir la app';
  static const queHacer =
      'Tocá «Reintentar». Si sigue sin abrir, cerrá la app y volvé a abrirla. Tus visitas y '
      'cobranzas siguen guardadas en el teléfono.';
  static const reintentar = 'Reintentar';
}

/// Lo primero que dibuja la app (#780, «ninguna pantalla en negro»).
///
/// `main()` no espera nada antes del primer cuadro: monta esto y la preparación (Supabase, el almacén
/// seguro, las carpetas, los plugins) corre detrás de una pantalla con la marca. Así un paso lento o
/// que falla nunca deja la pantalla de lanzamiento del sistema congelada ni un lienzo vacío:
/// - mientras prepara: la marca y «Preparando la app…»; si pasa de [avisoDeDemora], suma qué hacer;
/// - si falla: «No pudimos abrir la app», el motivo corto del paso y «Reintentar»;
/// - cuando termina: lo que devolvió [preparar] (la raíz de la app).
///
/// «Reintentar» vuelve a llamar a [preparar] completo, así que [preparar] tiene que poder correr más
/// de una vez. Dos toques seguidos son un solo intento.
class ArranqueDeLaApp extends StatefulWidget {
  const ArranqueDeLaApp({
    required this.preparar,
    this.avisoDeDemora = const Duration(seconds: 10),
    super.key,
  });

  /// Prepara la app y devuelve su raíz. Si lanza, se muestra el error con «Reintentar».
  final Future<Widget> Function() preparar;

  /// Cuánto se espera antes de decir que está tardando.
  final Duration avisoDeDemora;

  @override
  State<ArranqueDeLaApp> createState() => _ArranqueDeLaAppState();
}

class _ArranqueDeLaAppState extends State<ArranqueDeLaApp> {
  Widget? _raiz;
  PasoDeArranque? _falla;
  var _preparando = false;
  var _demorado = false;
  Timer? _relojDeDemora;

  @override
  void initState() {
    super.initState();
    unawaited(_preparar());
  }

  @override
  void dispose() {
    _relojDeDemora?.cancel();
    super.dispose();
  }

  Future<void> _preparar() async {
    if (_preparando || _raiz != null) return;
    _preparando = true;
    _falla = null;
    _demorado = false;
    _relojDeDemora?.cancel();
    _relojDeDemora = Timer(widget.avisoDeDemora, () {
      if (mounted && _preparando) setState(() => _demorado = true);
    });
    if (mounted) setState(() {});
    Widget? raiz;
    PasoDeArranque? falla;
    try {
      raiz = await widget.preparar();
    } on Object catch (e, st) {
      falla = e is FallaDeArranque ? e.paso : PasoDeArranque.otro;
      final causa = e is FallaDeArranque ? e.causa : e;
      // Sin el mensaje de la excepción: puede traer rutas o datos; alcanza con el paso y el tipo.
      AppLogger.instance.error(
        LogModulo.db,
        'ARRANQUE',
        'la app no pudo arrancar',
        {'paso': falla.name, 'tipo': (causa ?? e).runtimeType.toString()},
        null,
        st,
      );
    }
    _relojDeDemora?.cancel();
    _preparando = false;
    if (!mounted) return;
    setState(() {
      _raiz = raiz;
      _falla = falla;
      _demorado = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final raiz = _raiz;
    if (raiz != null) return raiz;
    final falla = _falla;
    return MaterialApp(
      title: 'Colportores',
      debugShowCheckedModeBanner: false,
      theme: temaClaro(),
      // #829: si el teléfono está en modo oscuro, el arranque ya sale oscuro (el mismo fondo que la
      // pantalla nativa), sin el salto al crema.
      darkTheme: temaOscuro(),
      home: falla == null
          ? _PantallaPreparando(demorado: _demorado)
          : _PantallaFalla(paso: falla, alReintentar: () => unawaited(_preparar())),
    );
  }
}

/// Lado del símbolo, el mismo que dibuja la pantalla nativa: su imagen es de 512 px y se pone a 4x
/// (`tool/marca/splash-simbolo-*.png`, Android `drawable-xxxhdpi`; iOS `LaunchImage@3x` de 384 px).
const ladoDeLaMarca = 128.0;

/// El símbolo de la marca (#795), más grande: es lo único de la pantalla mientras la app se prepara.
///
/// Es el mismo que dibuja la pantalla de arranque nativa (`flutter_native_splash.yaml`: crema
/// `#FAFAF7` y el símbolo centrado), así que entre una y otra no hay salto. Mide [ladoDeLaMarca] y
/// queda en el centro de la pantalla, donde la deja la nativa.
class _Marca extends StatelessWidget {
  const _Marca();

  @override
  Widget build(BuildContext context) {
    return const SimboloColportores(key: Key('arranque_marca'), lado: ladoDeLaMarca);
  }
}

class _PantallaPreparando extends StatelessWidget {
  const _PantallaPreparando({required this.demorado});

  final bool demorado;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // El símbolo va EXACTAMENTE en el centro de la pantalla, del mismo tamaño que el de la pantalla
    // nativa: arriba y abajo hay dos `Expanded` iguales, y lo demás cuelga debajo (sin `SafeArea`, que
    // desplazaría el centro: la pantalla nativa se centra sobre la pantalla entera).
    return Scaffold(
      body: Column(
        children: [
          const Expanded(child: SizedBox.shrink()),
          const _Marca(),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                24,
                32,
                24,
                24,
              ), // 32 = un cuarto del símbolo (su aire)
              child: SizedBox(
                width: double.infinity,
                child: Column(
                  children: [
                    const ExcludeSemantics(
                      child: SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        TextosArranque.preparando,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                    if (demorado) ...[
                      const SizedBox(height: 14),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          TextosArranque.demora,
                          key: const Key('arranque_demora'),
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PantallaFalla extends StatelessWidget {
  const _PantallaFalla({required this.paso, required this.alReintentar});

  final PasoDeArranque paso;
  final VoidCallback alReintentar;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Center(child: _Marca()),
                const SizedBox(height: 28),
                // Un solo nodo vivo con el título, el motivo y qué hacer: el lector de pantalla lo
                // anuncia entero cuando aparece.
                Semantics(
                  key: const Key('arranque_falla_aviso'),
                  liveRegion: true,
                  container: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        TextosArranque.titulo,
                        key: const Key('arranque_falla_titulo'),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        paso.motivo,
                        key: const Key('arranque_falla_motivo'),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyLarge,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        TextosArranque.queHacer,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),
                FilledButton(
                  key: const Key('arranque_reintentar'),
                  onPressed: alReintentar,
                  child: const Text(TextosArranque.reintentar),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
