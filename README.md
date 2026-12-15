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
