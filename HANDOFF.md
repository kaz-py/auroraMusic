# Handoff: rediseño de los cuatro temas, nube y DJ (8/12/2026)

Rama de trabajo: `refactor/architecture`, solo local. **No hagas push**: el usuario quiere
probar antes de subir nada a GitHub. Lee primero `CLAUDE.md`, que tiene las reglas estrictas:
800 líneas como máximo, código en inglés y capas.

## 1. Ya integrado en `refactor/architecture` (HEAD `024a7ae`)

Estado: `flutter analyze` limpio, **1866 tests pasan** y 0 fallan. El backend pasa 75
pruebas (`cd cloud && npm test`).

- **Arquitectura.** El código está en `lib/features/<f>/{domain,data,application,presentation}`,
  más `lib/app`, `lib/core` y `lib/shared`. Hay tres guardas en `test/architecture/`:
  - tamaño de archivo;
  - capas, con `layer_allowlist.dart`, que **solo puede encoger**;
  - contrato de rutas entre la app y el Worker (`cloud_routes_contract_test.dart`).
- **DJ v2.**
  - Ranker en Rust: `aurora_ai_dj` (`embed_v2`, `profile_v2`, `rank_v2`).
  - Conexión en Dart: `lib/features/dj/application/dj_*`.
  - Funciones: «No me gusta», veto de artistas, saltos ponderados y arranque en frío.
  - Herramienta de comparación: `tool/dj_eval.dart`.
- **Studio** de dos platos: crate `aurora_mixer`, puente en `rust/src/api/mixer.rs` y la
  pantalla en `lib/features/studio`.
- **Importación de Spotify** desde `YourLibrary.json` o una lista pública, sin OAuth.
- **Nube (Cloudflare).**
  - El código está en `cloud/` y está desplegado en `https://aurora-cloud.kazpy.workers.dev`.
  - Base D1 `aurora`, con las migraciones 0001 a 0003 aplicadas.
  - Login solo con Discord (PKCE). El Worker comprueba `/oauth2/@me` y que
    `application.id` coincida, y emite su propia sesión HS256. El secreto
    `SESSION_SIGNING_KEY` ya está subido a Cloudflare.
  - Sincronización: un archivo gzip por usuario (`/sync/snapshot`) que se mezcla en el
    cliente. Se sincroniza al abrir, al cerrar y con el botón; hay topes diarios.
  - Amigos, chat y presencia van por el Worker. La Jam va por WebRTC (STUN de Google),
    con chat P2P.
  - Supabase y Clerk se eliminaron por completo.
- **Separación por tema en páginas compartidas.**
  - Páginas: Buscar, Biblioteca (con detalle de lista), Ajustes, Cuenta, Descargas, DJ,
    Jam, Artistas, Studio, Ecualizador y Spotify.
  - Patrón: `<feat>_page_data.dart` + `<feat>_theme.dart`, y un archivo por tema en
    `presentation/themes/<tema>/<feat>_<tema>.dart`. Hoy todos los temas devuelven el
    diseño por defecto.
  - También se añadieron `MiniPlayerState.upcoming` (las 3 próximas canciones),
    `MiniPlayerHost.suppressFor` y la sección `spotifyImportSection = 16`.

## 2. Configuración local (fuera de git)

- `~/.config/aurora/dart-defines.json`: `AURORA_CLOUD_URL`, `AURORA_DISCORD_CLIENT_ID`
  (1563615846197235863) y `AURORA_DISCORD_LOOPBACK_PORT` (53682). Se ejecuta con:
  `flutter run -d linux --dart-define-from-file=$HOME/.config/aurora/dart-defines.json`
- `cloud/wrangler.local.toml` (ignorado por git) lleva el ID real de D1 y el Client ID.
  `wrangler.toml` se queda en git con valores por defecto.
- Desplegar:
  1. `npx wrangler login`;
  2. `npx wrangler deploy -c wrangler.local.toml` y
     `npx wrangler d1 migrations apply aurora --remote -c wrangler.local.toml`;
  3. `npx wrangler logout` al terminar. El usuario prefiere sesiones cortas.
- Discord Developer Portal (app 1563615846197235863):
  - redirecciones `http://127.0.0.1:53682/callback` y `aurora://auth-callback`;
  - Public Client activado. **Verificar que el usuario lo configuró.**
- **Pendiente:** probar el login con Discord real y la Jam entre dos dispositivos. Todo lo
  hecho se probó solo con simulaciones.

## 3. Rediseño: portar el lienzo a la app (EN CURSO)

Lienzo: https://claude.ai/artifact/YTAjsvhEw82ULpefwjY2q2 (slug
`feb2a376-2d54-44a2-bc3c-0b506921ea3d`). La app **debe quedar igual** a él. Reglas de Modern:

- Ningún panel, tarjeta, fila, chip, botón, campo, insignia ni la barra superior lleva fondo:
  solo el borde fino, como el chip «Jam».
- **Excepciones con fondo:**
  - la barra lateral (los elementos de dentro son transparentes);
  - la cápsula del reproductor y el mini reproductor del móvil;
  - diálogos, portadas y avatares.

Instrucciones para los agentes, en `docs/handoff/briefs/`:

- **`PORT-DESIGN.md`** y **`PORT-SCREENS.md`**: por pantalla, con su sección «Clarifications».
  - Quitar lo que el tablero no muestra.
  - No añadir entradas a la lista de excepciones de capas.
  - No borrar ni debilitar pruebas.
- **`THEME-HOOKS-2.md`**: la segunda tanda de cambios compartidos.

Funcionó mejor **un agente Sonnet (esfuerzo medio) por cada 1 o 2 pantallas**, en serie
dentro de la rama de cada tema y con un commit tras cada pantalla. Un agente para un tema
entero se queda sin contexto.

**Ojo:** `Agent(isolation: "worktree")` creó copias desde `main` (código viejo). Crea tú
las copias de trabajo:

```
git worktree add -b <rama> /home/kaz/repos/aurora-wt/<rama> refactor/architecture
ln -s /home/kaz/repos/auroraMusic/rust/target <worktree>/rust/target
```

### Estado de cada rama (sin integrar en `refactor/architecture`)

| Rama / copia de trabajo | Hecho (con commit) | Sin commit (revisar) | ¿Tiene la separación por tema? |
|---|---|---|---|
| `port-brasa` (`aurora-wt/port-brasa`) | shell con reproductor «hilo» en la barra lateral y línea de avance, Inicio escritorio y móvil, Reproduciendo escritorio y móvil, estilo del chat de Amigos, **modo claro** (`BrasaPalette`); 1878 tests en verde | nada | sí (merge `446caff`) |
| `port-slush` (`aurora-wt/port-slush`) | shell (dock y banda), Inicio escritorio y móvil, Reproduciendo escritorio y móvil, pruebas de desbordamiento restauradas | nada | sí (merge hecho, 1872 tests en verde) |
| `port-modern` (`aurora-wt/port-modern`) | shell (riel de 72 px y barra superior con «Ctrl K»), Inicio escritorio, Reproduciendo escritorio, **Buscar** | **7 archivos**: Biblioteca a medias, sin revisar | sí |
| `worktree-agent-ad10797814ad1d6d4` (`.claude/worktrees/agent-ad10797814ad1d6d4`, Atelier) | cabecera tipo revista, barra «Hilo», navegación móvil, Inicio escritorio, Reproduciendo escritorio | **7 archivos**: Inicio y Reproduciendo móvil a medias, sin revisar | **no**: hacer merge de `refactor/architecture` |
| `theme-hooks-2` (`aurora-wt/theme-hooks-2`) | puntos 1, 2 y 5 de THEME-HOOKS-2: Amigos, Descargas de vídeo y DjPanel con separación por tema; `PlaylistCover`/`PlaylistPhoto` pasan a `shared/widgets` | **5 archivos**: punto 3 (callbacks de `HomePageData`) a medias, sin revisar | sí |

### Lo que falta

1. **`theme-hooks-2`.** Revisar lo que quedó sin commit y terminar:
   - punto 3: `onLibrary`, `onDjPage` y `onProfile` en `HomePageData`;
   - punto 4: historial de atrás y adelante en `ShellScope`;
   - punto 6: conectar `suppressFor` por tema, para ocultar la cápsula en Brasa cuando el
     reproductor está en la barra lateral.

   Después integrar la rama en `refactor/architecture` y hacer merge de esta en las cuatro
   ramas de tema.
2. **Pantallas que faltan por tema** (escritorio y después móvil):
   - Buscar (Modern ya está);
   - Biblioteca y Lista;
   - DJ y Jam;
   - Amigos: las 3 columnas, cuando exista su separación por tema;
   - Cuenta y Ajustes;
   - Ecualizador y Descargas;
   - Artistas;
   - Studio y Spotify;
   - en móvil: Buscar, Amigos, Jam y Más.
3. **Pendientes concretos que dejaron los agentes:**
   - Modern: conectar las flechas de la barra superior cuando exista el historial de
     navegación.
   - Modern y Atelier: mostrar las próximas canciones del «hilo» con `MiniPlayerState.upcoming`.
   - Atelier: quitar de Inicio las secciones sobrantes (recomendaciones y «Encontradas en
     YouTube») cuando el DJ tenga su página enlazada.
   - Brasa: decidir si el banner del DJ envuelto en tema oscuro (en `dj_panel.dart`,
     compartido) se queda así.
   - Slush: revisar el cambio compartido `MiniPlayerHost.isVisible(bandOnPlayer)`.
4. **Al integrar cada rama de tema:**
   - analyze y la batería completa de tests;
   - `test/ui_guard` con `--dart-define=UI_GUARD=full`;
   - comprobar que la lista de excepciones de capas no crece;
   - **capturas reales para el usuario.** Las pidió y no se llegaron a hacer: arrancar la
     app en Linux con cada tema, o escribir una prueba que renderice con las fuentes del
     paquete.
5. **Fase final:**
   - revisión de seguridad, solo lectura: auth con Discord, aislamiento en D1, límites,
     Jam/WebRTC e importación de Spotify;
   - documentación: `MIGRATION_PENDIENTES.md`, `docs/jam.md`, `docs/LINUX.md` y las URLs
     de `get.sh` y `uninstall.sh` (pasar de `rust-migration` a `main`).

## 4. Decisiones del usuario (también en memoria)

- Solo planes gratuitos (Cloudflare Workers, D1 y Durable Objects); subdominio `kazpy.workers.dev`.
- Login: solo Discord. Los mensajes y lo que se comparte siguen dentro de Aurora; no hay
  mensajes directos por Discord.
- Sincronización: un archivo por usuario que reemplaza al anterior, tras mezclar en el cliente.
- Spotify: sin Premium, sin OAuth y sin suplantar su cliente.
- El modo letra no se rediseña.
- Trabajo de diseño: agentes Sonnet en esfuerzo medio.
