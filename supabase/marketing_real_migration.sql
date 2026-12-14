-- Welcome AI Today - Migracion a la estructura REAL de marketing (ejecutar de una vez en el SQL editor).
-- Idempotente. Reemplaza los datos ficticios (solo mkt_couples, mkt_opcs, mkt_hotels y lo que cuelga de
-- ellos; NO toca mkt_profiles, welcome_calls ni profiles) por: 2 zonas (Norte, Sur), 11 hoteles con sala
-- (7 Norte + 4 Sur), 10 hoteles solo-parejas, rutas hotel->sala, 219 OPCs, 22,000 parejas de ejemplo
-- (400 dias), ventas de ejemplo y las vistas de metricas (penetracion, cierre, VPG, volumen).
-- Supuestos: ver cabeceras del bloque 4 (rutas/zonas) y de la seccion 6 (definiciones de metricas).
-- Si un mkt_profiles (gerente/hostess) apunta a un hotel ficticio, ese hotel NO se borra (el conteo de
-- hoteles sera > 21); reasigna ese perfil y vuelve a ejecutar.
-- Si ya habias ejecutado la version anterior (1,500 parejas / 8-12 OPCs), esta tambien la limpia.

begin;

-- =====================================================================
-- 1. Estructura nueva
-- =====================================================================
alter table public.mkt_hotels add column if not exists has_sales_room boolean not null default true;

create table if not exists public.mkt_hotel_routes (
  origin_hotel_id  uuid not null references public.mkt_hotels (id) on delete cascade,
  room_hotel_id    uuid not null references public.mkt_hotels (id) on delete cascade,
  primary key (origin_hotel_id, room_hotel_id)
);

alter table public.mkt_couples add column if not exists room_hotel_id uuid references public.mkt_hotels (id) on delete restrict;

create index if not exists mkt_hotel_routes_room_idx on public.mkt_hotel_routes (room_hotel_id);
create index if not exists mkt_couples_room_idx      on public.mkt_couples (room_hotel_id);
alter table public.mkt_hotel_routes enable row level security;

-- =====================================================================
-- 2. Borrar datos ficticios (orden de FKs). Real = id = md5('hotel-' || nombre); lo demas se borra.
-- =====================================================================
delete from public.mkt_couples c
using public.mkt_hotels h
where h.id in (c.hotel_id, c.room_hotel_id) and h.id <> md5('hotel-' || h.name)::uuid;

delete from public.mkt_opcs o
using public.mkt_hotels h
where h.id = o.hotel_id and h.id <> md5('hotel-' || h.name)::uuid;

-- Limpieza de una version anterior de este seed (parejas 'couple-real-*' y OPCs sembrados que ya no aplican)
delete from public.mkt_couples
where id in (select md5('couple-real-' || i)::uuid from generate_series(1, 1500) i);

delete from public.mkt_opcs o
where o.id in (select md5('opc-' || o.hotel_id || '-' || n)::uuid from generate_series(1, 12) n)
  and not exists (select 1 from public.mkt_couples c where c.opc_id = o.id)
  and o.id not in (
    select md5('opc-' || x.id || '-' || n)::uuid
    from (select id, row_number() over (order by name) - 1 as hn from public.mkt_hotels) x
    cross join generate_series(1, 12) n
    where n <= 9 + x.hn % 4);

delete from public.mkt_hotels h
where h.id <> md5('hotel-' || h.name)::uuid
  and not exists (select 1 from public.mkt_profiles p where p.hotel_id = h.id);

-- Zonas: solo Norte y Sur (ya no hay hoteles 'Centro' salvo el caso de perfiles descrito arriba)
alter table public.mkt_hotels drop constraint if exists mkt_hotels_zone_check;
alter table public.mkt_hotels add constraint mkt_hotels_zone_check check (zone in ('Norte','Sur')) not valid;

-- Rutas: se regeneran por completo en el bloque 4 (configuracion derivada del seed)
delete from public.mkt_hotel_routes;

-- =====================================================================
-- 3. Funciones, RLS, privilegios y vistas (copia de marketing_schema.sql, secciones 2-5)
-- =====================================================================
-- =====================================================================
-- 2. Funciones de rol (security definer para evitar recursion de RLS)
-- =====================================================================
create or replace function public.mkt_can_see_hotel(p_hotel uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.mkt_profiles p
    where p.id = (select auth.uid())
      and (
        p.role in ('direccion_marketing','admin')
        or (p.role in ('gerente_marketing_hotel','hostess') and p.hotel_id = p_hotel)
      )
  );
$$;

-- Quien puede registrar llegadas (UPDATE): hostess de ese hotel y admin.
create or replace function public.mkt_can_checkin_hotel(p_hotel uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.mkt_profiles p
    where p.id = (select auth.uid())
      and (
        p.role = 'admin'
        or (p.role = 'hostess' and p.hotel_id = p_hotel)
      )
  );
$$;

revoke all on function public.mkt_can_see_hotel(uuid)     from public, anon;
revoke all on function public.mkt_can_checkin_hotel(uuid) from public, anon;
grant execute on function public.mkt_can_see_hotel(uuid)     to authenticated;
grant execute on function public.mkt_can_checkin_hotel(uuid) to authenticated;

-- =====================================================================
-- 3. RLS
-- =====================================================================
alter table public.mkt_hotels   enable row level security;
alter table public.mkt_opcs     enable row level security;
alter table public.mkt_couples  enable row level security;
alter table public.mkt_profiles enable row level security;
alter table public.mkt_hotel_routes enable row level security;

drop policy if exists "mkt_profiles_select_own" on public.mkt_profiles;
create policy "mkt_profiles_select_own" on public.mkt_profiles
  for select to authenticated
  using (id = (select auth.uid()));

drop policy if exists "mkt_hotels_select_by_role" on public.mkt_hotels;
create policy "mkt_hotels_select_by_role" on public.mkt_hotels
  for select to authenticated
  using (public.mkt_can_see_hotel(id));

drop policy if exists "mkt_hotel_routes_select_by_role" on public.mkt_hotel_routes;
create policy "mkt_hotel_routes_select_by_role" on public.mkt_hotel_routes
  for select to authenticated
  using (public.mkt_can_see_hotel(origin_hotel_id) or public.mkt_can_see_hotel(room_hotel_id));

drop policy if exists "mkt_opcs_select_by_role" on public.mkt_opcs;
create policy "mkt_opcs_select_by_role" on public.mkt_opcs
  for select to authenticated
  using (public.mkt_can_see_hotel(hotel_id));

drop policy if exists "mkt_couples_select_by_role" on public.mkt_couples;
create policy "mkt_couples_select_by_role" on public.mkt_couples
  for select to authenticated
  using (public.mkt_can_see_hotel(hotel_id)
         or (room_hotel_id is not null and public.mkt_can_see_hotel(room_hotel_id)));

-- Unico UPDATE para authenticated: check-in de la hostess (columnas limitadas por GRANT abajo).
drop policy if exists "mkt_couples_update_checkin" on public.mkt_couples;
create policy "mkt_couples_update_checkin" on public.mkt_couples
  for update to authenticated
  using (public.mkt_can_checkin_hotel(coalesce(room_hotel_id, hotel_id)))
  with check (public.mkt_can_checkin_hotel(coalesce(room_hotel_id, hotel_id)));

-- Sin politicas para anon ni insert/delete (ver supuesto 4).

-- =====================================================================
-- 4. Privilegios (defensa en profundidad)
-- =====================================================================
revoke all on public.mkt_hotels, public.mkt_opcs, public.mkt_couples, public.mkt_profiles, public.mkt_hotel_routes
  from anon, authenticated;

grant select on public.mkt_hotels, public.mkt_opcs, public.mkt_couples, public.mkt_profiles, public.mkt_hotel_routes
  to authenticated;
grant update (status, hostess_checkin_at) on public.mkt_couples to authenticated;

-- =====================================================================
-- 5. Vistas del dia (America/Cancun). security_invoker => respetan RLS.
-- =====================================================================
drop view if exists public.mkt_zone_stats_hoy;
drop view if exists public.mkt_opc_stats;
drop view if exists public.mkt_hotel_stats_hoy;

-- Incluye TODOS los hoteles (con sala y solo-parejas): las parejas se atribuyen al hotel de origen.
create view public.mkt_hotel_stats_hoy
with (security_invoker = true) as
select
  h.id   as hotel_id,
  h.name as hotel,
  h.zone,
  (count(c.id) filter (where c.status <> 'cancelada'))::int                                   as invitadas,
  (count(c.id) filter (where c.status in ('confirmada','llego_restaurante','llego_sala')))::int as confirmadas,
  (count(c.id) filter (where c.status in ('llego_restaurante','llego_sala')))::int            as llegaron_restaurante,
  (count(c.id) filter (where c.status = 'llego_sala'))::int                                   as llegaron_sala,
  (count(c.id) filter (where c.status = 'no_show'))::int                                      as no_show,
  round(100.0 * count(c.id) filter (where c.status = 'llego_sala')
        / nullif(count(c.id) filter (where c.status <> 'cancelada'), 0), 1)                   as pct_asistencia,
  h.has_sales_room
from public.mkt_hotels h
left join public.mkt_couples c
  on c.hotel_id = h.id
 and c.tour_date = (now() at time zone 'America/Cancun')::date
group by h.id, h.name, h.zone, h.has_sales_room;

create view public.mkt_opc_stats
with (security_invoker = true) as
select
  o.id   as opc_id,
  o.name as opc,
  h.id   as hotel_id,
  h.name as hotel,
  h.zone,
  (count(c.id) filter (where c.status <> 'cancelada'))::int  as invitadas,
  (count(c.id) filter (where c.status = 'llego_sala'))::int  as llegaron_sala,
  round(100.0 * count(c.id) filter (where c.status = 'llego_sala')
        / nullif(count(c.id) filter (where c.status <> 'cancelada'), 0), 1) as pct_asistencia,
  h.has_sales_room
from public.mkt_opcs o
join public.mkt_hotels h on h.id = o.hotel_id
left join public.mkt_couples c
  on c.opc_id = o.id
 and c.tour_date = (now() at time zone 'America/Cancun')::date
group by o.id, o.name, h.id, h.name, h.zone, h.has_sales_room;

create view public.mkt_zone_stats_hoy
with (security_invoker = true) as
select
  zone,
  count(*)::int                                      as hoteles,
  (count(*) filter (where has_sales_room))::int      as salas,
  (count(*) filter (where not has_sales_room))::int  as solo_parejas,
  coalesce(sum(invitadas), 0)::int      as invitadas,
  coalesce(sum(confirmadas), 0)::int    as confirmadas,
  coalesce(sum(llegaron_restaurante), 0)::int as llegaron_restaurante,
  coalesce(sum(llegaron_sala), 0)::int  as llegaron_sala,
  coalesce(sum(no_show), 0)::int        as no_show,
  round(100.0 * sum(llegaron_sala) / nullif(sum(invitadas), 0), 1) as pct_asistencia
from public.mkt_hotel_stats_hoy
group by zone;

revoke all on public.mkt_hotel_stats_hoy, public.mkt_opc_stats, public.mkt_zone_stats_hoy from anon;
grant select on public.mkt_hotel_stats_hoy, public.mkt_opc_stats, public.mkt_zone_stats_hoy to authenticated;

-- =====================================================================
-- 6. Ventas y metricas (penetracion, cierre, VPG, volumen)
-- =====================================================================
-- Definiciones (SUPUESTOS, confirmar):
--   QS / "entraron a sala" = parejas con status 'llego_sala'.
--   penetracion % = entraron / invitadas (invitadas = no canceladas)
--   cierre %      = ventas / entraron      (una venta por pareja: mkt_sales.couple_id es unico)
--   VPG           = volumen_usd / entraron (volume per guest/tour)
--   parejas Q     = parejas con qualified = true (columna q_*)
--   Dia/mes/anio  = America/Cancun; mes y anio son acumulados hasta hoy (calendario).
--   Las parejas cuentan en su tour_date; las ventas en la fecha de sold_at.
--   Por OPC y por hotel las ventas se atribuyen al hotel de ORIGEN; "por sala" (mkt_room_metrics)
--   agrupa por sala destino. Solo direccion_marketing, admin y gerente del hotel ven ventas (no hostess).
-- Nunca se guardan datos de tarjetas ni de pago.

create table if not exists public.mkt_sales (
  id             uuid primary key default gen_random_uuid(),
  couple_id      uuid not null unique references public.mkt_couples (id) on delete cascade,
  room_hotel_id  uuid not null references public.mkt_hotels (id) on delete restrict,
  opc_id         uuid not null references public.mkt_opcs (id) on delete restrict,
  amount_usd     numeric(12,2) not null check (amount_usd >= 0),
  sold_at        timestamptz not null default now()
);
create index if not exists mkt_sales_room_sold_idx on public.mkt_sales (room_hotel_id, sold_at);
create index if not exists mkt_sales_opc_idx       on public.mkt_sales (opc_id);

create or replace function public.mkt_can_see_sales(p_hotel uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.mkt_profiles p
    where p.id = (select auth.uid())
      and (
        p.role in ('direccion_marketing','admin')
        or (p.role = 'gerente_marketing_hotel' and p.hotel_id = p_hotel)
      )
  );
$$;
revoke all on function public.mkt_can_see_sales(uuid) from public, anon;
grant execute on function public.mkt_can_see_sales(uuid) to authenticated;

alter table public.mkt_sales enable row level security;
drop policy if exists "mkt_sales_select_by_role" on public.mkt_sales;
create policy "mkt_sales_select_by_role" on public.mkt_sales
  for select to authenticated
  using (public.mkt_can_see_sales(room_hotel_id)
         or public.mkt_can_see_sales((select c.hotel_id from public.mkt_couples c where c.id = couple_id)));

revoke all on public.mkt_sales from anon, authenticated;
grant select on public.mkt_sales to authenticated;   -- solo lectura; escribe service_role

drop view if exists public.mkt_zone_metrics;
drop view if exists public.mkt_room_metrics;
drop view if exists public.mkt_hotel_metrics;
drop view if exists public.mkt_opc_metrics;
drop view if exists public.mkt_metric_events;

-- Eventos: una fila por pareja (invitada/entro/q) y una por venta (venta/monto)
create view public.mkt_metric_events
with (security_invoker = true) as
select c.opc_id, c.hotel_id, coalesce(c.room_hotel_id, c.hotel_id) as sala_id, c.tour_date as d,
       (c.status <> 'cancelada')::int as invitada,
       (c.status = 'llego_sala')::int as entro,
       (c.qualified is true)::int     as q,
       0 as venta, 0::numeric as monto
from public.mkt_couples c
union all
select s.opc_id, c.hotel_id, s.room_hotel_id, (s.sold_at at time zone 'America/Cancun')::date,
       0, 0, 0, 1, s.amount_usd
from public.mkt_sales s
join public.mkt_couples c on c.id = s.couple_id;

create view public.mkt_opc_metrics
with (security_invoker = true) as
select
  opc_id, opc, hotel_id, hotel, zone, has_sales_room,
  invitadas_hoy, entraron_hoy, q_hoy, ventas_hoy, volumen_usd_hoy,
  round(100.0 * entraron_hoy / nullif(invitadas_hoy, 0), 1) as penetracion_pct_hoy,
  round(100.0 * ventas_hoy   / nullif(entraron_hoy, 0), 1)  as cierre_pct_hoy,
  round(volumen_usd_hoy / nullif(entraron_hoy, 0), 0)       as vpg_hoy,
  invitadas_mes, entraron_mes, q_mes, ventas_mes, volumen_usd_mes,
  round(100.0 * entraron_mes / nullif(invitadas_mes, 0), 1) as penetracion_pct_mes,
  round(100.0 * ventas_mes   / nullif(entraron_mes, 0), 1)  as cierre_pct_mes,
  round(volumen_usd_mes / nullif(entraron_mes, 0), 0)       as vpg_mes,
  invitadas_anio, entraron_anio, q_anio, ventas_anio, volumen_usd_anio,
  round(100.0 * entraron_anio / nullif(invitadas_anio, 0), 1) as penetracion_pct_anio,
  round(100.0 * ventas_anio   / nullif(entraron_anio, 0), 1)  as cierre_pct_anio,
  round(volumen_usd_anio / nullif(entraron_anio, 0), 0)       as vpg_anio
from (
  select
    o.id as opc_id, o.name as opc, h.id as hotel_id, h.name as hotel, h.zone, h.has_sales_room,
  coalesce(sum(e.invitada) filter (where e.d = (now() at time zone 'America/Cancun')::date), 0)::int as invitadas_hoy,
  coalesce(sum(e.entro)    filter (where e.d = (now() at time zone 'America/Cancun')::date), 0)::int as entraron_hoy,
  coalesce(sum(e.q)        filter (where e.d = (now() at time zone 'America/Cancun')::date), 0)::int as q_hoy,
  coalesce(sum(e.venta)    filter (where e.d = (now() at time zone 'America/Cancun')::date), 0)::int as ventas_hoy,
  coalesce(sum(e.monto)    filter (where e.d = (now() at time zone 'America/Cancun')::date), 0)::numeric(14,2) as volumen_usd_hoy,
  coalesce(sum(e.invitada) filter (where e.d >= date_trunc('month', (now() at time zone 'America/Cancun')::date)::date and e.d <= (now() at time zone 'America/Cancun')::date), 0)::int as invitadas_mes,
  coalesce(sum(e.entro)    filter (where e.d >= date_trunc('month', (now() at time zone 'America/Cancun')::date)::date and e.d <= (now() at time zone 'America/Cancun')::date), 0)::int as entraron_mes,
  coalesce(sum(e.q)        filter (where e.d >= date_trunc('month', (now() at time zone 'America/Cancun')::date)::date and e.d <= (now() at time zone 'America/Cancun')::date), 0)::int as q_mes,
  coalesce(sum(e.venta)    filter (where e.d >= date_trunc('month', (now() at time zone 'America/Cancun')::date)::date and e.d <= (now() at time zone 'America/Cancun')::date), 0)::int as ventas_mes,
  coalesce(sum(e.monto)    filter (where e.d >= date_trunc('month', (now() at time zone 'America/Cancun')::date)::date and e.d <= (now() at time zone 'America/Cancun')::date), 0)::numeric(14,2) as volumen_usd_mes,
  coalesce(sum(e.invitada) filter (where e.d >= date_trunc('year', (now() at time zone 'America/Cancun')::date)::date and e.d <= (now() at time zone 'America/Cancun')::date), 0)::int as invitadas_anio,
  coalesce(sum(e.entro)    filter (where e.d >= date_trunc('year', (now() at time zone 'America/Cancun')::date)::date and e.d <= (now() at time zone 'America/Cancun')::date), 0)::int as entraron_anio,
  coalesce(sum(e.q)        filter (where e.d >= date_trunc('year', (now() at time zone 'America/Cancun')::date)::date and e.d <= (now() at time zone 'America/Cancun')::date), 0)::int as q_anio,
  coalesce(sum(e.venta)    filter (where e.d >= date_trunc('year', (now() at time zone 'America/Cancun')::date)::date and e.d <= (now() at time zone 'America/Cancun')::date), 0)::int as ventas_anio,
  coalesce(sum(e.monto)    filter (where e.d >= date_trunc('year', (now() at time zone 'America/Cancun')::date)::date and e.d <= (now() at time zone 'America/Cancun')::date), 0)::numeric(14,2) as volumen_usd_anio
  from public.mkt_opcs o
  join public.mkt_hotels h on h.id = o.hotel_id
  left join public.mkt_metric_events e on e.opc_id = o.id
  group by o.id, o.name, h.id, h.name, h.zone, h.has_sales_room
) t;

-- Por hotel de ORIGEN (todos: con sala y solo-parejas)
create view public.mkt_hotel_metrics
with (security_invoker = true) as
select
  hotel_id, hotel, zone, has_sales_room,
  invitadas_hoy, entraron_hoy, q_hoy, ventas_hoy, volumen_usd_hoy,
  round(100.0 * entraron_hoy / nullif(invitadas_hoy, 0), 1) as penetracion_pct_hoy,
  round(100.0 * ventas_hoy   / nullif(entraron_hoy, 0), 1)  as cierre_pct_hoy,
  round(volumen_usd_hoy / nullif(entraron_hoy, 0), 0)       as vpg_hoy,
  invitadas_mes, entraron_mes, q_mes, ventas_mes, volumen_usd_mes,
  round(100.0 * entraron_mes / nullif(invitadas_mes, 0), 1) as penetracion_pct_mes,
  round(100.0 * ventas_mes   / nullif(entraron_mes, 0), 1)  as cierre_pct_mes,
  round(volumen_usd_mes / nullif(entraron_mes, 0), 0)       as vpg_mes,
  invitadas_anio, entraron_anio, q_anio, ventas_anio, volumen_usd_anio,
  round(100.0 * entraron_anio / nullif(invitadas_anio, 0), 1) as penetracion_pct_anio,
  round(100.0 * ventas_anio   / nullif(entraron_anio, 0), 1)  as cierre_pct_anio,
  round(volumen_usd_anio / nullif(entraron_anio, 0), 0)       as vpg_anio
from (
  select
    h.id as hotel_id, h.name as hotel, h.zone, h.has_sales_room,
  coalesce(sum(e.invitada) filter (where e.d = (now() at time zone 'America/Cancun')::date), 0)::int as invitadas_hoy,
  coalesce(sum(e.entro)    filter (where e.d = (now() at time zone 'America/Cancun')::date), 0)::int as entraron_hoy,
  coalesce(sum(e.q)        filter (where e.d = (now() at time zone 'America/Cancun')::date), 0)::int as q_hoy,
  coalesce(sum(e.venta)    filter (where e.d = (now() at time zone 'America/Cancun')::date), 0)::int as ventas_hoy,
  coalesce(sum(e.monto)    filter (where e.d = (now() at time zone 'America/Cancun')::date), 0)::numeric(14,2) as volumen_usd_hoy,
  coalesce(sum(e.invitada) filter (where e.d >= date_trunc('month', (now() at time zone 'America/Cancun')::date)::date and e.d <= (now() at time zone 'America/Cancun')::date), 0)::int as invitadas_mes,
  coalesce(sum(e.entro)    filter (where e.d >= date_trunc('month', (now() at time zone 'America/Cancun')::date)::date and e.d <= (now() at time zone 'America/Cancun')::date), 0)::int as entraron_mes,
  coalesce(sum(e.q)        filter (where e.d >= date_trunc('month', (now() at time zone 'America/Cancun')::date)::date and e.d <= (now() at time zone 'America/Cancun')::date), 0)::int as q_mes,
  coalesce(sum(e.venta)    filter (where e.d >= date_trunc('month', (now() at time zone 'America/Cancun')::date)::date and e.d <= (now() at time zone 'America/Cancun')::date), 0)::int as ventas_mes,
  coalesce(sum(e.monto)    filter (where e.d >= date_trunc('month', (now() at time zone 'America/Cancun')::date)::date and e.d <= (now() at time zone 'America/Cancun')::date), 0)::numeric(14,2) as volumen_usd_mes,
  coalesce(sum(e.invitada) filter (where e.d >= date_trunc('year', (now() at time zone 'America/Cancun')::date)::date and e.d <= (now() at time zone 'America/Cancun')::date), 0)::int as invitadas_anio,
  coalesce(sum(e.entro)    filter (where e.d >= date_trunc('year', (now() at time zone 'America/Cancun')::date)::date and e.d <= (now() at time zone 'America/Cancun')::date), 0)::int as entraron_anio,
  coalesce(sum(e.q)        filter (where e.d >= date_trunc('year', (now() at time zone 'America/Cancun')::date)::date and e.d <= (now() at time zone 'America/Cancun')::date), 0)::int as q_anio,
  coalesce(sum(e.venta)    filter (where e.d >= date_trunc('year', (now() at time zone 'America/Cancun')::date)::date and e.d <= (now() at time zone 'America/Cancun')::date), 0)::int as ventas_anio,
  coalesce(sum(e.monto)    filter (where e.d >= date_trunc('year', (now() at time zone 'America/Cancun')::date)::date and e.d <= (now() at time zone 'America/Cancun')::date), 0)::numeric(14,2) as volumen_usd_anio
  from public.mkt_hotels h
  left join public.mkt_metric_events e on e.hotel_id = h.id
  group by h.id, h.name, h.zone, h.has_sales_room
) t;

-- Por SALA de ventas (destino): parejas que entraron y ventas del dia / mes / anio
create view public.mkt_room_metrics
with (security_invoker = true) as
select
  hotel_id, hotel, zone,
  invitadas_hoy, entraron_hoy, q_hoy, ventas_hoy, volumen_usd_hoy,
  round(100.0 * entraron_hoy / nullif(invitadas_hoy, 0), 1) as penetracion_pct_hoy,
  round(100.0 * ventas_hoy   / nullif(entraron_hoy, 0), 1)  as cierre_pct_hoy,
  round(volumen_usd_hoy / nullif(entraron_hoy, 0), 0)       as vpg_hoy,
  invitadas_mes, entraron_mes, q_mes, ventas_mes, volumen_usd_mes,
  round(100.0 * entraron_mes / nullif(invitadas_mes, 0), 1) as penetracion_pct_mes,
  round(100.0 * ventas_mes   / nullif(entraron_mes, 0), 1)  as cierre_pct_mes,
  round(volumen_usd_mes / nullif(entraron_mes, 0), 0)       as vpg_mes,
  invitadas_anio, entraron_anio, q_anio, ventas_anio, volumen_usd_anio,
  round(100.0 * entraron_anio / nullif(invitadas_anio, 0), 1) as penetracion_pct_anio,
  round(100.0 * ventas_anio   / nullif(entraron_anio, 0), 1)  as cierre_pct_anio,
  round(volumen_usd_anio / nullif(entraron_anio, 0), 0)       as vpg_anio
from (
  select
    h.id as hotel_id, h.name as hotel, h.zone,
  coalesce(sum(e.invitada) filter (where e.d = (now() at time zone 'America/Cancun')::date), 0)::int as invitadas_hoy,
  coalesce(sum(e.entro)    filter (where e.d = (now() at time zone 'America/Cancun')::date), 0)::int as entraron_hoy,
  coalesce(sum(e.q)        filter (where e.d = (now() at time zone 'America/Cancun')::date), 0)::int as q_hoy,
  coalesce(sum(e.venta)    filter (where e.d = (now() at time zone 'America/Cancun')::date), 0)::int as ventas_hoy,
  coalesce(sum(e.monto)    filter (where e.d = (now() at time zone 'America/Cancun')::date), 0)::numeric(14,2) as volumen_usd_hoy,
  coalesce(sum(e.invitada) filter (where e.d >= date_trunc('month', (now() at time zone 'America/Cancun')::date)::date and e.d <= (now() at time zone 'America/Cancun')::date), 0)::int as invitadas_mes,
  coalesce(sum(e.entro)    filter (where e.d >= date_trunc('month', (now() at time zone 'America/Cancun')::date)::date and e.d <= (now() at time zone 'America/Cancun')::date), 0)::int as entraron_mes,
  coalesce(sum(e.q)        filter (where e.d >= date_trunc('month', (now() at time zone 'America/Cancun')::date)::date and e.d <= (now() at time zone 'America/Cancun')::date), 0)::int as q_mes,
  coalesce(sum(e.venta)    filter (where e.d >= date_trunc('month', (now() at time zone 'America/Cancun')::date)::date and e.d <= (now() at time zone 'America/Cancun')::date), 0)::int as ventas_mes,
  coalesce(sum(e.monto)    filter (where e.d >= date_trunc('month', (now() at time zone 'America/Cancun')::date)::date and e.d <= (now() at time zone 'America/Cancun')::date), 0)::numeric(14,2) as volumen_usd_mes,
  coalesce(sum(e.invitada) filter (where e.d >= date_trunc('year', (now() at time zone 'America/Cancun')::date)::date and e.d <= (now() at time zone 'America/Cancun')::date), 0)::int as invitadas_anio,
  coalesce(sum(e.entro)    filter (where e.d >= date_trunc('year', (now() at time zone 'America/Cancun')::date)::date and e.d <= (now() at time zone 'America/Cancun')::date), 0)::int as entraron_anio,
  coalesce(sum(e.q)        filter (where e.d >= date_trunc('year', (now() at time zone 'America/Cancun')::date)::date and e.d <= (now() at time zone 'America/Cancun')::date), 0)::int as q_anio,
  coalesce(sum(e.venta)    filter (where e.d >= date_trunc('year', (now() at time zone 'America/Cancun')::date)::date and e.d <= (now() at time zone 'America/Cancun')::date), 0)::int as ventas_anio,
  coalesce(sum(e.monto)    filter (where e.d >= date_trunc('year', (now() at time zone 'America/Cancun')::date)::date and e.d <= (now() at time zone 'America/Cancun')::date), 0)::numeric(14,2) as volumen_usd_anio
  from public.mkt_hotels h
  left join public.mkt_metric_events e on e.sala_id = h.id
  where h.has_sales_room
  group by h.id, h.name, h.zone
) t;

-- Por zona + fila 'Total' (suma de todas las salas)
create view public.mkt_zone_metrics
with (security_invoker = true) as
select
  zone,
  invitadas_hoy, entraron_hoy, q_hoy, ventas_hoy, volumen_usd_hoy,
  round(100.0 * entraron_hoy / nullif(invitadas_hoy, 0), 1) as penetracion_pct_hoy,
  round(100.0 * ventas_hoy   / nullif(entraron_hoy, 0), 1)  as cierre_pct_hoy,
  round(volumen_usd_hoy / nullif(entraron_hoy, 0), 0)       as vpg_hoy,
  invitadas_mes, entraron_mes, q_mes, ventas_mes, volumen_usd_mes,
  round(100.0 * entraron_mes / nullif(invitadas_mes, 0), 1) as penetracion_pct_mes,
  round(100.0 * ventas_mes   / nullif(entraron_mes, 0), 1)  as cierre_pct_mes,
  round(volumen_usd_mes / nullif(entraron_mes, 0), 0)       as vpg_mes,
  invitadas_anio, entraron_anio, q_anio, ventas_anio, volumen_usd_anio,
  round(100.0 * entraron_anio / nullif(invitadas_anio, 0), 1) as penetracion_pct_anio,
  round(100.0 * ventas_anio   / nullif(entraron_anio, 0), 1)  as cierre_pct_anio,
  round(volumen_usd_anio / nullif(entraron_anio, 0), 0)       as vpg_anio
from (
  select
    coalesce(h.zone, 'Total') as zone,
  coalesce(sum(e.invitada) filter (where e.d = (now() at time zone 'America/Cancun')::date), 0)::int as invitadas_hoy,
  coalesce(sum(e.entro)    filter (where e.d = (now() at time zone 'America/Cancun')::date), 0)::int as entraron_hoy,
  coalesce(sum(e.q)        filter (where e.d = (now() at time zone 'America/Cancun')::date), 0)::int as q_hoy,
  coalesce(sum(e.venta)    filter (where e.d = (now() at time zone 'America/Cancun')::date), 0)::int as ventas_hoy,
  coalesce(sum(e.monto)    filter (where e.d = (now() at time zone 'America/Cancun')::date), 0)::numeric(14,2) as volumen_usd_hoy,
  coalesce(sum(e.invitada) filter (where e.d >= date_trunc('month', (now() at time zone 'America/Cancun')::date)::date and e.d <= (now() at time zone 'America/Cancun')::date), 0)::int as invitadas_mes,
  coalesce(sum(e.entro)    filter (where e.d >= date_trunc('month', (now() at time zone 'America/Cancun')::date)::date and e.d <= (now() at time zone 'America/Cancun')::date), 0)::int as entraron_mes,
  coalesce(sum(e.q)        filter (where e.d >= date_trunc('month', (now() at time zone 'America/Cancun')::date)::date and e.d <= (now() at time zone 'America/Cancun')::date), 0)::int as q_mes,
  coalesce(sum(e.venta)    filter (where e.d >= date_trunc('month', (now() at time zone 'America/Cancun')::date)::date and e.d <= (now() at time zone 'America/Cancun')::date), 0)::int as ventas_mes,
  coalesce(sum(e.monto)    filter (where e.d >= date_trunc('month', (now() at time zone 'America/Cancun')::date)::date and e.d <= (now() at time zone 'America/Cancun')::date), 0)::numeric(14,2) as volumen_usd_mes,
  coalesce(sum(e.invitada) filter (where e.d >= date_trunc('year', (now() at time zone 'America/Cancun')::date)::date and e.d <= (now() at time zone 'America/Cancun')::date), 0)::int as invitadas_anio,
  coalesce(sum(e.entro)    filter (where e.d >= date_trunc('year', (now() at time zone 'America/Cancun')::date)::date and e.d <= (now() at time zone 'America/Cancun')::date), 0)::int as entraron_anio,
  coalesce(sum(e.q)        filter (where e.d >= date_trunc('year', (now() at time zone 'America/Cancun')::date)::date and e.d <= (now() at time zone 'America/Cancun')::date), 0)::int as q_anio,
  coalesce(sum(e.venta)    filter (where e.d >= date_trunc('year', (now() at time zone 'America/Cancun')::date)::date and e.d <= (now() at time zone 'America/Cancun')::date), 0)::int as ventas_anio,
  coalesce(sum(e.monto)    filter (where e.d >= date_trunc('year', (now() at time zone 'America/Cancun')::date)::date and e.d <= (now() at time zone 'America/Cancun')::date), 0)::numeric(14,2) as volumen_usd_anio
  from public.mkt_hotels h
  join public.mkt_metric_events e on e.hotel_id = h.id
  group by rollup (h.zone)
) t;

revoke all on public.mkt_metric_events, public.mkt_opc_metrics, public.mkt_hotel_metrics,
              public.mkt_room_metrics, public.mkt_zone_metrics from anon;
grant select on public.mkt_metric_events, public.mkt_opc_metrics, public.mkt_hotel_metrics,
                public.mkt_room_metrics, public.mkt_zone_metrics to authenticated;

-- =====================================================================
-- 4. Datos reales + OPCs, parejas y ventas de ejemplo (copia de marketing_seed.sql)
-- =====================================================================
-- Datos REALES de estructura (hoteles, rutas) + OPCs y parejas de EJEMPLO ficticios.
-- Ejecutar despues de marketing_schema.sql. Idempotente: ids deterministicos + on conflict.
-- 2 zonas (Norte, Sur) · 11 hoteles con sala de ventas (7 Norte + 4 Sur) · 10 hoteles que SOLO generan parejas.
-- Cada hotel tiene 9-12 OPCs (nombres inventados, sin personas reales) -> 219 OPCs.
-- 22,000 parejas de ejemplo (~55/dia, hoy + 399 dias atras) y ventas de ejemplo (cierre 15-30% por sala,
-- 15-25 mil USD por venta) para que dia / mes / anio tengan numeros. Todo FICTICIO.
-- NO crea mkt_profiles (requieren usuarios reales de auth.users). Ejemplo para despues:
--   insert into public.mkt_profiles (id, role, hotel_id) values ('<uuid auth>', 'direccion_marketing', null);
--
-- SUPUESTOS (revisar; todo es configurable editando mkt_hotels / mkt_hotel_routes):
--  * Zona de los hoteles solo-parejas = zona geografica de origen (Vivid: Sur; Jade, Sapphire, Zilara,
--    Sands, Breathless: Norte; Puerto Aventuras, Secrets Tulum, Secrets Cozumel: Sur).
--  * Dreams Sands -> Dreams Playa Mujeres y Dreams Natura; Breathless Riviera Cancun -> Secrets Mirabel y
--    Secrets Playa Blanca (el brief no dice a que sala; ASIGNACION SUPUESTA).
--  * Jade (Dreams Jade / "Now Jade") SOLO manda parejas (a Moxche).
--  * Cozumel tiene UNA sola sala: Secrets Aura Cozumel. Dreams Cozumel y Secrets Cozumel mandan parejas a ella.
--    NOMBRE DUDOSO: el usuario mencionó otros dos hoteles de Cozumel sin nombre claro; aqui solo se
--    incluye 'Secrets Cozumel' (nombre dado en el brief). Agregar los otros dos en mkt_hotels + ruta.
--  * Hyatt Ziva tiene sala propia (Norte) y ademas manda a Secrets Moxche.
--  * Los hoteles con sala se rutean a si mismos (fila origen = sala).

-- Hoteles. id = md5('hotel-' || nombre)
insert into public.mkt_hotels (id, name, zone, city, has_sales_room)
select md5('hotel-' || name)::uuid, name, zone, city, has_room
from (values
  -- Salas de ventas NORTE
  ('Secrets Mirabel',                  'Norte', 'Cancun',          true),
  ('Hyatt Ziva',                       'Norte', 'Cancun',          true),
  ('Secrets Playa Blanca',             'Norte', 'Costa Mujeres',   true),
  ('Dreams Playa Mujeres',             'Norte', 'Playa Mujeres',   true),
  ('Dreams Natura',                    'Norte', 'Cancun',          true),
  ('Secrets Impression Isla Mujeres',  'Norte', 'Isla Mujeres',    true),
  ('Secrets Maroma',                   'Norte', 'Playa del Carmen',true),
  -- Salas de ventas SUR (Dreams Cozumel NO es sala: solo manda a Secrets Aura Cozumel)
  ('Secrets Moxche',                   'Sur',   'Playa del Carmen',true),
  ('Secrets Akumal',                   'Sur',   'Akumal',          true),
  ('Dreams Tulum',                     'Sur',   'Tulum',           true),
  ('Secrets Aura Cozumel',             'Sur',   'Cozumel',         true),
  -- Solo generan parejas
  ('Dreams Cozumel',                   'Sur',   'Cozumel',         false),
  ('Hyatt Vivid',                      'Sur',   'Playa del Carmen',false),
  ('Dreams Jade',                      'Norte', 'Puerto Morelos',  false),
  ('Dreams Sapphire',                  'Norte', 'Puerto Morelos',  false),
  ('Hyatt Zilara',                     'Norte', 'Cancun',          false),
  ('Dreams Puerto Aventuras',          'Sur',   'Puerto Aventuras',false),
  ('Secrets Tulum',                    'Sur',   'Tulum',           false),
  ('Secrets Cozumel',                  'Sur',   'Cozumel',         false),
  ('Dreams Sands',                     'Norte', 'Cancun',          false),
  ('Breathless Riviera Cancun',        'Norte', 'Puerto Morelos',  false)
) v(name, zone, city, has_room)
on conflict (id) do update
  set name = excluded.name, zone = excluded.zone, city = excluded.city, has_sales_room = excluded.has_sales_room;

-- Rutas: hoteles con sala -> a si mismos
insert into public.mkt_hotel_routes (origin_hotel_id, room_hotel_id)
select id, id from public.mkt_hotels where has_sales_room
on conflict do nothing;

-- Rutas: hoteles solo-parejas -> sala(s) destino (EDITABLE)
insert into public.mkt_hotel_routes (origin_hotel_id, room_hotel_id)
select o.id, r.id
from (values
  ('Hyatt Vivid',               'Secrets Moxche'),
  ('Dreams Jade',               'Secrets Moxche'),
  ('Dreams Sapphire',           'Secrets Moxche'),
  ('Hyatt Ziva',                'Secrets Moxche'),
  ('Hyatt Zilara',              'Secrets Moxche'),
  ('Dreams Puerto Aventuras',   'Secrets Akumal'),
  ('Dreams Puerto Aventuras',   'Dreams Tulum'),
  ('Secrets Tulum',             'Secrets Akumal'),
  ('Secrets Tulum',             'Dreams Tulum'),
  ('Dreams Cozumel',            'Secrets Aura Cozumel'),
  ('Secrets Cozumel',           'Secrets Aura Cozumel'),   -- nombre de hotel DUDOSO (ver cabecera)
  ('Dreams Sands',              'Dreams Playa Mujeres'),   -- SUPUESTO
  ('Dreams Sands',              'Dreams Natura'),          -- SUPUESTO
  ('Breathless Riviera Cancun', 'Secrets Mirabel'),        -- SUPUESTO
  ('Breathless Riviera Cancun', 'Secrets Playa Blanca')    -- SUPUESTO
) v(origin_name, room_name)
join public.mkt_hotels o on o.name = v.origin_name
join public.mkt_hotels r on r.name = v.room_name
on conflict do nothing;

-- OPCs: 9 a 12 por hotel (9 + hn % 4). Nombres ficticios.
insert into public.mkt_opcs (id, name, hotel_id, active)
select
  md5('opc-' || h.id || '-' || n)::uuid,
  (array['Andres','Brenda','Carlos','Diana','Emilio','Fernanda','Gael','Itzel','Joaquin','Karla',
         'Leonel','Mireya','Nestor','Olga','Pablo','Rosa','Sergio','Tania','Ulises','Vanessa',
         'Jason','Megan','Tyler','Ashley','Brandon','Chloe','Derek','Emily','Kyle','Hannah'])[1 + ((h.hn * 7 + n * 3) % 30)]
    || ' ' ||
  (array['Mora','Salinas','Tapia','Ibarra','Zavala','Cuevas','Duran','Lara','Pacheco','Mendoza',
         'Aguilar','Cardenas','Beltran','Carter','Bennett','Hayes','Russell','Foster','Reyes','Valdez',
         'Soto','Campos','Ortega','Medina'])[1 + ((h.hn * 11 + n * 7) % 24)],
  h.id,
  not (n = 8 and h.hn % 3 = 0)   -- algunos OPCs inactivos
from (select id, row_number() over (order by name) - 1 as hn from public.mkt_hotels) h
cross join generate_series(1, 12) n
where n <= 9 + h.hn % 4
on conflict (id) do nothing;

-- 22,000 parejas en 400 dias (~55/dia), estados realistas (no todas llegan). Hotel = origen del OPC;
-- sala destino elegida entre las rutas del hotel (reparto uniforme).
with base as (
  select
    i,
    (i - 1) % 21                              as hn,     -- hotel (21 hoteles)
    (i % 400)                                 as d_off,  -- dias atras (0 = hoy)
    random()                                  as r,
    random()                                  as r2
  from generate_series(1, 22000) i
), h as (
  select id, row_number() over (order by name) - 1 as hn from public.mkt_hotels
), rt as (
  select origin_hotel_id, room_hotel_id,
         row_number() over (partition by origin_hotel_id order by room_hotel_id) - 1 as rn,
         count(*)    over (partition by origin_hotel_id) as cn
  from public.mkt_hotel_routes
), calc as (
  select
    b.*, h.id as hotel_id,
    md5('opc-' || h.id || '-' || (((b.i - 1) / 21) % (9 + b.hn % 4) + 1))::uuid as opc_id,
    rt.room_hotel_id,
    ((now() at time zone 'America/Cancun')::date - b.d_off) as tour_date,
    case
      when b.d_off = 0 then               -- hoy: aun en proceso
        case when b.r < 0.25 then 'invitada'
             when b.r < 0.55 then 'confirmada'
             when b.r < 0.70 then 'llego_restaurante'
             when b.r < 0.95 then 'llego_sala'
             else 'cancelada' end
      else                                -- dias pasados: ya resuelto
        case when b.r < 0.52 then 'llego_sala'
             when b.r < 0.62 then 'llego_restaurante'  -- fueron al restaurante pero no pasaron a sala
             when b.r < 0.88 then 'no_show'
             else 'cancelada' end
    end as status
  from base b
  join h on h.hn = b.hn
  left join rt on rt.origin_hotel_id = h.id and rt.rn = b.i % rt.cn
)
insert into public.mkt_couples
  (id, opc_id, hotel_id, room_hotel_id, guest_name, guest_phone, created_at, tour_date, qr_token,
   status, restaurant_checkin_at, hostess_checkin_at, qualified, notes)
select
  md5('couple-s2-' || i)::uuid,
  opc_id,
  hotel_id,
  room_hotel_id,
  (array['Alejandro','Beatriz','Cristian','Daniela','Eduardo','Fabiola','Gerardo','Helena','Ivan','Julia',
         'Kevin','Laura','Mauricio','Natalia','Oscar','Patricia'])[1 + (i % 16)]
    || ' y ' ||
  (array['Sofia','Ricardo','Valeria','Hugo','Monica','Raul','Ines','Samuel','Camila','Arturo',
         'Regina','Ernesto','Paulina','Manuel','Alicia','Diego'])[1 + ((i * 7) % 16)]
    || ' ' ||
  (array['Navarro','Robledo','Escobar','Fuentes','Gallardo','Heredia','Maldonado','Orozco','Pineda','Quiroz',
         'Rangel','Sandoval','Trujillo','Urbina','Villarreal','Zamora'])[1 + ((i * 5) % 16)],
  case when r2 < 0.85 then '+52 998 555 ' || lpad((1000 + i)::text, 4, '0') end,
  least(now(), (tour_date::timestamp - ((1 + (r2 * 3)::int) || ' days')::interval + interval '10 hours')
               at time zone 'America/Cancun'),
  tour_date,
  encode(sha256((random()::text || clock_timestamp()::text || i::text)::bytea), 'hex'),
  status,
  case when status in ('llego_restaurante','llego_sala')
       then least(now(), (tour_date::timestamp + interval '8 hours' + (r2 * 120 || ' minutes')::interval)
                         at time zone 'America/Cancun') end,
  case when status = 'llego_sala'
       then least(now(), (tour_date::timestamp + interval '9 hours' + (r2 * 120 + 25 || ' minutes')::interval)
                         at time zone 'America/Cancun') end,
  case when status = 'llego_sala' and d_off > 0 then r2 < 0.75 end,
  case when status = 'cancelada' then 'Cancelo por cambio de planes' end
from calc
on conflict (id) do nothing;

-- Ventas de ejemplo: solo parejas que llegaron a sala. Cierre por sala 15-30% (determinista por sala),
-- ticket 15,000-25,000 USD. Decision y monto deterministas (hash del id) => re-ejecutar no cambia nada.
insert into public.mkt_sales (id, couple_id, room_hotel_id, opc_id, amount_usd, sold_at)
select
  md5('sale-' || c.id)::uuid,
  c.id,
  coalesce(c.room_hotel_id, c.hotel_id),
  c.opc_id,
  (15000 + round(get_byte(decode(md5('amt-' || c.id), 'hex'), 1) / 255.0 * 100) * 100)::numeric(12,2),
  least(now(), c.hostess_checkin_at + interval '2 hours'
               + (get_byte(decode(md5('amt-' || c.id), 'hex'), 2) % 120) * interval '1 minute')
from public.mkt_couples c
where c.status = 'llego_sala'
  and c.hostess_checkin_at is not null
  and c.qualified is not false
  and get_byte(decode(md5('sale-' || c.id), 'hex'), 0) / 255.0
      < (0.15 + get_byte(decode(md5('rate-' || coalesce(c.room_hotel_id, c.hotel_id)), 'hex'), 0) / 255.0 * 0.15)
        / (case when c.qualified then 0.75 else 1 end)
on conflict do nothing;

commit;

-- =====================================================================
-- 5. Verificacion. Esperado: hoteles 21 (11 con sala + 10 solo-parejas); Norte 12 (7+5), Sur 9 (4+5);
--    rutas 26 (11 propias + 15); OPCs 219 (9-12 por hotel); parejas 22000; ventas > 0 (cierre 15-30%).
-- =====================================================================
select * from (
  select 1 as o, 'hoteles_total' as metrica, count(*)::text as valor from public.mkt_hotels
  union all select 2, 'hoteles_con_sala',   count(*)::text from public.mkt_hotels where has_sales_room
  union all select 3, 'hoteles_solo_parejas', count(*)::text from public.mkt_hotels where not has_sales_room
  union all select 4, 'rutas',              count(*)::text from public.mkt_hotel_routes
  union all select 5, 'opcs_total',         count(*)::text from public.mkt_opcs
  union all select 6, 'parejas_total',      count(*)::text from public.mkt_couples
  union all select 7, 'ventas_total',       count(*)::text from public.mkt_sales
  union all select 10, 'zona ' || zone || ': hoteles/salas/solo-parejas',
         count(*) || ' / ' || count(*) filter (where has_sales_room) || ' / ' || count(*) filter (where not has_sales_room)
    from public.mkt_hotels group by zone
  union all select 20, 'zona ' || h.zone || ': OPCs', count(*)::text
    from public.mkt_opcs o join public.mkt_hotels h on h.id = o.hotel_id group by h.zone
  union all select 30, 'zona ' || h.zone || ': parejas', count(*)::text
    from public.mkt_couples c join public.mkt_hotels h on h.id = c.hotel_id group by h.zone
  union all select 40, 'opcs por hotel (min-max)', min(n) || ' - ' || max(n)
    from (select count(*) n from public.mkt_opcs group by hotel_id) t
  union all select 50, 'metricas ' || zone || ' (hoy/mes/anio): entraron | ventas | cierre% | VPG | volumen USD',
         entraron_hoy || '/' || entraron_mes || '/' || entraron_anio || ' | ' || ventas_hoy || '/' || ventas_mes || '/' || ventas_anio
         || ' | ' || coalesce(cierre_pct_anio::text, '-') || ' | ' || coalesce(vpg_anio::text, '-') || ' | ' || volumen_usd_anio
    from public.mkt_zone_metrics
) v order by o, metrica;
