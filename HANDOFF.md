# Handoff: rediseño de los cuatro temas y estado del proyecto (11/12/2026, al cierre del día)

Rama base: `refactor/architecture`, solo local. **No hagas push**: el usuario quiere probar
antes de subir nada a GitHub. Lee primero `CLAUDE.md` (800 líneas como máximo, código en
inglés, capas).

El usuario pide **un tema a la vez mediante un subagente**. El principal orquesta, revisa las
capturas y verifica las pruebas. Tema en curso: **Modern** (casi cerrado).

## 1. Cómo continuar (en este orden)

1. **Esperar el resultado de la prueba del usuario** con su copia de Modern (ver sección 4):
   reproducción tras el arreglo del 400, Jam por internet entre dos equipos, Amigos y la Jam
   rediseñada. Nada de eso está probado con cuentas reales de Discord.
2. **Cerrar Modern** en `aurora-wt/port-modern`, que está limpia:
   - **Amigos** (escritorio y móvil): tableros `ModernAmigos` y `ModernMovilAmigos`. El Worker
     ya devuelve solicitudes y búsqueda, así que hay datos reales.
   - Comparar contra su tablero **Inicio, Reproduciendo y Buscar** (portados antes de los
     cambios de la estructura común).
   - **Móvil**: Inicio, Buscar, Más, Reproduciendo y Amigos (el móvil de la Jam ya está).
   - Revisar las pantallas de la Jam que no tienen tablero (ver sección 5): las hizo el agente
     por su cuenta.
   - Menor: en Importar de Spotify, «Revisar dudosas (2)» aparece con la fila Dudosas en 0.
3. **Integrar `port-modern` en `refactor/architecture`** antes de seguir con otro tema.
   `port-modern` ya contiene todo `refactor/architecture`, así que basta un avance rápido.
   Trae cambios compartidos (sección 3).
4. **Hacer merge de `refactor/architecture`** en `port-brasa` (15 commits detrás),
   `port-slush` (15) y la copia de Atelier (23), y seguir con los temas que faltan (sección 2),
   de uno en uno.
5. Decisiones abiertas y pendientes del proyecto: secciones 5 y 7.

## 2. Estado de las ramas y temas que faltan

| Copia de trabajo | Rama y HEAD | Estado |
|---|---|---|
| repo principal | `refactor/architecture` (`65bf7be` + este handoff) | Cloud, Jam y arreglos del 11/12. `run_build_tool.sh` aparece modificado (solo el bit de ejecución, de antes): no commitearlo |
| `aurora-wt/port-modern` | `port-modern` (`c76a67e`) | 30 commits por delante, 0 detrás. Limpia. Es lo que usa el usuario |
| `aurora-wt/port-brasa` | `446caff` | Sin cambios desde el handoff anterior; 15 detrás |
| `aurora-wt/port-slush` | `b5155bf` | Sin cambios; 15 detrás |
| `.claude/worktrees/agent-ad10797814ad1d6d4` (Atelier) | `b9ec6f5` | **7 archivos sin commit** (Inicio y Reproduciendo móvil a medias): `home_atelier.dart`, `atelier_dotted_seek.dart`, `player_atelier.dart`, `test/home_carousels_test.dart`, `test/player_widgets_test.dart` y los nuevos `home_atelier_mobile.dart`, `player_atelier_mobile.dart`. 23 detrás |
| `port-modern-haiku`, `theme-hooks-2`, `fix-jam-errors` | | Ya integradas en `port-modern`: se pueden borrar (`git worktree remove`) |

Pruebas: `refactor/architecture` `+1891 ~10` y `port-modern` `+1983 ~10` (repetida por el
principal en `01dc1fb`; después solo se repitieron 18 pruebas de Jam y el análisis).

### Pantallas de cada tema (todas tienen tablero; la de Letras no se rediseña)

Escritorio: Inicio, Reproduciendo (y panel oculto), Buscar, Biblioteca, Lista, Artistas, DJ,
Jam, Amigos, Descargas, Ecualizador, Studio, Importar de Spotify, Ajustes, Cuenta.
Móvil: Inicio, Buscar, Reproduciendo, Más, Amigos, Jam. Cada tema tiene además su versión
oscura o clara.

| Tema | Hecho | Falta |
|---|---|---|
| **Modern** | Shell, Inicio (con Recomendaciones y Últimos lanzamientos), Reproduciendo, Buscar, Biblioteca, Lista, Artistas, DJ, Jam (todas sus hojas y su móvil), Descargas, Ecualizador, Studio, Spotify, Ajustes, Cuenta | Amigos; comparar Inicio, Reproduciendo y Buscar; móvil de Inicio, Buscar, Más, Reproduciendo y Amigos |
| **Brasa** | Shell, Inicio (escritorio y móvil), Reproduciendo (escritorio y móvil), chat de Amigos, modo claro | Biblioteca, Lista, Buscar, Artistas, DJ, Jam, Amigos (lista), Descargas, Ecualizador, Studio, Spotify, Ajustes, Cuenta; móvil de Buscar, Más, Amigos y Jam |
| **Slush** | Shell (dock inferior), Inicio (escritorio y móvil), Reproduciendo (escritorio y móvil) | Todo lo demás, igual que Brasa |
| **Atelier** | Cabecera de revista, barra El hilo, Reproduciendo y Inicio de escritorio; Inicio y Reproduciendo móvil sin commit | Resto de pantallas, igual que Brasa |

### Hecho en `port-modern`

| Commit | Contenido |
|---|---|
| `b60b878` a `74462ca` | Shell, Inicio, Reproduciendo, Buscar |
| `48f320f`, `f9ec803`, `f954881` | Biblioteca y Lista, «Novedades de tus artistas», álbumes, origen y descripción de listas |
| `aedf551` | DJ y Jam (página principal) |
| `5d4b764`, `044cacd` | Estructura común (barra lateral, barra superior con atrás/adelante, cápsula, fondo, panel derecho) y accesos recuperados en el menú del avatar |
| `ab5b41c`, `4ab1201`, `05104fa` | Ajustes y Cuenta |
| `ed8cfd3` | Ecualizador y Descargas |
| `f22c5e1` | Cola y Modo Vinilo en la barra lateral |
| `53947a0`, `8b7accf` | Artistas y Studio |
| `00cca6c` | Importar de Spotify |
| `2a9de75` | Inicio: Recomendaciones y Últimos lanzamientos (`home_recommendations.dart`; `FollowService` gana `loaded`, `loadFailed`, `checkFailed` y `retry()`) |
| `01dc1fb` | Resto de la sección Jam: móvil compacto, página inicial, invitar, añadir canción, panel de sesión, ajustes del anfitrión |

## 3. Cambios compartidos que solo están en `port-modern`

- **Base de datos:** `playlists` gana `description` y `origin` como columnas opcionales,
  añadidas al abrir. **El esquema se queda en versión 4** a propósito: subirlo impediría que la
  versión anterior abriera la biblioteca. No volver a subirlo sin avisar.
- **Puente Rust cambiado:** hay que recompilar Rust al hacer merge. Esa copia tiene su propio
  `rust/target` (no es enlace).
- `lib/shared/**` (temas Modern, `mini_player_model`), `shell_frame.dart`, `shell_chrome.dart`,
  `aurora_shell.dart`, `jam_service_queue` (voto negativo; un anfitrión antiguo rechaza `-1`),
  `VideoDownloadsController`, `ModernSwitch`, una entrada obsoleta menos en la lista de capas.
- **Jam:** `jam_theme.dart` tiene los ganchos opcionales `buildInviteSheet`, `buildAddSheet` y
  `buildSessionPanel` (nulos por defecto, así Brasa, Slush y Atelier no cambian);
  `jam_person_menu.dart` sale de `jam_people_section.dart`; `jamConfirm`, `jamGuestsControl` y
  `jamSetGuestsControl` pasan a ser públicos. Slush también lleva `ModernMarker`, por eso los
  `isModern` compartidos de `jam_flows` y `jamNotice` se quedaron.
- Los `Gtk-WARNING` al arrancar vienen del `gtk.css` del sistema.

## 4. Compilar y probar

La copia que usa el usuario está en `~/Descargas/Aurora-Modern/` (ejecutable `aurora_music`,
con `lib/` y `data/` al lado). Hoy corresponde a `c76a67e` (con la Jam de Modern rediseñada y
los arreglos del Worker). Está en marcha mientras el usuario prueba: comprobar con
`ps -eo pid,args | grep "[a]urora_music"` y, si corre, dejarle la orden `cp` para que la copie
él (así se hizo todo el día).

```
cd /home/kaz/repos/aurora-wt/port-modern
export PATH="$HOME/.cargo/bin:$HOME/development/flutter/bin:$PATH"
chmod +x rust_builder/cargokit/run_build_tool.sh   # restaurarlo después con chmod -x
flutter build linux --release --dart-define-from-file=$HOME/.config/aurora/dart-defines.json
cp -a build/linux/x64/release/bundle/. ~/Descargas/Aurora-Modern/   # con la app cerrada
```

- Compilar solo desde un árbol limpio.
- La app comparte los datos reales del usuario (`~/.local/share/com.aurora.aurora_music`).
  Copia previa de la base: `backup-before-port-modern-2026-12-11/` en esa carpeta. No abrir la
  app real para pruebas: usar pruebas de widgets o `XDG_DATA_HOME` temporal.
- Comprobación de la reproducción sin abrir la app: `dart run tool/probe_innertube_clients.dart <id>`
  y `dart run tool/verify_stream_chain.dart`.
- **Probar WebRTC en Linux:** `createOffer` se cuelga solo dentro de `flutter test
  integration_test/` (el bucle de GLib no entrega el resultado). En una app normal funciona.
  Para verificar la Jam por internet: un `main()` temporal con dos `JamService`, compilado con
  `flutter build linux --debug -t <archivo>`, contra `wrangler dev` local. Borrar el archivo
  después.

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

- ¿Quiere el chat de la Jam y de invitados? Está en el tablero y la función no existe; no se
  construyó.
- ¿Recuperar la búsqueda dentro de Ajustes? El tablero no la muestra.
- Quitado en Modern porque el tablero no lo muestra: tarjeta de deslizar del DJ, contador de
  sesión, «Iniciar/Detener DJ» en la página DJ (sigue en Inicio), modos para invitados de la
  Jam, importar/escanear en Descargas (sigue en Biblioteca), cerrar y nota de Jam en
  Ecualizador, el titular «Una cola compartida / Escuchen juntos» de la Jam inactiva y el botón
  ⋮ de la cola en móvil (las acciones siguen en pulsación larga).
- **Jam de Modern:** los tableros solo muestran la sesión activa. La página inicial, la hoja de
  invitar, la de añadir canción, el panel de sesión y los ajustes del anfitrión son
  interpretación del agente en el mismo estilo: pedir al usuario que las revise.
- Datos que el tablero de la Jam muestra y la app no tiene (no se inventaron): dispositivo y
  latencia de cada persona, «Reconectando», motivo ICE, «Pasar a LAN» y «con audio directo».
- El diálogo del escáner QR no se rediseñó (solo funciona en Android).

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

## 7. Resto del proyecto

- Ya integrado: arquitectura por capas con tres guardas en `test/architecture/`, DJ v2
  (`aurora_ai_dj`), Studio (`aurora_mixer`), importación de Spotify y nube en Cloudflare
  (`https://aurora-cloud.kazpy.workers.dev`, D1 `aurora` con migraciones 0001–0004, login solo
  con Discord, sincronización por instantánea, Jam por WebRTC). Backend: `cd cloud && npm test`
  (80 pruebas).
- Configuración fuera de git: `~/.config/aurora/dart-defines.json` y `cloud/wrangler.local.toml`.
- Desplegar (el usuario inicia sesión con `! cd cloud && npx wrangler login`, que abre el
  navegador): `npx wrangler deploy -c wrangler.local.toml`; si hay migraciones nuevas,
  `npx wrangler d1 migrations apply aurora --remote -c wrangler.local.toml` **después** de
  desplegar; `npx wrangler logout`. Último despliegue: 11/12/2026, versión `141082cc`.
- Discord Developer Portal (app 1563615846197235863): redirecciones
  `http://127.0.0.1:53682/callback` y `aurora://auth-callback`, Public Client activado
  (verificar que el usuario lo configuró).
- Decisiones: solo planes gratuitos; login solo Discord, mensajes dentro de Aurora; un archivo
  de sincronización por usuario; Spotify sin Premium, sin OAuth y sin suplantar su cliente;
  **sin estado de amigos ni «escuchando»** (quitado el 11/12; la tabla `presence` se borró con
  la migración 0004; la presencia de Discord propia se queda).

### Hecho el 11/12 en el Worker, la Jam y la reproducción

- Jam por internet: ahora funciona de punta a punta en una app real (antes fallaba por seis
  causas: POST sin cuerpo, `https` en el WebSocket, ids `discord:`, anfitrión cortado a los
  10 min, **el invitado no guardaba los canales de datos y nunca podía enviar**, orden de los
  candidatos ICE). Las salas **no tienen límite de duración**: el Worker las renueva cada
  30 min mientras el anfitrión está conectado; sin anfitrión duran 2 h más. Bloquear a un
  invitado se aplica en el servidor (403 al volver); expulsar no.
- Amigos: ruta `GET /friends/requests`, búsqueda con `id` y en minúsculas, contadores diarios
  que cuentan una fila ausente como cero, y quien rechazó una solicitud puede volver a
  pedirla (a quien fue rechazado le sigue dando 409).
- Reproducción: `StreamOrchestrator` reintenta hasta 3 veces la descarga de `visitorData` y
  repite una vez si `player` responde 400 («Precondition check failed»). Si el usuario sigue
  viendo el 400, pedirle el texto exacto: no se llegó a ver el error de su app.
- Sincronización: tras un 412 se descarga la instantánea completa (antes se podían borrar los
  cambios de otro dispositivo). ZIP de Spotify: la descompresión se corta al pasar el límite.
  Transferencia LAN: ya no pierde filas con la misma marca de tiempo ni entra en bucle con
  filas de marca 0. Carátulas de amigos: solo `https` de servidores públicos.

### Pendientes del proyecto (no son de diseño)

- **Auditoría del 11/12** (agente DeepSeek, solo lectura; informe en
  `~/.claude/projects/-home-kaz-repos-auroraMusic/memory/aurora-audit-report-2026-12-11.txt`).
  Sin arreglar y por decidir:
  - Un miembro de la Jam puede mandar un `offer` antes que el anfitrión y hacerse pasar por él
    ante un invitado nuevo. Arreglarlo en el Worker (solo el anfitrión envía ofertas) rompe el
    traspaso de anfitrión, que hoy decide cada cliente sin el servidor (`claimHost` se asigna
    solo) y que en la nube probablemente ya no funciona. Hay que decidir antes cómo se cambia de
    anfitrión.
  - Silenciar, co-anfitrión y cambiar el acceso no se guardan en la Jam por internet
    (`CloudJamTransport` los deja vacíos); `members` devuelve siempre invitado sin silenciar.
  - Los mensajes sin leer se calculan en memoria (`_seen`): tras reiniciar vuelven a contar.
  - Amigos: `onShare` nunca se llama, así que no hay avisos de canciones o listas recibidas.
  - Pendiente de aprobar por el usuario: quitar el sondeo de Amigos cada 60 s (hoy 2 peticiones
    por ciclo, 120 por hora) y comprobar solicitudes al abrir la página y cada 10 min; cargar
    las conversaciones solo al abrirlas. Cada refresco hace hasta 20 peticiones y el límite
    del Worker es 60 por minuto.
  - Los demás hallazgos del informe no se verificaron.
- **Sin probar de verdad:** login con Discord y Jam entre dos dispositivos reales. Sin servidor
  TURN, algunas redes no podrán conectar por internet (queda la Jam local).
- **Jam local en este equipo:** `ufw` está activo y bloquea la entrada. El puerto es fijo
  (47891): `sudo ufw allow from 192.168.100.0/24 to any port 47891 proto tcp`.
- **Fase final:** merge de las ramas con `test/ui_guard` en `--dart-define=UI_GUARD=full`;
  revisión de seguridad de solo lectura (auth, aislamiento en D1, límites, Jam/WebRTC,
  importación); documentación (`MIGRATION_PENDIENTES.md`, `docs/jam.md`, `docs/LINUX.md`, URLs
  de `get.sh` y `uninstall.sh` de `rust-migration` a `main`).
