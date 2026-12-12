#!/usr/bin/env bash
# Regenera los sprite sheets de pixelfx usados por el juego.
# Uso: PIXELFX=/ruta/a/pixelfx ./tools/build_fx.sh <carpeta_salida>
set -euo pipefail
PIXELFX=${PIXELFX:?define PIXELFX con la ruta del checkout de patch-gg/pixelfx}
DEST=${1:?carpeta de salida (assets/fx)}
mkdir -p "$DEST"; TMP=$(mktemp -d)
BLOOD='["#14040a","#3a0a14","#6a101c","#a01824","#d42a30","#ff5a50","#ff9a8a"]'
POISON='["#0d1a0c","#173a14","#265e18","#3f8a1e","#6cb82a","#a8e04a","#e0ff8a"]'
r() { # nombre id fps [opts-json]
  local name=$1 id=$2 fps=$3 opts=${4:-}
  local args=(--sheet --no-actor --fps "$fps" --out "$TMP")
  [ -n "$opts" ] && args+=(--opts "$opts")
  (cd "$PIXELFX" && node tools/render.mjs "$id" "${args[@]}" >/dev/null)
  local base=${id##*/}
  cp "$TMP/$id/$base.png" "$DEST/$name.png"; cp "$TMP/$id/$base.json" "$DEST/$name.json"
}
r hit_spark      impacts/hit-spark           24
r hit_blood      impacts/hit-spark           24 "{\"palette\":$BLOOD}"
r crit           impacts/crit-hit            24
r explosion      explosions/small-explosion  20 '{"size":0.55}'
r barrel         explosions/barrel-explosion 20
r poof           spawn/poof                  24
r coin_drop      spawn/coin-drop             20
r medkit         pickups/heart-pickup        20
r collect        pickups/collect-burst       24
r campfire       fire/campfire               20
r muzzle_pistol  projectiles/muzzle-pistol   30
r muzzle_shotgun projectiles/muzzle-shotgun  30
r muzzle_smg     projectiles/muzzle-smg      30
r flame          fire/fire-breath            24
r spawn_rift     spawn/spawn-portal          20 "{\"palette\":$POISON}"
r rain           weather/rain                12
r storm          weather/storm               12
r fireflies      weather/fireflies           12
r countdown      ui/countdown                24 '{"word":"YA!"}'
r wave_clear     ui/quest-complete           20 '{"text":"OLEADA SUPERADA"}'
r level_up       ui/level-up                 20 '{"text":"MEJORA!"}'
rm -rf "$TMP"
