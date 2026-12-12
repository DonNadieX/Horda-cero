# Prototipo 02 · Mudanza Caótica (friendslop gris)

Cooperativo en red de 1 a 4 jugadores. Todo son cubos. Cargad los muebles de la casa hasta el camión
(rampa, barra giratoria, puente estrecho) antes de que acabe el tiempo. Los muebles pesados necesitan
a varios jugadores para levantarse.

Controles: WASD mover · ESPACIO saltar · mantener E o clic = agarrar · F = empujón · R (anfitrión) = repetir.

Jugar: abrir con Godot 4.7, F5. Uno pulsa CREAR PARTIDA (también sirve para jugar solo), los demás UNIRSE con su IP.
Puerto UDP 7777 (en internet hay que abrirlo en el router, o usar una VPN tipo Radmin/ZeroTier/Tailscale).

Pruebas sin ventana: anfitrión `godot --headless -- --host --bot --quit=30`, cliente `godot --headless -- --join=127.0.0.1 --bot --quit=26`.
