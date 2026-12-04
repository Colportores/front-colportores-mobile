import 'package:colportores_mobile/core/theme/tema_colportaje.dart';
import 'package:flutter/material.dart';

/// El tema con el que los arneses montan las pantallas: el claro, salvo que un test lo cambie en su
/// `setUp` (`temaDeLasPruebas = temaOscuro`) para ver la misma pantalla en modo oscuro (#837). Cada
/// archivo de test corre en su propio isolate: el cambio no se filtra a otros archivos.
ThemeData Function() temaDeLasPruebas = temaClaro;
