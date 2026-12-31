# Financify — Finanzas Personales 100% Locales (Flutter)

Aplicación móvil multiplataforma (**Android e iOS**) de finanzas personales enfocada en la **privacidad y el funcionamiento 100% local en el dispositivo**, sin servidores externos ni suscripciones de pago.

Diseñada en modo oscuro moderno, permite registrar movimientos automáticamente leyendo notificaciones bancarias en Android, editar o corregir cualquier registro manualmente, administrar tarjetas de crédito, préstamos, cuentas de débito, ahorro e inversiones (como Cetes), analizar gastos por calendario y categorías, y consultar un **Asesor IA local** enfocado en liquidar deudas.

---

## Funcionalidades y Pantallas

1. **Inicio (Dashboard)**
   - Carrusel deslizable de tarjetas/cuentas con gráfica de línea suave (*Flujo Mensual*) de la cuenta seleccionada.
   - Resumen del mes dividido en 4 bloques: **Ingresos**, **Egresos**, **Créditos** y **Ahorros / Inv.**
   - Historial reciente de movimientos (toca cualquier registro para editarlo, corregirlo o eliminarlo).
   - Acceso rápido a **Perfil y Ajustes** en la esquina superior derecha.

2. **Mis Cuentas**
   - Balance total consolidado (Activos totales, Deuda total y Balance neto).
   - Alta y clasificación de cuentas: **Tarjeta de Crédito (TDC)**, **Crédito / Préstamo**, **Débito**, **Cuenta de Ahorro**, **Cetes / Inversión** u otros instrumentos.
   - Tasa anual editable en ahorro/inversión con cálculo aproximado de rendimiento mensual y anual.
   - Aviso visible indicando que todos los datos y rendimientos son aproximados.

3. **Análisis**
   - Selector de periodo: **Este mes**, **3 meses** y **Año**.
   - Gráfico de dona central (`TOTAL GASTADO`) y desglose por categorías con porcentajes y montos.
   - Acceso directo al **Análisis Mensual profundo**.

4. **Análisis Mensual (Calendario profundo)**
   - Calendario mensual interactivo completo para navegar entre meses y filtrar por un día específico.
   - Gráfica diaria de tendencia destacando el **día de mayor gasto**, el **total del mes** y el **promedio diario**.
   - Exportación local del histórico mensual a archivo **CSV**.

5. **Detalle de Tarjeta / Cuenta de Crédito**
   - Saldo actual, **pago para no generar intereses**, pago mínimo, CAT/tasa y fecha límite de pago.
   - Acción directa **`PAGAR TARJETA`** para registrar abonos.
   - Sección de **Recompensas** excluyente según la tarjeta (**Cashback acumulado aproximado** o **Puntos disponibles**).
   - Botón superior derecho para agregar movimientos manuales y menú para editar/eliminar la cuenta.
   - Lista de movimientos propios de la tarjeta, todos editables o eliminables.

6. **Detalle de Inversión / Ahorro**
   - Saldo activo, medidor circular de rendimiento generado y tasa anual editable.
   - Gráfica de proyección de crecimiento compuesto a **1, 3 y 6 meses**.
   - Registro manual de movimientos (depósitos/rendimientos), menú de cuenta y aviso legal.

7. **Asesor IA Local (Agente de Deudas)**
   - Arquitectura híbrida en **2 capas 100% offline**:
     - **Capa 1 — Motor financiero determinista:** realiza cálculos matemáticos exactos de estrategias **Avalancha** (mayor tasa/CAT primero) vs. **Bola de Nieve** (menor saldo primero), asignación de dinero extra, ahorro estimado en intereses y proyecciones de inversión.
     - **Capa 2 — Puente para LLM en el dispositivo:** preparado para integrarse con **Gemini Nano (AICore)** en Android o **Foundation Models / LLM local** en iOS, con respaldo instantáneo del motor determinista.

8. **Perfil y Ajustes**
   - Estado y acceso directo a permisos de lectura de notificaciones bancarias en Android.
   - **Simulador de notificaciones bancarias** integrado para probar el parser de bancos mexicanos (BBVA, Nu México, Banamex, Santander, Banorte, HSBC, Hey Banco, Mercado Pago, Amex, Klar, Stori) desde cualquier dispositivo.
   - **Respaldo local (JSON)** y **Restauración / Importación** de datos directamente en el dispositivo.

---

## Cómo descargar el APK (sin instalar Flutter)

Este repositorio incluye un workflow automático de **GitHub Actions** (`.github/workflows/build_android_apk.yml`) que compila la app en cada push a `main`:

1. Ve a la pestaña **Actions** de este repositorio en GitHub.
2. Abre la ejecución más reciente de **Build Android APK**.
3. En la sección **Artifacts**, descarga **`financify-android-apk`**.
4. Descomprime el archivo e instala `app-release.apk` en tu teléfono Android.

---

## Cómo ejecutar y compilar localmente

### Requisitos
- [Flutter SDK](https://docs.flutter.dev/get-started/install) `3.38+` (probado en `3.50.0` / Dart `3.14.0`).
- Android Studio / Android SDK (para compilar Android).
- Xcode en macOS (para compilar iOS).

### Instalación y ejecución
```bash
git clone https://github.com/GeneralMichi/financify.git
cd financify
flutter pub get
```

Correr análisis estático y pruebas unitarias:
```bash
flutter analyze
flutter test
```

Ejecutar en emulador o dispositivo conectado:
```bash
flutter run
```

Compilar APK instalable para Android:
```bash
flutter build apk --release
# El archivo se genera en: build/app/outputs/flutter-apk/app-release.apk
```

---

## Activar lectura automática de notificaciones (Android)

1. Instala e inicia **Financify** en tu celular Android.
2. Toca el ícono de **Perfil** (esquina superior derecha en Inicio).
3. En **Ajustes → Lectura de notificaciones bancarias**, toca **Configurar**.
4. Activa el permiso para **Financify Lector Bancario Local**.

> **Nota sobre iOS:** Por políticas de seguridad de Apple, iOS no permite que aplicaciones de terceros lean notificaciones de otras apps. En iOS la app funciona de forma completa mediante registro manual, importación/respaldo local y automatizaciones con Atajos de Apple.

---

## Estructura del Proyecto

```text
lib/
├── main.dart                          # Punto de entrada y Provider raíz
├── theme/app_theme.dart               # Paleta oscura estilo Stitch
├── models/                            # Account, FinanceTransaction, ChatMessage
├── data/database_helper.dart          # SQLite local + respaldo JSON + export CSV
├── services/
│   ├── notification_parser.dart       # Parser local de notificaciones bancarias MX
│   ├── financial_engine.dart          # Motor exacto (Avalancha, Bola de Nieve, interés compuesto)
│   ├── hybrid_ai_advisor.dart         # Asesor IA híbrido en 2 capas offline
│   └── native_bridge.dart             # MethodChannel / EventChannel (Android & iOS)
├── state/finance_provider.dart        # Estado reactivo sobre SQLite
├── widgets/                           # Tarjetas, formularios modales, avisos, formateadores
└── screens/                           # Las 8 pantallas + barra de navegación principal
android/
└── app/src/main/kotlin/com/financify/financify/
    ├── BankNotificationListenerService.kt
    └── MainActivity.kt
```

---

## Aviso legal y privacidad

Todos los datos financieros se almacenan exclusivamente en la base de datos SQLite local de tu dispositivo. Los saldos, cálculos de intereses, recompensas y proyecciones de rendimiento son aproximados y de carácter informativo; pueden variar según las condiciones, comisiones, impuestos (ISR) y fechas de corte de cada institución financiera.
