#!/usr/bin/env bash
# valida-mapa.sh — detector de deriva entre lo que la skill AFIRMA y lo que hay en disco.
#
# Los seis índices de recuperación se calculan en vivo y no necesitan mantenimiento.
# Lo que sí caduca en silencio es la CAPA CURADA: las rutas que la skill cita, las
# cifras con las que justifica su propio diseño, y el índice de playbooks. Este script
# es el oráculo de esa capa: si una cifra aquí no coincide con la escrita, se corrige
# la escrita, no el script.
#
# Uso:  bash .claude/skills/pkm-copilot/references/valida-mapa.sh
#       bash .claude/skills/pkm-copilot/references/valida-mapa.sh -q   # solo fallos
# Salida: 0 si no hay deriva, 1 si la hay.

set -u
cd "$(dirname "$0")/../../../.." || { echo "No encuentro la raíz del vault"; exit 2; }

SKILL=".claude/skills/pkm-copilot"
REFS="$SKILL/references"
GUIA="02 - Recursos/Copiloto de auditoría - guía de uso.md"
QUIET=0; [ "${1:-}" = "-q" ] && QUIET=1

OK=0; KO=0
ok()  { OK=$((OK+1)); [ "$QUIET" -eq 1 ] || echo "  ✅ $1"; }
ko()  { KO=$((KO+1)); echo "  ❌ $1"; }
nota(){ [ "$QUIET" -eq 1 ] || echo "  ·  $1"; }
cab() { [ "$QUIET" -eq 1 ] || printf '%s\n' "$@"; }

# 1586 -> 1.586
fmt() { printf '%s' "$1" | sed -e ':a' -e 's/\B[0-9]\{3\}\>/.&/;ta'; }

# ───────────────────────────────────────────────────────────────────
cab "══ A · Rutas que la skill cita ═══════════════════════════════"
cab "   Una ruta rota aquí no es cosmética: la skill la ofrece al pentester para abrirla."

for F in "$SKILL/SKILL.md" "$REFS"/*.md "$GUIA"; do
  [ -f "$F" ] || continue
  ROTAS=0; SALTADAS=0; VISTAS=0
  while IFS= read -r p; do
    case "$p" in
      *'...'*|*'<'*|*'*'*|*'('*') - '*) SALTADAS=$((SALTADAS+1)); continue ;;
    esac
    VISTAS=$((VISTAS+1))
    if [ -f "$p" ] || [ -f "Red Team/$p" ] || [ -f "$SKILL/$p" ] || [ -f "$REFS/${p##*/}" ]; then
      :
    elif [ -n "$(find . -name "${p##*/}" -print -quit 2>/dev/null)" ]; then
      # Existe un fichero con ese nombre, pero no en la ruta escrita: la skill lo cita
      # abreviado, que es justo lo que su propia política prohíbe («se cita con la ruta
      # completa tal y como está en disco; nunca abreviada — eso no se puede abrir»).
      ko "${F##*/} → ruta ABREVIADA, no se puede abrir tal cual: $p"; ROTAS=$((ROTAS+1))
    else
      ko "${F##*/} → ruta inexistente: $p"; ROTAS=$((ROTAS+1))
    fi
  done < <(grep -o '`[^`]*\.md`' "$F" 2>/dev/null | tr -d '`' | sort -u)
  [ "$ROTAS" -eq 0 ] && ok "${F##*/}: $VISTAS rutas comprobadas, 0 rotas$([ "$SALTADAS" -gt 0 ] && printf ' (%s abreviadas, no verificables)' "$SALTADAS")"
done

# ───────────────────────────────────────────────────────────────────
cab ""
cab "══ B · Cifras con las que la skill justifica su diseño ═══════"
cab "   Este script DEFINE el método de conteo. Si discrepa, se corrige el texto."

# Un lienzo .excalidraw.md es un dibujo, no un apunte: su cuerpo es JSON y
# falsearía cada conteo (nota sin Descripción, nota de >2.500 palabras...).
# NOTAS_RT lista las notas reales de Red Team/ una sola vez.
notas_rt() { find "Red Team" -name '*.md' ! -name '*.excalidraw.md' -print0; }

NOTAS=$(notas_rt | tr -dc '\0' | wc -c)
DESCR=$(notas_rt | xargs -0 grep -l '^Descripción:' | wc -l)
ENCAB=$(notas_rt | xargs -0 awk '
          FNR==1{f=0} /^[[:space:]]*```/{f=!f;next} f{next} /^#{1,6} /{n++} END{print n+0}' \
        | awk '{s+=$1} END{print s+0}')
CORAL=$(notas_rt | xargs -0 grep -oh 'background: #FF5582A6' | wc -l)
BASES=$(find . -name '*.base' | wc -l)
CANVAS=$(find . -name '*.canvas' | wc -l)
DIAGR=$(find . -name '*.excalidraw.md' | wc -l)
WLRT=$(notas_rt | xargs -0 grep -oh '\[\[[^]]*\]\]' | wc -l)
WLALL=$(find . -name '*.md' ! -name '*.excalidraw.md' -not -path './.claude/*' -print0 \
        | xargs -0 grep -oh '\[\[[^]]*\]\]' | wc -l)
CO4=$(notas_rt | xargs -0 grep -ohE '^> \[!(warning|important|danger|success)\]' | wc -l)
CO8=$(notas_rt | xargs -0 grep -ohE '^> \[!(warning|important|danger|success|info|example|tip|error)\]' | wc -l)
GORDAS=$(notas_rt | xargs -0 wc -w 2>/dev/null \
         | awk '$2!="total" && $1>2500 {n++} END{print n+0}')
PB=$(notas_rt | xargs -0 grep -l '^  - Tipo/Playbook$' | wc -l)

# cifra <etiqueta> <valor vivo> <fichero> [plantilla]
#   Sin plantilla: basta con que el número formateado aparezca en el fichero. Vale para
#   cifras de cuatro dígitos o más, donde una coincidencia por azar es improbable.
#   Con plantilla: un patrón grep -E con @ donde va el número. OBLIGATORIO por debajo de
#   1.000 — si no, un «47» suelto en cualquier frase da por buena una cifra obsoleta.
cifra() {
  local et="$1" v="$2" f="$3" tpl="${4:-}" s pat
  s=$(fmt "$v")
  if [ -n "$tpl" ]; then
    pat=${tpl//@/$s}
    if grep -qE -- "$pat" "$f"; then ok "$et = $s"
    else ko "$et: en disco hay **$s**; «${f##*/}» dice «$(grep -ohE -- "${tpl//@/[0-9.]+}" "$f" | head -1)»"; fi
  else
    if grep -qF -- "$s" "$f"; then ok "$et = $s"
    else ko "$et: en disco hay **$s** y «${f##*/}» no lo dice"; fi
  fi
}

cifra "notas en Red Team/"        "$NOTAS"  "$SKILL/SKILL.md"
cifra "notas con Descripción"     "$DESCR"  "$SKILL/SKILL.md"
cifra "encabezados (sin fences)"  "$ENCAB"  "$SKILL/SKILL.md"
cifra "marks coral"               "$CORAL"  "$SKILL/SKILL.md"
cifra "wikilinks en Red Team/"    "$WLRT"   "$SKILL/SKILL.md"
cifra "wikilinks en el vault"     "$WLALL"  "$SKILL/SKILL.md"
cifra "callouts (4 tipos)"        "$CO4"    "$SKILL/SKILL.md"
cifra "callouts (8 tipos)"        "$CO8"    "$SKILL/SKILL.md"
cifra "notas >2.500 palabras"     "$GORDAS" "$SKILL/SKILL.md" "\*\*@ notas\*\* de más de 2\.500"
cifra "ficheros .base"            "$BASES"  "$SKILL/SKILL.md" "\| @ \+ [0-9]+ \|"

if [ "$DESCR" -eq "$NOTAS" ]; then ok "cobertura de Descripción = 100 % ($DESCR/$NOTAS)"
else ko "cobertura de Descripción: $DESCR/$NOTAS — la skill afirma 100 %"; fi

nota "canvas en el vault: $CANVAS (la tabla de índices dice «$BASES + $CANVAS»)"
nota "lienzos .excalidraw.md: $DIAGR (fuera de los conteos de nota: son dibujos, no apuntes)"

# ───────────────────────────────────────────────────────────────────
cab ""
cab "══ C · La misma cifra en varios ficheros ═════════════════════"
cab "   El fallo real de diciembre de 2026: 37 en el mapa y 18 en SKILL.md y la guía."

coherente() { # <descripción> <patrón grep -E> <fichero...>
  local d="$1" pat="$2"; shift 2
  local vals="" f v
  for f in "$@"; do
    [ -f "$f" ] || continue
    v=$(grep -ohE "$pat" "$f" | sort -u | tr '\n' ' ')
    [ -z "$v" ] && { ko "$d: «${f##*/}» no menciona la cifra"; return; }
    vals="$vals|${f##*/}=$v"
  done
  local distintos; distintos=$(printf '%s' "$vals" | tr '|' '\n' | sed 's/^[^=]*=//' | sort -u | grep -c .)
  if [ "$distintos" -le 1 ]; then ok "$d: coherente en todos ($(printf '%s' "$vals" | tr '|' '\n' | sed -n '2p' | sed 's/^[^=]*=//'))"
  else ko "$d: DISCREPAN →$vals"; fi
}

coherente "cobertura de playbooks" '[0-9]+ de 173 sub-temas' \
  "$SKILL/SKILL.md" "$GUIA"
coherente "denominador de sub-temas" '173 sub-temas' \
  "$SKILL/SKILL.md" "$REFS/mapa-del-vault.md" "$GUIA"

# ───────────────────────────────────────────────────────────────────
cab ""
cab "══ D · Índice de playbooks: disco vs mapa ════════════════════"
cab "   Un playbook que el mapa no lista no se consulta: la Fase 2 lo busca ahí."

FALTAN=0
while IFS= read -r f; do
  base="${f##*/}"; base="${base%.md}"
  grep -qF -- "$base" "$REFS/mapa-del-vault.md" || { ko "playbook sin entrada en el mapa: $f"; FALTAN=$((FALTAN+1)); }
done < <(notas_rt | xargs -0 grep -l '^  - Tipo/Playbook$' | sort)
[ "$FALTAN" -eq 0 ] && ok "los $PB playbooks de disco están listados en el mapa"

ESCRITOS=$(grep -ohE 'los [0-9]+ playbooks' "$REFS/mapa-del-vault.md" | grep -ohE '[0-9]+' | sort -u | tr '\n' ' ')
if printf '%s' "$ESCRITOS" | grep -qw "$PB"; then ok "el mapa dice «los $PB playbooks» y en disco hay $PB"
else ko "el mapa dice «los $ESCRITOS playbooks» y en disco hay $PB"; fi

# ───────────────────────────────────────────────────────────────────
cab ""
cab "══ F · Sub-temas de segundo nivel vs el mapa ═════════════════"
cab "   Una carpeta nueva dentro de un área: el caso más frecuente, y el que el conteo"
cab "   global de notas solo delata de rebote."

# F.1 · cada carpeta de sub-tema debe aparecer en la enumeración de su área.
#   El mapa enumera por NÚMERO y con el nombre abreviado a propósito (`07` Memoria y
#   persistencia, para la carpeta «07 - Memoria y persistencia en agentes»), así que se
#   comprueba el número dentro de la línea de enumeración de ESA área, no el nombre.
#   Solo se exige a las áreas cuya cabecera declara un recuento: son las que el mapa
#   promete enumerar. Las que cubre en prosa (OSINT, C2) no hacen esa promesa.
HUECOS=0; MIRADOS=0
while IFS= read -r area; do
  linea=$(grep -A3 -F -- "### \`$area/\`" "$REFS/mapa-del-vault.md" | grep -F '`0' | head -1)
  [ -z "$linea" ] && continue
  while IFS= read -r d; do
    nn="${d##*/}"; nn="${nn%% *}"
    case "$nn" in *[!0-9]*) continue ;; esac
    MIRADOS=$((MIRADOS+1))
    printf '%s' "$linea" | grep -qF -- "\`$nn\`" \
      || { ko "sub-tema fuera de la enumeración de «${area#Red Team/}»: $d"; HUECOS=$((HUECOS+1)); }
  done < <(find "$area" -mindepth 1 -maxdepth 1 -type d | sort)
done < <(grep -ohE '^### `Red Team/[^`]*` — [0-9]+ sub-temas' "$REFS/mapa-del-vault.md" \
         | sed 's/^### `//; s/\/` .*//')
[ "$HUECOS" -eq 0 ] && ok "los $MIRADOS sub-temas de las áreas enumeradas están en su lista"

# F.2 · los recuentos que el mapa declara por área
while IFS= read -r linea; do
  area=$(printf '%s' "$linea" | sed -n 's/^### `\(Red Team\/[^`]*\)\/`.*/\1/p')
  escrito=$(printf '%s' "$linea" | sed -n 's/.*— \([0-9]\+\) sub-temas.*/\1/p')
  [ -z "$area" ] || [ -z "$escrito" ] && continue
  real=$(find "$area" -mindepth 1 -maxdepth 1 -type d | wc -l)
  if [ "$escrito" -eq "$real" ]; then ok "«${area#Red Team/}»: $real sub-temas, como dice el mapa"
  else ko "«${area#Red Team/}»: el mapa dice $escrito sub-temas y en disco hay $real"; fi
done < <(grep -E '^### `Red Team/[^`]*` — [0-9]+ sub-temas' "$REFS/mapa-del-vault.md")

cab ""
cab "══ E · Áreas de primer nivel presentes en el mapa ════════════"
cab "   Un área que el mapa no nombra se responde con «el PKM no tiene nada de esto»."

# Solo Red Team/: es el ámbito de la § «Frontera de cobertura». Blue Team, Redes e
# Ingenieria entran en el mapa como bloque, no sub-carpeta a sub-carpeta, así que
# comprobarlas una a una produciría ruido en vez de señal.
HUERF=0
while IFS= read -r d; do
  nombre="${d##*/}"
  grep -qF -- "$nombre" "$REFS/mapa-del-vault.md" || { ko "área de Red Team/ sin mención en el mapa: $d"; HUERF=$((HUERF+1)); }
done < <(find "Red Team" -mindepth 1 -maxdepth 1 -type d | sort)
[ "$HUERF" -eq 0 ] && ok "las $(find "Red Team" -mindepth 1 -maxdepth 1 -type d | wc -l) áreas de Red Team/ están nombradas en el mapa"

for raiz in "Blue Team" "Redes" "Ingenieria"; do
  [ -d "$raiz" ] || continue
  grep -qF -- "$raiz" "$REFS/mapa-del-vault.md" && ok "raíz «$raiz» presente en el mapa" \
    || ko "raíz «$raiz» no aparece en el mapa"
done

# ───────────────────────────────────────────────────────────────────
cab ""
cab "═══════════════════════════════════"
cab "  Deriva: $OK ✅ / $KO ❌"
cab "═══════════════════════════════════"
if [ "$KO" -gt 0 ]; then
  cab ""
  cab "⚠  Hay deriva. Regla: **este script es el oráculo** — se corrige el texto de la"
  cab "   skill con las cifras de arriba, no al revés. Una cifra obsoleta no rompe la"
  cab "   recuperación, pero la skill la usa como argumento de su propio diseño, y eso"
  cab "   sí cambia las respuestas (fue el caso del «18 de 173»)."
  exit 1
fi
cab ""
cab "Sin deriva. Recuerda que esto NO mide si la skill responde bien — eso es casos.md."
exit 0
