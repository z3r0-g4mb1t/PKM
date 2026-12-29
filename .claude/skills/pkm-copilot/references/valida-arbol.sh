#!/usr/bin/env bash
# Valida un árbol de estado del engagement contra las cuatro reglas deterministas
# de estado-del-engagement.md § Validación antes de aceptar un árbol reescrito.
#
#   bash valida-arbol.sh <arbol-nuevo.md>                 → reglas 1, 2 y 3
#   bash valida-arbol.sh <arbol-nuevo.md> <arbol-viejo.md> → además la regla 4
#
# Salida: una línea por fallo, y un veredicto. Código 0 = válido, 1 = inválido.
set -u
NUEVO="${1:?uso: valida-arbol.sh <nuevo.md> [viejo.md]}"
VIEJO="${2:-}"
[ -f "$NUEVO" ] || { echo "✗ no existe: $NUEVO"; exit 1; }
FALLOS=0
fallo() { echo "  ✗ $1"; FALLOS=$((FALLOS+1)); }

# Extrae los nodos: "<numero>\t<descripcion>\t<estado>"
nodos() {
  grep -nE '^[[:space:]]*[0-9]+(\.[0-9]+)* .+ — \((to-do|in-progress|completed|not applicable)\)[[:space:]]*$' "$1" \
    | sed -E 's/^([0-9]+):[[:space:]]*([0-9]+(\.[0-9]+)*) (.+) — \((to-do|in-progress|completed|not applicable)\)[[:space:]]*$/\2\t\4\t\5/'
}
# Líneas que PARECEN nodo pero no casan el formato (estado ausente o mal escrito)
malformadas() {
  grep -nE '^[[:space:]]*[0-9]+(\.[0-9]+)* ' "$1" \
    | grep -vE ' — \((to-do|in-progress|completed|not applicable)\)[[:space:]]*$'
}

echo "── Validando: $NUEVO"
N=$(nodos "$NUEVO")
[ -n "$N" ] || fallo "no se reconoce ni un nodo: ¿el árbol usa el formato 'N.N descripción — (estado)'?"

# Regla 1 · números únicos
DUP=$(printf '%s\n' "$N" | cut -f1 | sort | uniq -d)
[ -n "$DUP" ] && while IFS= read -r d; do fallo "regla 1 · número duplicado: $d"; done <<< "$DUP"

# Regla 2 · todo nodo con uno de los tres estados
MAL=$(malformadas "$NUEVO")
[ -n "$MAL" ] && while IFS= read -r m; do fallo "regla 2 · línea sin estado válido → ${m:0:90}"; done <<< "$MAL"

# Regla 2b · in-progress SOLO en nodos con hijos (es un estado derivado, no se pone a mano)
while IFS=$'\t' read -r num _ est; do
  [ "$est" = "in-progress" ] || continue
  printf '%s\n' "$N" | cut -f1 | grep -qE "^${num//./\\.}\\.[0-9]" \
    || fallo "regla 2b · $num es una HOJA y está en in-progress: una hoja solo puede ser to-do, completed o not applicable"
done <<< "$N"

# Regla 3 · todo hijo tiene a su padre
while IFS=$'\t' read -r num _ _; do
  case "$num" in *.*) p="${num%.*}"
    printf '%s\n' "$N" | cut -f1 | grep -qxF "$p" || fallo "regla 3 · $num no tiene padre ($p) en el árbol" ;;
  esac
done <<< "$N"

# Regla 4 · ninguna tarea CON HIJOS cambió de número, descripción o estado
if [ -n "$VIEJO" ]; then
  if [ ! -f "$VIEJO" ]; then fallo "no existe el árbol anterior: $VIEJO"; else
    V=$(nodos "$VIEJO")
    echo "── Comparando con: $VIEJO"
    while IFS=$'\t' read -r num desc est; do
      # ¿tenía hijos en el árbol viejo?
      printf '%s\n' "$V" | cut -f1 | grep -qE "^${num//./\\.}\.[0-9]" || continue
      linea_n=$(printf '%s\n' "$N" | awk -F'\t' -v n="$num" '$1==n{print $2"\t"$3}')
      if [ -z "$linea_n" ]; then
        fallo "regla 4 · la tarea con hijos $num ha DESAPARECIDO"
      elif [ "$linea_n" != "$desc	$est" ]; then
        fallo "regla 4 · la tarea con hijos $num cambió:"
        echo "        antes: $desc — ($est)"
        echo "        ahora: $(printf '%s' "$linea_n" | cut -f1) — ($(printf '%s' "$linea_n" | cut -f2))"
      fi
    done <<< "$V"
  fi
fi

echo
if [ "$FALLOS" -eq 0 ]; then
  echo "  ✅ árbol válido · $(printf '%s\n' "$N" | wc -l) nodos · $(printf '%s\n' "$N" | grep -c 'not applicable') refutados"
  exit 0
else
  echo "  ❌ $FALLOS fallo(s). Se corrige UNA vez; si vuelve a fallar, se conserva el árbol anterior y se dice."
  exit 1
fi
