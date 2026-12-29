#!/usr/bin/env bash
# Sondeo multi-índice del PKM para el copiloto de auditoría.
#
#   bash .claude/skills/pkm-copilot/references/sondeo.sh "SameSite" "cookie cross-site"
#   bash .claude/skills/pkm-copilot/references/sondeo.sh -a "ESC1"              # -a = TODO el vault
#   bash .claude/skills/pkm-copilot/references/sondeo.sh -e "unknown template"  # -e = modo EVIDENCIA
#
# Consulta los índices del vault en una sola pasada, de más preciso a más amplio.
# Pensado para ejecutarse desde la raíz del vault.
#
# Cifras medidas el 2026-12-29 sobre Red Team/ (1.582 notas):
#   nombre de fichero 1.582 · encabezados reales 9.608 · Descripción 1.582 (100 %)
#   marks coral 3.189 · callouts de los 4 tipos 2645 · wikilinks 15.910 en Red Team (19.238 en el vault)
#
# Todas las búsquedas de término son LITERALES (substring), no regex: un término con
# `.`, `(`, `+` o `*` —`pdf.js`, `ESC1-ESC4`, `C++`— se busca tal cual y no genera ruido.

set -uo pipefail

AMBITO=("Red Team" "02 - Recursos/🛠️ Tools" "Blue Team" "Redes" "Ingenieria/Bases de Datos")
MODO="normal"

while [ $# -gt 0 ]; do
  case "${1:-}" in
    -a) AMBITO=("Red Team" "02 - Recursos" "Blue Team" "Redes" "Ingenieria"); shift ;;
    -e) MODO="evidencia"; AMBITO=("Red Team" "02 - Recursos" "Blue Team" "Redes" "Ingenieria"); shift ;;
    *) break ;;
  esac
done

[ $# -eq 0 ] && { echo "uso: sondeo.sh [-a|-e] <termino> [termino...]"; exit 1; }

# Lista de ficheros del ámbito, una vez. Incluye .canvas y .base: el vault tiene
# 305 .base (los índices de sub-tema) y 1 .canvas (el mapa de decisión del recon web),
# y los cinco índices clásicos son ciegos a ambos.
# Se excluyen las notas META: ADRs, plantillas y la guía del copiloto citan literales
# de error como EJEMPLO, no como contenido técnico, y ensuciaban el índice de evidencia
# (medido 2026-12-29: 2 de 3 hits de NT_STATUS_PASSWORD_MUST_CHANGE eran el ADR 079).
FICHEROS_MD=$(find "${AMBITO[@]}" -name "*.md" 2>/dev/null \
  | grep -vF "02 - Recursos/Decisiones estructurales/" \
  | grep -vF "02 - Recursos/Templates/" \
  | grep -vF "Copiloto de auditoría - guía de uso.md")

# Límite de palabra para acrónimos cortos. Sin esto, la búsqueda por substring hace que
# IDOR case dentro de "servIDOR": medido el 2026-12-29, un sondeo de IDOR devolvía 177
# líneas con servidor/Servidores sobre 29 aciertos reales. Afectaría igual a ESC1, SSI, PE.
# Solo se aplica a términos de ≤5 caracteres y puramente alfanuméricos: con un patrón que
# empieza o acaba en carácter no-palabra (krb5tgs$23, msDS-Allowed..., .base) el -w de grep
# no hace lo que parece, así que esos se dejan como substring a propósito.
limite_palabra() {
  case "$1" in
    *[!A-Za-z0-9]*) return 0 ;;
  esac
  [ "${#1}" -le 5 ] && printf -- '-w'
  return 0
}
FICHEROS_OTROS=$(find "${AMBITO[@]}" \( -name "*.canvas" -o -name "*.base" \) 2>/dev/null)

# ── Modo EVIDENCIA ────────────────────────────────────────────────────────────
# Para lo que el OBJETIVO devuelve, no para un término técnico: el string literal
# de un error, un banner, un código de estado, un nombre de excepción.
# Busca en todo el vault, sin filtro de carpeta y sin trocear el término.
if [ "$MODO" = "evidencia" ]; then
  for T in "$@"; do
    echo "═══════════════════════════════════════════════════════════"
    echo "  EVIDENCIA LITERAL: $T"
    echo "═══════════════════════════════════════════════════════════"
    HITS=$(printf '%s\n' "$FICHEROS_MD" | tr '\n' '\0' | xargs -0 grep -niF $(limite_palabra "$T") -- "$T" 2>/dev/null | cut -c1-220)
    if [ -n "$HITS" ]; then
      printf '%s\n' "$HITS" | sed 's|^|  ‼ |'
    else
      echo "  (sin coincidencia literal)"
      echo "  → El vault NO indexa este string. Descomponlo antes de concluir nada:"
      echo "      · el componente que lo emite  (motor, librería, servicio, proxy)"
      echo "      · el mecanismo                (allowlist, parser, validador, caché)"
      echo "      · la clase de bug que implica"
      echo "    y sondea ESOS en modo normal. Un cero aquí es un hueco del PKM, no una respuesta."
    fi
    echo
  done
  exit 0
fi

# ── Modo NORMAL ───────────────────────────────────────────────────────────────
for T in "$@"; do
  echo "═══════════════════════════════════════════════════════════"
  echo "  TÉRMINO: $T"
  echo "═══════════════════════════════════════════════════════════"

  echo "── [1] NOMBRE de fichero ──────────────── (el más preciso para un término técnico)"
  # El índice de nombre también sufría el substring: find -iname "*IDOR*" casa servIDOR.
  # El grep posterior es no-op para términos largos (toda línea ya contiene el término)
  # y aplica el límite de palabra solo a los acrónimos cortos.
  find "${AMBITO[@]}" \( -name "*.md" -o -name "*.canvas" -o -name "*.base" \) -iname "*${T}*" 2>/dev/null \
    | grep $(limite_palabra "$T") -iF -- "$T" \
    | sed 's|^|  📄 |'

  echo "── [2] ENCABEZADO de sección ──────────── (9.608 reales en Red Team: el índice granular)"
  printf '%s\n' "$FICHEROS_MD" | tr '\n' '\0' | xargs -0 awk -v t="$T" -v wb="$(limite_palabra "$T")" '
    # Con wb="-w" se exige el término rodeado de no-alfanuméricos, para que IDOR no
    # case dentro de servIDOR. Con wb vacío, substring como siempre.
    function casa(linea,   l, p) {
      l = tolower(linea); p = tolower(t)
      if (wb == "") return index(l, p) > 0
      return match(l, "(^|[^a-z0-9])" p "($|[^a-z0-9])") > 0
    }
    FNR==1 { fence=0 }
    /^[[:space:]]*```/ { fence=!fence; next }
    fence { next }
    /^#+ / { if (casa($0)) printf "  § %s:%d: %s\n", FILENAME, FNR, $0 }
  ' 2>/dev/null

  echo "── [3] DESCRIPCIÓN ────────────────────── (el problema funcional, no el término)"
  printf '%s\n' "$FICHEROS_MD" | tr '\n' '\0' | xargs -0 awk -v t="$T" -v wb="$(limite_palabra "$T")" '
    function casa(linea,   l, p) {
      l = tolower(linea); p = tolower(t)
      if (wb == "") return index(l, p) > 0
      return match(l, "(^|[^a-z0-9])" p "($|[^a-z0-9])") > 0
    }
    /^Descripción:/ { if (casa($0)) printf "  ¶ %s:%d: %s\n", FILENAME, FNR, $0 }
  ' 2>/dev/null

  # El umbral baja a 2 cuando hay límite de palabra. El 3 se calibró contra un conteo
  # inflado por substring: con ESC1 el playbook de AD sumaba 8 líneas porque contaba
  # ESC16 y ESC17, y con el match preciso baja a 2 reales y se caía del índice. Medido
  # el 2026-12-29: con umbral 2 vuelven el playbook de AD y la nota 42 de ADCS.
  UMBRAL=3; [ -n "$(limite_palabra "$T")" ] && UMBRAL=2
  echo "── [4] CONCENTRACIÓN en cuerpo ────────── (>=${UMBRAL} hits en un fichero: ABRIRLO)"
  printf '%s\n' "$FICHEROS_MD" | tr '\n' '\0' | xargs -0 grep -ciF $(limite_palabra "$T") -- "$T" 2>/dev/null \
    | awk -F: -v u="$UMBRAL" '$NF>=u {printf "  %3d  %s\n", $NF, $1}' | sort -rn | head -15

  echo "── [5] MARCADO COMO CRÍTICO ───────────── (mark coral: hallazgo accionable, curado a mano)"
  printf '%s\n' "$FICHEROS_MD" | tr '\n' '\0' | xargs -0 grep -niF $(limite_palabra "$T") -- "$T" 2>/dev/null \
    | grep -F "FF5582A6" | sed 's|^|  ‼ |' | cut -c1-200 | head -6

  if [ -n "$FICHEROS_OTROS" ]; then
    echo "── [6] ÍNDICES Y LIENZOS ──────────────── (.base y .canvas: invisibles a los cinco de arriba)"
    printf '%s\n' "$FICHEROS_OTROS" | tr '\n' '\0' | xargs -0 grep -liF $(limite_palabra "$T") -- "$T" 2>/dev/null | sed 's|^|  🗂 |' | head -8
  fi

  echo
done

cat <<'FIN'
───────────────────────────────────────────────────────────
Cómo se lee:
  [1] y [2] mandan para un TÉRMINO TÉCNICO. Si [1] da un fichero, ya está: ábrelo.
  [3] manda para un PROBLEMA FUNCIONAL («el filtro bloquea todo», «cómo demuestro impacto»).
      Cobertura 100 % en Red Team/, pero es UNA frase por nota: un cero aquí no dice nada.
  [4] es el desempate: la concentración delata la nota aunque no la nombre el título.
      Varios hits en un fichero NO son ruido — son la sección que buscas. Ábrelo.
  [5] son las líneas que el autor marcó como hallazgo accionable o crítico.
  [6] .base y .canvas, que ningún otro índice toca.

  Un término no aparece aquí => NO concluyas que no hay nota.
  Prueba el sinónimo en inglés, el nombre del bug, el de la herramienta y el del
  mecanismo subyacente, y enumera el sub-tema entero antes de declarar un hueco.

  Si lo que tienes es lo que DEVUELVE EL OBJETIVO (un error literal, un banner,
  una excepción), usa el modo evidencia:  sondeo.sh -e "<el string tal cual>"
FIN
