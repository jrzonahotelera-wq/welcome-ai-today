# Flujo OPC (Parte A) - contrato
Ejecutar en el SQL editor de Supabase, DESPUES de `marketing_schema.sql` (y la migración real): pegar `supabase/opc_flow.sql` completo (idempotente; el último SELECT debe dar `ok = true` en todo).
- Rol `opc` en `mkt_profiles` (+ `opc_id`, obligatorio solo para ese rol). El OPC solo ve sus parejas.
- `mkt_opc_create_couple(p_guest_name, p_guest_phone, p_tour_date, p_notes)` -> `(id, qr_token, status)`; QR = 64 hex aleatorios; lanza excepción en español si nombre vacío o fecha < hoy (Cancún).
- `mkt_opc_my_couples(p_from, p_to)` -> parejas del OPC con sellos de check-in y `qualified`.
- `mkt_checkin_by_qr(p_qr_token, p_stage 'restaurante'|'sala')` -> jsonb `{ok, message, guest_name, opc_name, origin_hotel, room_hotel, status, already}`; errores con `ok:false` y mensaje en español. Idempotente. Restaurante = hotel de origen; sala = sala destino.
- Vistas: `mkt_couple_room` (sala destino; varias rutas => primera por nombre, no hay prioridad), `mkt_premanifest` (excluye canceladas), `mkt_premanifest_status` (hoy lista todas las salas, con `last_sent_at` nulo si no han recibido).
- `mkt_send_premanifest(p_room_hotel_id, p_tour_date, p_note)` -> jsonb; gerente de esa sala, admin o dirección. Solo inserta en `mkt_premanifest_sends` (no envía correo ni mensajes). Realtime activo en esa tabla.
- Crear un perfil OPC: `insert into mkt_profiles(id, role, opc_id) values ('<auth uid>', 'opc', '<mkt_opcs.id>');`
- Todo grant a `authenticated`; nada a `anon`. Nunca guardar datos de tarjetas.
