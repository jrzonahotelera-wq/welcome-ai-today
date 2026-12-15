-- Welcome AI Today - Parte A: flujo OPC -> restaurante -> sala -> premanifiesto
-- Idempotente: ejecutar DESPUES de marketing_schema.sql (y de marketing_real_migration.sql si aplica).
-- No envia correos ni mensajes externos; "enviar premanifiesto" solo registra la entrega interna.
-- Nunca se guardan datos de tarjetas. Nombre y telefono del huesped si.
--
-- SUPUESTOS:
--  * "Hoy" = America/Cancun.
--  * mkt_hotel_routes no tiene columna de prioridad: si un hotel sin sala tiene varias rutas,
--    la sala destino es la primera por nombre de hotel (ver mkt_room_for).
--  * Sala destino se fija al crear la pareja (mkt_couples.room_hotel_id) para que RLS la vea.
--  * Los RPC de negocio devuelven {ok:false, message} (no excepciones) en mkt_checkin_by_qr y
--    mkt_send_premanifest; mkt_opc_create_couple lanza excepcion con mensaje en espanol.
--  * Check-in de restaurante: hostess/gerente/admin del hotel de ORIGEN; de sala: de la SALA destino.
--    direccion_marketing solo lee. Parejas 'cancelada' o con tour_date futura se rechazan.
--  * mkt_premanifest excluye parejas 'cancelada'.

-- =====================================================================
-- 1. Perfiles: rol 'opc' + opc_id
-- =====================================================================
alter table public.mkt_profiles
  add column if not exists opc_id uuid references public.mkt_opcs (id) on delete restrict;

do $$
declare r record;
begin
  for r in select conname from pg_constraint
           where conrelid = 'public.mkt_profiles'::regclass and contype = 'c'
             and (pg_get_constraintdef(oid) like '%direccion_marketing%'
                  or conname in ('mkt_profiles_scope_ck', 'mkt_profiles_role_ck'))
  loop
    execute format('alter table public.mkt_profiles drop constraint %I', r.conname);
  end loop;
end $$;

alter table public.mkt_profiles add constraint mkt_profiles_role_ck
  check (role in ('direccion_marketing','gerente_marketing_hotel','hostess','admin','opc'));
-- gerente/hostess exigen hotel; opc exige opc_id (y solo opc lo lleva)
alter table public.mkt_profiles add constraint mkt_profiles_scope_ck check (
  (role not in ('gerente_marketing_hotel','hostess') or hotel_id is not null)
  and (role <> 'opc' or opc_id is not null)
  and (role = 'opc' or opc_id is null)
);

-- =====================================================================
-- 2. Helpers (security definer, search_path vacio)
-- =====================================================================
-- Sala destino: la indicada; si no, el propio hotel si tiene sala; si no, la primera ruta por nombre.
create or replace function public.mkt_room_for(p_origin uuid, p_room uuid)
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    p_room,
    (select h.id from public.mkt_hotels h where h.id = p_origin and h.has_sales_room),
    (select r.room_hotel_id
       from public.mkt_hotel_routes r
       join public.mkt_hotels rh on rh.id = r.room_hotel_id
      where r.origin_hotel_id = p_origin
      order by rh.name, r.room_hotel_id        -- sin columna de prioridad: primero por nombre
      limit 1)
  );
$$;

create or replace function public.mkt_hotel_name(p_hotel uuid)
returns text language sql stable security definer set search_path = ''
as $$ select h.name from public.mkt_hotels h where h.id = p_hotel; $$;

create or replace function public.mkt_opc_name(p_opc uuid)
returns text language sql stable security definer set search_path = ''
as $$ select o.name from public.mkt_opcs o where o.id = p_opc; $$;

-- opc_id del OPC logueado (NULL si no es OPC)
create or replace function public.mkt_my_opc_id()
returns uuid language sql stable security definer set search_path = ''
as $$
  select p.opc_id from public.mkt_profiles p
  where p.id = (select auth.uid()) and p.role = 'opc';
$$;

-- Direccion/admin: todo; gerente/hostess: su hotel
revoke all on function public.mkt_room_for(uuid, uuid), public.mkt_hotel_name(uuid),
                       public.mkt_opc_name(uuid), public.mkt_my_opc_id() from public, anon;
grant execute on function public.mkt_room_for(uuid, uuid), public.mkt_hotel_name(uuid),
                          public.mkt_opc_name(uuid), public.mkt_my_opc_id() to authenticated;

-- =====================================================================
-- 3. RLS adicional (politicas permisivas nuevas; no se tocan las existentes)
-- =====================================================================
drop policy if exists "mkt_couples_select_own_opc" on public.mkt_couples;
create policy "mkt_couples_select_own_opc" on public.mkt_couples
  for select to authenticated
  using (opc_id = public.mkt_my_opc_id());

-- Gerente/hostess de la sala destino ven la pareja aunque room_hotel_id sea NULL (datos viejos)
drop policy if exists "mkt_couples_select_room" on public.mkt_couples;
create policy "mkt_couples_select_room" on public.mkt_couples
  for select to authenticated
  using (public.mkt_can_see_hotel(public.mkt_room_for(hotel_id, room_hotel_id)));

-- =====================================================================
-- 4. Vistas: sala destino y premanifiesto
-- =====================================================================
drop view if exists public.mkt_premanifest_status;
drop view if exists public.mkt_premanifest;
drop view if exists public.mkt_couple_room;

create view public.mkt_couple_room
with (security_invoker = true) as
select c.id as couple_id,
       public.mkt_room_for(c.hotel_id, c.room_hotel_id) as room_hotel_id
from public.mkt_couples c;

create view public.mkt_premanifest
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
       c.notes
from public.mkt_couples c
join public.mkt_couple_room cr on cr.couple_id = c.id
where cr.room_hotel_id is not null
  and c.status <> 'cancelada';

-- =====================================================================
-- 5. Envios de premanifiesto (registro interno)
-- =====================================================================
create table if not exists public.mkt_premanifest_sends (
  id             uuid primary key default gen_random_uuid(),
  room_hotel_id  uuid not null references public.mkt_hotels (id) on delete cascade,
  tour_date      date not null,
  sent_by        uuid references auth.users (id) on delete set null,
  sent_at        timestamptz not null default now(),
  couple_count   int not null check (couple_count >= 0),
  note           text
);
create index if not exists mkt_premanifest_sends_room_date_idx
  on public.mkt_premanifest_sends (room_hotel_id, tour_date, sent_at desc);

alter table public.mkt_premanifest_sends enable row level security;
drop policy if exists "mkt_premanifest_sends_select_by_role" on public.mkt_premanifest_sends;
create policy "mkt_premanifest_sends_select_by_role" on public.mkt_premanifest_sends
  for select to authenticated
  using (public.mkt_can_see_hotel(room_hotel_id));

revoke all on public.mkt_premanifest_sends from anon, authenticated;
grant select on public.mkt_premanifest_sends to authenticated;   -- escribe solo el RPC

-- Una fila por (sala, fecha): parejas, ultimo envio y quien lo envio.
-- Incluye hoy todas las salas visibles (aunque no tengan parejas) para ver cuales NO han recibido.
create view public.mkt_premanifest_status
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
       s.sent_by
from keys k
left join lateral (
  select x.sent_at, x.sent_by from public.mkt_premanifest_sends x
  where x.room_hotel_id = k.room_hotel_id and x.tour_date = k.tour_date
  order by x.sent_at desc limit 1
) s on true;

revoke all on public.mkt_couple_room, public.mkt_premanifest, public.mkt_premanifest_status from anon;
grant select on public.mkt_couple_room, public.mkt_premanifest, public.mkt_premanifest_status to authenticated;

-- =====================================================================
-- 6. RPCs
-- =====================================================================
drop function if exists public.mkt_opc_create_couple(text, text, date, text);
drop function if exists public.mkt_opc_my_couples(date, date);
drop function if exists public.mkt_checkin_by_qr(text, text);
drop function if exists public.mkt_send_premanifest(uuid, date, text);

-- 6.1 OPC crea pareja (QR aleatorio: 2 x gen_random_uuid sin guiones = 64 hex, ~244 bits)
create function public.mkt_opc_create_couple(
  p_guest_name text, p_guest_phone text, p_tour_date date, p_notes text default null)
returns table (id uuid, qr_token text, status text)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_prof  record;
  v_opc   record;
  v_name  text := btrim(coalesce(p_guest_name, ''));
  v_today date := (now() at time zone 'America/Cancun')::date;
begin
  select p.role, p.opc_id into v_prof from public.mkt_profiles p where p.id = (select auth.uid());
  if v_prof.role is distinct from 'opc' then
    raise exception 'Solo un OPC puede crear parejas.' using errcode = '42501';
  end if;
  select o.id, o.hotel_id, o.active into v_opc from public.mkt_opcs o where o.id = v_prof.opc_id;
  if v_opc.id is null or not v_opc.active then
    raise exception 'Tu usuario OPC no esta activo.' using errcode = '42501';
  end if;
  if v_name = '' then
    raise exception 'El nombre del huesped es obligatorio.' using errcode = '22023';
  end if;
  if length(v_name) > 200 or length(coalesce(p_guest_phone, '')) > 40 or length(coalesce(p_notes, '')) > 2000 then
    raise exception 'Algun dato es demasiado largo.' using errcode = '22023';
  end if;
  if p_tour_date is null or p_tour_date < v_today then
    raise exception 'La fecha de la visita no puede ser anterior a hoy.' using errcode = '22023';
  end if;

  return query
  insert into public.mkt_couples as c
    (opc_id, hotel_id, guest_name, guest_phone, tour_date, notes, status, room_hotel_id, qr_token)
  values
    (v_opc.id, v_opc.hotel_id, v_name, nullif(btrim(coalesce(p_guest_phone, '')), ''), p_tour_date,
     nullif(btrim(coalesce(p_notes, '')), ''), 'invitada',
     public.mkt_room_for(v_opc.hotel_id, null),
     replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', ''))
  returning c.id, c.qr_token, c.status;
end;
$$;

-- 6.2 Mis parejas (solo las del OPC que llama)
create function public.mkt_opc_my_couples(
  p_from date default ((now() at time zone 'America/Cancun')::date - 7),
  p_to   date default ((now() at time zone 'America/Cancun')::date + 30))
returns table (id uuid, guest_name text, guest_phone text, tour_date date, status text, qr_token text,
               restaurant_checkin_at timestamptz, hostess_checkin_at timestamptz, qualified boolean)
language sql
stable
security definer
set search_path = ''
as $$
  select c.id, c.guest_name, c.guest_phone, c.tour_date, c.status, c.qr_token,
         c.restaurant_checkin_at, c.hostess_checkin_at, c.qualified
  from public.mkt_couples c
  where c.opc_id = public.mkt_my_opc_id()
    and c.tour_date between p_from and p_to
  order by c.tour_date, c.created_at;
$$;

-- 6.3 Check-in por QR ('restaurante' | 'sala')
create function public.mkt_checkin_by_qr(p_qr_token text, p_stage text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_role   text;
  v_hotel  uuid;
  v_c      public.mkt_couples%rowtype;
  v_room   uuid;
  v_target uuid;
  v_now    timestamptz := now();
  v_today  date := (now() at time zone 'America/Cancun')::date;
  v_already boolean := false;
  v_msg    text;
  v_res    jsonb;
begin
  if p_stage is null or p_stage not in ('restaurante','sala') then
    return jsonb_build_object('ok', false, 'message', 'Etapa invalida: usa "restaurante" o "sala".');
  end if;
  select p.role, p.hotel_id into v_role, v_hotel from public.mkt_profiles p where p.id = (select auth.uid());
  if v_role is null or v_role not in ('hostess','gerente_marketing_hotel','admin') then
    return jsonb_build_object('ok', false, 'message', 'Tu rol no puede registrar llegadas.');
  end if;

  select * into v_c from public.mkt_couples c
   where c.qr_token = btrim(coalesce(p_qr_token, '')) for update;
  if not found then
    return jsonb_build_object('ok', false, 'message', 'QR invalido: no corresponde a ninguna pareja.');
  end if;

  v_room   := public.mkt_room_for(v_c.hotel_id, v_c.room_hotel_id);
  v_target := case p_stage when 'restaurante' then v_c.hotel_id else v_room end;
  if v_target is null then
    return jsonb_build_object('ok', false, 'message', 'La pareja no tiene sala destino configurada.');
  end if;
  if v_role <> 'admin' and v_hotel is distinct from v_target then
    return jsonb_build_object('ok', false,
      'message', 'Fuera de alcance: esta pareja se registra en '
                 || case p_stage when 'restaurante' then 'el restaurante de ' else 'la sala de ' end
                 || coalesce(public.mkt_hotel_name(v_target), 'otro hotel') || '.');
  end if;
  if v_c.status = 'cancelada' then
    return jsonb_build_object('ok', false, 'message', 'La invitacion fue cancelada.');
  end if;
  if v_c.tour_date > v_today then
    return jsonb_build_object('ok', false,
      'message', 'La visita es el ' || to_char(v_c.tour_date, 'DD/MM/YYYY') || ', aun no corresponde.');
  end if;

  if p_stage = 'restaurante' then
    if v_c.status in ('llego_restaurante','llego_sala') or v_c.restaurant_checkin_at is not null then
      v_already := true;
      v_msg := 'Ya registrada en restaurante.';
    else
      update public.mkt_couples set status = 'llego_restaurante', restaurant_checkin_at = v_now
       where id = v_c.id returning status into v_c.status;
      v_msg := 'Llegada a restaurante registrada.';
    end if;
  else
    if v_c.status = 'llego_sala' or v_c.hostess_checkin_at is not null then
      v_already := true;
      v_msg := 'Ya registrada en sala.';
    else
      update public.mkt_couples set status = 'llego_sala', hostess_checkin_at = v_now
       where id = v_c.id returning status into v_c.status;
      v_msg := 'Llegada a sala registrada.';
    end if;
  end if;

  v_res := jsonb_build_object(
    'ok', true, 'already', v_already, 'message', v_msg,
    'guest_name', v_c.guest_name,
    'opc_name', public.mkt_opc_name(v_c.opc_id),
    'origin_hotel', public.mkt_hotel_name(v_c.hotel_id),
    'room_hotel', public.mkt_hotel_name(v_room),
    'status', v_c.status);
  return v_res;
end;
$$;

-- 6.4 Registrar envio de premanifiesto (solo registro interno; NO envia nada externo)
create function public.mkt_send_premanifest(p_room_hotel_id uuid, p_tour_date date, p_note text default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid   uuid := (select auth.uid());
  v_role  text;
  v_hotel uuid;
  v_n     int;
  v_id    uuid;
  v_at    timestamptz;
begin
  select p.role, p.hotel_id into v_role, v_hotel from public.mkt_profiles p where p.id = v_uid;
  if v_role is null
     or not (v_role in ('admin','direccion_marketing')
             or (v_role = 'gerente_marketing_hotel' and v_hotel = p_room_hotel_id)) then
    return jsonb_build_object('ok', false, 'message', 'Sin permiso para enviar el premanifiesto de esa sala.');
  end if;
  if p_tour_date is null or not exists (select 1 from public.mkt_hotels h where h.id = p_room_hotel_id and h.has_sales_room) then
    return jsonb_build_object('ok', false, 'message', 'Sala o fecha invalida.');
  end if;

  select count(*)::int into v_n
  from public.mkt_couples c
  where c.tour_date = p_tour_date and c.status <> 'cancelada'
    and public.mkt_room_for(c.hotel_id, c.room_hotel_id) = p_room_hotel_id;

  insert into public.mkt_premanifest_sends (room_hotel_id, tour_date, sent_by, couple_count, note)
  values (p_room_hotel_id, p_tour_date, v_uid, v_n, nullif(btrim(coalesce(p_note, '')), ''))
  returning id, sent_at into v_id, v_at;

  return jsonb_build_object('ok', true, 'message', 'Premanifiesto registrado.', 'id', v_id,
    'room_hotel_id', p_room_hotel_id, 'tour_date', p_tour_date, 'couple_count', v_n, 'sent_at', v_at);
end;
$$;

revoke all on function public.mkt_opc_create_couple(text, text, date, text),
                       public.mkt_opc_my_couples(date, date),
                       public.mkt_checkin_by_qr(text, text),
                       public.mkt_send_premanifest(uuid, date, text) from public, anon;
grant execute on function public.mkt_opc_create_couple(text, text, date, text),
                          public.mkt_opc_my_couples(date, date),
                          public.mkt_checkin_by_qr(text, text),
                          public.mkt_send_premanifest(uuid, date, text) to authenticated;

-- =====================================================================
-- 7. Realtime (idempotente)
-- =====================================================================
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
     and not exists (select 1 from pg_publication_tables
                     where pubname = 'supabase_realtime' and schemaname = 'public'
                       and tablename = 'mkt_premanifest_sends') then
    alter publication supabase_realtime add table public.mkt_premanifest_sends;
  end if;
end $$;

-- =====================================================================
-- 8. Verificacion (todo debe salir ok = true)
-- =====================================================================
select 'funciones' as tipo, f as nombre, to_regprocedure('public.' || f) is not null as ok
from unnest(array['mkt_opc_create_couple(text,text,date,text)','mkt_opc_my_couples(date,date)',
                  'mkt_checkin_by_qr(text,text)','mkt_send_premanifest(uuid,date,text)',
                  'mkt_room_for(uuid,uuid)']) f
union all
select 'vistas', v, to_regclass('public.' || v) is not null
from unnest(array['mkt_couple_room','mkt_premanifest','mkt_premanifest_status','mkt_premanifest_sends']) v
union all
select 'constraints', c, exists (select 1 from pg_constraint where conname = c)
from unnest(array['mkt_profiles_role_ck','mkt_profiles_scope_ck']) c
union all
select 'columna', 'mkt_profiles.opc_id',
       exists (select 1 from information_schema.columns
               where table_schema = 'public' and table_name = 'mkt_profiles' and column_name = 'opc_id');
