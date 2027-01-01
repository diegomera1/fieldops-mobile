# FieldOps Mobile

**In development · Aplicación nativa con pruebas en simulador**

[Ver la demo local · 50 s](docs/demo.mp4) · [Subtítulos en español](docs/demo.es.vtt) · [English captions](docs/demo.en.vtt)

[English](README.md) · [Arquitectura](docs/adr/001-native-client.md) · [Pruebas](docs/evidence.md) · [Guía de estudio](docs/study.md)

Un inspector guarda una medición y una foto de prueba sin conexión. Un compañero cambia la misma tarea. Al volver el servicio, la app presenta las dos versiones, pide una decisión y confirma el resultado en el servidor. Un reenvío de la misma operación recupera la respuesta sin crear otra revisión.

<p>
  <img src="docs/images/offline.png" alt="Cambio pendiente sin conexión" width="215"/>
  <img src="docs/images/reopened.png" alt="Informe tras cerrar y volver a entrar en la app" width="215"/>
  <img src="docs/images/compare.png" alt="Elección entre el informe guardado y el del compañero" width="215"/>
</p>

## Recorrido técnico

![¿Qué sobrevive a una caída de red?](docs/decision.es.svg)

En el simulador, guarda una lectura sin conexión y reinicia la aplicación. Al recuperar la red, compara el dato pendiente con el remoto. Un reenvío conserva su identificador. Una modificación incompatible exige una decisión explícita.

[Pruebas y resultados](docs/evidence.md) · [Guía de estudio](docs/study.md) · [Asistencia de IA](docs/AI-ASSISTANCE.md)

## Iniciar en el Mac

Necesitas Xcode con un simulador de iOS 17 o posterior, Node 24.22.3 y npm 11. Las pruebas locales incluyeron un iPhone 17 Pro y un [iPhone SE de tercera generación en modo oscuro](docs/images/route-compact.png), ambos simulados con iOS 27.3 y Xcode 27.3.

```sh
npm ci --ignore-scripts
npm run demo:ios
```

El comando crea su propio simulador la primera vez. Control+C detiene la API local y apaga ese simulador sin borrar su contenido. En el próximo inicio se reutiliza. El cliente usa SwiftUI, Keychain y SQLite. El Worker de Hono guarda tareas en D1 e imágenes en R2 mediante emulación local.

1. Elige **Inés Vega**. En **Account** activa **Pause sync**.
2. En **Route**, abre **Water pump**. Selecciona **Use sample** y **Add test photo**. Pulsa el disparador, confirma la imagen y elige **Save on device**.
3. En otra terminal ejecuta `npm run compete` para que el segundo inspector guarde un dato diferente en el mismo equipo.
4. Reactiva la sincronización. Abre **Outbox**, compara los dos informes y confirma cuál conservar. La nueva decisión solo se aplica a la revisión que acabas de ver.

## Verificar

Ejecuta `npm run setup`, `npm run lint`, `npm test`, `npm run e2e`, `npm run test:core` y `npm run test:ios`. Las pruebas nativas usan su propio simulador temporal y provocan una caída real del canal de prueba. No cambian el Wi-Fi del Mac. Consulta el [flujo de sincronización](docs/sync.md) y los [resultados](docs/evidence.md).

Al terminar, ejecuta `npm run test:ios -- --compact-dark` para repetir las cinco pruebas de interfaz en modo oscuro con un iPhone SE de tercera generación simulado. Necesitas un entorno de simulación de iOS 17 o posterior compatible con ese modelo. Comprueba que el título de selección de perfil quede completo, que el aviso de datos simulados aparezca encima de la ruta y que la barra inferior permita llegar a la última tarea. Ejecuta las dos variantes por separado porque usan los mismos puertos.

El [flujo de GitHub Actions](.github/workflows/ci.yml) usa el entorno estándar de macOS 26 con Intel. La ejecución manual permite repetir las mismas pruebas en Apple Silicon. Las dos configuraciones conservan los controles de Swift, la API y la interfaz de iOS.

Los perfiles y el manómetro son ficticios. La cámara física, el bloqueo del dispositivo, las redes móviles reales y la distribución por App Store siguen sin probarse. La app sincroniza en primer plano y conserva un cambio pendiente por tarea. El entorno local no produjo cargos de nube. La licencia MIT se aplica al trabajo original. La revisión personal de Diego sigue pendiente.
