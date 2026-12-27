#!/usr/bin/env bash
# Sondeo multi-índice del PKM para el copiloto de auditoría.
#
#   bash .claude/skills/pkm-copilot/references/sondeo.sh "SameSite" "cookie cross-site"
#   bash .claude/skills/pkm-copilot/references/sondeo.sh -a "ESC1"        # -a = incluye todo el vault
#
# Consulta los cinco índices del vault en una sola pasada, de más preciso a más amplio.
# Pensado para ejecutarse desde la raíz del vault.

set -uo pipefail

AMBITO=("Red Team" "02 - Recursos/🛠️ Tools")
if [ "${1:-}" = "-a" ]; then
  AMBITO=("Red Team" "02 - Recursos" "Blue Team" "Redes" "Ingenieria")
  shift
fi

[ $# -eq 0 ] && { echo "uso: sondeo.sh [-a] <termino> [termino...]"; exit 1; }

for T in "$@"; do
  echo "═══════════════════════════════════════════════════════════"
  echo "  TÉRMINO: $T"
  echo "═══════════════════════════════════════════════════════════"

  echo "── [1] NOMBRE de fichero ──────────────── (el más preciso para un término técnico)"
  find "${AMBITO[@]}" -name "*.md" -iname "*${T}*" 2>/dev/null | sed 's|^|  📄 |'

  echo "── [2] ENCABEZADO de sección ──────────── (9.655 en Red Team: el índice granular)"
  grep -rni --include="*.md" -E "^#{1,4} .*${T}" "${AMBITO[@]}" 2>/dev/null | sed 's|^|  § |'

  echo "── [3] DESCRIPCIÓN ────────────────────── (bueno para el problema, malo para el término)"
  grep -rni --include="*.md" -E "^Descripci.n:.*${T}" "${AMBITO[@]}" 2>/dev/null | sed 's|^|  ¶ |'

  echo "── [4] CONCENTRACIÓN en cuerpo ────────── (>=3 hits en un fichero: ABRIRLO)"
  grep -rci --include="*.md" -- "$T" "${AMBITO[@]}" 2>/dev/null \
    | awk -F: '$NF>=3 {printf "  %3d  %s\n", $NF, $1}' | sort -rn | head -12

  echo "── [5] MARCADO COMO CRÍTICO ───────────── (mark coral: hallazgo accionable, curado a mano)"
  grep -rni --include="*.md" -- "$T" "${AMBITO[@]}" 2>/dev/null \
    | grep -i "FF5582A6" | sed 's|^|  ‼ |' | cut -c1-200 | head -6

  echo
done

cat <<'FIN'
───────────────────────────────────────────────────────────
Cómo se lee:
  [1] y [2] mandan para un TÉRMINO TÉCNICO. Si [1] da un fichero, ya está: ábrelo.
  [3] manda para un PROBLEMA FUNCIONAL («el filtro bloquea todo», «cómo demuestro impacto»).
  [4] es el desempate: la concentración delata la nota aunque no la nombre el título.
      Varios hits en un fichero NO son ruido — son la sección que buscas. Ábrelo.
  [5] son las líneas que el autor marcó como hallazgo accionable o crítico.

  Un término no aparece aquí => NO concluyas que no hay nota.
  Prueba el sinónimo en inglés, el nombre del bug, el de la herramienta y el del
  mecanismo subyacente, y enumera el sub-tema entero antes de declarar un hueco.
FIN
