# Spotify en Aurora

YouTube Music es el servicio inicial. En **Ajustes · Reproducción**, activa **Usar Spotify por defecto**. El navegador abre el consentimiento de Spotify. Vuelve a Aurora al terminar. La selección se conserva al reiniciar.

- **Buscar**: canciones, artistas, álbumes y playlists. El icono del campo cambia el tipo de búsqueda. La vista de artista muestra resultados de búsqueda, no una clasificación de popularidad.
- **Playlists**: abre tus listas, crea una privada, añade canciones o quítalas desde el menú de cada canción. Spotify decide qué listas puedes consultar y editar. Quitar una canción de una lista elimina todas sus apariciones.
- **Me gusta**: el corazón guarda o quita canciones de tu biblioteca de Spotify.
- **Reproductor**: elige un dispositivo Spotify Connect, reproduce, pausa, salta o cambia de posición. Si no aparece ningún dispositivo, abre Spotify en el teléfono o el ordenador e inicia la reproducción. La Web API controla ese dispositivo: no proporciona audio para reproducir o descargar directamente en Aurora.

Para volver a YouTube Music, desactiva el interruptor en **Ajustes**. **Desconectar Spotify** también elimina la sesión guardada en este dispositivo. Para retirar el permiso de la aplicación, usa [las aplicaciones de tu cuenta de Spotify](https://www.spotify.com/account/apps/).

## FMTracker

En **Ajustes · FMTracker** puedes conectar tu cuenta y activar el envío. Se respeta la misma preferencia que en YouTube Music. Solo con el envío activo, Aurora publica lo que suena y registra las escuchas confirmadas por Spotify Connect. Excluye las sesiones que Spotify marca como privadas y los episodios de pódcast. No importa el historial anterior ni envía tus credenciales de Spotify. Si el sistema suspende Aurora, puede faltar parte del tiempo de escucha.

Con FMTracker conectado, los nuevos Me gusta de Spotify y favoritos de YouTube Music marcados desde Aurora se envían automáticamente a FMTracker. No se copian eliminaciones ni se activa el envío del historial. La canción debe existir en el catálogo de FMTracker. Si falta la sesión, puedes conectarte desde el aviso. También puedes usar **Guardar en FMTracker** desde el menú de una canción o Spotify Connect, o elegir **Enviar a FMTracker** en el menú de una playlist de Aurora para copiarla a una lista existente.

Para editar playlists, FMTracker exige iniciar sesión. Aurora envía la contraseña solo a FMTracker, no la guarda y solicita cerrar la sesión temporal al terminar o cancelar. El token de reproductor y OAuth sirven para Me gusta, pero no permiten editar playlists.

## Configuración

1. Crea una aplicación con Web API en el [panel de Spotify for Developers](https://developer.spotify.com/dashboard). Registra exactamente esta URI de redirección: `http://127.0.0.1:53683/callback`. No sustituyas la IP por `localhost`.
2. Autoriza la cuenta de prueba en el panel si tu nivel de acceso lo exige. La reproducción requiere Spotify Premium.
3. Introduce el **Client ID** público cuando Aurora lo solicite. Para compilar con un identificador predeterminado, añade `--dart-define=SPOTIFY_CLIENT_ID=…` a `flutter run` o `flutter build`. No introduzcas un **Client Secret**, una clave de Soloist ni un token de usuario. Aurora usa OAuth con PKCE y guarda el token de renovación en el almacén seguro del sistema.

Una cuenta Premium no da acceso automático a cualquier aplicación. El [nivel Personal](https://developer.spotify.com/personal/documentation/web-api/concepts/access-tiers) limita los usuarios autorizados. Antes de distribuir, revisa la [política de Spotify](https://developer.spotify.com/policy), incluidas las restricciones sobre otros servicios de streaming y la sustitución de la experiencia de Spotify. Un interruptor no concede autorización de distribución.

La importación de archivos de playlists y la lectura de enlaces públicos en el modo YouTube Music son independientes de Connect. La adaptación de modelos y caché conserva la licencia y atribución de `third_party/nuclear_spotify/NOTICE` y `LICENSE`.
