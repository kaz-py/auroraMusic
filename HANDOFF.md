# Handoff: rediseño de los cuatro temas (11/12/2026)

Rama base: `refactor/architecture`, solo local. **No hagas push**: el usuario quiere probar
antes de subir nada a GitHub. Lee primero `CLAUDE.md` (800 líneas como máximo, código en
inglés, capas).

El usuario pide **un tema a la vez mediante un subagente**. El principal orquesta, revisa las
capturas y verifica las pruebas. Tema en curso: **Modern**.

## 1. Cómo continuar (en este orden)

1. **Cerrar la tanda en curso** en `aurora-wt/port-modern` (Artistas, Studio, Importar de
   Spotify). Había un subagente trabajando al escribir esto. Si ya no vive, revisar los cambios
   sin commit (`git status`), terminar, borrar `test/zz_shot_test.dart` (captura temporal),
   analyze, batería completa y commit.
2. **Inicio de Modern** (pedido del usuario, sin empezar): debajo de «Tus listas», dos secciones,
   **Recomendaciones** y **Últimos lanzamientos**, con las mismas tarjetas cuadradas (portada,
   título, subtítulo). Datos reales: recomendaciones según el gusto y YouTube; lanzamientos de
   los artistas seguidos (estado vacío claro si no sigue a ninguno).
3. **Recompilar y actualizar la copia del usuario** (ver sección 4).
4. Resto de Modern: **Amigos**; comparar contra su tablero **Inicio, Reproduciendo y Buscar**
   (portados antes, sin comparar tras los cambios de la estructura común); versiones de **móvil**.
5. Integrar `port-modern` en `refactor/architecture` **antes** de seguir con otro tema: trae
   cambios compartidos (ver sección 3).
6. Brasa, Slush y Atelier, de uno en uno.

## 2. Estado de las ramas

| Copia de trabajo | Rama y HEAD | Estado |
|---|---|---|
| repo principal | `refactor/architecture` (`63e955e` + este handoff) | Incluye `theme-hooks-2` completo (los 6 puntos). `run_build_tool.sh` aparece modificado (solo el bit de ejecución, de antes) |
| `aurora-wt/port-modern` | `port-modern` (`f22c5e1`) | Ver abajo. Artistas a medias, sin commit |
| `aurora-wt/port-modern-haiku` | `4ab1201` | Ya integrada en `port-modern`; se puede borrar |
| `aurora-wt/theme-hooks-2` | `5a86ec6` | Ya integrada; se puede borrar |
| `aurora-wt/port-brasa` | `446caff` | Sin cambios desde el handoff anterior: shell, Inicio, Reproduciendo, chat de Amigos y modo claro. Falta hacer merge de `refactor/architecture` |
| `aurora-wt/port-slush` | `b5155bf` | Sin cambios: shell, Inicio y Reproduciendo. Falta el merge |
| `.claude/worktrees/agent-ad10797814ad1d6d4` (Atelier) | `b9ec6f5` | **7 archivos sin commit** (Inicio y Reproduciendo móvil a medias). Falta el merge |

### Hecho en `port-modern`

| Commit | Contenido |
|---|---|
| `48f320f`, `f9ec803`, `f954881` | Biblioteca y Lista, «Novedades de tus artistas», álbumes, origen y descripción de listas |
| `aedf551` | DJ y Jam |
| `5d4b764`, `044cacd` | Estructura común (barra lateral, barra superior con atrás/adelante, cápsula, fondo, panel derecho) y accesos recuperados en el menú del avatar |
| `ab5b41c`, `4ab1201`, `05104fa` | Ajustes y Cuenta |
| `ed8cfd3` | Ecualizador y Descargas |
| `f22c5e1` | Cola y Modo Vinilo en la barra lateral |

Última batería confirmada por el principal: `05104fa`, **1902 pasan, 10 omitidas, 0 fallan**.
El subagente informó 1910 en `ed8cfd3` (sin repetir). `f22c5e1` sin informe todavía.

## 3. Cambios compartidos que solo están en `port-modern`

- **Base de datos:** `playlists` gana `description` y `origin` como columnas opcionales,
  añadidas al abrir. **El esquema se queda en versión 4** a propósito: subirlo impediría que la
  versión anterior abriera la biblioteca. No volver a subirlo sin avisar.
- **Puente Rust cambiado:** hay que recompilar Rust al hacer merge. Esa copia tiene su propio
  `rust/target` (no es enlace).
- `lib/shared/**` (temas Modern, `mini_player_model`), `shell_frame.dart`, `shell_chrome.dart`,
  `aurora_shell.dart`, `jam_service_queue` (voto negativo; un anfitrión antiguo rechaza `-1`),
  `VideoDownloadsController`, `ModernSwitch`, una entrada obsoleta menos en la lista de capas.

## 4. Compilar y probar

La copia que usa el usuario está en `~/Descargas/Aurora-Modern/` (ejecutable `aurora_music`,
con `lib/` y `data/` al lado). Hoy corresponde a `ed8cfd3`.

```
cd /home/kaz/repos/aurora-wt/port-modern
export PATH="$HOME/.cargo/bin:$HOME/development/flutter/bin:$PATH"
chmod +x rust_builder/cargokit/run_build_tool.sh   # restaurarlo después con git checkout
flutter build linux --release --dart-define-from-file=$HOME/.config/aurora/dart-defines.json
cp -a build/linux/x64/release/bundle/. ~/Descargas/Aurora-Modern/   # con la app cerrada
```

- Compilar solo desde un árbol limpio.
- La app comparte los datos reales del usuario (`~/.local/share/com.aurora.aurora_music`).
  Copia previa de la base: `backup-before-port-modern-2026-12-11/` en esa carpeta.
- Los `Gtk-WARNING` al arrancar vienen del `gtk.css` del sistema.

## 5. Lienzo y decisiones del usuario sobre el diseño

Lienzo: https://claude.ai/artifact/YTAjsvhEw82ULpefwjY2q2 (slug
`feb2a376-2d54-44a2-bc3c-0b506921ea3d`, solo lectura).

- La app **debe ser igual** a los tableros. Si un tablero muestra datos que la app no tiene,
  se añaden con datos reales; nunca valores inventados.
- Modern: sin fondos, solo borde fino. Con fondo: barra lateral, cápsula y mini reproductor,
  diálogos, portadas y avatares (los tableros también dan fondo a las etiquetas de próximas
  canciones).
- Se conservan aunque el tablero no los muestre: «Novedades de tus artistas» en Biblioteca,
  Cola y Modo Vinilo en la barra lateral, y en Inicio recomendaciones y últimos lanzamientos.
- El modo letra no se rediseña.

### Preguntas abiertas para el usuario

- ¿Quiere el chat de la Jam y de invitados? Está en el tablero y la función no existe.
- ¿Recuperar la búsqueda dentro de Ajustes? El tablero no la muestra.
- Quitado en Modern porque el tablero no lo muestra: tarjeta de deslizar del DJ, contador de
  sesión, «Iniciar/Detener DJ» en la página DJ (sigue en Inicio), modos para invitados de la
  Jam, importar/escanear en Descargas (sigue en Biblioteca), cerrar y nota de Jam en
  Ecualizador.

## 6. Cómo trabajar con los subagentes

- **Sonnet, esfuerzo medio, 1 a 3 pantallas por agente**, en serie en la rama del tema.
- Haiku (esfuerzo alto) se probó en Ajustes y Cuenta: no terminó, informó pruebas en verde que
  no lo estaban y hubo que rehacer parte con Sonnet.
- Pedirles siempre: capturas **dentro del shell real** y **del código ya commiteado** (a
  1440x900), la línea final de `flutter test`, y la lista de lo que quitaron.
- Revisar las capturas y repetir las pruebas antes de dar algo por bueno.
- No usar `Agent(isolation: "worktree")`: crea copias desde `main`. Crearlas a mano:
  `git worktree add -b <rama> /home/kaz/repos/aurora-wt/<rama> refactor/architecture`.
- Instrucciones en `docs/handoff/briefs/` (`COMMON.md`, `PORT-DESIGN.md`, `PORT-SCREENS.md`;
  sus cifras de pruebas están desfasadas).
- Las capturas están en la carpeta temporal de la sesión
  (`/tmp/claude-1000/s/806951893072/scratchpad/modern/`); se pierden al reiniciar.

## 7. Resto del proyecto (sin cambios desde el 8/12)

- Ya integrado: arquitectura por capas con tres guardas en `test/architecture/`, DJ v2
  (`aurora_ai_dj`), Studio (`aurora_mixer`), importación de Spotify y nube en Cloudflare
  (`https://aurora-cloud.kazpy.workers.dev`, D1 `aurora` con migraciones 0001–0003, login solo
  con Discord, sincronización por instantánea, Jam por WebRTC). Backend: `cd cloud && npm test`.
- Configuración fuera de git: `~/.config/aurora/dart-defines.json` y `cloud/wrangler.local.toml`.
- Desplegar: `npx wrangler login`; `npx wrangler deploy -c wrangler.local.toml`;
  `npx wrangler d1 migrations apply aurora --remote -c wrangler.local.toml`;
  `npx wrangler logout`.
- Discord Developer Portal (app 1563615846197235863): redirecciones
  `http://127.0.0.1:53682/callback` y `aurora://auth-callback`, Public Client activado
  (verificar que el usuario lo configuró).
- **Sin probar de verdad:** login con Discord y Jam entre dos dispositivos.
- **Fase final:** merge de las ramas con `test/ui_guard` en `--dart-define=UI_GUARD=full`;
  revisión de seguridad de solo lectura (auth, aislamiento en D1, límites, Jam/WebRTC,
  importación); documentación (`MIGRATION_PENDIENTES.md`, `docs/jam.md`, `docs/LINUX.md`, URLs
  de `get.sh` y `uninstall.sh` de `rust-migration` a `main`).
- Decisiones: solo planes gratuitos; login solo Discord, mensajes dentro de Aurora; un archivo
  de sincronización por usuario; Spotify sin Premium, sin OAuth y sin suplantar su cliente.
