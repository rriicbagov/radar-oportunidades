-- Radar de Oportunidades: tabla pública de solo lectura y función de carga.
-- Fuente de verdad: data/oportunidades.json del repo rriicbagov/radar-oportunidades.

create table if not exists public.radar_oportunidades (
  id          text primary key,
  orden       integer not null,
  data        jsonb   not null,
  titulo      text    generated always as (data->>'title') stored,
  estado      text    generated always as (data->>'state') stored,
  producto    text    generated always as (data->>'product') stored,
  cierre      text    generated always as (data->>'deadline') stored,
  oculta      boolean generated always as (coalesce((data->>'hidden')::boolean, false)) stored,
  creada      timestamptz not null default now(),
  actualizada timestamptz not null default now()
);
comment on table public.radar_oportunidades is 'Radar de Oportunidades: una fila por convocatoria. data guarda el registro completo de oportunidades.json.';

alter table public.radar_oportunidades enable row level security;
revoke all on public.radar_oportunidades from anon, authenticated;
grant select on public.radar_oportunidades to anon, authenticated;
drop policy if exists "Lectura pública del radar" on public.radar_oportunidades;
create policy "Lectura pública del radar" on public.radar_oportunidades
  for select to anon, authenticated using (true);

-- Registro de cada carga (privado: RLS sin políticas).
create table if not exists public.radar_cargas (
  id        bigint generated always as identity primary key,
  fecha     timestamptz not null default now(),
  commit    text,
  total     integer not null,
  nuevas    integer not null,
  cambiadas integer not null,
  borradas  integer not null
);
alter table public.radar_cargas enable row level security;
revoke all on public.radar_cargas from anon, authenticated;

-- Reemplaza el contenido de la tabla por el JSON recibido, en una sola transacción.
create or replace function public.radar_cargar(payload jsonb, commit_sha text default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  n_total int; n_nuevas int; n_cambiadas int; n_borradas int;
begin
  if jsonb_typeof(payload) <> 'array' or jsonb_array_length(payload) = 0 then
    raise exception 'payload vacío o no es una lista';
  end if;

  create temp table _radar_in on commit drop as
    select e->>'id' as id, (o - 1)::int as orden, e as data
    from jsonb_array_elements(payload) with ordinality as t(e, o);

  if exists (select 1 from pg_temp._radar_in where id is null or id = '') then
    raise exception 'hay registros sin id';
  end if;
  if (select count(*) from pg_temp._radar_in) <> (select count(distinct id) from pg_temp._radar_in) then
    raise exception 'hay ids repetidos';
  end if;

  select count(*) into n_total from pg_temp._radar_in;
  select count(*) into n_nuevas from pg_temp._radar_in i
    where not exists (select 1 from public.radar_oportunidades r where r.id = i.id);
  select count(*) into n_cambiadas from pg_temp._radar_in i
    join public.radar_oportunidades r on r.id = i.id where r.data is distinct from i.data;

  delete from public.radar_oportunidades r
    where not exists (select 1 from pg_temp._radar_in i where i.id = r.id);
  get diagnostics n_borradas = row_count;

  insert into public.radar_oportunidades as r (id, orden, data)
    select id, orden, data from pg_temp._radar_in
  on conflict (id) do update
    set orden = excluded.orden, data = excluded.data,
        actualizada = case when r.data is distinct from excluded.data then now() else r.actualizada end
    where r.data is distinct from excluded.data or r.orden <> excluded.orden;

  insert into public.radar_cargas (commit, total, nuevas, cambiadas, borradas)
    values (commit_sha, n_total, n_nuevas, n_cambiadas, n_borradas);

  return jsonb_build_object('total', n_total, 'nuevas', n_nuevas, 'cambiadas', n_cambiadas, 'borradas', n_borradas);
end;
$$;

revoke all on function public.radar_cargar(jsonb, text) from public, anon, authenticated;
grant execute on function public.radar_cargar(jsonb, text) to service_role;
