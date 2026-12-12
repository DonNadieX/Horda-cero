# Horda Cero: Refugio

Prototipo 2D (PC) de **defensa de refugio** contra hordas de zombis, hecho con Godot 4.7.
De día preparas la defensa con la chatarra que recoges; de noche aguantas la oleada.
Si el generador del refugio cae, se acabó la partida.

## Cómo abrirlo

1. Instala [Godot 4.7](https://godotengine.org/download) (versión estándar, no .NET).
2. Abre `refugio/project.godot` y pulsa **Ejecutar** (F5).

No hay modelos, texturas ni audios externos: personajes, estructuras, suelo, luces y sonidos se generan por código.
Los efectos (explosiones, impactos, lluvia, tormenta, fogatas, cuenta atrás…) son
[pixelfx](https://github.com/patch-gg/pixelfx) exportados como sprite sheets en `assets/fx/`.

## Cómo se juega

| | Teclado y ratón | Mando |
|---|---|---|
| Mover / apuntar | WASD / ratón | stick izquierdo / derecho |
| Disparar | clic izquierdo (mantener) | RT |
| Recargar | R | X |
| Esquivar (invulnerable un instante) | Espacio o Shift | A |
| Modo construcción | B | Y |
| Elegir estructura / arma | 1-4 / 1-3 o rueda | cruceta / LB, RB |
| Colocar / vender | clic izquierdo / clic derecho | RT |
| Reparar (mantener cerca) | E | B |
| Adelantar la noche | Enter | Start |
| Pausa / pantalla completa | Esc / F11 | Back |

**Ciclo de juego**

1. **Día (30 s):** cobras chatarra extra y construyes dentro del radio del refugio.
2. **Cuenta atrás** y **noche:** llegan zombis desde grietas en los bordes del mapa. Cada baja da chatarra.
3. Al sobrevivir la oleada eliges **una de tres mejoras** (daño, cadencia, escopeta, subfusil, blindaje…) y vuelve a amanecer.

**Estructuras:** barricada (15), torreta ametralladora (60), torreta de llamas (90, quema), mina (35).
Vender devuelve entre el 30 % y el 60 % según su vida.

**Zombis:** común, corredor (rápido y frágil), hinchado (explota al morir), bruto (aguanta y destroza estructuras).
Los barriles rojos del mapa explotan en cadena.

**Sensación de juego:** impacto instantáneo con trazadoras, críticos, parada de impacto (hit-stop), temblor de cámara,
iluminación dinámica con linterna, ciclo día/noche, lluvia desde la oleada 3 y tormenta con relámpagos desde la 6,
mejor resultado guardado en `user://refugio.cfg`.

## Estructura

```
scripts/main.gd       director: mapa, fases, hordas, construcción, mejoras, luces, cámara
scripts/player.gd     jugador y armas
scripts/zombie.gd     infectados (IA: núcleo > obstáculo atacable > jugador cercano)
scripts/structure.gd  barricada, torretas, mina y núcleo
scripts/barrel.gd     barril explosivo
scripts/hud.gd        interfaz dibujada con fuentes bitmap
scripts/art.gd        arte procedural (sprites, suelo, luces)
scripts/fx.gd         reproductor de sprite sheets de pixelfx (autoload `Fx`)
scripts/sfx.gd        sonidos sintetizados (autoload `Sfx`)
scripts/game.gd       constantes, armas, entradas (autoload `Game`)
scripts/selftest.gd   prueba de interacción automática
assets/fx/            sprite sheets de pixelfx; assets/font/ fuentes bitmap
tools/                scripts para regenerar assets y ejecutar pruebas
```

## Pruebas y herramientas

```bash
# compila scripts, prueba de interacción y una partida automática de 10 minutos simulados
GODOT=/ruta/a/godot ./tools/test.sh

# regenerar los efectos y las fuentes desde un checkout de pixelfx
PIXELFX=/ruta/a/pixelfx ./tools/build_fx.sh assets/fx
PIXELFX=/ruta/a/pixelfx node tools/build_font.mjs assets/font
```

Argumentos de depuración (tras `--`): `--autotest --frames=N`, `--passive`, `--wave=N`, `--interact`,
`--show=build|upgrade|gameover|title`, `--shots=carpeta --shot-frames=30,600` (capturas con ventana real).

La exportación a Windows y Linux (`export_presets.cfg`, `.github/workflows/refugio-pc.yml`) está preparada pero aún no se ha ejecutado.

## Créditos

Efectos: [pixelfx](https://github.com/patch-gg/pixelfx) (MIT), basado en el método de Hugo Duprez.
