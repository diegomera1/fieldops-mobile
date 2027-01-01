# Guía de entrevista de FieldOps Mobile

## Una historia que puedes comprobar

Inés mide 50 psi en una bomba de prueba cuando la app no tiene servicio. Guarda una imagen, cierra el proceso y vuelve a entrar. Marco ya registró 48 psi desde otra sesión. El informe pendiente debe sobrevivir y la decisión debe quedar en manos del inspector. Si el servidor ya guardó una operación y solo se perdió la respuesta, el reintento debe recuperar el comprobante, sin solicitar una nueva decisión.

## Recorrido de lectura

1. `ios/Core/Domain.swift` tipa la inspección, el cambio y su fotografía. Distingue el identificador de tarea, la revisión y la operación que se reintenta.
2. `ios/Core/LocalStore.swift` conserva el borrador en SQLite. Busca la transacción que verifica la respuesta, guarda la versión aceptada y retira el cambio pendiente.
3. `ios/Core/Synchronizer.swift` procesa la cola antes de actualizar la ruta. Explica el orden con un ejemplo de respuesta perdida.
4. `ios/App/InspectionScreen.swift` guarda la revisión mostrada al abrir el formulario. `Workspace.swift` decide cuándo volver a sincronizar. `SecureAccess.swift` guarda la sesión en Keychain.
5. `worker/inspections.ts` comprueba el equipo, la versión y las claves de reenvío. El disparador de `migrations/0002_acknowledgements.sql` registra la respuesta exacta.
6. `scripts/bridge.mjs` interrumpe únicamente la conexión local del simulador, mientras otra sesión escribe en la misma API. `ios/UITests/FieldOpsUITests.swift` reproduce ese escenario.

## Práctica personal

- Ejecuta `npm run test:ios` y después `npm run test:ios -- --compact-dark`. Busca la última tarea en ambas capturas. Cambia el tamaño de letra en un simulador de prueba y explica cuándo el estado de una inspección debe pasar debajo de su ubicación.
- Ejecuta `npm run demo:ios`. Pausa la sincronización desde la cuenta, registra una medición de prueba y guarda una foto. Desde otra terminal ejecuta `npm run compete`. Vuelve a activar la sincronización y explica cada versión antes de decidir.
- Introduce un fallo temporal al descargar una imagen de prueba y escribe una aserción que preserve el informe confirmado. Comprueba qué ocurre con la imagen si cambia el valor medido.
- Implementa un indicador de la última revisión confirmada en la ruta y una prueba de accesibilidad para ese nuevo texto.
- Diseña una migración de SQLite que añada una nueva prioridad sin eliminar borradores de una versión anterior. Prueba la apertura con un archivo creado por el esquema anterior.
- Investiga cómo admitirías varias ediciones pendientes por tarea. Compara una cola encadenada con el límite de un cambio pendiente que usa esta demo.

## Preguntas de depuración

- El color de un aviso supera el contraste esperado y la prueba de iOS sigue fallando. ¿Cómo comprobarías si la barra de pestañas está tapando parte de ese aviso?
- ¿Por qué es útil conservar las mismas etiquetas al cambiar la disposición con `AnyLayout`? Explica qué ocurre cuando aumenta el tamaño de texto.
- El dispositivo indica Wi-Fi, pero la API se encuentra fuera de servicio. ¿Por qué el monitor de red no es suficiente?
- ¿Cuál de las dos operaciones necesita otro UUID, un reintento por falta de respuesta o una decisión sobre otra revisión?
- Si el inspector cambia de cuenta sin conexión, ¿dónde queda la tarea y quién puede volver a abrirla?
- ¿Qué ocurre si R2 confirma la imagen y al mismo tiempo otro inspector actualiza D1?
- El formulario contiene una foto de 50 psi y el usuario escribe 62. ¿Qué impide asociarla al nuevo valor?
- ¿Qué faltaría probar en un iPhone real, incluida la cámara, el bloqueo del dispositivo y la suspensión de la aplicación?

Codex generó la implementación inicial, las pruebas y la documentación. Los [resultados locales](evidence.md) no sustituyen la revisión personal. Registra una pregunta que ahora puedas contestar con el código abierto y un cambio que hayas implementado de forma independiente.
