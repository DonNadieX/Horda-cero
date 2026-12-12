# Prototipo 02 · Mudanza Caótica (friendslop gris)

Cooperativo en red de 1 a 4 jugadores. Todo son cubos. Cargad los muebles de la casa hasta el camión
(rampa, barra giratoria, puente estrecho) antes de que acabe el tiempo. Los muebles pesados necesitan
a varios jugadores para levantarse.

Controles (cada jugador local elige su dispositivo al unirse):
- Teclado 1: WASD · ESPACIO saltar · E o clic agarrar · F empujón
- Teclado 2: flechas · `,` saltar · `.` agarrar · `/` empujón
- Mando: stick o cruceta · A saltar · X / RB / gatillo derecho agarrar · B / LB empujón
- R (anfitrión) repite la partida.

Multijugador local (misma pantalla, una sola cámara que encuadra a todos): tras CREAR PARTIDA, cada jugador solo tiene que usar
su dispositivo (tecla WASD o flechas, o cualquier botón / el stick de un mando). El primer dispositivo que se use es J1, el
siguiente distinto es J2, y así hasta 4, sea teclado o mando. Salir para cambiar de dispositivo: F1 / F2 / botón Atrás.
Si un mando se desconecta, su jugador se queda quieto y avisa; al reconectarlo (o usando otro mando) lo recupera.
Los amigos online se unen además a la misma partida. Un cliente remoto controla un solo jugador (teclado y mandos mezclados).

Jugar: abrir con Godot 4.7, F5. Uno pulsa CREAR PARTIDA (también sirve para jugar solo), los demás UNIRSE con su IP.
Puerto UDP 7777 (en internet hay que abrirlo en el router, o usar una VPN tipo Radmin/ZeroTier/Tailscale).

Pruebas sin ventana: anfitrión `godot --headless -- --host --bot --quit=30`, cliente `godot --headless -- --join=127.0.0.1 --bot --quit=26`.

Prueba de asignación de dispositivos: `godot --headless -- --host --devtest`. Varios bots locales: `--host --bots=3`.

## Reglas (versión de puntos)
- Sin cuenta atrás. Cada mueble da puntos (etiqueta sobre él): sofá 40, nevera 50, piano 90, colchón 20, tele 14, silla 8, cajas 6. Los pequeños suman solo ~23% del total, así que no basta con llevar cajas.
- Los puntos se dan al entrar el mueble en la zona verde del camión, a quien lo estaba sujetando (si varios, se reparten). Si entra lanzado o empujado, al jugador más cercano.
- La partida termina cuando están los 8 muebles dentro a la vez; gana quien tenga más puntos. R (anfitrión) repite.
- Un jugador solo puede llevar cualquier mueble: sofá ~3 m/s, nevera ~1,7, piano ~1 m/s (arrastrándolo, con esfuerzo). Entre dos se levantan y van más rápido.
- Física: golpes fuertes (empujón, barra, mueble lanzado) tumban al cubo ~1 s; empujón con mueble en las manos = lanzarlo; trampolines rosas; rebotes.
- Pruebas: `--dragtest [--dragn=2]` (cuánto mueve cada mueble), `--scoretest` (reparto de puntos), `--devtest` (dispositivos).
