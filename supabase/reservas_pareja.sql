-- Welcome AI Today - Reserva completa de la pareja (como el demo "Welcome OPC")
-- Idempotente. Ejecutar DESPUES de origen_pareja.sql.
-- Agrega: horario de la presentacion (8:00, 10:00 o 12:00), nombre de la pareja, hotel/pais/cuarto que
-- escribe el huesped, quiniela (2 parejas, 1 invitacion), idioma, y la cancelacion con su QR.
-- Regla de cierre: las reservaciones para manana cierran a las 8:00 pm (hora de Cancun).
-- SUPUESTOS: una quiniela cuenta como 4 personas; el huesped solo puede cancelar su propia reserva
-- con el QR (token largo y aleatorio); mkt_guest_reserve y mkt_guest_cancel son los unicos permisos a anon.

-- 1. Columnas nuevas
alter table public.mkt_couples add column if not exists tour_time     text;
alter table public.mkt_couples add column if not exists partner_name  text;
alter table public.mkt_couples add column if not exists guest_hotel   text;
alter table public.mkt_couples add column if not exists guest_country text;
alter table public.mkt_couples add column if not exists guest_room    text;
alter table public.mkt_couples add column if not exists is_quiniela   boolean not null default false;
alter table public.mkt_couples add column if not exists guest_lang    text;

alter table public.mkt_couples drop constraint if exists mkt_couples_tour_time_ck;
alter table public.mkt_couples add constraint mkt_couples_tour_time_ck
  check (tour_time is null or tour_time in ('8:00','10:00','12:00'));

-- 2. La lista del OPC ahora trae tambien horario y pareja
drop function if exists public.mkt_opc_my_couples(date, date);
create function public.mkt_opc_my_couples(
  p_from date default ((now() at time zone 'America/Cancun')::date - 7),
  p_to   date default ((now() at time zone 'America/Cancun')::date + 30))
returns table (id uuid, guest_name text, guest_phone text, tour_date date, status text, qr_token text,
               restaurant_checkin_at timestamptz, hostess_checkin_at timestamptz, qualified boolean,
               origen text, tour_time text, partner_name text, guest_hotel text, is_quiniela boolean)
language sql
stable
security definer
set search_path = ''
as $$
  select c.id, c.guest_name, c.guest_phone, c.tour_date, c.status, c.qr_token,
         c.restaurant_checkin_at, c.hostess_checkin_at, c.qualified, c.origen,
         c.tour_time, c.partner_name, c.guest_hotel, c.is_quiniela
  from public.mkt_couples c
  where c.opc_id = public.mkt_my_opc_id()
    and c.tour_date between p_from and p_to
  order by c.tour_date, c.created_at;
$$;
revoke all on function public.mkt_opc_my_couples(date, date) from public;
grant execute on function public.mkt_opc_my_couples(date, date) to authenticated;

-- 3. Reserva completa desde pareja.html (sin sesion)
create or replace function public.mkt_guest_reserve(
  p_opc_name text, p_guest_name text, p_partner_name text, p_hotel text, p_country text,
  p_room text, p_tour_date date, p_tour_time text, p_quiniela boolean, p_lang text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_name    text := btrim(coalesce(p_guest_name, ''));
  v_partner text := btrim(coalesce(p_partner_name, ''));
  v_opc     record;
  v_n       int;
  v_now     timestamp := (now() at time zone 'America/Cancun');
  v_today   date := v_now::date;
  v_min     date;
  v_token   text;
  v_c       record;
begin
  if v_name = '' or v_partner = '' or btrim(coalesce(p_hotel, '')) = '' or btrim(coalesce(p_country, '')) = ''
     or length(v_name) > 200 or length(v_partner) > 200 or length(coalesce(p_hotel, '')) > 120
     or length(coalesce(p_country, '')) > 80 or length(coalesce(p_room, '')) > 20 then
    return jsonb_build_object('ok', false, 'message', 'Completa los nombres, el hotel y el pais.');
  end if;
  if p_tour_time is null or p_tour_time not in ('8:00','10:00','12:00') then
    return jsonb_build_object('ok', false, 'message', 'Elige un horario.');
  end if;
  -- Cierre: despues de las 8:00 pm ya no se reserva para manana
  v_min := v_today + case when extract(hour from v_now) >= 20 then 2 else 1 end;
  if p_tour_date is null or p_tour_date < v_min or p_tour_date > v_today + 60 then
    return jsonb_build_object('ok', false, 'message', 'Fecha no disponible. La primera es ' || v_min::text || '.');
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
     and lower(btrim(c.guest_name)) = lower(v_name) and c.origen = 'qr_opc' and c.status <> 'cancelada'
   limit 1;
  if found then
    -- Mismo nombre y fecha: se actualiza la reserva (cambiar horario, cuarto, etc.)
    update public.mkt_couples
       set partner_name = v_partner, guest_hotel = btrim(p_hotel), guest_country = btrim(p_country),
           guest_room = nullif(btrim(coalesce(p_room, '')), ''), tour_time = p_tour_time,
           is_quiniela = coalesce(p_quiniela, false), guest_lang = case when p_lang in ('es','en') then p_lang end
     where id = v_c.id;
    return jsonb_build_object('ok', true, 'duplicate', true, 'qr_token', v_c.qr_token,
                              'tour_date', p_tour_date, 'tour_time', p_tour_time, 'message', 'Reserva actualizada.');
  end if;

  select count(*) into v_n from public.mkt_couples c
   where c.opc_id = v_opc.id and c.origen = 'qr_opc'
     and (c.created_at at time zone 'America/Cancun')::date = v_today;
  if v_n >= 100 then
    return jsonb_build_object('ok', false, 'message', 'Demasiados registros hoy. Habla con tu anfitrion.');
  end if;

  v_token := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
  insert into public.mkt_couples
    (opc_id, hotel_id, guest_name, partner_name, guest_hotel, guest_country, guest_room, tour_date, tour_time,
     status, room_hotel_id, qr_token, origen, is_quiniela, guest_lang)
  values
    (v_opc.id, v_opc.hotel_id, v_name, v_partner, btrim(p_hotel), btrim(p_country),
     nullif(btrim(coalesce(p_room, '')), ''), p_tour_date, p_tour_time,
     'invitada', public.mkt_room_for(v_opc.hotel_id, null), v_token, 'qr_opc',
     coalesce(p_quiniela, false), case when p_lang in ('es','en') then p_lang end);

  return jsonb_build_object('ok', true, 'duplicate', false, 'qr_token', v_token,
                            'tour_date', p_tour_date, 'tour_time', p_tour_time, 'message', 'Reserva lista.');
end;
$$;
revoke all on function public.mkt_guest_reserve(text, text, text, text, text, text, date, text, boolean, text) from public;
grant execute on function public.mkt_guest_reserve(text, text, text, text, text, text, date, text, boolean, text) to anon, authenticated;

-- 4. Cancelar con el QR (solo reservas autoinvitadas que aun no llegan)
create or replace function public.mkt_guest_cancel(p_qr_token text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare v_id uuid;
begin
  update public.mkt_couples
     set status = 'cancelada', notes = coalesce(notes, 'Cancelo el huesped desde su app')
   where qr_token = btrim(coalesce(p_qr_token, '')) and origen = 'qr_opc'
     and status in ('invitada','confirmada') and restaurant_checkin_at is null
  returning id into v_id;
  if v_id is null then
    return jsonb_build_object('ok', false, 'message', 'No se pudo cancelar. Habla con tu anfitrion.');
  end if;
  return jsonb_build_object('ok', true, 'message', 'Reservacion cancelada.');
end;
$$;
revoke all on function public.mkt_guest_cancel(text) from public;
grant execute on function public.mkt_guest_cancel(text) to anon, authenticated;

-- 5. El premanifiesto ahora trae horario (ola), nombres, hotel/cuarto del huesped, quiniela e idioma
create or replace view public.mkt_premanifest
with (security_invoker = true) as
select c.tour_date,
       cr.room_hotel_id,
       public.mkt_hotel_name(cr.room_hotel_id) as room_name,
       c.id                                    as couple_id,
       c.guest_name,
       c.guest_phone,
       c.opc_id,
       public.mkt_opc_name(c.opc_id)           as opc_name,
       c.hotel_id                              as origin_hotel_id,
       public.mkt_hotel_name(c.hotel_id)       as origin_hotel_name,
       c.status,
       c.restaurant_checkin_at,
       c.hostess_checkin_at,
       c.qualified,
       c.notes,
       c.tour_time,
       c.partner_name,
       c.guest_hotel,
       c.guest_country,
       c.guest_room,
       c.is_quiniela,
       c.guest_lang,
       c.origen
from public.mkt_couples c
join public.mkt_couple_room cr on cr.couple_id = c.id
where cr.room_hotel_id is not null
  and c.status <> 'cancelada';

-- 6. Verificacion
select 'columnas' as cosa, count(*) as n from information_schema.columns
 where table_schema = 'public' and table_name = 'mkt_couples'
   and column_name in ('tour_time','partner_name','guest_hotel','guest_country','guest_room','is_quiniela','guest_lang')
union all
select 'funciones', count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
 where n.nspname = 'public' and p.proname in ('mkt_guest_reserve','mkt_guest_cancel');

-- 7. Mensajes del OPC a la pareja POR LA APP (sin WhatsApp)
create table if not exists public.mkt_couple_messages (
  id         uuid primary key default gen_random_uuid(),
  couple_id  uuid not null references public.mkt_couples (id) on delete cascade,
  body       text not null check (length(body) between 1 and 600),
  created_at timestamptz not null default now()
);
alter table public.mkt_couple_messages enable row level security;
revoke all on public.mkt_couple_messages from anon, authenticated;

create or replace function public.mkt_opc_send_message(p_couple_id uuid, p_body text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare v_ok boolean;
begin
  select true into v_ok from public.mkt_couples c
   where c.id = p_couple_id and c.opc_id = public.mkt_my_opc_id();
  if v_ok is not true then
    return jsonb_build_object('ok', false, 'message', 'Esa pareja no es tuya.');
  end if;
  if btrim(coalesce(p_body, '')) = '' or length(p_body) > 600 then
    return jsonb_build_object('ok', false, 'message', 'Mensaje vacio o muy largo.');
  end if;
  insert into public.mkt_couple_messages (couple_id, body) values (p_couple_id, btrim(p_body));
  return jsonb_build_object('ok', true, 'message', 'Enviado por la app.');
end;
$$;
revoke all on function public.mkt_opc_send_message(uuid, text) from public;
grant execute on function public.mkt_opc_send_message(uuid, text) to authenticated;

create or replace function public.mkt_guest_messages(p_qr_token text)
returns table (body text, created_at timestamptz)
language sql
stable
security definer
set search_path = ''
as $$
  select m.body, m.created_at
  from public.mkt_couple_messages m
  join public.mkt_couples c on c.id = m.couple_id
  where c.qr_token = btrim(coalesce(p_qr_token, ''))
  order by m.created_at desc
  limit 20;
$$;
revoke all on function public.mkt_guest_messages(text) from public;
grant execute on function public.mkt_guest_messages(text) to anon, authenticated;

-- 8. Recepcion de la hostess: calificacion Q/NQ/CT, alergias y TIPO de tarjetas (nunca numeros)
alter table public.mkt_couples add column if not exists calificacion text;
alter table public.mkt_couples add column if not exists alergias     text;
alter table public.mkt_couples add column if not exists tarjetas     text;
alter table public.mkt_couples drop constraint if exists mkt_couples_calificacion_ck;
alter table public.mkt_couples add constraint mkt_couples_calificacion_ck
  check (calificacion is null or calificacion in ('Q','NQ','CT'));

create or replace function public.mkt_set_couple_recepcion(
  p_qr_token text, p_calificacion text, p_alergias text, p_tarjetas text)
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
  if p_calificacion is not null and p_calificacion not in ('Q','NQ','CT') then
    return jsonb_build_object('ok', false, 'message', 'Calificacion invalida.');
  end if;
  if length(coalesce(p_alergias, '')) > 120 or length(coalesce(p_tarjetas, '')) > 60 then
    return jsonb_build_object('ok', false, 'message', 'Texto muy largo.');
  end if;
  -- Defensa: las tarjetas solo guardan el TIPO; si trae digitos se rechaza.
  if coalesce(p_tarjetas, '') ~ '[0-9]' then
    return jsonb_build_object('ok', false, 'message', 'Solo el tipo de tarjeta, nunca numeros.');
  end if;
  select p.role, p.hotel_id into v_role, v_hotel from public.mkt_profiles p where p.id = (select auth.uid());
  if v_role is null or v_role not in ('hostess','gerente_marketing_hotel','admin') then
    return jsonb_build_object('ok', false, 'message', 'Tu rol no puede guardar la recepcion.');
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
  update public.mkt_couples
     set calificacion = coalesce(p_calificacion, calificacion),
         qualified    = case when p_calificacion = 'Q' then true when p_calificacion = 'NQ' then false else qualified end,
         alergias     = coalesce(nullif(btrim(p_alergias), ''), alergias),
         tarjetas     = coalesce(nullif(btrim(p_tarjetas), ''), tarjetas)
   where id = v_c.id;
  return jsonb_build_object('ok', true, 'message', 'Recepcion guardada.');
end;
$$;
revoke all on function public.mkt_set_couple_recepcion(text, text, text, text) from public;
grant execute on function public.mkt_set_couple_recepcion(text, text, text, text) to authenticated;
