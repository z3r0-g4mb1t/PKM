---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Modern-Exploitation
  - IDOR
Descripción: "El mismo IDOR de segundo orden, pero sin código fuente"
Fecha de actualización: 2026-07-15
Nota previa: "[[01 - Second-Order IDOR (whitebox)]]"
Nota siguiente: "[[03 - Second-Order LFI]]"
Area: "[[Ataques de segundo orden.base|Ataques de segundo orden]]"
---

El mismo IDOR de segundo orden, pero **sin código fuente**. Sin whitebox, hay que inferir el comportamiento interno explorando la app y razonando cómo interactúan sus funciones.

# Identificar la referencia

Al abrir un fichero, la URL es `file.php?file=c81e728d9d4c2f636f067f89cc14862c` — el parámetro parece un **hash**. Además, el perfil (`profile.php`) muestra una **preview** (primeros caracteres) del último fichero accedido.

Para enumerar, aplicamos la metodología de [[09 - Bypass de referencias codificadas|referencias codificadas]] de Web Attacks: identificar cómo se calcula el hash. Un poco de investigación revela que <mark style="background: #FFB86CA6;">es el `MD5` del ID del fichero</mark> (`c81e728d...` = `md5("2")`). Con eso, un script itera IDs y detecta los válidos por el mensaje `File does not exist!`:

```python
import hashlib, requests

URL = "http://target/file.php"
COOKIE = {"PHPSESSID": "..."}

for file_id in range(1000):
    id_hash = hashlib.md5(str(file_id).encode()).hexdigest()
    r = requests.get(URL, params={"file": id_hash}, cookies=COOKIE)
    if "File does not exist!" not in r.text:
        print(f"Found file with id: {file_id} -> {id_hash}")
```

```shell-session
$ python3 discover_fileids.py
Found file with id: 1 -> c4ca4238a0b923820dcc509a6f75849b
Found file with id: 2 -> c81e728d9d4c2f636f067f89cc14862c
...
```

Sabemos que los ficheros 2, 3, 4 son nuestros. Al intentar acceder al **1** (de otro usuario), <mark style="background: #FFB8EBA6;">la app tiene un control de acceso que bloquea el acceso directo</mark>. El IDOR de primer orden falla, igual que en el caso whitebox.

# Explotar el segundo orden

La pregunta clave del blackbox: <mark style="background: #8000E1A6;">¿qué **otras** funciones se ven afectadas por nuestro intento fallido de acceso?</mark>. Aquí, aunque el acceso al fichero 1 se deniega, la app **igualmente** lo registra como "recientemente accedido" en la base de datos — y `profile.php` muestra los primeros caracteres del último fichero, **sin** un control de acceso adicional.

La cadena:

1. Enumeramos y encontramos el hash del fichero ajeno (id=1).
2. Pedimos `file.php?file=md5(1)` → el acceso directo se deniega, **pero** el fichero queda marcado como "reciente".
3. Abrimos `profile.php` → muestra la preview del fichero del admin. <mark style="background: #FF5582A6;">El control estaba en `file.php` pero no en la preview del perfil</mark> → IDOR de segundo orden.

# La dificultad del mundo real

> [!warning]+ En el lab es casi inevitable; en producción, no
> Esta app es tan pequeña que "tropiezas" con el segundo orden. Las apps reales tienen **decenas de funciones** que se afectan entre sí: exports, notificaciones, feeds de actividad, cachés, PDFs generados, webhooks. Descubrir el segundo orden exige <mark style="background: #FFB86CA6;">modelar cómo una acción "fallida" deja rastro en **otro** flujo sin control de acceso</mark>.

Metodología blackbox para segundo orden, desarrollada como procedimiento en el [[06 - Playbook de ataques de segundo orden|playbook]]:

1. **Enumera referencias** (IDs, hashes) y confirma dónde el acceso directo se bloquea.
2. **Cataloga los efectos secundarios** de cada acción: ¿qué se actualiza al acceder/intentar acceder? (previews, "recientes", contadores, logs visibles, notificaciones).
3. **Cruza**: por cada efecto secundario, comprueba si expone datos del objeto **sin** revalidar autorización.
4. **Canario**: marca objetos y busca dónde reaparecen (ver [[00 - Introducción a los ataques de segundo orden|intro]]).

Siguiente: llevamos el segundo orden al [[03 - Second-Order LFI|Local File Inclusion]].

## Referencias

- HTB Academy — *Web Attacks* ([[09 - Bypass de referencias codificadas|referencias codificadas]])
- PortSwigger — [Access control](https://portswigger.net/web-security/access-control)
- HTB Academy — *Modern Web Exploitation Techniques* (base, 2023)
