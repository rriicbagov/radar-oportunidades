# radar-oportunidades

Radar de oportunidades de la Subsecretaría de Relaciones Internacionales.
Sitio: https://rriicbagov.github.io/radar-oportunidades/

## Cómo se actualizan los datos

1. Todos los días a las 7:41 (hora de Córdoba) una tarea de Claude copia el radar a este repo:
   `index.html`, `data/oportunidades.json` y el logo.
2. Cada vez que cambia `data/oportunidades.json`, y además todos los días a las 8:15, el
   Action **Cargar radar en Supabase** (`.github/workflows/cargar-supabase.yml`) llama a la
   función `radar-sync` del proyecto Supabase `radar-oportunidades`, que lee el JSON de `main`
   y lo carga en la tabla `public.radar_oportunidades` (altas, cambios y bajas).
3. La página lee los datos de Supabase con `assets/radar-datos.js`. Si Supabase no responde,
   usa `data/oportunidades.json` como respaldo.

Esquema de la base: `supabase/migrations/`. Código de la función: `supabase/functions/radar-sync/`.
La tabla es de solo lectura para el público; solo la función puede escribir.

## Analítica

`assets/radar-analitica.js` registra en la tabla `public.radar_eventos` de Supabase las visitas,
las fichas abiertas, los clics al enlace de cada convocatoria, las búsquedas, las pestañas y las
temáticas elegidas. No usa cookies ni guarda datos personales: cada pestaña del navegador recibe
un id aleatorio que se borra al cerrarla. El público solo puede insertar eventos, no leerlos.

- **Panel:** `panel.html` (https://rriicbagov.github.io/radar-oportunidades/panel.html), con clave.
  Lee el resumen con la función `radar_estadisticas(clave, dias)`; la clave se guarda solo como hash
  en `public.radar_panel`.
- **No contar tus visitas:** abre el sitio una vez con `?no-medir` (o marca la casilla en el panel).
  Con `?medir` se vuelve a contar.
- **Campañas:** agrega `?utm_source=nombre` a los enlaces que compartas para ver de dónde llegan.
- La sincronización diaria (`sync.py`) vuelve a insertar el script en `index.html` cada vez que
  copia el radar, así que no se pierde.
