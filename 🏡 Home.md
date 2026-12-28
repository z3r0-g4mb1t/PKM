---
cssclasses:
  - home
Descripción: "Panel de entrada del vault: qué toca hoy, hoja de ruta del plan, progreso del temario, cobertura de los ejes y salud del vault"
Fecha de actualización: 2026-12-27
---

```dataviewjs
/* ══════════════════════════════════════════════════════════════════════════
   BLOQUE 1 · Cabecera y buscador · Ahora · Hoja de ruta · Certificaciones
   ---------------------------------------------------------------------------
   Lo que se mira a diario va arriba. Nada se escribe a mano aquí:
     · los contadores y el buscador salen del índice de Dataview;
     · el plan, los anillos y los pendientes, de las casillas de `📋 Temario`.
   ══════════════════════════════════════════════════════════════════════════ */

const TEMARIO = "📋 Temario";
const YO = dv.current().file.path;
const HOY = dv.luxon.DateTime.now().setLocale("es");

/* Encabezados reservados del temario: no son catálogos de módulos, se
   parsean aparte y NO alimentan «Siguiente en el temario».
     · «Plan de estudio» → las tareas con fechas (Ahora y Hoja de ruta) y la
                           tabla «Desglose por módulo» (chips de módulo)
     · «Deuda conocida»  → lo que está a medias a propósito (bloque 2)
     · «Ejes»            → las fichas de los ejes (las lee el bloque 2)      */
const SECCION_PLAN = "plan de estudio";
const SECCION_EJES = "ejes";
const SECCION_DEUDA = "deuda conocida";
const RESERVADAS = [SECCION_PLAN, SECCION_EJES, SECCION_DEUDA];

/* Las certificaciones NO se declaran aquí: se descubren leyendo el temario.
   Esto solo fija el tono de las que ya existían, para que no cambien de
   color al añadir otra. Una sigla nueva coge el primer color libre. */
const COLOR_FIJO = { CPTS: "red", COAE: "violet", CWES: "green", CWEE: "amber", CWPE: "blue" };
const PALETA = ["teal", "pink", "blue", "amber", "green", "violet", "red"];

/* ── Iconos (Lucide, el set nativo de Obsidian) ──────────────────────────
   SVG y no emoji: hay un plugin del vault que reescribe los emoji a
   <img class="emoji"> sin retirar el glifo, y el icono sale duplicado.    */
const SVG = (d) =>
  '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" ' +
  'stroke="currentColor" stroke-width="2" stroke-linecap="round" ' +
  'stroke-linejoin="round" aria-hidden="true">' + d + "</svg>";

const ICONO = {
  buscar:     SVG('<circle cx="11" cy="11" r="8"/><path d="m21 21-4.3-4.3"/>'),
  temario:    SVG('<path d="m3 17 2 2 4-4"/><path d="m3 7 2 2 4-4"/><path d="M13 6h8"/><path d="M13 12h8"/><path d="M13 18h8"/>'),
  plan:       SVG('<rect width="18" height="18" x="3" y="4" rx="2"/><path d="M16 2v4"/><path d="M3 10h18"/><path d="M8 2v4"/><path d="M17 14h-6"/><path d="M13 18H7"/><path d="M7 14h.01"/><path d="M17 18h.01"/>'),
  biblioteca: SVG('<path d="m16 6 4 14"/><path d="M12 6v14"/><path d="M8 8v12"/><path d="M4 4v16"/>'),
  plantillas: SVG('<rect width="18" height="7" x="3" y="3" rx="1"/><rect width="9" height="7" x="3" y="14" rx="1"/><rect width="5" height="7" x="16" y="14" rx="1"/>'),
  adr:        SVG('<line x1="3" x2="21" y1="22" y2="22"/><line x1="6" x2="6" y1="18" y2="11"/><line x1="10" x2="10" y1="18" y2="11"/><line x1="14" x2="14" y1="18" y2="11"/><line x1="18" x2="18" y1="18" y2="11"/><polygon points="12 2 20 7 4 7"/>'),
  tools:      SVG('<path d="M14.7 6.3a1 1 0 0 0 0 1.4l1.6 1.6a1 1 0 0 0 1.4 0l3.77-3.77a6 6 0 0 1-7.94 7.94l-6.91 6.91a2.12 2.12 0 0 1-3-3l6.91-6.91a6 6 0 0 1 7.94-7.94l-3.76 3.76z"/>'),
  copiloto:   SVG('<circle cx="12" cy="12" r="10"/><polygon points="16.24 7.76 14.12 14.12 7.76 16.24 9.88 9.88 16.24 7.76"/>'),
  readme:     SVG('<path d="M15 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V7Z"/><path d="M14 2v4a2 2 0 0 0 2 2h4"/><path d="M10 9H8"/><path d="M16 13H8"/><path d="M16 17H8"/>'),
  chevron:    SVG('<path d="m6 9 6 6 6-6"/>'),
  mas:        SVG('<path d="M5 12h14"/><path d="M12 5v14"/>'),
  check:      SVG('<path d="M20 6 9 17l-5-5"/>'),
  ayuda:      SVG('<circle cx="12" cy="12" r="10"/><path d="M9.09 9a3 3 0 0 1 5.83 1c0 2-3 3-3 3"/><path d="M12 17h.01"/>'),
  info:       SVG('<circle cx="12" cy="12" r="10"/><path d="M12 16v-4"/><path d="M12 8h.01"/>'),
  reloj:      SVG('<circle cx="12" cy="12" r="10"/><polyline points="12 6 12 12 16 14"/>'),
};

/* Accesos rápidos: viven en la cabecera, no al pie. Al fondo de una página
   de 9.000 px no los usaba nadie. Siempre a una nota o a un `.base`, nunca
   a una carpeta (pulsarlo crearía una nota vacía con su nombre). */
const ACCESOS = [
  { icono: ICONO.temario,    texto: "Temario",      destino: "📋 Temario" },
  { icono: ICONO.plan,       texto: "Plan",         destino: "📋 Temario#Plan de estudio" },
  { icono: ICONO.copiloto,   texto: "Copiloto",     destino: "02 - Recursos/Copiloto de auditoría - guía de uso" },
  { icono: ICONO.tools,      texto: "Herramientas", destino: "02 - Recursos/🛠️ Tools/Tools.base" },
  { icono: ICONO.biblioteca, texto: "Biblioteca",   destino: "02 - Recursos/Biblioteca/Librería.base" },
  { icono: ICONO.plantillas, texto: "Plantillas",   destino: "02 - Recursos/Templates/Plantillas.base" },
  { icono: ICONO.adr,        texto: "Decisiones",   destino: "02 - Recursos/Decisiones estructurales/Decisiones estructurales.base" },
  { icono: ICONO.readme,     texto: "README",       destino: "README" },
];

/* ── Utilidades (copiadas en los tres bloques: no comparten ámbito) ────── */

const esc = (s) => String(s).replace(/[&<>"]/g, (c) =>
  ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]));
const nf = new Intl.NumberFormat("es-ES", { maximumFractionDigits: 1 });
const enlace = (destino, html, cls = "") =>
  `<a class="internal-link ${cls}" href="${esc(destino)}" data-href="${esc(destino)}">${html}</a>`;

function fechaDe(p) {
  const v = p["Fecha de actualización"];
  if (!v) return null;
  if (typeof v.diff === "function") return v;
  const d = dv.date(String(v));
  return d && d.isValid ? d : null;
}

/* Animación de entrada solo en el PRIMER pintado de la sesión. Dataview
   reconstruye el bloque cada vez que cambia un fichero del vault, y repetir
   la entrada en cada refresco hacía que el panel parpadease sin motivo. */
window.__pkmHomeAnim = window.__pkmHomeAnim || {};
if (!window.__pkmHomeAnim.b1) {
  dv.container.classList.add("pkm-anim");
  window.__pkmHomeAnim.b1 = true;
}

/* Quita lo que el plugin Tasks cuelga al final (✅ 2026-07-31, prioridades,
   fechas de inicio…), el tachado de los saltados y la ruta tras el guion
   largo: "28 · Attacking… — `ruta` ✅ 2026-07-31" → "28 · Attacking…". */
function limpiar(texto) {
  return String(texto)
    .replace(/[✅➕🛫⏳📅🔁⏫🔼🔽⏬🆔⛔🏁][^\n]*$/u, "")
    .replace(/~~/g, "")
    .split(" — ")[0]
    .trim();
}

/* Una línea del plan de estudio a objeto. Todo menos la tarea es opcional:
   `- [/] Tarea [[bloque]] 🛫 2026-08-01 📅 2026-08-20 ⏫ [esfuerzo:: 8h] [hecho:: 40%]`   */
function parsearTarea(marca, resto) {
  const campo = (nombre) => {
    const m = resto.match(new RegExp("\\[" + nombre + "\\s*::\\s*([^\\]]+)\\]", "i"));
    return m ? m[1].trim() : null;
  };
  const fecha = (emoji) => {
    const m = resto.match(new RegExp(emoji + "\\s*(\\d{4}-\\d{2}-\\d{2})"));
    return m ? dv.date(m[1]) : null;
  };
  const vinculo = resto.match(/\[\[([^\]|]+)(?:\|[^\]]+)?\]\]/);

  const titulo = resto
    .replace(/\[\[[^\]]+\]\]/g, "")
    .replace(/\[[^\]:]+::[^\]]*\]/g, "")
    .replace(/[🛫📅⏳➕✅❌🔁]\s*\d{4}-\d{2}-\d{2}/g, "")
    .replace(/[🔺⏫🔼🔽⏬]/g, "")
    .replace(/\s{2,}/g, " ")
    .trim();

  const prioridad = /🔺|⏫/.test(resto) ? 3 : /🔼/.test(resto) ? 2 : /🔽|⏬/.test(resto) ? 1 : 0;
  const estado =
    marca === undefined ? "pendiente" :
    marca.toLowerCase() === "x" ? "hecha" :
    marca === "/" ? "curso" :
    marca === "-" ? "cancelada" : "pendiente";

  return {
    titulo,
    estado,
    prioridad,
    bloque: vinculo ? vinculo[1].trim() : null,
    inicio: fecha("🛫"),
    limite: fecha("📅"),
    esfuerzo: campo("esfuerzo"),
    /* Porcentaje ya hecho de una tarea a medias, acotado a 0-100. */
    hecho: (() => {
      const m = String(campo("hecho") ?? "").match(/([\d.]+)/);
      return m ? Math.max(0, Math.min(100, parseFloat(m[1]))) : null;
    })(),
    depende: campo("depende"),
    nota: campo("nota"),
  };
}

/* Lee el temario CRUDO y lo parsea a mano, no con `file.tasks`:
     · Obsidian normaliza el subpath de un heading y se come el `·`, que es
       justo lo que distingue "CPTS · Penetration Tester" de una sección
       auxiliar;
     · los saltados son ítems SIN casilla y Dataview no los indexa.
   Añadir un `## SIGLA · Nombre` al temario basta para que salga su anillo. */
/* Una celda del desglose: «Password Attacks (147) 24» o, si el módulo va
   partido, «Attacking Common Applications (113) 1/2 — *Setting the Stage →
   Servlet Containers*, 12/33 secc. — 12». Las horas son el último número.
   Un `✅` delante marca el módulo como estudiado: lo pone y lo quita el
   chip de la Home, y de ahí sale el avance de la semana. */
const MARCA_MOD = "✅";
function parsearCeldaModulos(celda) {
  return celda.split(" · ").map((parte, i) => {
    const limpia = parte.trim();
    const hecho = limpia.startsWith(MARCA_MOD);
    const m = limpia.replace(/^✅\s*/u, "").match(/^(.+?)\s*\((\d+)\)\s*(.*)$/);
    if (!m) return null;
    const resto = m[3];
    return {
      i, hecho,
      nombre: m[1].trim(),
      id: m[2],
      horas: Number((resto.match(/(\d+)\s*$/) || [])[1]) || null,
      parte: (resto.match(/^(\d+\/\d+)/) || [])[1] || null,
      tramo: (resto.match(/\*([^*]+)\*/) || [])[1] || null,
      secciones: (resto.match(/(\d+\/\d+)\s*(?:secc\.)?\s*—\s*\d+\s*$/) || [])[1] || null,
    };
  }).filter(Boolean);
}

function parsearTemario(crudo) {
  const secciones = [];
  const plan = [];
  const desglose = new Map();     // nº de semana -> [módulos]
  let actual = null;
  let enPlan = false;
  let nLinea = -1;

  for (const linea of crudo.split("\n")) {
    nLinea++;
    const encabezado = linea.match(/^##\s+(.+?)\s*$/);
    if (encabezado) {
      const titulo = encabezado[1].trim();
      const clave = titulo.toLowerCase();
      enPlan = clave === SECCION_PLAN;
      if (RESERVADAS.includes(clave)) { actual = null; continue; }

      const trozos = titulo.split("·").map((s) => s.trim());
      const esCertificacion = trozos.length > 1 && trozos[0].length > 0;
      actual = {
        sigla: esCertificacion ? trozos[0] : null,
        nombre: esCertificacion ? trozos.slice(1).join(" · ") : titulo,
        encabezado: titulo,
        desc: "",
        hechos: 0,
        saltados: 0,
        pendientes: [],
        modulos: [],              // todos, con sus rutas: los chips del plan
      };
      secciones.push(actual);
      continue;
    }

    /* Las tareas del plan se parsean aparte. Se guarda el número de línea:
       es lo que permite marcarlas desde la Home sin buscarlas por texto. */
    if (enPlan) {
      const tarea = linea.match(/^\s*[-*]\s+\[(.)\]\s*(.+)$/);
      if (tarea) { plan.push({ ...parsearTarea(tarea[1], tarea[2]), linea: nLinea }); continue; }
      /* Fila del `### Desglose por módulo`: | Sem | Fechas | Módulos | h |. */
      const fila = linea.match(/^\|\s*(\d+)\s*\|[^|]*\|([^|]+)\|/);
      if (fila) desglose.set(Number(fila[1]), parsearCeldaModulos(fila[2]));
      continue;
    }

    if (!actual) continue;

    const item = linea.match(/^\s*[-*]\s+(?:\[(.)\]\s*)?(.+)$/);
    if (item) {
      const marca = item[1];
      const texto = limpiar(item[2]);
      if (!texto) continue;
      /* Las rutas van entre backticks tras el guion largo; `limpiar` las
         quita del texto, así que se recogen antes. */
      const rutas = [...item[2].matchAll(/`([^`]+)`/g)].map((m) => m[1].trim()).filter((r) => r.includes("/"));
      const hecho = !!marca && marca.toLowerCase() === "x";
      actual.modulos.push({ texto, rutas, hecho, pendiente: !!marca && !hecho && marca !== "-" });
      if (marca === undefined || marca === "-") actual.saltados++;
      else if (marca.toLowerCase() === "x") actual.hechos++;
      else actual.pendientes.push(texto);
      continue;
    }

    const suelta = linea.trim();
    if (!actual.desc && suelta && !suelta.startsWith(">") && !suelta.startsWith("#")) {
      actual.desc = suelta;
    }
  }

  /* Color: el fijo si la sigla ya lo tenía; si no, el primero que no esté
     cogido. Solo se repite tono cuando se agota la paleta. */
  const usados = new Set();
  const certis = secciones.filter((x) => x.sigla);
  for (const s of certis) {
    const fijo = COLOR_FIJO[s.sigla.toUpperCase()];
    if (fijo) { s.accent = fijo; usados.add(fijo); }
  }
  let vuelta = 0;
  for (const s of certis.filter((x) => !x.accent)) {
    const libre = PALETA.find((c) => !usados.has(c));
    s.accent = libre || PALETA[vuelta++ % PALETA.length];
    usados.add(s.accent);
  }

  return {
    certis,
    auxiliares: secciones.filter((s) => !s.sigla),
    plan,
    desglose,
    modulos: secciones.reduce((n, s) => n + s.hechos + s.saltados + s.pendientes.length, 0),
  };
}

/* ── Del nombre de un módulo a su `.base` ────────────────────────────────
   El desglose nombra el módulo como HTB («AD Enumeration & Attacks») y la
   sección de la certi como el temario («13 · Active Directory Enumeration &
   Attacks — `Red Team/Active Directory/`»). Se casan por solape de tokens
   dentro de la MISMA certi (con 0,6 de umbral: medido el 2026-12-27, casan
   los 59 módulos del plan sin un solo falso positivo), y la ruta entre
   backticks se resuelve a la carpeta y de ahí a su `.base`, o al del
   ancestro más cercano que lo tenga (`Tools/07 - Wi-Fi/` no tiene índice
   propio: cae en `Tools.base`). */
const VACIAS_MOD = new Set("the of to and with for a an in on y de la el".split(" "));
const ALIAS_MOD = { ad: ["active", "directory"] };
function tokensModulo(s) {
  const out = [];
  for (let t of String(s).toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "").match(/[a-z0-9]+/g) || []) {
    if (VACIAS_MOD.has(t)) continue;
    if (ALIAS_MOD[t]) { out.push(...ALIAS_MOD[t]); continue; }
    t = t.replace(/(ing|ions|ion|es|s)$/, "");
    if (t.length > 1) out.push(t);
  }
  return out;
}
function casarModulo(nombre, candidatos) {
  const t = tokensModulo(nombre);
  let mejor = null;
  for (const c of candidatos) {
    c.tokens = c.tokens || tokensModulo(c.texto.replace(/^\d+\s*·\s*/, ""));
    const comunes = t.filter((x) => c.tokens.includes(x)).length;
    const s = comunes / Math.max(t.length, 1) - (c.tokens.length - comunes) * 0.01;
    if (!mejor || s > mejor.s) mejor = { s, c };
  }
  return mejor && mejor.s >= 0.6 ? mejor.c : null;
}
let CARPETAS = null;
function baseDeRuta(ruta) {
  CARPETAS = CARPETAS || app.vault.getAllLoadedFiles().filter((f) => f.children);
  const limpia = String(ruta).replace(/\/+$/, "");
  let c = CARPETAS.find((f) => f.path === limpia) || CARPETAS.find((f) => f.path.endsWith("/" + limpia));
  for (; c && c.path !== "/"; c = c.parent) {
    const b = c.children.find((f) => f.extension === "base");
    if (b) return b;
  }
  return null;
}

/* El temario se resuelve por `metadataCache` y NO por `dv.page()`: la Home se
   abre al arrancar y ahí el índice de Dataview todavía se está montando. Si
   la lectura sale vacía, se reintenta un par de veces antes de darla por
   buena (si no, los anillos salían a 0/0 un instante en cada arranque). */
async function leerTemario() {
  const archivo = app.metadataCache.getFirstLinkpathDest(TEMARIO, "");
  if (!archivo) return null;
  let resultado = null;
  for (let intento = 0; intento < 4; intento++) {
    resultado = parsearTemario(await app.vault.cachedRead(archivo));
    if (resultado.modulos > 0) return resultado;
    await new Promise((listo) => setTimeout(listo, 220));
  }
  return resultado;
}

/* Cabecera de sección: título en serif + ⓘ con la explicación larga (en el
   tooltip) + criterio en corto + acción. La sección pasa a ser una región
   con nombre: un lector de pantalla puede saltar entre ellas. */
function cabecera(destino, titulo, nota = "", accion = "", ayuda = "") {
  destino.setAttribute("role", "region");
  destino.setAttribute("aria-label", titulo);
  destino.insertAdjacentHTML("beforeend",
    `<div class="pkm-sh"><span class="pkm-sh-t" role="heading" aria-level="2">${esc(titulo)}</span>` +
    (ayuda ? `<span class="pkm-sh-i" role="img" tabindex="0" aria-label="${esc(ayuda)}">${ICONO.info}</span>` : "") +
    (nota ? `<span class="pkm-sh-n">${nota}</span>` : "") +
    (accion ? `<span class="pkm-sh-a">${accion}</span>` : "") + `</div>`);
}

try {
  const temario = await leerTemario();
  const hoy = HOY.startOf("day");
  const dias = (f) => (f ? Math.round(f.startOf("day").diff(hoy, "days").days) : null);

  /* ══ Plan de estudio: diagnóstico de cada tarea ═══════════════════════ */

  const siglas = temario ? temario.certis.map((c) => c.sigla) : [];
  const certDe = (titulo) => siglas.find((s) =>
    new RegExp("(^|[^A-Za-z0-9])" + s + "([^A-Za-z0-9]|$)").test(titulo)) || null;

  const AVANCE_DESDE = 50, AVANCE_HOLGURA = 25;
  const tareas = (temario ? temario.plan : []).map((t) => {
    const restan = dias(t.limite);
    const desdeInicio = dias(t.inicio);
    const viva = t.estado === "pendiente" || t.estado === "curso";

    /* Plazo consumido: 0 % el día de inicio, 100 % el día del límite. */
    let consumido = null;
    if (t.inicio && t.limite) {
      const total = t.limite.diff(t.inicio, "days").days;
      consumido = total > 0
        ? Math.max(0, Math.min(100, Math.round(((0 - desdeInicio) / total) * 100)))
        : (restan < 0 ? 100 : 0);
    }

    /* Avance. Si la semana tiene fila en el desglose, sale de los módulos
       marcados con `✅`, ponderados por sus horas oficiales: es lo que se
       marca desde los chips, y manda sobre un `[hecho:: %]` escrito a mano.
       Sin desglose (tareas sueltas), vale el campo. Una tarea cerrada es el
       100 % aunque no se marcaran sus módulos uno a uno. */
    const nSemana = (t.titulo.match(/^Semana\s+(\d+)/i) || [])[1] || null;
    const mods = (nSemana && temario?.desglose.get(Number(nSemana))) || [];
    let hecho = t.hecho, avanceDe = t.hecho !== null ? "campo" : null;
    if (mods.length) {
      const hTot = mods.reduce((n, m) => n + (m.horas || 0), 0);
      const hHechas = mods.reduce((n, m) => n + (m.hecho ? m.horas || 0 : 0), 0);
      hecho = t.estado === "hecha" ? 100
        : Math.round(hTot ? (hHechas / hTot) * 100 : (mods.filter((m) => m.hecho).length / mods.length) * 100);
      avanceDe = "modulos";
    }
    t = { ...t, hecho };

    /* El diagnóstico convierte la lista en un panel de control. Con `hecho`
       se compara el avance con el plazo gastado a partir de la mitad: antes
       no, porque el estudio no es lineal y daría falsas alarmas el lunes. */
    const conAvance = t.hecho !== null;
    let alerta = null, motivo = null;
    if (t.estado === "hecha" || t.estado === "cancelada") alerta = null;
    else if (restan !== null && restan < 0) alerta = "vencida";
    else if (t.depende) alerta = "bloqueada";
    else if (desdeInicio !== null && desdeInicio <= 0 && t.estado === "pendiente" && !(t.hecho > 0)) alerta = "sin arrancar";
    else if (consumido !== null && consumido >= 60 && t.estado === "pendiente" && !conAvance) alerta = "en riesgo";
    else if (consumido !== null && conAvance && consumido >= AVANCE_DESDE && consumido - t.hecho >= AVANCE_HOLGURA) {
      alerta = "en riesgo";
      motivo = `Avance ${t.hecho} % con el ${consumido} % del plazo gastado`;
    }

    /* «Tensa»: viva, sin alerta y con el 85 % del plazo gastado. No cambia el
       diagnóstico, solo el color de la barra: antes una tarea que vencía hoy
       salía con la barra llena… y verde. */
    const tensa = viva && !alerta && consumido !== null && consumido >= 85;

    const sigla = certDe(t.titulo);
    const corto = t.titulo
      .replace(/^Semana\s+\d+\s*·\s*/i, "")
      .replace(sigla ? new RegExp("^" + sigla + "\\s*·\\s*") : /^$/, "");

    return { ...t, restan, desdeInicio, consumido, alerta, motivo, viva, tensa, sigla, nSemana, corto, avanceDe };
  });

  const accentDe = (sigla) => (temario?.certis.find((c) => c.sigla === sigla) || {}).accent || "teal";
  const totalSemanas = tareas.filter((t) => t.nSemana).length;

  /* Módulos de cada semana, del desglose, casados con su línea del temario
     y resueltos a su `.base`. Así cada módulo de una tarea es clicable, no
     solo el bloque principal que lleva el `[[wikilink]]` de la línea. */
  for (const t of tareas) {
    const lista = (t.nSemana && temario?.desglose.get(Number(t.nSemana))) || [];
    const certi = temario?.certis.find((c) => c.sigla === t.sigla);
    t.modulos = lista.map((m) => {
      const linea = certi ? casarModulo(m.nombre, certi.modulos) : null;
      const bases = linea ? linea.rutas.map(baseDeRuta).filter(Boolean) : [];
      let unicas = [...new Map(bases.map((b) => [b.path, b])).values()];
      /* Módulo repartido en varias carpetas y partido entre semanas: manda
         la carpeta que nombra el tramo («WebSocket Attacks + Skills» abre
         WebSockets, no DNS Rebinding). */
      if (unicas.length > 1 && m.tramo) {
        const tt = tokensModulo(m.tramo);
        const i = unicas.findIndex((b) => tokensModulo(b.basename).some((x) => tt.includes(x)));
        if (i > 0) unicas = [unicas[i], ...unicas.filter((_, j) => j !== i)];
      }
      return { ...m, linea: linea ? linea.texto : null, base: unicas[0] || null, otras: unicas.slice(1) };
    });
  }

  /* La tarea de «esta semana»: la que tiene hoy dentro de su ventana; si no
     hay ninguna viva, la siguiente pendiente por fecha de inicio. */
  const porInicio = [...tareas].filter((t) => t.inicio).sort((a, b) => a.inicio.ts - b.inicio.ts);
  const actual =
    porInicio.find((t) => t.viva && t.desdeInicio <= 0 && t.restan >= 0) ||
    porInicio.find((t) => t.viva && t.desdeInicio > 0) || null;

  /* ══ Cabecera: marca, métricas, buscador y accesos ════════════════════ */

  const paginas = dv.pages().where((p) => p.file.path !== YO);
  const totalNotas = paginas.length;
  const conArea = paginas.where((p) => p.Area).length;
  const tocadas7 = paginas.where((p) => {
    const f = fechaDe(p);
    return f && hoy.diff(f.startOf("day"), "days").days <= 6;
  }).length;
  const pctIndexadas = totalNotas ? Math.round((conArea / totalNotas) * 100) : 0;

  const fechaLarga = HOY.toFormat("cccc d 'de' LLLL");
  const ojo = [fechaLarga];
  if (actual && actual.nSemana) ojo.push(`semana ${actual.nSemana} de ${totalSemanas} del plan`);

  const hero = dv.container.createDiv({ cls: "pkm-hero" });
  hero.insertAdjacentHTML("beforeend", `
<div class="pkm-hero-mesh"></div>
<div class="pkm-hero-grid"></div>
<div class="pkm-hero-head">
<div class="pkm-hero-copy">
<div class="pkm-eyebrow">${esc(ojo.join(" · "))}</div>
<div class="pkm-title" role="heading" aria-level="1">Todo lo que sé, a dos clics</div>
<p class="pkm-tagline">Notas atómicas de referencia profesional para pentesting y bug bounty. Escritas para ejecutar, no para aprobar un examen.</p>
</div>
<div class="pkm-stats">
<div class="pkm-stat" role="group" aria-label="${nf.format(totalNotas)} notas indexadas por Dataview: todo el vault menos esta Home"><b>${nf.format(totalNotas)}</b><span>notas</span></div>
<div class="pkm-stat" role="group" aria-label="${nf.format(tocadas7)} notas con la Fecha de actualización en los últimos 7 días"><b>${tocadas7 ? "+" + nf.format(tocadas7) : "0"}</b><span>tocadas en 7 días</span></div>
<div class="pkm-stat" role="group" aria-label="${pctIndexadas} % de las notas llevan Area y salen en el .base de su sub-tema; el resto solo se encuentra buscando o por enlace"><b>${pctIndexadas} %</b><span>en un índice .base</span></div>
</div>
</div>`);

  /* ── Buscador «Ir a una nota» ─────────────────────────────────────────
     Busca por TOKENS con BM25 sobre nombre (peso 3), `Descripción` y
     etiquetas (peso 1): «kerberoasting con rubeus sin levantar alertas»
     encuentra la nota aunque ninguna contenga esa frase. NO lee el cuerpo a
     propósito: es «ir a una nota» y responde al instante. La pregunta «¿qué
     pruebo aquí?» vive en el copiloto de auditoría, no aquí.
     Teclado: ↑ ↓ para moverse, Intro abre (Ctrl+Intro en pestaña nueva),
     Esc limpia, y `/` enfoca la caja desde la vista de lectura. */

  const sinAcentos = (s) => s.normalize("NFD").replace(/[\u0300-\u036f]/g, "");
  const PARE = new Set("a al ante con contra de del desde el en entre la las lo los o para por que se si sin so su sus un una unas unos y e u como".split(" "));
  const raiz = (t) => (t.length > 4 ? t.replace(/(es|s)$/, "") : t);
  const tokenizar = (s) => (sinAcentos(String(s).toLowerCase()).match(/[a-z0-9]+/g) || [])
    .filter((t) => t.length > 1 && !PARE.has(t))
    .map(raiz);

  const indice = paginas.map((p) => {
    let tagsArr = [];
    try { const r = p.file.tags; tagsArr = r && r.array ? r.array() : Array.from(r || []); } catch (e) {}
    const tags = tagsArr.join(" ").replace(/[#/_-]/g, " ");
    const tagsNorm = tagsArr.map((t) => sinAcentos(String(t).replace(/^#/, "").toLowerCase()));
    const tf = new Map();
    const sumar = (texto, peso) => {
      for (const t of tokenizar(texto)) tf.set(t, (tf.get(t) || 0) + peso);
    };
    sumar(p.file.name, 3);
    sumar(String(p["Descripción"] ?? ""), 1);
    sumar(tags, 1);
    return {
      n: p.file.name,
      d: String(p["Descripción"] ?? ""),
      ruta: p.file.path,
      carpeta: p.file.folder,
      tags: tagsNorm,
      tf,
      len: [...tf.values()].reduce((a, b) => a + b, 0) || 1,
    };
  }).array();

  const df = new Map();
  for (const x of indice) for (const t of x.tf.keys()) df.set(t, (df.get(t) || 0) + 1);
  const N = indice.length || 1;
  const lenMedia = indice.reduce((a, x) => a + x.len, 0) / N;
  /* Vocabulario por frecuencia: para completar la palabra a medio escribir. */
  const vocab = [...df.entries()].sort((a, b) => b[1] - a[1]).map(([t]) => t);

  /* Sinónimos del dominio, atados al eje que los representa. «kerberoasting
     sin alertas» ponía primero una nota de alertas de Kismet: «alertas» es
     más raro que «kerberoasting» y el IDF lo premiaba. Con los grupos,
     «alertas» también casa con detección, evasión, OPSEC… y una nota con
     `Tipo/Deteccion` cuenta como que lo cumple. */
  const GRUPOS = [
    { tipo: "tipo/deteccion", t: "alerta alertar deteccion detectar detecta evasion evadir evade opsec sigilo sigiloso ruido telemetria edr siem caza hunting stealth" },
    { tipo: "tipo/defensa", t: "defensa defender mitigacion mitigar prevencion prevenir hardening endurecer bastionado remediacion" },
    { tipo: "tipo/arsenal", t: "arsenal herramienta tool tooling" },
    { tipo: "tipo/playbook", t: "playbook procedimiento metodologia checklist" },
    { tipo: "tipo/introduccion", t: "introduccion intro fundamento basico empezar" },
  ].map((g) => ({ tipo: g.tipo, set: new Set(g.t.split(" ").map(raiz)) }));

  const bm25 = (x, t) => {
    const f = x.tf.get(t);
    if (!f) return 0;
    const n = df.get(t) || 1;
    const idf = Math.log(1 + (N - n + 0.5) / (n + 0.5));
    return idf * (f * 2.2) / (f + 1.2 * (0.25 + 0.75 * x.len / lenMedia));
  };

  /* La consulta se parte en GRUPOS: un término y sus variantes (sinónimos a
     0,45, palabras que empiezan igual a 0,6 si es la última y aún la estás
     escribiendo). Cada grupo aporta su mejor variante, y el total se
     multiplica por la fracción de grupos que casan: una nota que cubre toda
     la consulta gana a otra que solo cubre su término más raro. */
  function analizar(crudo) {
    const filtros = [], libres = [];
    for (const w of crudo.split(/\s+/).filter(Boolean)) {
      if (w.startsWith("#") && w.length > 1) filtros.push(sinAcentos(w.slice(1).toLowerCase()));
      else libres.push(w);
    }
    const terminos = [...new Set(tokenizar(libres.join(" ")))];
    const escribiendo = libres.length && !/\s$/.test(crudo);
    const grupos = terminos.map((t, i) => {
      const variantes = [{ t, w: 1 }];
      const g = GRUPOS.find((x) => x.set.has(t));
      if (g) for (const o of g.set) if (o !== t) variantes.push({ t: o, w: 0.45, sinonimo: true });
      if (escribiendo && i === terminos.length - 1 && t.length >= 3) {
        let n = 0;
        for (const v of vocab) {
          if (v !== t && v.startsWith(t)) { variantes.push({ t: v, w: 0.6 }); if (++n >= 12) break; }
        }
      }
      return { variantes, tipo: g ? g.tipo : null };
    });
    return { grupos, filtros, palabras: libres.filter((w) => w.length > 1 && !PARE.has(sinAcentos(w.toLowerCase()))) };
  }
  const pasaFiltros = (x, filtros) => filtros.every((f) => x.tags.some((tg) => tg.startsWith(f) || tg.includes("/" + f)));
  /* Un grupo que casa por su término (o por cómo empieza) vale 1; por un
     sinónimo, 0,5; sin casar, pero con la etiqueta `Tipo/` de su eje, 0,5.
     El bonus del eje solo se suma si la nota casa ALGÚN término literal:
     si no, «evasion edr» devolvía cualquier nota de detección (la de
     alertas de Kismet incluida) con la consulta entera «cubierta». */
  /* Si la consulta trae un TEMA (un término que no es de ningún eje, como
     «kerberoasting»), los términos de eje («alertas») son modificadores:
     pesan 0,6 y el bonus exige casar el tema. Si no, «kerberoasting sin
     alertas» seguía poniendo la nota de alertas de Kismet en segundo lugar. */
  function puntuar(x, grupos) {
    const hayTema = grupos.some((g) => !g.tipo);
    let s = 0, credito = 0, literal = false;
    const ejes = new Set();
    for (const g of grupos) {
      if (g.tipo) ejes.add(g.tipo);
      let mejor = 0;
      for (const v of g.variantes) mejor = Math.max(mejor, bm25(x, v.t) * v.w);
      const lit = g.variantes.some((v) => !v.sinonimo && x.tf.has(v.t));
      if (mejor > 0) {
        s += g.tipo && hayTema ? mejor * 0.6 : mejor;
        credito += lit ? 1 : 0.5;
        if (lit && (!hayTema || !g.tipo)) literal = true;
      } else if (g.tipo && x.tags.includes(g.tipo)) credito += 0.5;
    }
    if (!s) return 0;
    if (literal) for (const e of ejes) if (x.tags.includes(e)) s += 2.5;
    return s * Math.pow(Math.min(1, credito / grupos.length), 1.5);
  }

  function resaltar(texto, palabras) {
    const limpio = esc(texto);
    if (!palabras.length) return limpio;
    const patron = palabras.map((p) => esc(p).replace(/[.*+?^${}()|[\]\\]/g, "\\$&")).join("|");
    return limpio.replace(new RegExp("(" + patron + ")", "gi"), "<mark>$1</mark>");
  }

  /* Migas: las DOS carpetas más cercanas a la nota, sin los `NN - `. Las dos
     primeras daban «Recursos › 🛠️ Tools» para las 300 notas de arsenal y
     «Red Team › Hacking web» para 600: no distinguían nada. */
  const migas = (carpeta) => String(carpeta || "").split("/").slice(-2)
    .map((c) => c.replace(/^\d+\s*-\s*/, "")).filter(Boolean).join(" › ");

  /* Ids únicos por pintado: puede haber dos Home abiertas y un id repetido
     rompe `aria-controls` / `aria-activedescendant`. */
  const UID = "pkm" + Math.random().toString(36).slice(2, 8);

  const caja = hero.createDiv({ cls: "pkm-search" });
  caja.insertAdjacentHTML("beforeend", `<span class="pkm-search-icon">${ICONO.buscar}</span>`);
  const input = caja.createEl("input", {
    attr: {
      type: "text",
      placeholder: "Ir a una nota — nombre, descripción o etiqueta entre " + nf.format(indice.length),
      spellcheck: "false",
      "aria-label": "Buscar una nota. Palabras en cualquier orden; #etiqueta filtra. Flechas para moverte, Intro abre, Control Intro en pestaña nueva, Escape limpia",
      role: "combobox",
      "aria-autocomplete": "list",
      "aria-expanded": "false",
      "aria-controls": UID + "-res",
    },
  });
  const contador = caja.createSpan({ cls: "pkm-search-count", attr: { "aria-live": "polite" } });
  caja.insertAdjacentHTML("beforeend", `<kbd class="pkm-kbd" aria-hidden="true">/</kbd>`);
  const salida = hero.createDiv({ cls: "pkm-results", attr: { id: UID + "-res", role: "listbox", "aria-label": "Resultados" } });

  /* La consulta sobrevive al refresco de Dataview: si cambia un fichero
     mientras escribes, el bloque se reconstruye y antes perdías lo tecleado. */
  const K_Q = "pkm-home:q", K_FOCO = "pkm-home:q-foco";
  let activo = -1;

  const marcarActivo = (i) => {
    const filas = [...salida.querySelectorAll(".pkm-result")];
    filas.forEach((el, j) => { el.classList.toggle("is-active", j === i); el.setAttribute("aria-selected", String(j === i)); });
    activo = i;
    if (filas[i]) { filas[i].scrollIntoView({ block: "nearest" }); input.setAttribute("aria-activedescendant", filas[i].id); }
    else input.removeAttribute("aria-activedescendant");
  };

  const fila = (x, i, palabras) => {
    const a = salida.createEl("a", {
      cls: "internal-link pkm-result",
      href: x.ruta,
      attr: { "data-href": x.ruta, role: "option", id: `${UID}-r${i}`, "aria-selected": "false" },
    });
    a.insertAdjacentHTML("beforeend",
      '<span class="pkm-result-name">' + resaltar(x.n, palabras) + "</span>" +
      '<span class="pkm-result-path">' + esc(migas(x.carpeta)) + "</span>" +
      '<span class="pkm-result-desc">' + resaltar(x.d || x.carpeta, palabras) + "</span>");
    a.addEventListener("mousemove", () => { if (activo !== i) marcarActivo(i); });
  };
  const abrir = (abierta) => input.setAttribute("aria-expanded", String(abierta));

  /* Con la caja vacía y el foco dentro, lo último que abriste: es lo que
     más se busca, y antes la caja vacía no ofrecía nada. */
  function recientes() {
    salida.empty();
    contador.setText("");
    const porRuta = new Map(indice.map((x) => [x.ruta, x]));
    /* Lo último abierto y, si no llega a seis (la lista de Obsidian guarda
       diez rutas y mete temporales y la propia Home), lo último editado. */
    const rutas = (app.workspace.getLastOpenFiles?.() || []).filter((r) => r !== YO && porRuta.has(r));
    if (rutas.length < 6) {
      const editadas = app.vault.getMarkdownFiles().filter((f) => f.path !== YO && porRuta.has(f.path))
        .sort((a, b) => b.stat.mtime - a.stat.mtime).slice(0, 12).map((f) => f.path);
      for (const r of editadas) if (rutas.length < 6 && !rutas.includes(r)) rutas.push(r);
    }
    const ultimas = rutas.slice(0, 6).map((r) => porRuta.get(r));
    if (!ultimas.length) { abrir(false); return; }
    salida.createDiv({ cls: "pkm-results-h", text: "Abiertas o editadas hace poco" });
    ultimas.forEach((x, i) => fila(x, i, []));
    salida.createDiv({ cls: "pkm-results-pie", text: "Escribe para buscar · #etiqueta filtra (#tipo/playbook, #active-directory) · ↑ ↓ Intro" });
    abrir(true);
    marcarActivo(-1);
  }

  function buscar() {
    const crudo = input.value.trim();
    sessionStorage.setItem(K_Q, input.value);
    salida.empty();
    contador.setText("");
    activo = -1;
    caja.classList.toggle("has-q", crudo.length >= 2);
    if (crudo.length < 2) {
      if (document.activeElement === input && !crudo) recientes(); else abrir(false);
      return;
    }

    const { grupos, filtros, palabras } = analizar(input.value);
    if (!grupos.length && !filtros.length) { abrir(false); return; }

    const candidatas = filtros.length ? indice.filter((x) => pasaFiltros(x, filtros)) : indice;
    const hit = (grupos.length
      ? candidatas.map((x) => ({ x, s: puntuar(x, grupos) })).filter((r) => r.s > 0)
      : candidatas.map((x) => ({ x, s: 0 })))
      .sort((a, b) => b.s - a.s || a.x.n.localeCompare(b.x.n));

    contador.setText(nf.format(hit.length) + (hit.length === 1 ? " nota" : " notas"));
    abrir(true);

    if (!hit.length) {
      salida.createDiv({ cls: "pkm-search-empty", text: "Ninguna nota coincide con «" + crudo + "»" + (filtros.length ? " con esas etiquetas." : ".") });
      return;
    }
    hit.slice(0, 12).forEach(({ x }, i) => fila(x, i, palabras));
    if (hit.length > 12) {
      salida.createDiv({ cls: "pkm-search-empty", text: "…y " + nf.format(hit.length - 12) + " más. Afina la búsqueda o filtra con #etiqueta." });
    }
    marcarActivo(0);
  }

  let temporizador;
  input.addEventListener("input", () => {
    clearTimeout(temporizador);
    temporizador = setTimeout(buscar, 90);
  });
  input.addEventListener("focus", () => {
    sessionStorage.setItem(K_FOCO, "1");
    if (!input.value.trim()) recientes();
  });
  /* El blur espera un instante: si no, el clic en una «reciente» vaciaba
     la lista antes de llegar al enlace. */
  input.addEventListener("blur", () => {
    sessionStorage.removeItem(K_FOCO);
    setTimeout(() => { if (!input.value.trim() && document.activeElement !== input) { salida.empty(); abrir(false); } }, 180);
  });
  input.addEventListener("keydown", (ev) => {
    ev.stopPropagation();                               // que no lo coja el editor
    const filas = [...salida.querySelectorAll(".pkm-result")];
    if (ev.key === "ArrowDown" && filas.length) {
      ev.preventDefault();
      marcarActivo(Math.min(activo + 1, filas.length - 1));
    } else if (ev.key === "ArrowUp" && filas.length) {
      ev.preventDefault();
      marcarActivo(Math.max(activo - 1, 0));
    } else if (ev.key === "Enter") {
      const el = filas[activo >= 0 ? activo : 0];
      if (!el) return;
      ev.preventDefault();
      app.workspace.openLinkText(el.dataset.href, YO, ev.ctrlKey || ev.metaKey ? "tab" : false);
    } else if (ev.key === "Escape") {
      ev.preventDefault();
      input.value = "";
      buscar();
      input.blur();
    }
  });

  const previo = sessionStorage.getItem(K_Q);
  if (previo) { input.value = previo; buscar(); }
  if (sessionStorage.getItem(K_FOCO)) {
    setTimeout(() => { input.focus(); input.setSelectionRange(input.value.length, input.value.length); }, 0);
  }

  /* `/` enfoca el buscador. Solo en la vista de LECTURA y sin foco en un
     campo editable: en Live Preview el `/` tiene que llegar al editor. Se
     registra una sola vez por ventana (el bloque se repinta a menudo). */
  if (window.__pkmHomeTecla) window.removeEventListener("keydown", window.__pkmHomeTecla, true);
  window.__pkmHomeTecla = (ev) => {
    if (!["/", "?"].includes(ev.key) || ev.ctrlKey || ev.metaKey || ev.altKey) return;
    const t = ev.target;
    if (t && (t.isContentEditable || /^(INPUT|TEXTAREA|SELECT)$/.test(t.tagName))) return;
    const vista = app.workspace.activeLeaf?.view;
    if (!vista || vista.file?.path !== YO || vista.getMode?.() !== "preview") return;
    const visible = (sel) => [...document.querySelectorAll(sel)].find((e) => e.getBoundingClientRect().width > 0);
    if (ev.key === "?") {
      const btn = visible(".home .pkm-guia-btn");
      if (!btn) return;
      ev.preventDefault();
      btn.click();
      return;
    }
    const caja = visible(".home .pkm-search input");
    if (!caja) return;
    ev.preventDefault();
    caja.focus();
    caja.select();
  };
  window.addEventListener("keydown", window.__pkmHomeTecla, true);

  hero.insertAdjacentHTML("beforeend",
    `<nav class="pkm-quick" aria-label="Accesos rápidos">` +
    ACCESOS.map((a) => enlace(a.destino, a.icono + `<span>${esc(a.texto)}</span>`, "pkm-chip")).join("") +
    `<button type="button" class="pkm-chip pkm-guia-btn" aria-expanded="false" aria-controls="${UID}-guia" aria-label="Cómo leer este panel (tecla ?)">${ICONO.ayuda}<span>Cómo se lee</span></button>` +
    `</nav>`);

  /* ── Guía «Cómo leer este panel» ───────────────────────────────────────
     Plegada por defecto (se mira una vez), con su estado en localStorage.
     Atajos, el código de colores y de dónde sale cada dato: lo que antes
     solo se sabía leyendo el código o la skill. */
  const guia = hero.createDiv({ cls: "pkm-guia", attr: { id: UID + "-guia", role: "region", "aria-label": "Cómo leer este panel" } });
  guia.innerHTML = `
<div class="pkm-guia-col"><b>Teclado</b><ul>
<li><kbd>/</kbd> enfoca el buscador · <kbd>?</kbd> abre y cierra esta guía (vista de lectura)</li>
<li><kbd>↑</kbd> <kbd>↓</kbd> recorren los resultados · <kbd>Intro</kbd> abre · <kbd>Ctrl</kbd>+<kbd>Intro</kbd> en pestaña nueva · <kbd>Esc</kbd> limpia</li>
<li>En el buscador, las palabras van en cualquier orden y <code>#etiqueta</code> filtra: <code>#tipo/playbook ssti</code></li>
<li><kbd>Tab</kbd> llega a los círculos de estado; <kbd>Intro</kbd> o <kbd>Espacio</kbd> los cambian</li>
</ul></div>
<div class="pkm-guia-col"><b>Colores y estados</b><ul>
<li>Círculo: <span class="pkm-guia-dot" data-e="pend"></span> pendiente · <span class="pkm-guia-dot" data-e="curso"></span> en progreso · <span class="pkm-guia-dot" data-e="hecha"></span> hecha. Pulsarlo cicla y reescribe el temario</li>
<li><span class="pkm-guia-sw" data-tono="mal"></span> vencida · <span class="pkm-guia-sw" data-tono="aviso"></span> sin arrancar, en riesgo o plazo tenso (≥ 85 %) · <span class="pkm-guia-sw" data-tono="curso"></span> en progreso · <span class="pkm-guia-sw" data-tono="ok"></span> a tiempo</li>
<li>Cada certificación tiene su color fijo, el mismo en anillos, fases y chips</li>
<li>Casi todo lleva tooltip: pasa el ratón por un número, una barra o un ⓘ</li>
</ul></div>
<div class="pkm-guia-col"><b>De dónde sale cada dato</b><ul>
<li><b>Ahora, Hoja de ruta, Certificaciones</b>: <code>📋 Temario</code> (casillas, «Plan de estudio» y su «Desglose por módulo»)</li>
<li><b>Cobertura de los ejes</b>: las etiquetas <code>Tipo/</code> de cada nota, sobre los sub-temas de Red Team, Blue Team y Redes</li>
<li><b>Actividad</b>: el campo <code>Fecha de actualización</code></li>
<li><b>Salud del vault</b>: el frontmatter, los enlaces y la sección «Deuda conocida» del temario</li>
</ul></div>`;
  const btnGuia = hero.querySelector(".pkm-guia-btn");
  const K_GUIA = "pkm-home:guia";
  const ponerGuia = (o) => {
    guia.classList.toggle("is-open", o);
    guia.hidden = !o;
    btnGuia.setAttribute("aria-expanded", String(o));
    btnGuia.classList.toggle("is-active", o);
  };
  ponerGuia(localStorage.getItem(K_GUIA) === "1");
  btnGuia.addEventListener("click", (ev) => {
    ev.preventDefault();
    const o = !guia.classList.contains("is-open");
    ponerGuia(o);
    localStorage.setItem(K_GUIA, o ? "1" : "0");
  });

  if (!temario) {
    dv.container.insertAdjacentHTML("beforeend",
      `<div class="pkm-section"><div class="dataview-error-box">No encuentro <b>${esc(TEMARIO)}</b>. El plan y el progreso salen de esa nota.</div></div>`);
  } else {
    /* ══ Ahora ══════════════════════════════════════════════════════════ */

    const PRIO = { 3: "alta", 2: "media", 1: "baja" };
    const ESTADOS = {
      pendiente: ["Pendiente", "pend"],
      curso: ["En progreso", "curso"],
      hecha: ["Hecha", "hecha"],
      cancelada: ["Cancelada", "cancel"],
    };
    const plazoVivoDe = (t) =>
      t.restan === null ? "sin fecha"
      : t.restan < 0 ? `${Math.abs(t.restan)} d de retraso`
      : t.restan === 0 ? "vence hoy"
      : t.restan === 1 ? "vence mañana"
      : `en ${t.restan} d`;
    const plazoDe = (t) =>
      t.estado === "hecha" ? "hecha" : t.estado === "cancelada" ? "cancelada" : plazoVivoDe(t);
    const ventana = (t) => (t.inicio && t.limite)
      ? `${t.inicio.setLocale("es").toFormat("d LLL")} – ${t.limite.setLocale("es").toFormat("d LLL")}`
      : "";

    /* Atributos de una tarea clicable: el círculo cicla su estado y
       reescribe la línea del temario (ver «Marcar desde la Home»). */
    const attrsTarea = (t) => {
      const [, clase] = ESTADOS[t.estado];
      return `data-estado="${clase}" data-estado-nombre="${t.estado}" data-linea="${t.linea}"` +
        (t.nSemana ? ` data-semana="${t.nSemana}"` : "") +
        (t.alerta ? ` data-alerta="${t.alerta}"` : "") + (t.tensa ? ` data-tensa="1"` : "");
    };
    /* El círculo dice su estado y lo que hará el clic: sin eso, ciclar
       pendiente → en progreso → hecha era adivinar. */
    const SIGUIENTE_ETQ = { pendiente: "en progreso", curso: "hecha", hecha: "pendiente", cancelada: "pendiente" };
    const ayudaCirculo = (estado) =>
      `${ESTADOS[estado][0]} · pulsa para pasarla a «${SIGUIENTE_ETQ[estado]}» (reescribe la línea del temario)`;
    const circulo = (t) =>
      `<span class="pkm-tarea-estado" role="button" tabindex="0" aria-label="${esc(ayudaCirculo(t.estado))}"></span>`;
    const siglaChip = (t) => t.sigla
      ? `<span class="pkm-sigla" data-accent="${accentDe(t.sigla)}">${esc(t.sigla)}</span>` : "";
    const titular = (t, texto) => t.bloque ? enlace(t.bloque, esc(texto)) : esc(texto);

    /* Chip de módulo: abre el `.base` del módulo; el tooltip dice las horas
       oficiales, la parte que entra esa semana y el id de HTB. */
    const ayudaModulo = (m) => [
      m.nombre,
      m.horas ? `${m.horas} h oficiales esta semana` : null,
      m.parte ? `parte ${m.parte}${m.tramo ? ": " + m.tramo : ""}${m.secciones ? ` (${m.secciones} secciones)` : ""}` : null,
      `módulo ${m.id} de HTB Academy`,
      m.base ? `abre ${m.base.basename}` + (m.otras.length ? ` (también ${m.otras.map((b) => b.basename).join(", ")})` : "")
        : "sin .base en el vault: revisa su ruta en el temario",
    ].filter(Boolean).join(" · ");
    /* Cada chip lleva dos controles: la casilla marca el módulo como
       estudiado (escribe `✅` en el desglose) y el nombre abre su `.base`.
       En una tarea cerrada todos salen marcados: cerrarla es darlos por
       estudiados, y el círculo los marca o desmarca a la vez. */
    const ayudaCasilla = (m, hecho) => `${m.nombre}: ${hecho ? "estudiado. Pulsa para desmarcarlo" : "pendiente. Pulsa para marcarlo como estudiado"}` +
      `${m.horas ? ` (${m.horas} h del avance de la semana)` : ""}`;
    const chipModulo = (t, m) => {
      const hecho = m.hecho || t.estado === "hecha";
      const dentro = `<span class="pkm-mod-n">${esc(m.nombre)}</span>` +
        (m.parte ? `<small>${esc(m.parte)}</small>` : "") + (m.horas ? `<em>${m.horas} h</em>` : "");
      const casilla = `<button class="pkm-mod-ck" type="button" role="checkbox" aria-checked="${hecho}" aria-label="${esc(ayudaCasilla(m, hecho))}">${ICONO.check}</button>`;
      const nombre = m.base
        ? `<a class="internal-link pkm-mod-a" href="${esc(m.base.path)}" data-href="${esc(m.base.path)}" aria-label="${esc(ayudaModulo(m))}">${dentro}</a>`
        : `<span class="pkm-mod-a" role="img" aria-label="${esc(ayudaModulo(m))}">${dentro}</span>`;
      return `<span class="pkm-mod${m.base ? "" : " is-sin"}" data-mod="${t.nSemana}:${m.i}" data-h="${m.horas || 0}" data-hecho="${hecho ? 1 : 0}">${casilla}${nombre}</span>`;
    };
    const chipsModulos = (t) => t.modulos?.length
      ? `<div class="pkm-mods" data-accent="${accentDe(t.sigla)}" role="group" aria-label="Módulos de la semana: marca la casilla al terminar cada uno">${t.modulos.map((m) => chipModulo(t, m)).join("")}</div>` : "";

    /* Fila de la lista completa (y versión mini para las listas de «Ahora»). */
    const pintarFila = (t, mini = false) => {
      const marcas = [];
      if (t.alerta) marcas.push(`<span class="pkm-tag" data-a="${t.alerta}">${t.alerta}</span>`);
      if (!mini && PRIO[t.prioridad]) marcas.push(`<span class="pkm-tag" data-p="${PRIO[t.prioridad]}">${PRIO[t.prioridad]}</span>`);
      if (!mini && t.esfuerzo) {
        const avance = t.hecho && t.estado !== "hecha" ? ` · ${t.hecho} %` : "";
        marcas.push(`<span class="pkm-tag" data-i="1">${esc(t.esfuerzo)}${avance}</span>`);
      }
      const pie = [];
      if (t.motivo) pie.push(esc(t.motivo));
      if (t.depende) pie.push(`<b>Depende de:</b> ${esc(t.depende)}`);
      if (t.nota) pie.push(esc(t.nota));
      const etiqueta = t.nSemana ? `<span class="pkm-tarea-n">S${t.nSemana}</span>` : "";

      return `<div class="pkm-tarea${mini ? " pkm-tarea--mini" : ""}" ${attrsTarea(t)}>
${circulo(t)}
<div class="pkm-tarea-cuerpo">
<div class="pkm-tarea-top">${etiqueta}${mini ? "" : siglaChip(t)}<span class="pkm-tarea-titulo">${titular(t, t.corto)}</span>${marcas.join("")}</div>
${chipsModulos(t)}
${!mini && t.consumido !== null ? `<div class="pkm-tarea-barra"><div class="pkm-tarea-fill" style="width:${t.consumido}%"></div></div>` : ""}
${!mini && pie.length ? `<div class="pkm-tarea-pie">${pie.join(" · ")}</div>` : ""}
</div>
<span class="pkm-tarea-plazo" data-vivo="${esc(plazoVivoDe(t))}">${plazoDe(t)}</span>
</div>`;
    };

    /* Indicadores globales del plan. */
    const vivas = tareas.filter((t) => t.viva);
    const cuenta = (f) => tareas.filter(f).length;
    const enCurso = cuenta((t) => t.estado === "curso");
    const vencidas = cuenta((t) => t.alerta === "vencida");
    const cerradas = cuenta((t) => t.estado === "hecha" || t.estado === "cancelada");
    const horasDe = (t) => {
      const m = String(t.esfuerzo ?? "").match(/([\d.]+)\s*h/i);
      return m ? parseFloat(m[1]) : 0;
    };
    /* Carga: el esfuerzo menos la parte `hecho`, redondeado al final. */
    const horas = vivas.reduce((n, t) => n + horasDe(t) * (1 - (t.hecho ?? 0) / 100), 0);

    const ultimo = tareas.filter((t) => t.limite).map((t) => t.limite).sort((a, b) => b.ts - a.ts)[0];
    const restante = (t) => horasDe(t) * (1 - (t.hecho ?? 0) / 100);
    const tonoDe = (necesario, plan) => necesario === null || !plan ? "info"
      : necesario > plan * 1.15 ? "mal" : necesario > plan ? "aviso" : "ok";
    const fmtFecha = (f, conAño = false) => f ? f.setLocale("es").toFormat(conAño ? "d LLL yyyy" : "d LLL").replace(".", "") : "—";

    /* ── Sub-planes: una fase por certificación ───────────────────────────
       El plan es una cadena CPTS → COAE → CWEE y el total («termina el 13
       de junio») no decía cuánto quedaba de la certi en curso. Cada fase
       son sus semanas (`Semana N · SIGLA`), con su fin, sus horas y el ritmo
       que pide. La PROYECCIÓN supone que estudias al ritmo que el propio
       plan reparte en esa fase: arranca hoy (o al empezar la fase, o cuando
       acabaría la anterior) y consume lo que queda. Así un retraso en CPTS
       se ve arrastrado a COAE y CWEE, que es lo que pasaría de verdad. */
    const ordenSiglas = [];
    for (const t of porInicio) if (t.nSemana && t.sigla && !ordenSiglas.includes(t.sigla)) ordenSiglas.push(t.sigla);
    let finPrevio = null;
    const fasesPlan = ordenSiglas.map((sigla, i) => {
      const ts = tareas.filter((t) => t.sigla === sigla && t.nSemana);
      const ini = ts.map((t) => t.inicio).filter(Boolean).sort((a, b) => a.ts - b.ts)[0] || null;
      const fin = ts.map((t) => t.limite).filter(Boolean).sort((a, b) => b.ts - a.ts)[0] || null;
      const vivasF = ts.filter((t) => t.viva);
      const horasTot = ts.reduce((n, t) => n + horasDe(t), 0);
      const horasQuedan = vivasF.reduce((n, t) => n + restante(t), 0);
      const ritmoPlanF = ts.length ? horasTot / ts.length : 0;
      const diasQuedan = fin ? dias(fin) : null;
      const semQuedan = diasQuedan !== null && diasQuedan >= 0 ? Math.max(1, (diasQuedan + 1) / 7) : null;
      const ritmoNec = semQuedan ? horasQuedan / semQuedan : null;
      let arranque = hoy;
      if (ini && ini.startOf("day") > arranque) arranque = ini.startOf("day");
      if (finPrevio && finPrevio.plus({ days: 1 }) > arranque) arranque = finPrevio.plus({ days: 1 });
      const proyeccion = !vivasF.length ? null
        : horasQuedan > 0 && ritmoPlanF > 0 ? arranque.plus({ days: Math.ceil((horasQuedan / ritmoPlanF) * 7) - 1 }) : arranque;
      finPrevio = proyeccion;
      const desvio = proyeccion && fin ? Math.round(proyeccion.diff(fin.startOf("day"), "days").days) : 0;
      const estado = !vivasF.length ? "hecha" : ini && dias(ini) > 0 ? "pendiente" : "curso";
      const nums = ts.map((t) => Number(t.nSemana));
      return {
        sigla, n: i + 1, ini, fin, estado, accent: accentDe(sigla),
        semanas: ts.length, cerradas: ts.length - vivasF.length,
        desde: Math.min(...nums), hasta: Math.max(...nums),
        horasTot, horasQuedan, ritmoPlanF, ritmoNec, diasQuedan, proyeccion, desvio,
        tono: tonoDe(ritmoNec, ritmoPlanF),
      };
    });
    const faseActual = fasesPlan.find((f) => f.sigla === actual?.sigla) || fasesPlan.find((f) => f.estado !== "hecha") || null;
    const faseDe = (sigla) => fasesPlan.find((f) => f.sigla === sigla) || null;

    const secA = dv.container.createDiv({ cls: "pkm-section", attr: { style: "--i:1" } });
    const anclaPlan = TEMARIO + "#Plan de estudio";
    cabecera(secA, "Ahora",
      actual ? `${esc(ventana(actual))} · pulsa el círculo de una tarea para cambiar su estado` : "sin tarea en la ventana de hoy",
      enlace(anclaPlan, "editar el plan", "pkm-link"),
      "La semana del plan que contiene hoy (o la siguiente si no hay ninguna viva), con un chip por módulo que abre su .base. " +
      "Debajo, lo atrasado, lo que llevas en paralelo y lo que viene después. A la derecha, los indicadores de la fase en curso y el plan por fases: " +
      "cuánto queda de cada certificación y cuándo acabarías al ritmo que reparte el plan. Todo sale de «Plan de estudio» en el temario.");

    const rejillaA = secA.createDiv({ cls: "pkm-now" });

    /* Tarjeta foco: la tarea de esta semana. */
    let foco;
    if (actual) {
      const t = actual;
      const origen = t.avanceDe === "modulos"
        ? "Avance calculado de los módulos marcados: horas oficiales de los estudiados entre las de la semana"
        : "Avance declarado en la línea del plan con [hecho:: %]";
      const avance = t.hecho !== null
        ? `<div class="pkm-meter-row" data-k="avance" aria-label="${esc(origen)}. A partir de la mitad del plazo, si va 25 puntos o más por detrás del plazo gastado, la tarea sale en riesgo"><span class="pkm-meter-l">Avance</span><div class="pkm-meter-bar"><i style="width:${t.hecho}%"></i></div><span class="pkm-meter-v">${t.hecho} %</span></div>`
        : `<div class="pkm-meter-hint">Sin dato de avance: añade <code>[hecho:: 40%]</code> a la línea del plan y la Home lo compara con el plazo.</div>`;
      /* Con chips de módulo, el «bloque» sobra en la meta: el título ya lo
         enlaza y cada módulo lleva el suyo. */
      const meta = [t.esfuerzo ? esc(t.esfuerzo.replace(/(\d)\s*h\b/i, "$1 h")) + " oficiales" : null, PRIO[t.prioridad] ? "prioridad " + PRIO[t.prioridad] : null,
        t.bloque && !t.modulos?.length ? "bloque " + enlace(t.bloque, esc(t.bloque.replace(/\.base$/i, "")), "pkm-link") : null,
        t.modulos?.length ? `${t.modulos.length} módulo${t.modulos.length === 1 ? "" : "s"}` : null].filter(Boolean);
      foco = `<div class="pkm-focus" ${attrsTarea(t)} data-accent="${accentDe(t.sigla)}">
<div class="pkm-focus-top">${circulo(t)}<span class="pkm-focus-kicker">${t.desdeInicio > 0 ? "La siguiente" : "Esta semana"}${t.nSemana ? ` · semana ${t.nSemana} de ${totalSemanas}` : ""}</span>${siglaChip(t)}${t.alerta ? `<span class="pkm-tag" data-a="${t.alerta}">${t.alerta}</span>` : ""}</div>
<div class="pkm-focus-title">${titular(t, t.corto)}</div>
<div class="pkm-focus-meta">${meta.join(" · ")}</div>
${chipsModulos(t)}
<div class="pkm-meter">
<div class="pkm-meter-row" data-k="plazo" aria-label="${esc(`Plazo gastado: ${t.consumido ?? 0} % del tramo ${ventana(t)}. Verde a tiempo, ámbar si aprieta (85 %) o va en riesgo, rojo si venció`)}"><span class="pkm-meter-l">Plazo</span><div class="pkm-meter-bar"><i style="width:${t.consumido ?? 0}%"></i></div><span class="pkm-meter-v pkm-tarea-plazo" data-vivo="${esc(plazoVivoDe(t))}">${plazoDe(t)}</span></div>
${avance}
</div>
${t.motivo ? `<div class="pkm-focus-note">${esc(t.motivo)}</div>` : ""}
</div>`;
    } else {
      foco = `<div class="pkm-focus pkm-focus--vacio"><div class="pkm-focus-kicker">Esta semana</div><div class="pkm-focus-title">Nada planificado para hoy</div><div class="pkm-focus-meta">Añade una tarea con fechas bajo <code>## Plan de estudio</code>.</div></div>`;
    }

    /* Listas cortas bajo el foco: lo que arde y lo que va en paralelo. */
    const atrasadas = vivas.filter((t) => t.alerta === "vencida" && t !== actual)
      .sort((a, b) => a.restan - b.restan);
    const paralelo = vivas.filter((t) => t.estado === "curso" && t !== actual && t.alerta !== "vencida");
    const siguiente = porInicio.find((t) => t.viva && t !== actual && !paralelo.includes(t) && !atrasadas.includes(t)
      && actual && t.inicio.ts > actual.inicio.ts);
    const grupo = (titulo, lista, tono) => lista.length
      ? `<div class="pkm-now-group" data-tono="${tono}"><div class="pkm-now-gt">${titulo}<span>${lista.length}</span></div>${lista.map((t) => pintarFila(t, true)).join("")}</div>` : "";

    const listas = grupo("Atrasadas", atrasadas, "mal") + grupo("En paralelo", paralelo, "curso") +
      grupo("Después", siguiente ? [siguiente] : [], "info");

    /* Cada indicador lleva en el tooltip QUÉ cuenta y CÓMO se calcula: un
       «33 h» suelto no dice si es mucho ni de dónde sale. */
    const kpi = (n, t, tono, sub, ayuda) =>
      `<div class="pkm-kpi" data-tono="${tono}" role="group" aria-label="${esc(ayuda)}"><span class="pkm-kpi-n">${n}</span><span class="pkm-kpi-t">${t}</span>${sub ? `<span class="pkm-kpi-s">${sub}</span>` : ""}</div>`;
    const h1 = (x) => nf.format(Math.round(x * 10) / 10);
    const F = faseActual;
    const kpisHtml = [
      kpi(vencidas, vencidas === 1 ? "vencida" : "vencidas", vencidas ? "mal" : "ok", "",
        `${vencidas} tarea${vencidas === 1 ? "" : "s"} viva${vencidas === 1 ? "" : "s"} con el límite ya pasado. Ciérralas con el círculo, reprográmalas en el temario o declara lo hecho con [hecho:: %]`),
      kpi(enCurso, "en progreso", "curso", "",
        `Tareas marcadas [/] en el plan. Más de una a la vez suele querer decir que alguna se ha quedado a medias`),
      F ? kpi(nf.format(Math.round(F.horasQuedan)) + " h", `por delante en ${esc(F.sigla)}`, "info",
        `de ${nf.format(Math.round(horas))} h en todo el plan`,
        `Horas oficiales de HTB que quedan en las semanas vivas de ${F.sigla}, descontando la parte declarada con [hecho:: %]. Todo el plan: ${nf.format(Math.round(horas))} h`)
        : kpi(nf.format(Math.round(horas)) + " h", "por delante", "info", "", "Horas oficiales de HTB que quedan en las tareas vivas del plan"),
      F ? kpi(F.ritmoNec !== null ? h1(F.ritmoNec) + " h" : "—", `por semana para cerrar ${esc(F.sigla)}`, F.tono,
        `el plan reparte ${h1(F.ritmoPlanF)} h`,
        `Lo que queda de ${F.sigla} (${nf.format(Math.round(F.horasQuedan))} h) entre las semanas que faltan hasta su último límite (${fmtFecha(F.fin)}). Ámbar si supera lo que reparte el plan, rojo si lo supera en más de un 15 %`)
        : "",
    ].join("");

    /* Plan por fases: una barra segmentada (ancho = semanas, relleno =
       semanas cerradas) y una fila por certi con su fin, lo que queda y la
       proyección al ritmo del plan. Sustituye a la barra única del plan. */
    const filaFase = (f) => {
      const proy = f.estado === "hecha" ? `<span class="pkm-fase-proy" data-tono="ok">cerrada</span>`
        : f.desvio > 0 ? `<span class="pkm-fase-proy" data-tono="${f.desvio > 7 ? "mal" : "aviso"}">al ritmo del plan, ~${fmtFecha(f.proyeccion)} (+${f.desvio} d)</span>`
        : `<span class="pkm-fase-proy" data-tono="ok">en plazo al ritmo del plan</span>`;
      const cuando = f.estado === "pendiente"
        ? `empieza el ${fmtFecha(f.ini)} · ${nf.format(Math.round(f.horasTot))} h en ${f.semanas} semanas`
        : f.estado === "hecha" ? `${f.semanas} semanas · ${nf.format(Math.round(f.horasTot))} h`
        : `termina el ${fmtFecha(f.fin)} · ${f.diasQuedan >= 0 ? `quedan ${f.diasQuedan} d` : `venció hace ${-f.diasQuedan} d`} · ${nf.format(Math.round(f.horasQuedan))} h`;
      const ayuda = `Fase ${f.n} · ${f.sigla}: semanas ${f.desde}-${f.hasta}, del ${fmtFecha(f.ini)} al ${fmtFecha(f.fin, true)}. ` +
        `${f.cerradas} de ${f.semanas} semanas cerradas, ${nf.format(Math.round(f.horasQuedan))} de ${nf.format(Math.round(f.horasTot))} h por delante. ` +
        (f.estado === "hecha" ? "" : `La proyección supone ${h1(f.ritmoPlanF)} h por semana (lo que reparte el plan en esta fase) y arrastra el retraso de la fase anterior.`);
      return `<div class="pkm-fase" data-accent="${f.accent}" data-estado="${f.estado}"${f === F ? ' data-actual="1"' : ""} role="listitem" aria-label="${esc(ayuda)}">
<span class="pkm-sigla" data-accent="${f.accent}">${esc(f.sigla)}</span>
<span class="pkm-fase-main">${esc(cuando)}</span>
<span class="pkm-fase-n">${f.cerradas}/${f.semanas}</span>
${proy}
</div>`;
    };
    const barraFases = fasesPlan.map((f) =>
      `<span class="pkm-fases-seg" data-accent="${f.accent}" style="flex:${f.semanas}"><i style="width:${f.semanas ? Math.round((f.cerradas / f.semanas) * 100) : 0}%"></i></span>`).join("");
    const fasesHtml = fasesPlan.length ? `<div class="pkm-fases">
<div class="pkm-fases-top"><span>Plan por fases</span><b>${cerradas} de ${tareas.length} tareas cerradas</b></div>
<div class="pkm-fases-bar" role="img" aria-label="${esc(fasesPlan.map((f) => `${f.sigla}: ${f.cerradas} de ${f.semanas} semanas`).join(" · "))}">${barraFases}</div>
<div class="pkm-fases-list" role="list">${fasesPlan.map(filaFase).join("")}</div>
<div class="pkm-fases-pie">plan completo: termina el ${esc(fmtFecha(ultimo, true))}${ultimo ? ` · quedan ${nf.format(dias(ultimo))} días` : ""}</div>
</div>` : "";

    rejillaA.insertAdjacentHTML("beforeend", `
<div class="pkm-now-main">${foco}${listas ? `<div class="pkm-now-lists">${listas}</div>` : ""}</div>
<div class="pkm-now-side">
<div class="pkm-kpis">${kpisHtml}</div>
${fasesHtml}
</div>`);

    /* ══ Hoja de ruta: el plan entero en una franja ════════════════════
       Sustituye a la lista de 28 filas (~2.800 px, la mitad del panel) en la
       que 23 eran semanas futuras con la barra vacía: cero información. La
       lista completa sigue debajo, plegada, para editar y marcar. */

    const enRuta = porInicio.filter((t) => t.limite);
    const secR = dv.container.createDiv({ cls: "pkm-section", attr: { style: "--i:2" } });
    cabecera(secR, "Hoja de ruta",
      `${tareas.length} tareas · ${cerradas} cerradas · ${vencidas} vencida${vencidas === 1 ? "" : "s"}`, "",
      "El plan entero en una franja: arriba las fases (una por certificación), en medio un tramo por semana coloreado por su estado y la marca de hoy. " +
      "El tooltip de cada tramo lista sus módulos con las horas oficiales de HTB. «Todas las tareas» despliega la lista completa para marcar y editar.");

    if (enRuta.length) {
      const t0 = enRuta[0].inicio.startOf("day");
      const t1 = enRuta.map((t) => t.limite).sort((a, b) => b.ts - a.ts)[0].startOf("day").plus({ days: 1 });
      const span = t1.diff(t0, "days").days || 1;
      const pos = (f) => Math.max(0, Math.min(100, (f.startOf("day").diff(t0, "days").days / span) * 100));

      /* Fases: tramos consecutivos de la misma certificación, cortados si
         hay un hueco de más de una semana entre dos tareas. */
      const fases = [];
      for (const t of enRuta) {
        const f = fases[fases.length - 1];
        const hueco = f ? t.inicio.diff(f.fin, "days").days : 0;
        if (f && f.sigla === t.sigla && hueco <= 8) { f.fin = t.limite; f.n++; }
        else fases.push({ sigla: t.sigla, ini: t.inicio, fin: t.limite, n: 1 });
      }
      /* Una fase de una semana mide ~3 % y la sigla no cabe: si a su derecha
         hay hueco hasta la siguiente fase, la etiqueta se desborda en vez de
         quedarse en «CP…». */
      const htmlFases = fases.map((f, i) => {
        const l = pos(f.ini), w = pos(f.fin.plus({ days: 1 })) - l;
        const sig = fases[i + 1] ? pos(fases[i + 1].ini) : 100;
        const libre = w < 6 && sig - l >= 6 ? ' data-libre="1"' : "";
        const fp = faseDe(f.sigla);
        const ayuda = `${f.sigla || "—"}: ${fmtFecha(f.ini)} → ${fmtFecha(f.fin, true)}, ${f.n} semana${f.n === 1 ? "" : "s"}` +
          (fp && f.n > 1 ? ` · fase ${fp.n} del plan, ${nf.format(Math.round(fp.horasTot))} h` : "");
        return `<span class="pkm-rm-phase" data-accent="${accentDe(f.sigla)}"${libre} style="left:${l}%;width:${w}%" aria-label="${esc(ayuda)}">${esc(f.sigla || "—")}<em>${f.n > 1 ? f.n + " sem." : ""}</em></span>`;
      }).join("");

      const htmlSegs = enRuta.map((t) => {
        const l = pos(t.inicio), w = pos(t.limite.plus({ days: 1 })) - l;
        const mods = t.modulos?.length ? " · " + t.modulos.map((m) => `${m.nombre}${m.parte ? " " + m.parte : ""} ${m.horas ?? "?"} h`).join(", ") : "";
        const etq = `${t.titulo} · ${ventana(t)} · ${plazoDe(t)}${mods}`;
        const a = `class="pkm-rm-seg" ${attrsTarea(t)} style="left:${l}%;width:${w}%" aria-label="${esc(etq)}"`;
        return t.bloque
          ? `<a ${a.replace('class="pkm-rm-seg"', 'class="internal-link pkm-rm-seg"')} href="${esc(t.bloque)}" data-href="${esc(t.bloque)}"></a>`
          : `<span ${a}></span>`;
      }).join("");

      /* Marcas de mes: el día 1 de cada mes dentro del tramo. */
      /* Enero lleva el año entero: «ene 27» se leía como «27 de enero» (el
         `''yy` de Luxon no escapa la comilla, la come). */
      const etqMes = (m) => m.setLocale("es").toFormat("LLL").replace(".", "") + (m.month === 1 ? " " + m.year : "");
      const meses = [];
      const primerMes = t0.startOf("month").plus({ months: 1 });
      if (pos(primerMes) > 6) meses.push(`<span class="pkm-rm-month" style="left:0%">${esc(etqMes(t0))}</span>`);
      for (let m = primerMes; m < t1; m = m.plus({ months: 1 })) {
        meses.push(`<span class="pkm-rm-month" style="left:${pos(m)}%">${esc(etqMes(m))}</span>`);
      }
      const hoyPos = hoy >= t0 && hoy < t1 ? pos(hoy.plus({ hours: 12 })) : null;

      secR.insertAdjacentHTML("beforeend", `
<div class="pkm-rm">
<div class="pkm-rm-phases">${htmlFases}</div>
<div class="pkm-rm-track">${htmlSegs}${hoyPos !== null ? `<span class="pkm-rm-today" style="left:${hoyPos}%"><em>hoy</em></span>` : ""}</div>
<div class="pkm-rm-months">${meses.join("")}</div>
<div class="pkm-rm-legend"><span data-l="hecha">hecha</span><span data-l="curso">en progreso</span><span data-l="vencida">vencida</span><span data-l="pend">pendiente</span><span class="pkm-rm-hint">cada tramo es una semana · pasa el ratón para ver sus módulos, pulsa para abrir su bloque</span></div>
</div>`);
    }

    /* Lista completa, plegada: vivas por urgencia y las cerradas al final
       (atenuadas, para poder revertir un clic accidental). */
    const peso = { vencida: 0, "sin arrancar": 1, "en riesgo": 2 };
    const ordenVivas = [...vivas].sort((a, b) => {
      /* `?? 8`: una alerta fuera de `peso` («bloqueada») daría NaN. */
      const pa = peso[a.alerta] ?? 8, pb = peso[b.alerta] ?? 8;
      if (pa !== pb) return pa - pb;
      if (a.restan === null) return 1;
      if (b.restan === null) return -1;
      return a.restan - b.restan;
    });
    const ultimasCerradas = tareas.filter((t) => t.estado === "hecha" || t.estado === "cancelada").slice(-4);

    const kFold = "pkm-home:fold:plan";
    const abierto = localStorage.getItem(kFold) === "1";
    const fold = secR.createDiv({ cls: "pkm-fold" + (abierto ? " is-open" : "") });
    const btnFold = fold.createEl("button", { cls: "pkm-fold-btn", attr: { type: "button", "aria-expanded": String(abierto), "aria-controls": UID + "-plan" } });
    btnFold.innerHTML = ICONO.chevron + `<span>Todas las tareas</span><em>${vivas.length} vivas · ${cerradas} cerradas</em>`;
    btnFold.addEventListener("click", () => {
      const o = !fold.classList.contains("is-open");
      fold.classList.toggle("is-open", o);
      btnFold.setAttribute("aria-expanded", String(o));
      localStorage.setItem(kFold, o ? "1" : "0");
    });
    const cuerpoFold = fold.createDiv({ cls: "pkm-fold-body", attr: { id: UID + "-plan" } });
    cuerpoFold.insertAdjacentHTML("beforeend",
      `<div class="pkm-tareas">${ordenVivas.map((t) => pintarFila(t)).join("")}${ultimasCerradas.map((t) => pintarFila(t)).join("")}</div>` +
      `<div class="pkm-plan-pie"><button class="pkm-btn" type="button">${ICONO.mas}<span>Nueva tarea</span></button><span class="pkm-plan-nota">Se añade al final de <code>## Plan de estudio</code> y se abre para que la edites</span></div>`);

    /* ── Marcar desde la Home ──────────────────────────────────────────────
       Dos controles escriben en el temario, siempre con `vault.process` (lee
       y escribe de forma atómica: si el temario está abierto, no se pisan
       los cambios):
       · el círculo cicla pendiente → en progreso → hecha → pendiente;
       · la casilla de cada chip marca un módulo como estudiado (`✅` delante
         del módulo en su fila del desglose).
       Los dos van de acuerdo: cerrar una tarea marca todos sus módulos y
       reabrirla desde «hecha» los desmarca; marcar uno la pone en progreso,
       marcar el último la cierra y desmarcar en una cerrada la reabre. Al
       cerrar se pone la fecha `✅`, como hace el plugin Tasks. La tarea se
       localiza por NÚMERO DE LÍNEA y se comprueba que siga siendo una tarea;
       la fila del desglose, por su número de semana dentro del desglose. */
    const SIMBOLO = { pendiente: " ", curso: "/", hecha: "x", cancelada: "-" };
    const CLASE = { pendiente: "pend", curso: "curso", hecha: "hecha", cancelada: "cancel" };
    const SIGUIENTE = { pendiente: "curso", curso: "hecha", hecha: "pendiente", cancelada: "pendiente" };
    const estadoTras = (previo, k, n) =>
      previo === "cancelada" ? previo : k === n ? "hecha" : k > 0 ? "curso" : previo === "hecha" ? "pendiente" : previo;

    const conEstado = (l, estado, hoyISO) => {
      l = l.replace(/^(\s*[-*]\s+\[)(.)(\])/, `$1${SIMBOLO[estado]}$3`);
      l = l.replace(/\s*✅\s*\d{4}-\d{2}-\d{2}/g, "");
      return estado === "hecha" ? l.trimEnd() + " ✅ " + hoyISO : l;
    };
    /* `marcas` es { posición del módulo en la celda: estudiado }. Solo se
       tocan esas posiciones; si la fila no aparece o no tiene tantos
       módulos, no se escribe nada. */
    const conMarcas = (lineas, semana, marcas) => {
      let enDesglose = false;
      const fila = new RegExp(`^\\|\\s*${semana}\\s*\\|`);
      for (let i = 0; i < lineas.length; i++) {
        if (/^#{2,3}\s/.test(lineas[i])) enDesglose = /^###\s+desglose/i.test(lineas[i]);
        if (!enDesglose || !fila.test(lineas[i])) continue;
        const celdas = lineas[i].split("|");
        if (celdas.length < 5) return false;
        const partes = celdas[3].split(" · ");
        if (Object.keys(marcas).some((j) => Number(j) >= partes.length)) return false;
        celdas[3] = " " + partes.map((p, j) => {
          if (!(j in marcas)) return p.trim();
          const limpia = p.trim().replace(/^✅\s*/u, "");
          return marcas[j] ? `${MARCA_MOD} ${limpia}` : limpia;
        }).join(" · ") + " ";
        lineas[i] = celdas.join("|");
        return true;
      }
      return false;
    };
    async function escribir(nLinea, estado, semana, marcas) {
      const archivo = app.metadataCache.getFirstLinkpathDest(TEMARIO, "");
      if (!archivo) throw new Error("sin temario");
      const hoyISO = dv.luxon.DateTime.now().toFormat("yyyy-MM-dd");
      let ok = true;
      await app.vault.process(archivo, (contenido) => {
        const lineas = contenido.split("\n");
        const l = lineas[nLinea];
        if (!l || !/^\s*[-*]\s+\[.\]/.test(l)) { ok = false; return contenido; }   // se movió: no tocar
        if (marcas && !conMarcas(lineas, semana, marcas)) { ok = false; return contenido; }
        if (estado) lineas[nLinea] = conEstado(l, estado, hoyISO);
        return lineas.join("\n");
      });
      if (!ok) throw new Error("el temario cambió por debajo");
    }

    /* Pintado optimista: Dataview reconstruye el bloque en su propio ciclo
       (`refreshInterval`, 2500 ms) y esperar a que vuelva dejaba cada clic
       sin respuesta. Se repintan en el acto TODAS las vistas de esa tarea
       (foco, lista y franja) y, si la escritura falla, vuelven atrás. */
    const pintarEstado = (nLinea, estado, restaurar) => {
      for (const el of dv.container.querySelectorAll(`[data-linea="${nLinea}"]`)) {
        el.dataset.estadoNombre = estado;
        el.dataset.estado = CLASE[estado];
        el.querySelector(".pkm-tarea-estado")?.setAttribute("aria-label", ayudaCirculo(estado));
        const plazo = el.querySelector(".pkm-tarea-plazo");
        if (!plazo) continue;
        if (restaurar !== undefined) { plazo.textContent = restaurar; continue; }
        plazo.textContent = estado === "hecha" ? "hecha" : estado === "cancelada" ? "cancelada" : plazo.dataset.vivo || plazo.textContent;
      }
    };
    /* La misma semana sale en la tarjeta foco y en la lista: se lee una vez
       por módulo y se repintan todas sus copias, con el avance de la tarjeta. */
    const marcasDe = (semana) => {
      const out = {};
      for (const c of dv.container.querySelectorAll(`[data-mod^="${semana}:"]`)) out[c.dataset.mod.split(":")[1]] = c.dataset.hecho === "1";
      return out;
    };
    const pintarMarcas = (semana, marcas) => {
      let tot = 0, hechas = 0;
      const vistos = new Set();
      for (const c of dv.container.querySelectorAll(`[data-mod^="${semana}:"]`)) {
        const i = c.dataset.mod.split(":")[1];
        const h = i in marcas ? !!marcas[i] : c.dataset.hecho === "1";
        c.dataset.hecho = h ? "1" : "0";
        const ck = c.querySelector(".pkm-mod-ck");
        ck?.setAttribute("aria-checked", String(h));
        ck?.setAttribute("aria-label", ayudaCasilla({ nombre: c.querySelector(".pkm-mod-n")?.textContent || "", horas: Number(c.dataset.h) }, h));
        if (vistos.has(i)) continue;
        vistos.add(i);
        tot += Number(c.dataset.h) || 0;
        hechas += h ? Number(c.dataset.h) || 0 : 0;
      }
      const pct = tot ? Math.round((hechas / tot) * 100) : 0;
      for (const r of dv.container.querySelectorAll(`.pkm-focus[data-semana="${semana}"] .pkm-meter-row[data-k="avance"]`)) {
        const barra = r.querySelector(".pkm-meter-bar i");
        if (barra) barra.style.width = pct + "%";
        const v = r.querySelector(".pkm-meter-v");
        if (v) v.textContent = pct + " %";
      }
    };

    for (const marca of dv.container.querySelectorAll(".pkm-tarea-estado")) {
      const accion = async (ev) => {
        ev.preventDefault();
        ev.stopPropagation();
        const fila = ev.currentTarget.closest("[data-linea]");
        const nLinea = Number(fila?.dataset.linea);
        if (!fila || Number.isNaN(nLinea)) return;
        const previo = fila.dataset.estadoNombre;
        const siguiente = SIGUIENTE[previo] ?? "pendiente";
        const textoPrevio = fila.querySelector(".pkm-tarea-plazo")?.textContent;
        const semana = fila.dataset.semana;
        const antes = semana ? marcasDe(semana) : {};
        const todas = (v) => Object.fromEntries(Object.keys(antes).map((i) => [i, v]));
        const marcas = !Object.keys(antes).length ? null
          : siguiente === "hecha" ? todas(true) : previo === "hecha" ? todas(false) : null;
        pintarEstado(nLinea, siguiente);
        if (marcas) pintarMarcas(semana, marcas);
        try {
          await escribir(nLinea, siguiente, semana, marcas);
          app.workspace.trigger("dataview:refresh-views");
        } catch (e) {
          pintarEstado(nLinea, previo, textoPrevio);
          if (marcas) pintarMarcas(semana, antes);
        }
      };
      marca.addEventListener("click", accion);
      marca.addEventListener("keydown", (ev) => { if (ev.key === "Enter" || ev.key === " ") accion(ev); });
    }

    /* Casilla de módulo. Se escribe el estado de TODOS los módulos de la
       semana tal como se ven: en una tarea cerrada salen marcados aunque el
       desglose no lo diga, y desmarcar uno tiene que dejar los demás. */
    for (const ck of dv.container.querySelectorAll(".pkm-mod-ck")) {
      ck.addEventListener("click", async (ev) => {
        ev.preventDefault();
        ev.stopPropagation();
        const chip = ev.currentTarget.closest("[data-mod]");
        const fila = chip?.closest("[data-linea]");
        const nLinea = Number(fila?.dataset.linea);
        if (!chip || !fila || Number.isNaN(nLinea)) return;
        const [semana, i] = chip.dataset.mod.split(":");
        const previo = fila.dataset.estadoNombre;
        const antes = marcasDe(semana);
        const despues = { ...antes, [i]: chip.dataset.hecho !== "1" };
        const k = Object.values(despues).filter(Boolean).length;
        const nuevo = estadoTras(previo, k, Object.keys(despues).length);
        const textoPrevio = fila.querySelector(".pkm-tarea-plazo")?.textContent;
        pintarMarcas(semana, despues);
        if (nuevo !== previo) pintarEstado(nLinea, nuevo);
        try {
          await escribir(nLinea, nuevo !== previo ? nuevo : null, semana, despues);
          app.workspace.trigger("dataview:refresh-views");
        } catch (e) {
          pintarMarcas(semana, antes);
          if (nuevo !== previo) pintarEstado(nLinea, previo, textoPrevio);
        }
      });
    }

    /* Nueva tarea: plantilla al final de la sección y el temario abierto con
       el placeholder ya seleccionado. Un formulario aquí sería más vistoso y
       bastante más frágil: esto deja el control en el editor. El cursor
       reintenta 12 veces cada 60 ms porque `openLinkText` resuelve antes de
       que el editor esté montado. */
    cuerpoFold.querySelector(".pkm-btn")?.addEventListener("click", async () => {
      const archivo = app.metadataCache.getFirstLinkpathDest(TEMARIO, "");
      if (!archivo) return;
      const dentroDe = dv.luxon.DateTime.now().plus({ days: 7 }).toFormat("yyyy-MM-dd");
      const hoyISO = dv.luxon.DateTime.now().toFormat("yyyy-MM-dd");
      const PREFIJO = "- [ ] ";
      const PLACEHOLDER = "Tarea nueva";
      let lineaNueva = -1;
      await app.vault.process(archivo, (contenido) => {
        const lineas = contenido.split("\n");
        let corte = lineas.length;
        let dentro = false;
        for (let i = 0; i < lineas.length; i++) {
          if (/^##\s+/.test(lineas[i])) dentro = lineas[i].toLowerCase().includes(SECCION_PLAN);
          else if (dentro && /^\s*[-*]\s+\[.\]/.test(lineas[i])) corte = i + 1;
        }
        lineaNueva = corte;
        lineas.splice(corte, 0, `${PREFIJO}${PLACEHOLDER} 🛫 ${hoyISO} 📅 ${dentroDe} [esfuerzo:: 4h]`);
        return lineas.join("\n");
      });
      await app.workspace.openLinkText(TEMARIO + "#Plan de estudio", "", false);
      for (let intento = 0; intento < 12; intento++) {
        const editor = app.workspace.activeEditor?.editor;
        if (editor && editor.getLine(lineaNueva)?.includes(PLACEHOLDER)) {
          editor.setSelection(
            { line: lineaNueva, ch: PREFIJO.length },
            { line: lineaNueva, ch: PREFIJO.length + PLACEHOLDER.length });
          editor.scrollIntoView(
            { from: { line: lineaNueva, ch: 0 }, to: { line: lineaNueva, ch: 0 } }, true);
          editor.focus();
          break;
        }
        await new Promise((listo) => setTimeout(listo, 60));
      }
    });

    /* ══ Certificaciones · un anillo por cada `## SIGLA · Nombre` ═════════
       El anillo mide NOTAS EXTRAÍDAS del temario, no estudio: CPTS sale al
       100 % mientras se estudia. Por eso la certi de la tarea de esta semana
       lleva la marca «en estudio»: así las dos ideas no se contradicen. */

    const secC = dv.container.createDiv({ cls: "pkm-section", attr: { style: "--i:3" } });
    const pendientesTotal = temario.certis.reduce((n, c) => n + c.pendientes.length, 0);
    cabecera(secC, "Certificaciones",
      `notas extraídas por módulo del temario · ${pendientesTotal} módulo${pendientesTotal === 1 ? "" : "s"} sin marcar`,
      enlace(TEMARIO, "abrir el temario", "pkm-link"),
      "Un anillo por cada «## SIGLA · Nombre» del temario. Mide NOTAS EXTRAÍDAS (casillas marcadas), no estudio: por eso CPTS sale al 100 % mientras la estudias. " +
      "La línea de abajo dice su fase en el plan. Los módulos saltados (tachados, sin casilla) no cuentan. «Siguiente en el temario» lista los primeros pendientes de cada certificación.");

    const R = 26;
    const C = 2 * Math.PI * R;
    const siglaActual = actual?.sigla || null;
    const tiles = temario.certis.map((c) => {
      const total = c.hechos + c.pendientes.length;            // los saltados no entran
      const pct = total ? Math.round((c.hechos / total) * 100) : 0;
      const offset = (C * (1 - pct / 100)).toFixed(1);
      const estado = c.sigla === siglaActual ? ["estudio", "en estudio"]
        : total && c.hechos >= total ? ["completa", "completa"]
        : c.hechos ? ["curso", "en curso"] : ["vacia", "sin empezar"];
      /* Si la certi tiene fase en el plan, el tile lo dice: el anillo mide
         notas extraídas y la fase dice cuándo toca estudiarla. */
      const fp = faseDe(c.sigla);
      const plan = !fp ? "" : fp.estado === "hecha" ? `fase ${fp.n} · cerrada`
        : fp.estado === "curso" ? `fase ${fp.n} · hasta ${fmtFecha(fp.fin)}` : `fase ${fp.n} · desde ${fmtFecha(fp.ini)}`;
      const ayuda = [
        `${c.sigla} · ${c.nombre}: ${c.hechos} de ${total} módulos con notas extraídas (${pct} %)`,
        c.saltados ? `${c.saltados} saltado${c.saltados > 1 ? "s" : ""}, fuera de la cuenta` : "",
        fp ? `en el plan, ${plan}` : "fuera del plan de estudio",
        c.desc,
      ].filter(Boolean).join(" — ");
      return `<a class="internal-link pkm-cert" data-accent="${c.accent}" data-k="${estado[0]}" href="${esc(TEMARIO + "#" + c.encabezado)}" data-href="${esc(TEMARIO + "#" + c.encabezado)}" aria-label="${esc(ayuda)}">
<span class="pkm-ring" aria-hidden="true"><svg viewBox="0 0 64 64"><circle class="pkm-ring-bg" cx="32" cy="32" r="${R}"/><circle class="pkm-ring-fg" cx="32" cy="32" r="${R}" style="--c:${C.toFixed(1)};--o:${offset}"/></svg><span class="pkm-ring-txt">${pct}<small>%</small></span></span>
<span class="pkm-cert-name">${esc(c.sigla)}</span>
<span class="pkm-cert-num">${c.hechos}/${total}</span>
<span class="pkm-cert-chip">${estado[1]}</span>
${plan ? `<span class="pkm-cert-plan">${esc(plan)}</span>` : ""}
</a>`;
    }).join("");
    secC.insertAdjacentHTML("beforeend", `<div class="pkm-certs">${tiles}</div>`);

    /* Siguiente en el temario: una línea por certi con su próximo módulo y
       los dos de después. Antes eran 15 tarjetas, 13 de ellas de CAPE. Las
       secciones sin `·` aportan aquí su primer pendiente. */
    /* El primer pendiente enlaza al `.base` de su ruta (si la tiene), y la
       sigla, a su sección del temario. */
    const enlaceModulo = (seccion, texto, cls = "") => {
      const m = seccion.modulos.find((x) => x.pendiente && x.texto === texto);
      const b = m ? m.rutas.map(baseDeRuta).find(Boolean) : null;
      return b ? enlace(b.path, esc(texto), cls) : `<span class="${cls}">${esc(texto)}</span>`;
    };
    const filasNext = [
      ...temario.certis.filter((c) => c.pendientes.length)
        .map((c) => ({ etq: c.sigla, accent: c.accent, lista: c.pendientes, sec: c })),
      ...temario.auxiliares.filter((a) => a.pendientes.length)
        .map((a) => ({ etq: a.nombre, accent: "teal", lista: a.pendientes, sec: a })),
    ];
    if (filasNext.length) {
      secC.insertAdjacentHTML("beforeend", `<div class="pkm-next">
<div class="pkm-next-h">Siguiente en el temario</div>
${filasNext.map((f) => `<div class="pkm-next-row" data-accent="${f.accent}">
${enlace(TEMARIO + "#" + f.sec.encabezado, esc(f.etq), "pkm-sigla").replace("<a ", `<a data-accent="${f.accent}" aria-label="${esc(`Abrir ${f.etq} en el temario: ${f.lista.length} pendiente${f.lista.length === 1 ? "" : "s"}`)}" `)}
${enlaceModulo(f.sec, f.lista[0], "pkm-next-main")}
${f.lista.length > 1 ? `<span class="pkm-next-then">${f.lista.slice(1, 3).map((x) => enlaceModulo(f.sec, x)).join('<i>·</i>')}</span>` : ""}
${f.lista.length > 3 ? `<span class="pkm-next-more">+${f.lista.length - 3}</span>` : ""}
</div>`).join("")}
</div>`);
    }
  }
} catch (e) {
  dv.container.insertAdjacentHTML("beforeend", `
<div class="pkm-hero pkm-hero--error">
<div class="pkm-eyebrow">Segundo cerebro · seguridad ofensiva</div>
<div class="pkm-title">Todo lo que sé, a dos clics</div>
<p class="pkm-tagline">Dataview no ha podido construir el panel: ${esc(e.message)}. Las áreas siguen accesibles desde el explorador y desde los .base.</p>
</div>`);
}
```

```dataviewjs
/* ══════════════════════════════════════════════════════════════════════════
   BLOQUE 2 · Áreas · Cobertura de los ejes · Actividad · Salud del vault
   ══════════════════════════════════════════════════════════════════════════ */

const HOY = dv.luxon.DateTime.now().setLocale("es");
const YO = dv.current().file.path;
const TEMARIO = "📋 Temario";

const esc = (s) => String(s).replace(/[&<>"]/g, (c) =>
  ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]));
const nf = new Intl.NumberFormat("es-ES", { maximumFractionDigits: 1 });
const enlace = (destino, html, cls = "") =>
  `<a class="internal-link ${cls}" href="${esc(destino)}" data-href="${esc(destino)}">${html}</a>`;

window.__pkmHomeAnim = window.__pkmHomeAnim || {};
if (!window.__pkmHomeAnim.b2) {
  dv.container.classList.add("pkm-anim");
  window.__pkmHomeAnim.b2 = true;
}

const SVG = (d) =>
  '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" ' +
  'stroke="currentColor" stroke-width="2" stroke-linecap="round" ' +
  'stroke-linejoin="round" aria-hidden="true">' + d + "</svg>";

const ICONO = {
  crosshair: SVG('<circle cx="12" cy="12" r="10"/><line x1="22" x2="18" y1="12" y2="12"/><line x1="6" x2="2" y1="12" y2="12"/><line x1="12" x2="12" y1="6" y2="2"/><line x1="12" x2="12" y1="22" y2="18"/>'),
  escudo:    SVG('<path d="M20 13c0 5-3.5 7.5-7.66 8.95a1 1 0 0 1-.67-.01C7.5 20.5 4 18 4 13V6a1 1 0 0 1 1-1c2 0 4.5-1.2 6.24-2.72a1.17 1.17 0 0 1 1.52 0C14.51 3.81 17 5 19 5a1 1 0 0 1 1 1z"/><path d="m9 12 2 2 4-4"/>'),
  red:       SVG('<rect x="16" y="16" width="6" height="6" rx="1"/><rect x="2" y="16" width="6" height="6" rx="1"/><rect x="9" y="2" width="6" height="6" rx="1"/><path d="M5 16v-3a1 1 0 0 1 1-1h12a1 1 0 0 1 1 1v3"/><path d="M12 12V8"/>'),
  cpu:       SVG('<rect x="4" y="4" width="16" height="16" rx="2"/><rect x="9" y="9" width="6" height="6"/><path d="M15 2v2"/><path d="M15 20v2"/><path d="M2 15h2"/><path d="M2 9h2"/><path d="M20 15h2"/><path d="M20 9h2"/><path d="M9 2v2"/><path d="M9 20v2"/>'),
  libros:    SVG('<path d="m16 6 4 14"/><path d="M12 6v14"/><path d="M8 8v12"/><path d="M4 4v16"/>'),
  llave:     SVG('<path d="M14.7 6.3a1 1 0 0 0 0 1.4l1.6 1.6a1 1 0 0 0 1.4 0l3.77-3.77a6 6 0 0 1-7.94 7.94l-6.91 6.91a2.12 2.12 0 0 1-3-3l6.91-6.91a6 6 0 0 1 7.94-7.94l-3.76 3.76z"/>'),
  ok:        SVG('<path d="M20 6 9 17l-5-5"/>'),
};

/* ── Áreas raíz: una sola tabla para las tarjetas, los puntos de color de la
   actividad y la agrupación de los ejes (antes había dos copias). ────── */
const AREAS = [
  { icon: ICONO.crosshair, nombre: "Red Team",   accent: "red",
    desc: "Web, pentesting, AD, IA ofensiva, evasión y desarrollo",
    base: "Red Team/Red-Team.base", carpeta: "Red Team" },
  { icon: ICONO.escudo,    nombre: "Blue Team",  accent: "blue",
    desc: "Incidentes, red y logs, defensa de sistemas de IA",
    base: "Blue Team/Blue-Team.base", carpeta: "Blue Team" },
  { icon: ICONO.red,       nombre: "Redes",      accent: "teal",
    desc: "Fundamentos de protocolo: el «cómo funciona»",
    base: "Redes/Redes.base", carpeta: "Redes" },
  { icon: ICONO.cpu,       nombre: "Ingeniería", accent: "amber",
    desc: "Bases de datos, IA/ML, full-stack y empresa",
    base: "Ingenieria/Ingenieria.base", carpeta: "Ingenieria" },
  { icon: ICONO.libros,    nombre: "Recursos",   accent: "violet",
    desc: "Biblioteca, plantillas, lenguajes y ADR",
    base: "02 - Recursos/Recursos.base", carpeta: "02 - Recursos" },
  { icon: ICONO.llave,     nombre: "Arsenal",    accent: "green",
    desc: "Una referencia por herramienta, por función",
    base: "02 - Recursos/🛠️ Tools/Tools.base", carpeta: "02 - Recursos/🛠️ Tools",
    contarCarpetas: true, unidad: "herramientas" },
];
const accentRaiz = (carpeta) => {
  const raiz = String(carpeta || "").split("/")[0];
  return (AREAS.find((a) => a.carpeta === raiz) || {}).accent || "violet";
};

/* Áreas temporales fuera de la Home (CLAUDE.md): ni actividad ni deuda. */
const FUERA_HOME = ["Inglés", "Optimizaciones"];
const fueraHome = (p) => FUERA_HOME.some((d) => p.file.folder === d || p.file.folder.startsWith(d + "/"));

function fechaDe(p) {
  const v = p["Fecha de actualización"];
  if (!v) return null;
  if (typeof v.diff === "function") return v;
  const d = dv.date(String(v));
  return d && d.isValid ? d : null;
}
const hoy = HOY.startOf("day");
const diasDesde = (p) => {
  const f = fechaDe(p);
  return f ? Math.round(hoy.diff(f.startOf("day"), "days").days) : null;
};
const relativo = (d) =>
  d === null ? "sin fecha" : d <= 0 ? "hoy" : d === 1 ? "ayer" : d < 30 ? "hace " + d + " d" : "hace " + Math.round(d / 30) + " m";

const etiquetasDe = (p, campo = "tags") => {
  try { const r = p.file[campo]; return (r && r.array ? r.array() : Array.from(r || [])).map((t) => String(t).replace(/^#/, "")); }
  catch (e) { return []; }
};

const INFO = SVG('<circle cx="12" cy="12" r="10"/><path d="M12 16v-4"/><path d="M12 8h.01"/>');
function cabecera(destino, titulo, nota = "", accion = "", ayuda = "") {
  destino.setAttribute("role", "region");
  destino.setAttribute("aria-label", titulo);
  destino.insertAdjacentHTML("beforeend",
    `<div class="pkm-sh"><span class="pkm-sh-t" role="heading" aria-level="2">${esc(titulo)}</span>` +
    (ayuda ? `<span class="pkm-sh-i" role="img" tabindex="0" aria-label="${esc(ayuda)}">${INFO}</span>` : "") +
    (nota ? `<span class="pkm-sh-n">${nota}</span>` : "") +
    (accion ? `<span class="pkm-sh-a">${accion}</span>` : "") + `</div>`);
}

/* El temario crudo, una sola lectura para las tres cosas que este bloque
   saca de él: las fichas de `## Ejes`, la `## Deuda conocida` y las rutas
   de módulo de cada certificación (para avisar de las que no existen). */
async function leerTemarioCrudo() {
  const archivo = app.metadataCache.getFirstLinkpathDest(TEMARIO, "");
  return archivo ? await app.vault.cachedRead(archivo) : "";
}
const CRUDO_TEMARIO = await leerTemarioCrudo();
const seccionesTemario = (() => {
  const out = [];
  let actual = null;
  for (const linea of CRUDO_TEMARIO.split("\n")) {
    const h = linea.match(/^##\s+(.+?)\s*$/);
    if (h) { actual = { titulo: h[1].trim(), lineas: [] }; out.push(actual); continue; }
    if (actual) actual.lineas.push(linea);
  }
  return out;
})();
const seccionTemario = (nombre) => seccionesTemario.find((s) => s.titulo.toLowerCase() === nombre) || { lineas: [] };

/* `## Deuda conocida`: `` - `ruta/` · motivo `` (solo el primer nivel; las
   sub-viñetas son notas para humanos). Fuente única: ni este bloque ni el
   CLAUDE.md guardan otra copia. */
const DEUDA = seccionTemario("deuda conocida").lineas
  .map((l) => l.match(/^[-*]\s+`([^`]+)`\s*·\s*(.+)$/))
  .filter(Boolean)
  .map((m) => ({ ruta: m[1].trim(), motivo: m[2].trim(), nota: (m[1].trim().match(/^\[\[(.+?)\]\]$/) || [])[1] || null }));

try {
  const todas = dv.pages().where((p) => p.file.path !== YO);

  /* ══ Áreas del vault ══════════════════════════════════════════════════ */

  function medir(area, paginas) {
    if (!area.contarCarpetas) return paginas.length;
    /* Tools anida por función: `Tools/NN - función/Herramienta/`. Una
       «herramienta» es la carpeta de 2.º nivel (ADR 026), con clave
       `función/herramienta` para no fundir homónimas (evilginx está en Web
       y en Wi-Fi). */
    const profundidad = area.carpeta.split("/").length;
    const sub = new Set();
    for (const p of paginas) {
      const trozos = p.file.folder.split("/");
      if (trozos.length > profundidad + 1) sub.add(trozos[profundidad] + "/" + trozos[profundidad + 1]);
    }
    return sub.size;
  }

  const secA = dv.container.createDiv({ cls: "pkm-section", attr: { style: "--i:4" } });
  cabecera(secA, "Áreas del vault", "cada tarjeta abre su índice <code>.base</code> · la barra es su peso en el vault", "",
    "Las seis carpetas raíz con contenido. El número son sus notas (Arsenal cuenta herramientas: carpetas de 2.º nivel de Tools), la barra su peso sobre el total y el pie cuántas tienen la Fecha de actualización en los últimos 30 días.");
  const tarjetas = AREAS.map((a) => {
    const paginas = dv.pages('"' + a.carpeta + '"');
    const n = medir(a, paginas);
    const unidad = a.unidad || (n === 1 ? "nota" : "notas");
    const recientes = paginas.where((p) => { const d = diasDesde(p); return d !== null && d <= 30; }).length;
    const peso = todas.length ? (paginas.length / todas.length) * 100 : 0;
    const ayuda = `${a.nombre}: ${nf.format(n)} ${unidad}, ${nf.format(recientes)} tocadas en 30 días, ${nf.format(peso)} % de las notas del vault. ${a.desc}. Abre ${a.base.split("/").pop()}`;
    return `<a class="internal-link pkm-card" data-accent="${a.accent}" href="${esc(a.base)}" data-href="${esc(a.base)}" aria-label="${esc(ayuda)}">
<span class="pkm-card-icon">${a.icon}</span>
<span class="pkm-card-body"><span class="pkm-card-name">${esc(a.nombre)}</span><span class="pkm-card-desc">${esc(a.desc)}</span></span>
<span class="pkm-card-num"><b>${nf.format(n)}</b><span>${esc(unidad)}</span></span>
<span class="pkm-card-foot"><span class="pkm-card-bar"><i style="width:${Math.max(1.5, peso).toFixed(1)}%"></i></span><span class="pkm-card-act">${recientes ? "+" + nf.format(recientes) + " en 30 d" : "sin cambios en 30 d"}</span></span>
</a>`;
  }).join("");
  secA.insertAdjacentHTML("beforeend", `<div class="pkm-grid">${tarjetas}</div>`);

  /* ══ Cobertura de los ejes ════════════════════════════════════════════
     Una MATRIZ grupo × eje en vez de cinco tarjetas largas. Cada celda dice
     qué parte de los sub-temas de ese grupo tiene ya una nota de ese eje;
     al pulsarla se listan los que faltan, enlazados a su Level 2.

     ÁMBITO: los ejes son vistas del conocimiento ofensivo y defensivo, así
     que el denominador son los sub-temas de Red Team, Blue Team y Redes. Se
     dejan fuera Proyectos (artefactos de portfolio, no sub-temas), las 74
     herramientas de Tools (cada una es su propio Level 2 y no lleva una
     «defensa» ni un «playbook» propios), Ingeniería (fundamentos
     académicos), Recursos e Inglés. Antes contaba los 280 Level 2 del vault
     y los huecos que más pesaban eran Proyectos, Laboratorios y Librería:
     ruido. (Decisión del 2026-12-27.) */

  const AMBITO_EJES = ["Red Team", "Blue Team", "Redes"];
  const FUERA_EJES = ["Red Team/Proyectos"];
  const COLORES = ["red", "blue", "teal", "amber", "violet", "green"];
  const COLOR_EJE_LIBRE = ["amber", "teal", "green", "blue", "violet", "red"];

  /* Fichas de los ejes en `## Ejes` de 📋 Temario:
     `Tipo/Tag · Título · color · criterio` (color opcional). */
  function leerFichasEjes() {
    const fichas = {};
    for (const linea of seccionTemario("ejes").lineas) {
      const item = linea.match(/^\s*[-*]\s+(.+)$/);
      if (!item) continue;
      const trozos = item[1].split("·").map((s) => s.trim());
      if (trozos.length < 2 || !/^tipo\//i.test(trozos[0])) continue;
      const hayColor = trozos.length > 2 && COLORES.includes(trozos[2].toLowerCase());
      fichas[trozos[0]] = {
        titulo: trozos[1],
        accent: hayColor ? trozos[2].toLowerCase() : null,
        criterio: trozos.slice(hayColor ? 3 : 2).join(" · ").trim(),
      };
    }
    return fichas;
  }
  const FICHA_EJE = leerFichasEjes();

  /* Los `Tipo/*` salen del índice de etiquetas, no de una lista: un tipo
     nuevo aparece solo. `Tipo/Proyecto` no es un eje (es la nota-artefacto
     de portfolio y tiene su propia sección). */
  const censo = app.metadataCache.getTags();
  const tagsTipo = Object.keys(censo).map((t) => t.replace(/^#/, ""))
    .filter((t) => /^tipo\//i.test(t) && !/^tipo\/proyecto$/i.test(t));
  const conocidos = Object.keys(FICHA_EJE);
  tagsTipo.sort((a, b) => {
    const ia = conocidos.indexOf(a), ib = conocidos.indexOf(b);
    if (ia !== -1 && ib !== -1) return ia - ib;
    if (ia !== -1) return -1;
    if (ib !== -1) return 1;
    return a.localeCompare(b);
  });
  let colorLibre = 0;
  const EJES = tagsTipo.map((tag) => {
    const ficha = FICHA_EJE[tag];
    return {
      tag,
      titulo: ficha?.titulo || tag.split("/").pop(),
      accent: ficha?.accent || COLOR_EJE_LIBRE[colorLibre++ % COLOR_EJE_LIBRE.length],
      criterio: ficha?.criterio || "Sin descripción todavía. Añade una línea en la sección «Ejes» de 📋 Temario.",
    };
  });

  /* Sub-temas = los `.base` Level 2 que reciben notas por su `Area`. */
  const SUBTEMAS = new Map();     // nombre -> { ruta, notas, ejes:Set }
  for (const p of todas) {
    if (!p.Area) continue;
    const crudo = typeof p.Area === "object" && p.Area.path ? p.Area.path : String(p.Area);
    const destino = crudo.replace(/^\[\[/, "").replace(/\]\]$/, "").split("|")[0].split("#")[0].trim();
    const hoja = destino.split("/").pop();
    if (!/\.base$/i.test(hoja)) continue;
    const nombre = hoja.replace(/\.base$/i, "");
    if (!SUBTEMAS.has(nombre)) {
      const dest = app.metadataCache.getFirstLinkpathDest(hoja, p.file.path);
      SUBTEMAS.set(nombre, { ruta: dest ? dest.path : destino, notas: 0, ejes: new Set() });
    }
    const st = SUBTEMAS.get(nombre);
    st.notas++;
    for (const t of etiquetasDe(p)) if (/^tipo\//i.test(t)) st.ejes.add(t);
  }

  /* Grupo de un sub-tema: la carpeta de 2.º nivel en Red Team («Hacking
     web», «Active Directory»…); Blue Team y Redes van enteros. */
  const grupos = new Map();       // nombre -> { base, subtemas: [[nombre, st]] }
  for (const [nombre, st] of SUBTEMAS) {
    const partes = st.ruta.split("/");
    const raiz = partes[0];
    if (!AMBITO_EJES.includes(raiz)) continue;
    if (FUERA_EJES.some((f) => st.ruta.startsWith(f + "/"))) continue;
    const g = raiz === "Red Team" ? partes[1] : raiz;
    if (!grupos.has(g)) {
      const carpeta = raiz === "Red Team" ? raiz + "/" + partes[1] : raiz;
      const base = app.vault.getAllLoadedFiles().find((f) =>
        f.extension === "base" && f.parent?.path === carpeta);
      grupos.set(g, { raiz, base: base ? base.path : null, subtemas: [] });
    }
    grupos.get(g).subtemas.push([nombre, st]);
  }
  const filasG = [...grupos.entries()].sort((a, b) => b[1].subtemas.length - a[1].subtemas.length);
  const totalAmbito = filasG.reduce((n, [, g]) => n + g.subtemas.length, 0);

  const secE = dv.container.createDiv({ cls: "pkm-section", attr: { style: "--i:5" } });
  cabecera(secE, "Cobertura de los ejes",
    `${EJES.length} vistas por el campo <code>Tipo/</code> sobre ${totalAmbito} sub-temas de Red Team, Blue Team y Redes · pulsa una celda para ver los huecos`,
    enlace(TEMARIO + "#Ejes", "editar las fichas", "pkm-link"),
    "Cada fila es un grupo de sub-temas (un sub-tema = un .base Level 2 que recibe notas por su Area) y cada columna un eje. " +
    "La celda dice qué parte de los sub-temas del grupo tiene al menos una nota con esa etiqueta Tipo/. Al pulsarla, debajo salen los que faltan, " +
    "ordenados por número de notas: los primeros son los huecos que más pesan. Quedan fuera Proyectos, Tools, Ingeniería y Recursos.");

  const cobertura = (lista, tag) => {
    const faltan = lista.filter(([, st]) => !st.ejes.has(tag)).sort((a, b) => b[1].notas - a[1].notas);
    return { faltan, total: lista.length, pct: lista.length ? Math.round(((lista.length - faltan.length) / lista.length) * 100) : 0 };
  };
  const todosSub = filasG.flatMap(([, g]) => g.subtemas);

  const cols = `grid-template-columns: minmax(150px, 1.25fr) repeat(${EJES.length}, minmax(0, 1fr))`;
  let html = `<div class="pkm-mx" style="${cols}">`;
  html += `<div class="pkm-mx-corner">Grupo<span>sub-temas</span></div>`;
  for (const e of EJES) {
    const c = cobertura(todosSub, e.tag);
    html += `<div class="pkm-mx-head" data-accent="${e.accent}" aria-label="${esc(`${e.titulo} (#${e.tag}): ${c.pct} % de los ${todosSub.length} sub-temas. ${e.criterio}`)}"><span class="pkm-mx-ht">${esc(e.titulo)}</span><span class="pkm-mx-hp">${c.pct}<small>%</small></span><span class="pkm-mx-hb"><i style="width:${c.pct}%"></i></span></div>`;
  }
  for (const [g, info] of filasG) {
    const nombreG = info.base ? enlace(info.base, esc(g)) : esc(g);
    html += `<div class="pkm-mx-row" data-accent="${accentRaiz(info.raiz)}"><span class="pkm-mx-rt">${nombreG}</span><span class="pkm-mx-rn" role="img" aria-label="${info.subtemas.length} sub-temas en ${esc(g)}">${info.subtemas.length}</span></div>`;
    for (const e of EJES) {
      const c = cobertura(info.subtemas, e.tag);
      const etq = `${g} · ${e.titulo}: ${c.total - c.faltan.length} de ${c.total} sub-temas cubiertos (${c.pct} %)` +
        (c.faltan.length ? `. Pulsa para ver los ${c.faltan.length} que faltan` : "");
      html += `<button type="button" class="pkm-mx-cell" data-accent="${e.accent}" data-g="${esc(g)}" data-e="${esc(e.tag)}" data-full="${c.pct === 100 ? 1 : 0}" style="--p:${Math.round(c.pct * 0.34)}%" aria-pressed="false" aria-label="${esc(etq)}"><b>${c.pct}<small>%</small></b><span>${c.total - c.faltan.length}/${c.total}</span></button>`;
    }
  }
  html += `</div><div class="pkm-mx-detail"></div>`;
  secE.insertAdjacentHTML("beforeend", html);

  /* Detalle de la celda elegida. La selección sobrevive al refresco; por
     defecto se abre la celda con más huecos, que es por donde empezar. */
  const detalle = secE.querySelector(".pkm-mx-detail");
  const K_SEL = "pkm-home:eje-sel";
  function mostrar(g, tag) {
    const info = grupos.get(g);
    const eje = EJES.find((x) => x.tag === tag);
    if (!info || !eje) return false;
    secE.querySelectorAll(".pkm-mx-cell").forEach((b) => {
      const sel = b.dataset.g === g && b.dataset.e === tag;
      b.classList.toggle("is-sel", sel);
      b.setAttribute("aria-pressed", String(sel));
    });
    const c = cobertura(info.subtemas, tag);
    detalle.dataset.accent = eje.accent;
    detalle.innerHTML =
      `<div class="pkm-mx-dt"><b>${esc(eje.titulo)}</b> en <b>${esc(g)}</b>` +
      `<span>${c.faltan.length ? `faltan ${c.faltan.length} de ${c.total}` : "cubierto entero"}</span><code>#${esc(tag)}</code></div>` +
      `<div class="pkm-mx-crit">${esc(eje.criterio)}</div>` +
      (c.faltan.length
        ? `<div class="pkm-mx-gaps">${c.faltan.map(([n, st]) => enlace(st.ruta, `${esc(n)}<em>${st.notas}</em>`, "pkm-gap")).join("")}</div>`
        : `<div class="pkm-mx-ok">Todos los sub-temas de este grupo tienen ya su nota de ${esc(eje.titulo.toLowerCase())}.</div>`);
    sessionStorage.setItem(K_SEL, g + "|" + tag);
    return true;
  }
  secE.querySelectorAll(".pkm-mx-cell").forEach((b) =>
    b.addEventListener("click", (ev) => { ev.preventDefault(); mostrar(b.dataset.g, b.dataset.e); }));
  const [gSel, eSel] = (sessionStorage.getItem(K_SEL) || "").split("|");
  if (!mostrar(gSel, eSel)) {
    let peor = null;
    for (const [g, info] of filasG) for (const e of EJES) {
      const n = cobertura(info.subtemas, e.tag).faltan.length;
      if (!peor || n > peor.n) peor = { g, tag: e.tag, n };
    }
    if (peor) mostrar(peor.g, peor.tag);
  }

  /* ══ Actividad ════════════════════════════════════════════════════════
     Mapa de calor de las últimas 30 semanas por `Fecha de actualización`.
     Es la ÚLTIMA edición de cada nota, así que una nota tocada dos veces
     cuenta solo el último día: mide dónde está el trabajo vivo, no el
     total de ediciones. */

  const enActividad = todas.where((p) => !fueraHome(p));
  const porDia = new Map();
  for (const p of enActividad) {
    const f = fechaDe(p);
    if (!f) continue;
    const k = f.toISODate();
    porDia.set(k, (porDia.get(k) || 0) + 1);
  }
  const SEMANAS = 30;
  const inicio = hoy.startOf("week").minus({ weeks: SEMANAS - 1 });
  const nivel = (n) => (n === 0 ? 0 : n <= 2 ? 1 : n <= 6 ? 2 : n <= 15 ? 3 : 4);
  let celdas = "", meses = "", mesPrevio = -1;
  for (let w = 0; w < SEMANAS; w++) {
    const lunes = inicio.plus({ weeks: w });
    meses += `<span>${lunes.month !== mesPrevio ? esc(lunes.setLocale("es").toFormat("LLL").replace(".", "")) : ""}</span>`;
    mesPrevio = lunes.month;
    for (let d = 0; d < 7; d++) {
      const dia = lunes.plus({ days: d });
      if (dia > hoy) { celdas += `<i data-l="x"></i>`; continue; }
      const n = porDia.get(dia.toISODate()) || 0;
      celdas += `<i data-l="${nivel(n)}" aria-label="${n} nota${n === 1 ? "" : "s"} · ${esc(dia.setLocale("es").toFormat("cccc d 'de' LLLL"))}"></i>`;
    }
  }
  const ultimos = (n) => [...Array(n).keys()].map((i) => porDia.get(hoy.minus({ days: i }).toISODate()) || 0);
  const ult30 = ultimos(30);
  const tocadas30 = ult30.reduce((a, b) => a + b, 0);
  const activos30 = ult30.filter((n) => n > 0).length;
  /* Racha: días seguidos con alguna nota tocada, contando desde hoy o desde
     ayer (si hoy aún no has tocado nada, la racha no se ha roto). */
  let racha = 0;
  const serie = ultimos(400);
  for (let i = serie[0] > 0 ? 0 : 1; i < serie.length && serie[i] > 0; i++) racha++;

  const recientes = enActividad
    .where((p) => fechaDe(p) !== null)
    .sort((p) => fechaDe(p).ts, "desc")
    .slice(0, 7)
    .array();

  const secT = dv.container.createDiv({ cls: "pkm-section", attr: { style: "--i:6" } });
  cabecera(secT, "Actividad", "por <code>Fecha de actualización</code> (la última edición de cada nota) · sin Inglés ni Optimizaciones", "",
    "Un cuadro por día de las últimas 30 semanas, más oscuro cuantas más notas tienen ese día como Fecha de actualización. Es la ÚLTIMA edición de cada nota: " +
    "una nota tocada dos veces solo cuenta el último día, así que mide dónde está el trabajo vivo, no el total de ediciones. La racha no se rompe si hoy aún no has tocado nada.");
  secT.insertAdjacentHTML("beforeend", `<div class="pkm-act">
<div class="pkm-panel pkm-heat">
<div class="pkm-heat-stats">
<div role="group" aria-label="${nf.format(tocadas30)} notas con la Fecha de actualización en los últimos 30 días"><b>${nf.format(tocadas30)}</b><span>notas tocadas en 30 días</span></div>
<div role="group" aria-label="${activos30} de los últimos 30 días con alguna nota tocada"><b>${activos30}</b><span>días activos de 30</span></div>
<div role="group" aria-label="${racha} días seguidos con alguna nota tocada, contando desde hoy o desde ayer"><b>${racha}</b><span>${racha === 1 ? "día" : "días"} de racha</span></div>
</div>
<div class="pkm-heat-months" style="grid-template-columns:repeat(${SEMANAS},1fr)">${meses}</div>
<div class="pkm-heat-grid" style="grid-template-columns:repeat(${SEMANAS},1fr)">${celdas}</div>
<div class="pkm-heat-legend"><span>menos</span><i data-l="0"></i><i data-l="1"></i><i data-l="2"></i><i data-l="3"></i><i data-l="4"></i><span>más</span></div>
</div>
<div class="pkm-panel pkm-recent">
<div class="pkm-panel-head"><span class="pkm-panel-t">Lo último que toqué</span></div>
<div class="pkm-recent-list">${recientes.map((p) => enlace(p.file.path,
  `<i class="pkm-dot" data-accent="${accentRaiz(p.file.folder)}"></i><span class="pkm-recent-n">${esc(p.file.name)}</span><span class="pkm-recent-d">${relativo(diasDesde(p))}</span>`,
  "pkm-recent-row").replace("<a ", `<a aria-label="${esc(`${p.file.name} · ${p.file.folder} · ${relativo(diasDesde(p))}`)}" `)).join("")}</div>
</div>
</div>`);

  /* ══ Salud del vault ══════════════════════════════════════════════════
     Mantenimiento e integridad en una tira de indicadores; el detalle sale
     al pulsar uno, no en seis listas con scroll propio dentro de la página.

     EXENTAS de Area y cadena (ADR 013): las ADR, las plantillas, los
     paneles y lo suelto en la raíz. Sus `.base` son legítimos aunque
     ninguna nota los declare en su `Area`.

     DEUDA CONOCIDA: la sección `## Deuda conocida` del temario (lo que está
     a medias a propósito). Se sigue viendo, agrupada y con su motivo, pero
     no cuenta como aviso: si no, el indicador nunca llega a cero y deja de
     significar nada. Al cerrar una deuda, se borra su línea del temario. */
  const EXENTAS = ["02 - Recursos/Decisiones estructurales", "02 - Recursos/Templates", ...FUERA_HOME];
  const dentroDe = (ruta, lista) => lista.some((d) => ruta === d || ruta.startsWith(d.endsWith("/") ? d : d + "/"));
  const exenta = (p) => !p.file.folder || dentroDe(p.file.folder, EXENTAS);
  const conocida = (ruta) => DEUDA.find((d) => !d.nota && (ruta.startsWith(d.ruta.endsWith("/") ? d.ruta : d.ruta + "/") || ruta === d.ruta)) || null;

  const vivas = todas.where((p) => !exenta(p));
  const item = (p, meta) => ({ texto: p.file.name, destino: p.file.path, meta, conocida: conocida(p.file.path) });

  const sinFecha = vivas.where((p) => fechaDe(p) === null).map((p) => item(p, "sin fecha")).array();
  const sinAreaP = vivas.where((p) => !p.Area);
  const sinArea = sinAreaP.map((p) => item(p, p.file.folder)).array();
  const sinDesc = vivas.where((p) => p.Area && !p["Descripción"]).map((p) => item(p, p.file.folder)).array();

  /* Cadenas Zettelkasten rotas: los wikilinks rotos son silenciosos. */
  const rotas = [];
  for (const p of todas) {
    for (const campo of ["Nota previa", "Nota siguiente"]) {
      const v = p[campo];
      if (!v) continue;
      const crudo = typeof v === "object" && v.path ? v.path : String(v);
      const destino = crudo.replace(/^\[\[/, "").replace(/\]\]$/, "").split("|")[0].split("#")[0].trim();
      if (destino && !app.metadataCache.getFirstLinkpathDest(destino, p.file.path)) {
        rotas.push(item(p, campo.replace("Nota ", "") + " → " + destino));
      }
    }
  }

  /* `.base` Level 2 sin notas (prematuro o vaciado en una migración). Un
     Level 0/1 indexa otros `.base` por debajo y es legítimo. */
  const bases = app.vault.getAllLoadedFiles().filter((f) => f.extension === "base");
  const huerfanos = [];
  for (const b of bases) {
    if (SUBTEMAS.has(b.basename)) continue;
    const carpeta = b.parent ? b.parent.path : "";
    if (bases.some((o) => o !== b && o.path.startsWith(carpeta + "/"))) continue;
    if (dentroDe(carpeta, EXENTAS)) continue;
    huerfanos.push({ texto: b.basename, destino: b.path, meta: carpeta, conocida: conocida(b.path) });
  }

  /* Enlaces rotos en el CUERPO (las cadenas solo miran previa/siguiente).
     Sale del índice de Obsidian (`unresolvedLinks`), que ya distingue un
     enlace a nota de uno a carpeta o a fichero. Sin las plantillas, que
     llevan `[[X.base]]` de ejemplo a propósito. */
  const fantasmas = [];
  for (const [ruta, destinos] of Object.entries(app.metadataCache.unresolvedLinks || {})) {
    if (ruta === YO) continue;
    const carpeta = ruta.includes("/") ? ruta.slice(0, ruta.lastIndexOf("/")) : "";
    if (carpeta && dentroDe(carpeta, EXENTAS)) continue;
    const nombre = ruta.split("/").pop().replace(/\.md$/i, "");
    for (const d of Object.keys(destinos)) {
      /* Un fichero sin extensión de Obsidian (el `LICENSE` del README) existe
         pero no se resuelve: no es un enlace roto. */
      if (app.vault.getAbstractFileByPath(carpeta ? carpeta + "/" + d : d)) continue;
      const planificada = DEUDA.find((e) => e.nota && e.nota.toLowerCase() === d.toLowerCase()) || null;
      fantasmas.push({ texto: nombre, destino: ruta, meta: "→ " + d, conocida: planificada || conocida(ruta) });
    }
  }

  /* Rutas de módulo del temario que no existen: la Home las usa para los
     chips del plan y «Siguiente en el temario», así que una ruta rota deja
     un módulo sin enlace sin que nada lo diga. */
  const CARPETAS = new Set(app.vault.getAllLoadedFiles().filter((f) => f.children).map((f) => f.path));
  const existeCarpeta = (r) => {
    const l = r.replace(/\/+$/, "");
    if (CARPETAS.has(l)) return true;
    for (const c of CARPETAS) if (c.endsWith("/" + l)) return true;
    return false;
  };
  const rutasRotas = [];
  for (const s of seccionesTemario.filter((x) => x.titulo.includes("·"))) {
    for (const l of s.lineas) {
      const it = l.match(/^\s*[-*]\s+(?:\[.\]\s*)?(.+)$/);
      if (!it) continue;
      for (const m of it[1].matchAll(/`([^`]+)`/g)) {
        const r = m[1].trim();
        if (!r.includes("/") || existeCarpeta(r)) continue;
        rutasRotas.push({ texto: s.titulo.split("·")[0].trim() + " · " + it[1].replace(/~~/g, "").split(" — ")[0].trim(),
          destino: TEMARIO + "#" + s.titulo, meta: r, conocida: null });
      }
    }
  }
  const sinIndice = sinAreaP
    .where((p) => p.file.folder && p.file.folder.includes("/"))
    .groupBy((p) => p.file.folder)
    .map((g) => ({ texto: g.key, destino: g.rows[0].file.path, meta: g.rows.length + " nota" + (g.rows.length === 1 ? "" : "s"), conocida: conocida(g.key + "/") }))
    .array();

  /* Taxonomía: padre+hijo en la misma nota (con `file.etags`, las etiquetas
     tal cual se escriben: `file.tags` expande los padres y daba 1838 falsos
     positivos), etiquetas con espacio, `#` o no-ASCII, y las de un uso. */
  const escritos = new Set();
  const conflictos = [];
  for (const p of vivas) {
    const arr = etiquetasDe(p, "etags");
    for (const t of arr) escritos.add(t);
    const padres = arr.filter((a) => arr.some((b) => b !== a && b.startsWith(a + "/")));
    if (padres.length) conflictos.push(item(p, "padre+hijo: " + padres.join(", ")));
  }
  const malFormados = [...escritos].filter((t) => /\s/.test(t) || /^#/.test(t) || /[^\x00-\x7F]/.test(t))
    .map((t) => ({ texto: "#" + t, destino: null, meta: "formato no canónico", conocida: false }));
  const unicos = [...escritos].filter((t) => censo["#" + t] === 1).length;

  /* `ayuda` dice qué cuenta; `arreglo`, cómo se deja a cero. Las dos salen
     en el tooltip del indicador y en la cabecera de su detalle. */
  const CHECKS = [
    { id: "rotas",  titulo: "Cadenas rotas", tono: "mal", lista: rotas,
      ayuda: "Nota previa o Nota siguiente que apuntan a una nota que no existe",
      arreglo: "Corrige el nombre en el frontmatter o crea la nota que falta (skill zettelkasten-linking)" },
    { id: "links",  titulo: "Enlaces rotos", tono: "mal", lista: fantasmas,
      ayuda: "Wikilinks del cuerpo a notas que no existen (índice de Obsidian, sin plantillas)",
      arreglo: "Corrige el nombre exacto del destino, escribe la nota o quita el enlace" },
    { id: "rutas",  titulo: "Rutas del temario", tono: "aviso", lista: rutasRotas,
      ayuda: "Rutas entre backticks de un módulo del temario que no llevan a ninguna carpeta",
      arreglo: "Escribe la ruta real, una carpeta por par de backticks (sin {a, b} ni rangos 01-02)" },
    { id: "fecha",  titulo: "Sin fecha", tono: "aviso", lista: sinFecha,
      ayuda: "Notas sin Fecha de actualización: no cuentan en Actividad ni en Antigüedad",
      arreglo: "Añade Fecha de actualización: YYYY-MM-DD al frontmatter" },
    { id: "area",   titulo: "Sin Area", tono: "aviso", lista: sinArea,
      ayuda: "Notas sin su .base Level 2: no salen en ningún índice",
      arreglo: "Añade Area: \"[[X.base|X]]\" con el .base Level 2 de su carpeta (skill pkm-bases)" },
    { id: "desc",   titulo: "Sin Descripción", tono: "aviso", lista: sinDesc,
      ayuda: "Notas indexadas sin Descripción: el buscador y el copiloto no las ven bien",
      arreglo: "Añade Descripción: una frase de ≤ 180 caracteres sin punto final" },
    { id: "huerf",  titulo: ".base sin notas", tono: "aviso", lista: huerfanos,
      ayuda: "Level 2 huérfanos: prematuros o vaciados en una migración",
      arreglo: "Escribe sus notas o borra el .base junto con su carpeta" },
    { id: "indice", titulo: "Carpetas sin índice", tono: "aviso", lista: sinIndice,
      ayuda: "Carpetas con notas sin Area",
      arreglo: "Crea su .base Level 2 y ponles el Area (skill pkm-bases)" },
    { id: "padre",  titulo: "Padre + hijo", tono: "aviso", lista: conflictos,
      ayuda: "Notas con una etiqueta y su padre a la vez",
      arreglo: "Deja solo la jerárquica: gana el hijo" },
    { id: "tags",   titulo: "Etiquetas mal formadas", tono: "aviso", lista: malFormados,
      ayuda: "Con espacio, # o caracteres no ASCII",
      arreglo: "Kebab-case con iniciales en mayúscula, sin espacios ni tildes" },
  ];
  const avisos = CHECKS.reduce((n, c) => n + c.lista.filter((x) => !x.conocida).length, 0);
  const conocidas = CHECKS.reduce((n, c) => n + c.lista.filter((x) => x.conocida).length, 0);

  /* Antigüedad por cohortes, no por umbral fijo: con 522 notas compartiendo
     fecha de julio, un «>180 días» salta de 119 a 529 en enero sin que
     cambie nada del vault (mide el calendario, no el mantenimiento). */
  const COHORTES = [
    { etq: "≤ 30 d", max: 30 }, { etq: "1-3 m", max: 90 }, { etq: "3-6 m", max: 180 },
    { etq: "6-12 m", max: 365 }, { etq: "> 1 año", max: Infinity },
  ];
  const edades = vivas.map((p) => diasDesde(p)).array().filter((d) => d !== null);
  const reparto = COHORTES.map((c, i) => ({
    ...c, i,
    n: edades.filter((d) => d <= c.max && (i === 0 || d > COHORTES[i - 1].max)).length,
  }));
  const totalEdades = edades.length || 1;

  const secS = dv.container.createDiv({ cls: "pkm-section", attr: { style: "--i:7" } });
  cabecera(secS, "Salud del vault",
    (avisos ? `${avisos} aviso${avisos === 1 ? "" : "s"}` : "sin avisos") +
    (conocidas ? ` · ${conocidas} de ${enlace(TEMARIO + "#Deuda conocida", "deuda conocida", "pkm-link")}` : "") +
    ` · ${SUBTEMAS.size} sub-temas · ${bases.length} .base · ${escritos.size} etiquetas (${unicos} de un solo uso)`,
    `<code>pkm-structure-audit</code> para el resto`,
    "Indicadores de mantenimiento: pulsa uno para ver la lista y cómo arreglarlo. Rojo rompe la navegación, ámbar es deuda de formato, verde está a cero. " +
    "Lo declarado en «Deuda conocida» del temario sale aparte, con su motivo, y no cuenta como aviso. La barra de antigüedad reparte las notas por cohortes de su última edición.");

  const tira = CHECKS.map((c) => {
    const reales = c.lista.filter((x) => !x.conocida).length;
    const conoc = c.lista.length - reales;
    const etq = `${c.titulo}: ${reales ? reales : "ninguno"}${conoc ? ` (+${conoc} de deuda conocida)` : ""}. ${c.ayuda}. Arreglo: ${c.arreglo}`;
    return `<button type="button" class="pkm-check" data-id="${c.id}" data-tono="${reales ? c.tono : "ok"}" aria-pressed="false" aria-label="${esc(etq)}">
<span class="pkm-check-n">${reales ? nf.format(reales) : ICONO.ok}</span>
<span class="pkm-check-t">${esc(c.titulo)}</span>
${conoc ? `<span class="pkm-check-k">+${conoc} conocida${conoc === 1 ? "" : "s"}</span>` : ""}
</button>`;
  }).join("");
  const barra = reparto.map((c) =>
    `<i data-i="${c.i}" style="flex:${Math.max(c.n, 0.0001)}" aria-label="${esc(c.etq)}: ${c.n} notas (${Math.round((c.n / totalEdades) * 100)} %) editadas por última vez en ese tramo"></i>`).join("");
  const leyenda = reparto.map((c) => `<span data-i="${c.i}"><i></i>${esc(c.etq)} <b>${nf.format(c.n)}</b></span>`).join("");
  secS.insertAdjacentHTML("beforeend", `<div class="pkm-checks">${tira}</div>
<div class="pkm-age"><span class="pkm-age-t">Antigüedad</span><div class="pkm-age-bar">${barra}</div><div class="pkm-age-legend">${leyenda}</div></div>
<div class="pkm-check-detail"></div>`);

  const detalleS = secS.querySelector(".pkm-check-detail");
  const K_CHECK = "pkm-home:check";
  function abrirCheck(id) {
    const c = CHECKS.find((x) => x.id === id);
    secS.querySelectorAll(".pkm-check").forEach((b) => {
      b.classList.toggle("is-sel", b.dataset.id === id);
      b.setAttribute("aria-pressed", String(b.dataset.id === id));
    });
    if (!c) { detalleS.innerHTML = ""; sessionStorage.removeItem(K_CHECK); return; }
    sessionStorage.setItem(K_CHECK, id);
    const fila = (x) => `<div class="pkm-dl-row${x.conocida ? " is-known" : ""}">` +
      (x.destino ? enlace(x.destino, esc(x.texto)) : `<span>${esc(x.texto)}</span>`) +
      `<span class="pkm-dl-meta">${esc(x.meta || "")}</span></div>`;
    const reales = c.lista.filter((x) => !x.conocida);
    const MAX = 40;
    /* La deuda conocida, agrupada por su entrada del temario y con el
       motivo escrito allí: así se sabe POR QUÉ no cuenta. */
    const grupos = DEUDA.map((d) => ({ d, filas: c.lista.filter((x) => x.conocida === d) })).filter((g) => g.filas.length);
    detalleS.innerHTML =
      `<div class="pkm-dl-h"><b>${esc(c.titulo)}</b><span>${esc(c.ayuda)}</span></div>` +
      `<div class="pkm-dl-fix"><b>Cómo se arregla</b> ${esc(c.arreglo)}</div>` +
      (reales.length ? reales.slice(0, MAX).map(fila).join("") : `<div class="pkm-dl-ok">Nada que arreglar aquí.</div>`) +
      (reales.length > MAX ? `<div class="pkm-dl-more">…y ${reales.length - MAX} más</div>` : "") +
      grupos.map((g) => `<div class="pkm-dl-sub"><span>Deuda conocida · <code>${esc(g.d.ruta)}</code> · ${g.filas.length}</span><em>${esc(g.d.motivo)}</em></div>${g.filas.map(fila).join("")}`).join("");
  }
  secS.querySelectorAll(".pkm-check").forEach((b) => b.addEventListener("click", (ev) => {
    ev.preventDefault();
    abrirCheck(b.classList.contains("is-sel") ? null : b.dataset.id);
  }));
  const guardado = sessionStorage.getItem(K_CHECK);
  if (guardado) abrirCheck(guardado);

} catch (e) {
  dv.container.createDiv({ cls: "dataview-error-box", text: "No se han podido construir los paneles: " + e.message });
}
```

```dataviewjs
/* ══════════════════════════════════════════════════════════════════════════
   BLOQUE 3 · Proyectos ofensivos · catálogo de más simple a capstone
   ---------------------------------------------------------------------------
   Lee las notas de `Red Team/Proyectos` que llevan `Dificultad` y las ordena
   por número de fichero (de menor a mayor dificultad). Va PLEGADO por
   defecto: es un catálogo de consulta, no algo que mirar cada día, y abierto
   ocupaba 3.800 px. El color del rail sale del nivel (1 verde → 5 violeta).
   ══════════════════════════════════════════════════════════════════════════ */

const esc = (s) => String(s).replace(/[&<>"]/g, (c) =>
  ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]));
const CHEVRON = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="m6 9 6 6 6-6"/></svg>';
const INFO = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><circle cx="12" cy="12" r="10"/><path d="M12 16v-4"/><path d="M12 8h.01"/></svg>';

try {
  const YO = dv.current().file.path;
  const norm = (s) => String(s ?? "").trim().toLowerCase();
  const claseEstado = (e) => {
    const k = norm(e);
    if (k.includes("termin") || k.includes("hecho")) return "hecho";
    if (k.includes("curso") || k.includes("progreso")) return "curso";
    if (k.includes("descart") || k.includes("pausa")) return "descartado";
    return "idea";
  };
  const langOf = (p) => {
    let arr = [];
    try { const raw = p.file.tags; arr = (raw && raw.array ? raw.array() : Array.from(raw || [])).map((t) => String(t).toLowerCase()); } catch (e) {}
    // El tramo de hardware se comprueba PRIMERO: sus notas llevan además Go o
    // Python, y el botón «Hardware» tiene que enseñarlos solo a ellos. Así los
    // cuatro cubos son disjuntos y las cuentas de la cabecera suman.
    if (arr.includes("#hardware")) return "hardware";
    if (arr.includes("#python")) return "python";
    if (arr.includes("#go")) return "go";
    return "otro";
  };

  const proyectos = dv.pages('"Red Team/Proyectos"')
    .where((p) => p.Dificultad != null && p.file.path !== YO)
    .sort((p) => p.file.name, "asc")
    .array();

  const baseHref = "Red Team/Proyectos/Proyectos ofensivos.base";
  const nGo = proyectos.filter((p) => langOf(p) === "go").length;
  const nPy = proyectos.filter((p) => langOf(p) === "python").length;
  const nHw = proyectos.filter((p) => langOf(p) === "hardware").length;
  const cuentaEstado = (k) => proyectos.filter((p) => claseEstado(p.Estado) === k).length;
  const porNivel = [1, 2, 3, 4, 5].map((d) => proyectos.filter((p) => Number(p.Dificultad) === d).length);
  const maxNivel = Math.max(1, ...porNivel);

  const kFold = "pkm-home:fold:proyectos";
  const abierto = localStorage.getItem(kFold) === "1";
  const UID = "pkm" + Math.random().toString(36).slice(2, 8);
  const sec = dv.container.createDiv({ cls: "pkm-section pkm-fold pkm-fold--sec" + (abierto ? " is-open" : ""), attr: { style: "--i:8", role: "region", "aria-label": "Proyectos ofensivos" } });

  const cab = sec.createDiv({ cls: "pkm-sh" });
  const btn = cab.createEl("button", { cls: "pkm-fold-btn pkm-fold-btn--sec", attr: { type: "button", "aria-expanded": String(abierto), "aria-controls": UID + "-proj" } });
  btn.innerHTML = CHEVRON + '<span class="pkm-sh-t">Proyectos ofensivos</span>';
  cab.insertAdjacentHTML("beforeend",
    `<span class="pkm-sh-i" role="img" tabindex="0" aria-label="${esc("El catálogo de proyectos de Red Team/Proyectos con Dificultad, de más simple a capstone. El histograma reparte los proyectos por dificultad (1 verde a 5 violeta). Plegado por defecto: es consulta, no algo de cada día. Los botones filtran por lenguaje, y «Hardware» aísla el tramo de proyectos con placa — esas notas llevan además su lenguaje, pero cuentan como hardware para que los cuatro botones sean disjuntos.")}">${INFO}</span>`);
  cab.insertAdjacentHTML("beforeend",
    `<span class="pkm-sh-n">${proyectos.length} proyectos · ${nGo} en Go · ${nPy} en Python · ${nHw} de hardware · ` +
    `${cuentaEstado("idea")} en idea · ${cuentaEstado("curso")} en curso · ${cuentaEstado("hecho")} terminados</span>` +
    `<span class="pkm-proj-hist" aria-label="Proyectos por dificultad, de 1 a 5">${porNivel.map((n, i) =>
      `<i data-dif="${i + 1}" style="height:${Math.max(8, (n / maxNivel) * 100)}%" aria-label="Dificultad ${i + 1}: ${n}"></i>`).join("")}</span>` +
    `<span class="pkm-sh-a"><a class="internal-link pkm-link" href="${esc(baseHref)}" data-href="${esc(baseHref)}">el catálogo</a></span>`);
  btn.addEventListener("click", () => {
    const o = !sec.classList.contains("is-open");
    sec.classList.toggle("is-open", o);
    btn.setAttribute("aria-expanded", String(o));
    localStorage.setItem(kFold, o ? "1" : "0");
  });

  const cuerpo = sec.createDiv({ cls: "pkm-fold-body", attr: { id: UID + "-proj" } });
  if (!proyectos.length) {
    cuerpo.createDiv({ cls: "dataview-error-box", text: "Ningún proyecto indexado todavía." });
  } else {
    const barra = cuerpo.createDiv({ cls: "pkm-langbar" });
    const projsDiv = cuerpo.createDiv({ cls: "pkm-projs" });
    projsDiv.innerHTML = proyectos.map((p) => {
      const m = p.file.name.match(/^(\d+)\s*-\s*(.+)$/);
      const num = m ? m[1] : "";
      const titulo = m ? m[2] : p.file.name;
      const dif = Number(p.Dificultad) || 0;
      const estado = String(p.Estado ?? "—");
      const ek = claseEstado(estado);
      const esf = p.Esfuerzo ? esc(String(p.Esfuerzo)) : "";
      const desc = p["Descripción"] ? esc(String(p["Descripción"])) : "";
      const pips = Array.from({ length: 5 }, (_, i) => `<i class="pkm-pip${i < dif ? " on" : ""}"></i>`).join("");
      return `<a class="internal-link pkm-proj" data-dif="${dif}" data-estado="${ek}" data-lang="${langOf(p)}" href="${esc(p.file.path)}" data-href="${esc(p.file.path)}" aria-label="${desc || esc(titulo)}">
<span class="pkm-proj-num">${esc(num)}</span>
<span class="pkm-proj-main"><span class="pkm-proj-name">${esc(titulo)}</span>${desc ? `<span class="pkm-proj-desc">${desc}</span>` : ""}</span>
<span class="pkm-proj-side"><span class="pkm-proj-pips" aria-label="Dificultad ${dif}/5">${pips}</span><span class="pkm-proj-estado" data-e="${ek}">${esc(estado)}</span>${esf ? `<span class="pkm-proj-esf">${esf}</span>` : ""}</span>
</a>`;
    }).join("");

    const aplicar = (f) => {
      projsDiv.dataset.filter = f;
      barra.querySelectorAll(".pkm-langbtn").forEach((b) => {
        b.classList.toggle("is-active", b.dataset.lang === f);
        b.setAttribute("aria-pressed", String(b.dataset.lang === f));
      });
      sessionStorage.setItem("pkm-home:lang", f);
    };
    const rotuloFiltro = (f, etq) =>
      f === "all" ? "todos los proyectos"
      : f === "hardware" ? "solo los proyectos de hardware, los que necesitan una placa"
      : "los proyectos en " + etq;
    [["all", "Todos", proyectos.length], ["go", "Go", nGo], ["python", "Python", nPy], ["hardware", "Hardware", nHw]].forEach(([f, etq, n]) => {
      const b = barra.createEl("button", { cls: "pkm-langbtn", attr: { type: "button", "aria-label": `Mostrar ${rotuloFiltro(f, etq)} (${n})` } });
      b.dataset.lang = f;
      b.insertAdjacentHTML("beforeend", `${esc(etq)}<span class="pkm-langbtn-n">${n}</span>`);
      b.addEventListener("click", () => aplicar(f));
    });
    aplicar(sessionStorage.getItem("pkm-home:lang") || "all");
  }
} catch (e) {
  dv.container.createDiv({ cls: "dataview-error-box", text: "No se ha podido construir el panel de proyectos: " + e.message });
}
```

<div class="pkm-foot">Zettelkasten en español · términos técnicos en inglés · índices en <code>.base</code> · contenido propio bajo CC BY-NC-SA 4.0, material de terceros con sus licencias</div>
