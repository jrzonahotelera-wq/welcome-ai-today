-- Welcome AI Today - Parte A: generacion de parejas (marketing)
-- Idempotente: se puede ejecutar varias veces. NO toca welcome_calls ni profiles.
--
-- SUPUESTOS / AMBIGUEDADES (confirmar con el usuario):
--  1. "Hoy" = dia calendario America/Cancun, comparado contra mkt_couples.tour_date
--     (la fecha de la visita, no created_at).
--  2. Definiciones de las vistas:
--       invitadas            = parejas del dia con status <> 'cancelada'
--       confirmadas          = status en (confirmada, llego_restaurante, llego_sala)  (embudo acumulado)
--       llegaron_restaurante = status en (llego_restaurante, llego_sala)
--       llegaron_sala        = status = 'llego_sala'
--       no_show              = status = 'no_show'
--       pct_asistencia       = llegaron_sala / invitadas * 100 (1 decimal; NULL si invitadas = 0)
--  3. hostess tambien exige hotel_id (ademas de gerente_marketing_hotel): trabaja en un solo hotel.
--  4. Escritura: authenticated NO tiene insert/delete. La creacion de parejas (OPC / QR) y
--     restaurant_checkin_at los escribe una Edge Function con service_role (ignora RLS).
--     Unica excepcion: UPDATE de la hostess (y admin) de ese hotel, limitado por GRANT de
--     columnas a status y hostess_checkin_at (la hostess registra la llegada).
--     qualified / notes / demas columnas: solo service_role.
--  5. mkt_profiles: cada usuario lee solo su fila; se administra desde el panel / service_role.
--  6. Direccion de Marketing (Monica Ramos) = rol direccion_marketing, ve todos los hoteles.
--  7. mkt_opc_stats es del dia (como pide el spec); para rangos de fechas consultar mkt_couples.
--  8. Estructura real: 2 zonas (Norte, Sur). Hay hoteles CON sala de ventas (has_sales_room = true) y
--     hoteles que SOLO generan parejas (false). mkt_hotel_routes(origin_hotel_id, room_hotel_id) dice a que
--     sala(s) manda parejas cada hotel (los hoteles con sala se rutean a si mismos). Las rutas son
--     configurables (editar la tabla). mkt_couples.hotel_id = hotel de origen del OPC (la generacion se
--     atribuye a el); mkt_couples.room_hotel_id = sala destino (NULL = su propio hotel).
--     La visibilidad (RLS) y el check-in de la hostess usan la sala destino ademas del hotel de origen.

-- =====================================================================
-- 1. Tablas
-- =====================================================================
create table if not exists public.mkt_hotels (
  id                      uuid primary key default gen_random_uuid(),
  name                    text not null unique,
  zone                    text not null check (zone in ('Norte','Sur')),
  city                    text,
  marketing_manager_name  text,
  has_sales_room          boolean not null default true
);

create table if not exists public.mkt_hotel_routes (
  origin_hotel_id  uuid not null references public.mkt_hotels (id) on delete cascade,
  room_hotel_id    uuid not null references public.mkt_hotels (id) on delete cascade,
  primary key (origin_hotel_id, room_hotel_id)
);

create table if not exists public.mkt_opcs (
  id          uuid primary key default gen_random_uuid(),
  name        text not null,
  hotel_id    uuid not null references public.mkt_hotels (id) on delete restrict,
  active      boolean not null default true,
  created_at  timestamptz not null default now(),
  unique (id, hotel_id)   -- permite FK compuesta desde mkt_couples (hotel coherente con el OPC)
);

create table if not exists public.mkt_couples (
  id                    uuid primary key default gen_random_uuid(),
  opc_id                uuid not null,
  hotel_id              uuid not null,
  guest_name            text not null,
  guest_phone           text,
  created_at            timestamptz not null default now(),
  tour_date             date not null default ((now() at time zone 'America/Cancun')::date),
  qr_token              text not null unique,
  status                text not null default 'invitada'
                        check (status in ('invitada','confirmada','llego_restaurante','llego_sala','no_show','cancelada')),
  restaurant_checkin_at timestamptz,
  hostess_checkin_at    timestamptz,
  qualified             boolean,
  notes                 text,
  room_hotel_id         uuid references public.mkt_hotels (id) on delete restrict,  -- sala destino (NULL = hotel propio)
  constraint mkt_couples_opc_hotel_fk
    foreign key (opc_id, hotel_id) references public.mkt_opcs (id, hotel_id)
);

create table if not exists public.mkt_profiles (
  id          uuid primary key references auth.users (id) on delete cascade,
  role        text not null
              check (role in ('direccion_marketing','gerente_marketing_hotel','hostess','admin')),
  hotel_id    uuid references public.mkt_hotels (id) on delete restrict,
  created_at  timestamptz not null default now(),
  constraint mkt_profiles_scope_ck check (
    role not in ('gerente_marketing_hotel','hostess') or hotel_id is not null
  )
);

-- Upgrade de instalaciones previas (no-op en instalaciones nuevas)
alter table public.mkt_hotels  add column if not exists has_sales_room boolean not null default true;
alter table public.mkt_couples add column if not exists room_hotel_id uuid references public.mkt_hotels (id) on delete restrict;

create index if not exists mkt_hotel_routes_room_idx   on public.mkt_hotel_routes (room_hotel_id);
create index if not exists mkt_couples_room_idx        on public.mkt_couples (room_hotel_id);
create index if not exists mkt_opcs_hotel_idx          on public.mkt_opcs (hotel_id);
create index if not exists mkt_couples_hotel_date_idx  on public.mkt_couples (hotel_id, tour_date);
create index if not exists mkt_couples_opc_date_idx    on public.mkt_couples (opc_id, tour_date);
create index if not exists mkt_couples_date_idx        on public.mkt_couples (tour_date);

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
