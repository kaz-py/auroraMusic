# Servicios en línea (nube propia y Discord) y modo local

Aurora usa un Worker propio en Cloudflare para la **cuenta**, la sincronización,
los **amigos**, el chat y la **Jam por internet**. El inicio de sesión es
**Discord OAuth 2.0** (Authorization Code + PKCE, cliente público, sin secreto).
Todo lo demás (reproducir, biblioteca, DJ, letras, Jam por red local,
transferencia por QR) funciona sin la nube.

## Interruptor general

`lib/core/feature_flags.dart` → `kCloudEnabled` y `cloudServicesEnabled`. La
aplicación viene con la nube activada; si la compilación no trae credenciales,
`CloudConfig.environmentProblem` explica qué falta y las funciones de cuenta,
amigos y Jam en línea aparecen como no configuradas, sin romper el arranque.
Apagado o sin credenciales:

- no se contacta con el servidor (`connectAccount` sale al principio);
- se ocultan **Amigos** y la sección **Cuenta** de Ajustes; «Servicios en línea»
  explica que está desactivado;
- la Jam automática se crea **en red local** (código QR).

Variables de compilación:

```
--dart-define=AURORA_CLOUD_URL=https://tu-worker.example.workers.dev
--dart-define=AURORA_DISCORD_CLIENT_ID=<Application ID de Discord>
--dart-define=AURORA_DISCORD_LOOPBACK_PORT=53682   # opcional
```

En el Discord Developer Portal: aplicación → OAuth2 → activar **Public Client**
y añadir los redirects `http://127.0.0.1:53682/callback` y
`aurora://auth-callback`. El Worker guarda el secreto
`SESSION_SIGNING_KEY` (`npx wrangler secret put SESSION_SIGNING_KEY`, mínimo 32
bytes). La configuración completa del Worker está en `docs/cloud.md`.

## Inicio de sesión con Discord

Es un cliente OAuth público: no hay contraseña ni secreto de cliente, y Aurora
nunca ve la contraseña de Discord.

1. La app genera `state` y un verificador PKCE (S256) y abre el navegador del
   sistema en `https://discord.com/oauth2/authorize` con `scope=identify`.
2. En Windows/Linux el retorno llega a un servidor loopback de un solo uso en
   `http://127.0.0.1:53682/callback`; en Android, al esquema
   `aurora://auth-callback`. Se valida `state`, el servidor se cierra y el
   navegador muestra «Listo, ya puedes volver a Aurora».
3. La app canjea el código en `https://discord.com/api/oauth2/token` con el
   verificador PKCE y envía el token de Discord una sola vez al Worker
   (`POST /v1/auth/discord`).
4. El Worker lee `GET /oauth2/@me`, comprueba que el token pertenece a su
   aplicación (`application.id`), que incluye `identify` y que no ha caducado,
   crea o actualiza el perfil (`discord:<id>`, nombre visible y avatar) y
   devuelve **su propia sesión**:
   un JWT de acceso de 1 hora y un refresh token opaco que rota en cada uso.
5. El token de Discord se descarta en ambos lados. Aurora guarda solo sus
   tokens en `flutter_secure_storage` (Keystore/Keychain/DPAPI), nunca en
   preferencias ni en logs. «Cerrar sesión» revoca el refresh token.

En Ajustes → Cuenta el botón «Iniciar sesión con Discord» abre el navegador; una
vez dentro se muestran el avatar y el nombre de Discord, el estado de
sincronización y «Cerrar sesión». No hay campos de correo ni contraseña.

## Detección del servidor

`OnlineStatus` (`lib/core/online_status.dart`) hace una petición a `/health`
(4 s de tope) y recuerda el resultado: 5 min si responde, 2 min si no. Si el
servidor está pausado o sin cuota:

- el arranque **no espera** a la red;
- la Jam automática usa la red local y las de «en línea» explican el motivo;
- se vuelve a probar sola y, al volver el servidor, se reconectan la cuenta y la
  sincronización.

Ajustes → Cuenta y servicios → **Servicios en línea** deja elegir «solo local».

## Sincronización, amigos, chat y presencia

- `CloudSnapshotRemote` implementa `SnapshotRemote` sobre `/v1/sync/snapshot`:
  baja un archivo gzip con `If-None-Match` (304 si no cambió), lo fusiona en
  local con «gana la escritura más reciente» (updatedAt y, en empate,
  deviceId) y lo sube con `If-Match`; ante 412 vuelve a bajar y reintenta. El
  archivo incluye favoritos, listas, historial (las 500 más recientes), gusto,
  vetos del DJ (`vetoes`) y ajustes (`settings`). Las lápidas duran 90 días.
- Se sincroniza al restaurar la sesión, al pausar/cerrar la app (mejor esfuerzo,
  con tiempo límite corto) y con «Sincronizar ahora». Sin temporizadores ni
  sincronización en segundo plano.
- Presupuesto diario por dispositivo (10 subidas y 20 bajadas, guardado en
  preferencias): al agotarse se detiene y muestra «Sincronización en pausa hasta
  mañana» con el botón desactivado; el contador se reinicia a las 00:00 UTC.
- Amigos y chat usan las rutas del Worker. El chat de la Jam viaja por su propio
  DataChannel de WebRTC y se mantiene solo en memoria.
- La presencia se escribe como mucho cada 2 minutos y solo con la app en primer
  plano; al pasar a segundo plano se marca `offline`.

## Jam por internet (WebRTC)

La sala la crea el Worker; el Durable Object solo retransmite señalización
WebRTC. La topología es en estrella alrededor del anfitrión y el audio/estado va
de par a par: el servidor no ve audio, claves ni la cola. Se usan dos
DataChannels fiables y ordenados: `jam` (protocolo de siempre, con la misma
validación en el anfitrión) y `chat` (solo memoria). Solo se configura
`stun:stun.l.google.com:19302`; no hay TURN. Si ICE falla se muestra el error
real («Sin conexión directa (ICE): …») y se ofrece la Jam por red local con QR,
que sigue funcionando igual.

Al conectar, el invitado envía `connected` y cierra el WebSocket de
señalización; el anfitrión lo mantiene para recibir a nuevos invitados. Los
mensajes del protocolo y los sobres tienen el mismo límite y validación que en
la LAN.

## Transferir la biblioteca por QR (misma red)

Ajustes → Cuenta y servicios → **Transferir por QR**. Sin internet, sin cuenta y
sin servidor:

1. En el dispositivo origen: **Enviar**. Se abre un servidor de solo lectura en
   tu IP privada (puerto aleatorio) y se muestra un QR que caduca a los
   5 minutos.
2. En el destino: **Recibir**, escanear el QR (Android) o pegar el código
   (`aurora-sync:…`).
3. Viajan favoritos, listas, historial y gusto del DJ. El destino recuerda hasta
   dónde recibió de cada origen y **la siguiente vez solo baja lo que cambió**;
   lo más reciente gana, con lápidas para lo borrado.

Seguridad: el código solo apunta a direcciones privadas (10.x, 172.16–31.x,
192.168.x), lleva una clave aleatoria de 256 bits que se compara en tiempo
constante, el servidor caduca solo, limita las peticiones y es de solo lectura.
Va por HTTP en la red local (el QR es el secreto): no lo uses en una Wi-Fi
pública. Lo anterior a cualquier sincronización (marca 0) se reenvía en cada
transferencia; es poco y no se duplica.

Pruebas: `test/cloud_auth_test.dart`, `test/cloud_snapshot_remote_test.dart`,
`test/snapshot_merge_test.dart`, `test/snapshot_sync_service_test.dart`,
`test/webrtc_jam_channel_test.dart`, `test/account_settings_discord_test.dart`,
`test/cloud_disabled_test.dart`, `test/online_status_test.dart`,
`test/lan_sync_test.dart`, `test/lan_sync_panel_test.dart`,
`test/account_test.dart` y `cd cloud && npm test`.
