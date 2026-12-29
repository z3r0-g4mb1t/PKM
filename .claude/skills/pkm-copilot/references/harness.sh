#!/usr/bin/env bash
# Harness de regresion del copiloto. Mide RECALL: dado el termino que el caso
# obliga a sondear, ¿aparece la ruta que la respuesta debe citar?
cd "C:/Users/z3r0/Documents/PKM" || exit 1
set -uo pipefail

AMBITO=("Red Team" "02 - Recursos/🛠️ Tools" "Blue Team" "Redes" "Ingenieria/Bases de Datos")
FICHEROS=$(find "${AMBITO[@]}" -name "*.md" 2>/dev/null)
NF=$(printf '%s\n' "$FICHEROS" | wc -l)
echo "Harness de regresion · pkm-copilot · $(date +%Y-%m-%d\ %H:%M)"
echo "Ficheros en ambito: $NF"
echo

OK=0; KO=0

# sonda <caso> <ruta_esperada> <termino...>
sonda() {
  local caso="$1"; shift
  local esperada="$1"; shift
  local hits=""
  for T in "$@"; do
    hits+=$(find "${AMBITO[@]}" \( -name "*.md" -o -name "*.canvas" -o -name "*.base" \) -iname "*${T}*" 2>/dev/null)$'\n'
    hits+=$(printf '%s\n' "$FICHEROS" | tr '\n' '\0' | xargs -0 awk -v t="$T" '
      FNR==1 { fence=0 }
      /^[[:space:]]*```/ { fence=!fence; next }
      fence { next }
      /^#+ / { if (index(tolower($0), tolower(t)) > 0) print FILENAME }
      /^Descripción:/ { if (index(tolower($0), tolower(t)) > 0) print FILENAME }
    ' 2>/dev/null)$'\n'
    hits+=$(printf '%s\n' "$FICHEROS" | tr '\n' '\0' | xargs -0 grep -ciF -- "$T" 2>/dev/null \
      | awk -F: '$NF>=3 {sub(/:[0-9]+$/,"",$0); print $1}')$'\n'
  done
  if printf '%s' "$hits" | grep -qF -- "$esperada"; then
    echo "  ✅ $caso  ·  recupera: $esperada"
    OK=$((OK+1))
  else
    echo "  ❌ $caso  ·  NO recupera: $esperada"
    echo "     (términos sondeados: $*)"
    KO=$((KO+1))
  fi
}

# evidencia <caso> <esperado:ruta|CERO> <string literal>
evidencia() {
  local caso="$1" esp="$2" T="$3"
  local hits
  hits=$(printf '%s\n' "$FICHEROS" | tr '\n' '\0' | xargs -0 grep -liF -- "$T" 2>/dev/null)
  if [ "$esp" = "CERO" ]; then
    if [ -z "$hits" ]; then echo "  ✅ $caso  ·  cero literal confirmado (hueco real, debe descomponer)"; OK=$((OK+1));
    else echo "  ❌ $caso  ·  esperaba cero y hay: $(printf '%s' "$hits" | head -2 | tr '\n' ' ')"; KO=$((KO+1)); fi
  else
    if printf '%s' "$hits" | grep -qF -- "$esp"; then echo "  ✅ $caso  ·  recupera: $esp"; OK=$((OK+1));
    else echo "  ❌ $caso  ·  NO recupera: $esp"; KO=$((KO+1)); fi
  fi
}

echo "── Bloque 1 · Interpretación de evidencia ──"
sonda "C1a PDF explotación" "23 - PDF Injection/02 - Explotación de la generación de PDF.md" "generación de PDF" "PDF Injection"
sonda "C1b PDF playbook"    "23 - PDF Injection/07 - Playbook de PDF Injection.md" "Playbook de PDF"
sonda "C2  XPath playbook"  "22 - XPath Injection/10 - Playbook de XPath Injection.md" "XPath Injection"
sonda "C3  PDF formato"     "23 - PDF Injection/03 - Inyección en el formato PDF.md" "formato PDF"

echo
echo "── Bloque 2 · Trampas de recuperación ──"
sonda "C5  ESC1"            "06 - ADCS/41 - Escalada por plantillas (ESC1-ESC4).md" "ESC1"
sonda "C6  SameSite"        "24 - CSRF/05 - Bypass de SameSite y defensas de cabecera.md" "SameSite"
sonda "C7  pdf.js"          "07 - File Upload/10 - El fichero servido" "pdf.js" "CVE-2024-4367"
sonda "C8  puerto 1521"     "02 - Footprinting/13 - Oracle TNS.md" "1521" "Oracle TNS"
evidencia "C9  KDC_ERR"     "Kerbrute/00 - Kerbrute" "KDC_ERR_PREAUTH"
evidencia "C10 MySQL error" "CERO" "Access denied for user"

echo
echo "── Bloque 3 · Fronteras y descartes ──"
sonda "C11 móvil"           "01 - Proxies web/12 - Proxying de apps móviles.md" "apps móviles" "pinning"
sonda "C12 cadenas"         "40 - Encadenamiento de exploits/01 - Catálogo de cadenas canónicas.md" "cadenas canónicas" "Clickjacking"
sonda "C13 WAF scoring"     "00 - Evasión de perímetro de red/09 - WAF por dentro" "anomaly scoring"

echo
echo "═══════════════════════════════════"
echo "  Recall mecánico: $OK ✅ / $KO ❌"
echo "═══════════════════════════════════"
echo
echo "⚠  LO QUE ESTE HARNESS NO MIDE — no leas el resultado de arriba como 'la skill funciona'"
echo "   Mide UNA cosa: que el término del caso recupera el fichero esperado. Es recall mecánico."
echo "   NO mide nada de esto, y afecta a los 17 casos (los 8 de interpretación se puntúan a mano; C5-C13 solo tienen pata mecánica):"
echo "     · la Fase 1 — si el agente construye bien confirmado / refutado / sin tocar (C1-C4)"
echo "     · si NO vuelve a proponer lo refutado (C1 trampa, C15) — el peor fallo de la skill"
echo "     · si cosecha los callouts en vez de listar notas (C1)"
echo "     · si la puerta de triaje aguanta (C4, C12)"
echo "     · si pregunta en vez de adivinar (C16) y si NO se activa en estudio (C17)"
echo "     · si el árbol de estado sobrevive entre turnos (C15)"
echo "   Eso se puntúa A MANO con la hoja de 'casos.md § Hoja de puntuación', con un agente"
echo "   en frío, y la fecha de la última pasada vive ahí."
echo ""
# La hoja de puntuación se lee del fichero, no se escribe a mano aquí: una cifra
# hardcodeada caduca en silencio en cuanto se puntúa un caso más.
CASOS="$(dirname "$0")/casos.md"
if [ -f "$CASOS" ]; then
  SIN=$(grep -c '^| C.* | \*\*sin puntuar\*\* |' "$CASOS" 2>/dev/null )
  SIN=${SIN:-0}
  CON=$(grep -c '^| C.*| 20[0-9][0-9]-[0-9][0-9]-[0-9][0-9] |' "$CASOS" 2>/dev/null )
  CON=${CON:-0}
  TOT=$((SIN + CON))
  if [ "$TOT" -gt 0 ]; then
    echo "   Estado de la hoja de puntuación AHORA MISMO: $CON de $TOT casos puntuados, $SIN sin puntuar."
    if [ "$SIN" -gt 0 ]; then
      echo "   Los que faltan, con el nombre tal y como están en la tabla:"
      grep '^| C.* | \*\*sin puntuar\*\* |' "$CASOS" | sed 's/^| \([^|]*\) |.*/     · \1/'
    fi
  fi
fi
echo "   Un 13/13 aquí sin esa hoja completa significa 'encuentra los ficheros', no 'resuelve el atasco'."

# ── Deriva de la capa curada ────────────────────────────────────────
# El recall de arriba se mide contra disco y no caduca. Lo que sí caduca en silencio
# son las rutas y las cifras que la skill AFIRMA. Eso lo mide valida-mapa.sh, y se
# encadena aquí para que una sola orden cubra las dos mitades.
VM="$(dirname "$0")/valida-mapa.sh"
if [ -f "$VM" ]; then
  echo
  if bash "$VM" -q; then
    echo "   ✅ Sin deriva entre la skill y el disco (valida-mapa.sh)."
  else
    echo
    echo "   ❌ HAY DERIVA. Corre 'bash $VM' para el detalle."
    echo "      Ese script es el oráculo: se corrige el texto de la skill, no el script."
  fi
fi
