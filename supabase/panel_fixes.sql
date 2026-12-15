-- =====================================================================
-- panel_fixes.sql — correcciones del panel de marketing (idempotente)
-- Ejecutar DESPUES de marketing_schema/real_migration y opc_flow.sql.
--
--  1. mkt_profiles.display_name: nombre legible para mostrar (no es el correo).
--  2. mkt_sender_label(): nombre legible de quien envio un premanifiesto
--     (security definer, solo si quien pregunta puede ver esa sala; nunca toca auth.users).
--  3. mkt_premanifest_status: agrega la columna sent_by_name (al final; sent_by sigue igual).
--
-- No-show: se calcula en el panel (no en vista): pareja no cancelada cuya fecha de tour ya
-- paso (America/Cancun) y que no llego a sala. El dia en curso nunca cuenta como no-show.
-- =====================================================================

-- 1. Nombre para mostrar
alter table public.mkt_profiles add column if not exists display_name text;

-- Ejemplo (rellenar con nombres reales; NO usar correos):
--   update public.mkt_profiles set display_name = 'Laura Méndez' where id = '<uuid del usuario>';

-- 2. Etiqueta legible del remitente
create or replace function public.mkt_sender_label(p_user uuid, p_room uuid)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when p_user is null or not public.mkt_can_see_hotel(p_room) then null
    else coalesce(
      nullif(btrim(p.display_name), ''),
      case p.role
        when 'gerente_marketing_hotel' then 'Gerente de marketing'
        when 'hostess'                 then 'Hostess'
        when 'direccion_marketing'     then 'Dirección de marketing'
        when 'admin'                   then 'Administración'
        else 'Usuario' end)
  end
  from public.mkt_profiles p
  where p.id = p_user;
$$;

revoke all on function public.mkt_sender_label(uuid, uuid) from public, anon;
grant execute on function public.mkt_sender_label(uuid, uuid) to authenticated;

-- 3. Vista de estado del premanifiesto con sent_by_name (mismas columnas + una al final)
create or replace view public.mkt_premanifest_status
with (security_invoker = true) as
with keys as (
  select h.id as room_hotel_id, (now() at time zone 'America/Cancun')::date as tour_date
  from public.mkt_hotels h where h.has_sales_room
  union
  select room_hotel_id, tour_date from public.mkt_premanifest
  union
  select room_hotel_id, tour_date from public.mkt_premanifest_sends
)
select k.room_hotel_id,
       public.mkt_hotel_name(k.room_hotel_id) as room_name,
       k.tour_date,
       (select count(*)::int from public.mkt_premanifest m
         where m.room_hotel_id = k.room_hotel_id and m.tour_date = k.tour_date) as couples,
       s.sent_at as last_sent_at,
       s.sent_by,
       public.mkt_sender_label(s.sent_by, k.room_hotel_id) as sent_by_name
from keys k
left join lateral (
  select x.sent_at, x.sent_by from public.mkt_premanifest_sends x
  where x.room_hotel_id = k.room_hotel_id and x.tour_date = k.tour_date
  order by x.sent_at desc limit 1
) s on true;

revoke all on public.mkt_premanifest_status from anon;
grant select on public.mkt_premanifest_status to authenticated;

-- Verificacion
select 'columna display_name' as chequeo,
       exists (select 1 from information_schema.columns
               where table_schema = 'public' and table_name = 'mkt_profiles' and column_name = 'display_name') as ok
union all
select 'vista con sent_by_name',
       exists (select 1 from information_schema.columns
               where table_schema = 'public' and table_name = 'mkt_premanifest_status' and column_name = 'sent_by_name');
