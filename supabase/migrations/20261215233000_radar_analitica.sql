-- Radar de Oportunidades: analítica propia, sin cookies ni datos personales.
-- La página (assets/radar-analitica.js) solo puede INSERTAR eventos; nadie puede leerlos con la clave pública.
-- El panel (panel.html) lee un resumen con radar_estadisticas(), que pide la clave del panel.

create table if not exists public.radar_eventos (
  id          bigint generated always as identity primary key,
  creado      timestamptz not null default now(),
  tipo        text not null check (tipo in ('visita', 'ficha', 'clic', 'busqueda', 'pestana', 'tematica')),
  oportunidad text check (char_length(oportunidad) <= 120),
  detalle     text check (char_length(detalle) <= 120),
  origen      text check (char_length(origen) <= 40),
  sesion      text check (char_length(sesion) <= 40),
  dispositivo text check (dispositivo in ('movil', 'tableta', 'escritorio')),
  referente   text check (char_length(referente) <= 120)
);
comment on table public.radar_eventos is 'Analítica del radar: un evento por visita, ficha abierta, clic a la convocatoria, búsqueda o filtro. sesion es un id aleatorio por pestaña del navegador (sessionStorage), no identifica personas.';

create index if not exists radar_eventos_creado_idx on public.radar_eventos (creado);
create index if not exists radar_eventos_sesion_idx on public.radar_eventos (sesion, creado);

alter table public.radar_eventos enable row level security;
revoke all on public.radar_eventos from anon, authenticated;
grant insert (tipo, oportunidad, detalle, origen, sesion, dispositivo, referente) on public.radar_eventos to anon, authenticated;
drop policy if exists "La página registra eventos" on public.radar_eventos;
create policy "La página registra eventos" on public.radar_eventos
  for insert to anon, authenticated with check (true);

-- Freno simple contra abusos: como máximo 300 eventos por sesión y por hora.
create or replace function public.radar_eventos_freno()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.sesion is null or new.sesion = '' then
    raise exception 'falta sesion';
  end if;
  if (select count(*) from public.radar_eventos e
      where e.sesion = new.sesion and e.creado > now() - interval '1 hour') >= 300 then
    return null; -- se descarta en silencio
  end if;
  return new;
end;
$$;
revoke all on function public.radar_eventos_freno() from public, anon, authenticated;

drop trigger if exists radar_eventos_freno on public.radar_eventos;
create trigger radar_eventos_freno before insert on public.radar_eventos
  for each row execute function public.radar_eventos_freno();

-- Clave del panel (solo el hash). Privada: RLS sin políticas.
create table if not exists public.radar_panel (
  id         int primary key default 1 check (id = 1),
  clave_hash text not null
);
alter table public.radar_panel enable row level security;
revoke all on public.radar_panel from anon, authenticated;

-- Resumen para el panel. Devuelve null si la clave no coincide.
create or replace function public.radar_estadisticas(clave text, dias int default 30)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  desde timestamptz;
  res jsonb;
begin
  if not exists (select 1 from public.radar_panel p
                 where p.clave_hash = extensions.crypt(clave, p.clave_hash)) then
    return null;
  end if;
  dias := least(greatest(coalesce(dias, 30), 1), 400);
  desde := date_trunc('day', now() at time zone 'America/Argentina/Cordoba') at time zone 'America/Argentina/Cordoba'
           - make_interval(days => dias - 1);

  with ev as (
    select e.*, (e.creado at time zone 'America/Argentina/Cordoba')::date as dia
    from public.radar_eventos e where e.creado >= desde
  )
  select jsonb_build_object(
    'desde', (desde at time zone 'America/Argentina/Cordoba')::date,
    'dias', dias,
    'totales', (select jsonb_build_object(
        'visitas',  count(*) filter (where tipo = 'visita'),
        'sesiones', count(distinct sesion) filter (where tipo = 'visita'),
        'fichas',   count(*) filter (where tipo = 'ficha'),
        'clics',    count(*) filter (where tipo = 'clic'),
        'busquedas', count(*) filter (where tipo = 'busqueda')) from ev),
    'por_dia', (select coalesce(jsonb_agg(jsonb_build_object('dia', d.dia::date, 'visitas', coalesce(x.v, 0), 'sesiones', coalesce(x.s, 0)) order by d.dia), '[]')
        from generate_series((desde at time zone 'America/Argentina/Cordoba')::date,
                             (now() at time zone 'America/Argentina/Cordoba')::date, interval '1 day') as d(dia)
        left join (select dia, count(*) v, count(distinct sesion) s from ev where tipo = 'visita' group by dia) x
          on x.dia = d.dia::date),
    'oportunidades', (select coalesce(jsonb_agg(t order by t.fichas + t.clics desc, t.titulo), '[]') from (
        select ev.oportunidad as id,
               coalesce(r.titulo, ev.oportunidad) as titulo,
               r.producto,
               (r.id is not null and not r.oculta and coalesce(r.estado, '') <> 'Cerrada') as vigente,
               count(*) filter (where tipo = 'ficha') as fichas,
               count(*) filter (where tipo = 'clic') as clics
        from ev left join public.radar_oportunidades r on r.id = ev.oportunidad
        where ev.tipo in ('ficha', 'clic') and ev.oportunidad is not null
        group by ev.oportunidad, r.id, r.titulo, r.producto, r.oculta, r.estado
        order by count(*) desc limit 30) t),
    'busquedas', (select coalesce(jsonb_agg(t order by t.n desc, t.termino), '[]') from (
        select lower(detalle) as termino, count(*) as n from ev
        where tipo = 'busqueda' and detalle is not null
        group by lower(detalle) order by count(*) desc limit 20) t),
    'origenes', (select coalesce(jsonb_agg(t order by t.n desc), '[]') from (
        select coalesce(nullif(referente, ''), 'Directo o sin dato') as origen, count(*) as n from ev
        where tipo = 'visita' group by 1 order by 2 desc limit 10) t),
    'dispositivos', (select coalesce(jsonb_object_agg(coalesce(dispositivo, 'sin dato'), n), '{}') from (
        select dispositivo, count(*) as n from ev where tipo = 'visita' group by dispositivo) t),
    'pestanas', (select coalesce(jsonb_object_agg(detalle, n), '{}') from (
        select detalle, count(*) as n from ev where tipo = 'pestana' and detalle is not null group by detalle) t),
    'tematicas', (select coalesce(jsonb_agg(t order by t.n desc), '[]') from (
        select detalle as tematica, count(*) as n from ev where tipo = 'tematica' and detalle is not null
        group by detalle order by 2 desc limit 12) t)
  ) into res;
  return res;
end;
$$;
revoke all on function public.radar_estadisticas(text, int) from public;
grant execute on function public.radar_estadisticas(text, int) to anon, authenticated;
