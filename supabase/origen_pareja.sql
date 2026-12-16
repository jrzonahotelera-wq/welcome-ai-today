-- Welcome AI Today - Origen de la pareja + autoinvitacion por el QR del OPC
-- Idempotente. Ejecutar DESPUES de marketing_schema.sql, marketing_real_migration.sql y opc_flow.sql
-- (y despues de security_hardening.sql: aqui se concede UN solo permiso a anon, ver 3).
--
-- Origenes: opc_persona (el OPC la invita en persona), qr_opc (se autoinvito con el QR/enlace del OPC),
--           socio, agencia, inhouse, otro_hotel.
-- Cobro extra: la vista mkt_app_generated cuenta, por OPC y por mes, las parejas con origen qr_opc.
-- SUPUESTOS:
--  * El enlace del OPC es pareja.html?o=<nombre del OPC>. Si dos OPC activos tienen el mismo nombre,
--    la autoinvitacion se rechaza (ambiguo) hasta que el enlace use un nombre unico.
--  * Antiabuso basico: maximo 100 autoinvitaciones por OPC y dia, y una pareja (mismo nombre, OPC y fecha)
--    no se duplica. No hay captcha.

-- 1. Columna de origen
alter table public.mkt_couples
  add column if not exists origen text not null default 'opc_persona';

alter table public.mkt_couples drop constraint if exists mkt_couples_origen_ck;
alter table public.mkt_couples add constraint mkt_couples_origen_ck
  check (origen in ('opc_persona','qr_opc','socio','agencia','inhouse','otro_hotel'));

create index if not exists mkt_couples_opc_origen_idx on public.mkt_couples (opc_id, origen, tour_date);

-- 2. RPCs que cambian de firma (se recrean con la columna origen)
drop function if exists public.mkt_opc_my_couples(date, date);
create function public.mkt_opc_my_couples(
  p_from date default ((now() at time zone 'America/Cancun')::date - 7),
  p_to   date default ((now() at time zone 'America/Cancun')::date + 30))
returns table (id uuid, guest_name text, guest_phone text, tour_date date, status text, qr_token text,
               restaurant_checkin_at timestamptz, hostess_checkin_at timestamptz, qualified boolean,
               origen text)
language sql
stable
security definer
set search_path = ''
as $$
  select c.id, c.guest_name, c.guest_phone, c.tour_date, c.status, c.qr_token,
         c.restaurant_checkin_at, c.hostess_checkin_at, c.qualified, c.origen
  from public.mkt_couples c
  where c.opc_id = public.mkt_my_opc_id()
    and c.tour_date between p_from and p_to
  order by c.tour_date, c.created_at;
$$;

-- 3. Autoinvitacion desde pareja.html (SIN sesion: unico permiso concedido a anon)
create or replace function public.mkt_guest_self_register(
  p_opc_name text, p_guest_name text, p_guest_phone text, p_tour_date date)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_name  text := btrim(coalesce(p_guest_name, ''));
  v_opc   record;
  v_n     int;
  v_today date := (now() at time zone 'America/Cancun')::date;
  v_token text;
  v_c     record;
begin
  if v_name = '' or length(v_name) > 200 or length(coalesce(p_guest_phone, '')) > 40 then
    return jsonb_build_object('ok', false, 'message', 'Revisa tu nombre y telefono.');
  end if;
  if p_tour_date is null or p_tour_date < v_today or p_tour_date > v_today + 60 then
    return jsonb_build_object('ok', false, 'message', 'Elige una fecha entre hoy y los proximos 60 dias.');
  end if;

  select count(*) into v_n from public.mkt_opcs o
   where o.active and lower(btrim(o.name)) = lower(btrim(coalesce(p_opc_name, '')));
  if v_n = 0 then
    return jsonb_build_object('ok', false, 'message', 'No encontramos a tu anfitrion. Pidele su enlace de nuevo.');
  elsif v_n > 1 then
    return jsonb_build_object('ok', false, 'message', 'Tu anfitrion necesita un enlace nuevo. Avisale, por favor.');
  end if;
  select o.id, o.hotel_id into v_opc from public.mkt_opcs o
   where o.active and lower(btrim(o.name)) = lower(btrim(p_opc_name));

  select * into v_c from public.mkt_couples c
   where c.opc_id = v_opc.id and c.tour_date = p_tour_date
     and lower(btrim(c.guest_name)) = lower(v_name) and c.origen = 'qr_opc'
     and c.status <> 'cancelada'
   limit 1;
  if found then
    return jsonb_build_object('ok', true, 'duplicate', true, 'qr_token', v_c.qr_token,
                              'tour_date', v_c.tour_date, 'message', 'Ya estabas registrada.');
  end if;

  select count(*) into v_n from public.mkt_couples c
   where c.opc_id = v_opc.id and c.origen = 'qr_opc'
     and (c.created_at at time zone 'America/Cancun')::date = v_today;
  if v_n >= 100 then
    return jsonb_build_object('ok', false, 'message', 'Demasiados registros hoy. Habla con tu anfitrion.');
  end if;

  v_token := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
  insert into public.mkt_couples
    (opc_id, hotel_id, guest_name, guest_phone, tour_date, status, room_hotel_id, qr_token, origen)
  values
    (v_opc.id, v_opc.hotel_id, v_name, nullif(btrim(coalesce(p_guest_phone, '')), ''), p_tour_date,
     'invitada', public.mkt_room_for(v_opc.hotel_id, null), v_token, 'qr_opc');

  return jsonb_build_object('ok', true, 'duplicate', false, 'qr_token', v_token,
                            'tour_date', p_tour_date, 'message', 'Registro listo.');
end;
$$;

revoke all on function public.mkt_guest_self_register(text, text, text, date) from public;
grant execute on function public.mkt_guest_self_register(text, text, text, date) to anon, authenticated;

-- 4. Hostess/gerente/admin corrigen el origen al registrar la llegada
create or replace function public.mkt_set_couple_origin(p_qr_token text, p_origen text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_role  text;
  v_hotel uuid;
  v_c     public.mkt_couples%rowtype;
begin
  if p_origen is null or p_origen not in ('opc_persona','qr_opc','socio','agencia','inhouse','otro_hotel') then
    return jsonb_build_object('ok', false, 'message', 'Origen invalido.');
  end if;
  select p.role, p.hotel_id into v_role, v_hotel from public.mkt_profiles p where p.id = (select auth.uid());
  if v_role is null or v_role not in ('hostess','gerente_marketing_hotel','admin') then
    return jsonb_build_object('ok', false, 'message', 'Tu rol no puede cambiar el origen.');
  end if;
  select * into v_c from public.mkt_couples c where c.qr_token = btrim(coalesce(p_qr_token, '')) for update;
  if not found then
    return jsonb_build_object('ok', false, 'message', 'QR invalido: no corresponde a ninguna pareja.');
  end if;
  if v_role <> 'admin'
     and v_hotel is distinct from v_c.hotel_id
     and v_hotel is distinct from public.mkt_room_for(v_c.hotel_id, v_c.room_hotel_id) then
    return jsonb_build_object('ok', false, 'message', 'Fuera de alcance: la pareja es de otro hotel.');
  end if;
  update public.mkt_couples set origen = p_origen where id = v_c.id;
  return jsonb_build_object('ok', true, 'origen', p_origen, 'message', 'Origen guardado.');
end;
$$;

revoke all on function public.mkt_set_couple_origin(text, text) from public, anon;
grant execute on function public.mkt_set_couple_origin(text, text) to authenticated;

-- 5. Parejas generadas por la app, por OPC y mes (base del cobro extra). Respeta RLS de quien consulta.
drop view if exists public.mkt_app_generated;
create view public.mkt_app_generated
with (security_invoker = true) as
select c.opc_id,
       public.mkt_opc_name(c.opc_id)                       as opc_name,
       c.hotel_id,
       public.mkt_hotel_name(c.hotel_id)                   as hotel_name,
       date_trunc('month', c.tour_date)::date              as mes,
       count(*)::int                                       as registradas,
       count(*) filter (where c.status in ('llego_restaurante','llego_sala'))::int as llegaron,
       count(*) filter (where c.status = 'llego_sala')::int                        as en_sala,
       count(*) filter (where c.qualified is true)::int                            as calificadas
from public.mkt_couples c
where c.origen = 'qr_opc' and c.status <> 'cancelada'
group by c.opc_id, c.hotel_id, date_trunc('month', c.tour_date);

revoke all on public.mkt_app_generated from anon;
grant select on public.mkt_app_generated to authenticated;

-- 6. Verificacion (todo debe salir ok = true)
select 'columna' as tipo, 'mkt_couples.origen' as nombre,
       exists (select 1 from information_schema.columns
               where table_schema='public' and table_name='mkt_couples' and column_name='origen') as ok
union all
select 'funcion', f, to_regprocedure('public.' || f) is not null
from unnest(array['mkt_guest_self_register(text,text,text,date)','mkt_set_couple_origin(text,text)',
                  'mkt_opc_my_couples(date,date)']) f
union all
select 'vista', 'mkt_app_generated', to_regclass('public.mkt_app_generated') is not null;
