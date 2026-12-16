-- Welcome AI Today - Datos demo creibles para el OPC de prueba "Ana" (ana.lopez)
-- Ejecutar DESPUES de reservas_pareja.sql. Idempotente (ids deterministas, on conflict do nothing).
-- Crea ~56 parejas en las ultimas 8 semanas para el/los OPC activos cuyo nombre empieza con 'Ana':
-- 70% llegan a sala, 6% solo restaurante, 14% no-show, 10% canceladas; 1 de cada 3 se autoinvito (origen qr_opc).
-- SUPUESTO: si hay mas de un OPC 'Ana...', se crea para todos; revisa con: select id, name from public.mkt_opcs where name ilike 'ana%';
with o as (
  select id as opc_id, hotel_id from public.mkt_opcs where active and name ilike 'ana%'
), s as (
  select o.*, g as i, random() as r, random() as r2,
         ((now() at time zone 'America/Cancun')::date - (1 + (g * 7) % 56)) as tour_date
  from o cross join generate_series(1, 56) g
)
insert into public.mkt_couples
  (id, opc_id, hotel_id, room_hotel_id, guest_name, guest_phone, created_at, tour_date, tour_time, qr_token,
   status, restaurant_checkin_at, hostess_checkin_at, qualified, origen, notes)
select
  md5('ana-demo-' || opc_id || '-' || i)::uuid, opc_id, hotel_id, public.mkt_room_for(hotel_id, null),
  (array['Mark','Jenna','Tom','Linda','Chris','Amy','Brian','Karen'])[1 + (i % 8)] || ' & ' ||
  (array['Sue','Paul','Rita','Dan','Nora','Eric','Beth','Sam'])[1 + ((i * 3) % 8)] || ' ' ||
  (array['Miller','Brooks','Hall','Nolan','Meyer','Ortega','Clark','Reed'])[1 + ((i * 5) % 8)],
  null,
  least(now(), (tour_date::timestamp - interval '1 day' + interval '12 hours') at time zone 'America/Cancun'),
  tour_date,
  (array['8:00','10:00','12:00'])[1 + (i % 3)],
  encode(sha256(('ana-demo-' || opc_id || i)::bytea), 'hex'),
  case when r < 0.70 then 'llego_sala' when r < 0.76 then 'llego_restaurante' when r < 0.90 then 'no_show' else 'cancelada' end,
  case when r < 0.76 then (tour_date::timestamp + interval '8 hours' + (r2 * 90 || ' minutes')::interval) at time zone 'America/Cancun' end,
  case when r < 0.70 then (tour_date::timestamp + interval '9 hours' + (r2 * 90 + 25 || ' minutes')::interval) at time zone 'America/Cancun' end,
  case when r < 0.70 then r2 < 0.75 end,
  case when i % 3 = 0 then 'qr_opc' else 'opc_persona' end,
  case when r >= 0.90 then 'Cancelo por cambio de planes' end
from s
on conflict (id) do nothing;
