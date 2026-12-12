# Recolectores de Basura (prototipo gris)

Friendslop cooperativo/competitivo para 1-4 jugadores (mismo PC y/o en línea). Todo son cubos y rectángulos, sin arte ni sonido.

## Cómo se juega
- Un camión de la basura recorre la calle sin esperar a nadie (a veces se detiene en un semáforo, a veces se emociona y acelera).
- Corred, **agarrad** la basura (bolsas, cajas, neumáticos, teles, colchones, lavadoras, sofás, neveras) y **lanzadla** a la caja del camión. Cuanto más pesada, más puntos.
- **Lanzar:** con la basura agarrada, mantén el botón de lanzar para cargar la fuerza (se dibuja la trayectoria con puntos de tu color) y suéltalo para lanzar. Mientras cargas te mueves más despacio y puedes apuntar con la dirección.
- Gana quien tenga más puntos cuando el camión llega al final de la ruta (barra de progreso arriba). El anfitrión repite con **R**.
- La basura pesada se puede arrastrar entre varios; si la meten entre varios, los puntos se reparten.

## El escenario (impredecible, sin daño)
- **Coches** (cubos): solo circulan por el carril contrario, a velocidades que cambian, frenan de golpe y tocan el claxon. Si te alcanzan, te lanzan por los aires (sin hacerte daño).
- **Peatones** (rectángulos verticales): pasean por las aceras, se paran y cruzan la calle sin mirar. Los empujones y los coches los tumban un rato. A veces tiran basura al suelo.
- Si te caes del mapa o te quedas muy atrás, vuelves detrás del camión.

## Controles
- **Teclado 1:** WASD · ESPACIO saltar · E o clic agarrar · F lanzar/empujar
- **Teclado 2:** flechas · `,` saltar · `.` agarrar · `/` lanzar/empujar
- **Mando:** stick o cruceta · A saltar · X o RB o RT agarrar · B o LB lanzar/empujar
- El primer dispositivo que uses es J1; el siguiente distinto que detecte el juego es J2, y así hasta 4. Salir: F1 / F2 / botón Atrás.

## Cómo abrirlo
Godot 4.7: abre `project.godot` y pulsa F5. "Crear partida" para jugar en este PC (y recibir amigos online por el puerto UDP 7777); "Unirse" con la IP del anfitrión.

## Pruebas (sin ventana)
```
godot --headless -- --host --devtest              # asignación de teclados/mandos
godot --headless -- --host --throwtest            # el lanzamiento real coincide con la trayectoria dibujada
godot --headless -- --host --bots=3 --quit=60     # partida con 3 bots (+ un cliente con --join=127.0.0.1 --bot)
```

## Pendiente de validar con personas
Si el bucle engancha, el equilibrio de puntos y de velocidad del camión, la sensación del lanzamiento y el mando físico (solo probado con eventos simulados).
