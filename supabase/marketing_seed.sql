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
