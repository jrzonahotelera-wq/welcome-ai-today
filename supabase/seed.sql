-- Welcome AI Today - datos de ejemplo (100% ficticios; nombres y IDs inventados)
-- Ejecutar despues de schema.sql. Idempotente por call_id.
-- Regla: >=70 verde | 60-69 amarillo | 50-59 naranja | <50 rojo | flag critica => critico_ejecutivo

insert into public.welcome_calls (
  call_id, member_id, member_name, membership_tier, contract_amount, contract_date,
  sales_room, zone, salesperson, sales_manager,
  call_datetime, call_duration_sec, call_status, transcript, call_summary,
  risk_score, risk_level, flags, pending_questions, followup_recommendation,
  followup_status
) values
-- 1. ROJO (alineado con Kowalski) - Norte
('demo_001','DEMO-100001','Gerardo Villaseca Mora','Zafiro',42000,current_date - 3,
 'Sala 3','Norte','Hector Landeros','Alejandra Sosa',
 now() - interval '1 hour', 438,'completada',
 E'Sofia: Buenas tardes, le habla Sofia de Welcome Concierge.\nSocio: Hola. Mire, nadie me explico la cuota anual de 185 dolares.\nSocio: Si me mintieron en una cosa, cuantas mas no me habran omitido.\nSocio: Cuanto tiempo tenemos para cancelar?',
 'Desconfianza generalizada tras descubrir una cuota anual de $185 USD no mencionada en la venta. Tono defensivo; pregunto por plazo de cancelacion.',
 31,'rojo',
 '[{"signal":"no_entiende_cuotas","topic":"Cuota anual de $185 USD","quote":"nadie me explico la cuota anual de 185 dolares","severity":"alta"},
   {"signal":"desconfianza_generalizada","topic":"Credibilidad de la venta","quote":"si me mintieron en una cosa, cuantas mas no me habran omitido","severity":"alta"},
   {"signal":"pregunta_cancelacion","topic":"Plazo de cancelacion","quote":"cuanto tiempo tenemos para cancelar","severity":"alta"}]'::jsonb,
 '["Plazo exacto de cancelacion","Desglose escrito de cuotas anuales"]'::jsonb,
 'Contacto humano en menos de 24 h. Aclarar cuota obligatoria y plazo de cancelacion.',
 'pendiente'),

-- 2. NARANJA (alineado con Reyes) - Centro
('demo_002','DEMO-100002','Lucia Barragan Ibarra','Zafiro',18500,current_date - 2,
 'Sala 1','Centro','Paola Rentería','Ricardo Dueñas',
 now() - interval '2 hours', 301,'completada',
 E'Sofia: Buenas tardes, le habla Sofia.\nSocia: Todavia no entiendo bien la diferencia entre las semanas Premier y las VIP.\nSofia: Con gusto se la explico...\nSocia: Ah, ya, gracias.',
 'Dudas sobre diferencia entre Premier Week y VIP Week. Sofia aclaro en la llamada; se marca para refuerzo. Tono positivo.',
 54,'naranja',
 '[{"signal":"confusion_beneficios","topic":"Premier Week vs VIP Week","quote":"todavia no entiendo bien la diferencia entre las semanas Premier y las VIP","severity":"media"}]'::jsonb,
 '[]'::jsonb,
 'Refuerzo educativo sobre beneficios en los proximos 3 dias.',
 'pendiente'),

-- 3. AMARILLO (alineado con Whitfield) - Sur
('demo_003','DEMO-100003','Tomas Aguirre Nava','Esmeralda',9800,current_date - 2,
 'Sala 5','Sur','Diana Colunga','Mauricio Ferrer',
 now() - interval '3 hours', 256,'completada',
 E'Socio: El precio nos parecio un poco alto, pero entendemos el valor.\nSocio: Y como se activa la membresia? ... Perfecto, entendido.',
 'Leve preocupacion por el precio. Sin objeciones de confianza. Duda de activacion resuelta en la llamada.',
 61,'amarillo',
 '[{"signal":"sensibilidad_precio","topic":"Precio del contrato","quote":"el precio nos parecio un poco alto","severity":"baja"}]'::jsonb,
 '[]'::jsonb,
 'Seguimiento estandar; revisar en junta matutina.',
 'pendiente'),

-- 4. CRITICO EJECUTIVO (alineado con Fabela) - Norte
('demo_004','DEMO-100004','Armando Quintanar Lede','Diamante',61200,current_date - 4,
 'Sala 3','Norte','Hector Landeros','Alejandra Sosa',
 now() - interval '4 hours', 389,'completada',
 E'Socio: A mi me dijeron otras tarifas y son diferentes a las que veo ahora.\nSocio: Si esto no se arregla, voy a levantar una queja formal.\nSofia: Entiendo, lo canalizo de inmediato.',
 'Socio de alto valor con tarifas distintas a las prometidas y desconfianza activa. Amenaza de queja formal. Notificar a Direccion.',
 22,'critico_ejecutivo',
 '[{"signal":"tarifas_distintas","topic":"Tarifas prometidas vs contrato","quote":"a mi me dijeron otras tarifas y son diferentes a las que veo ahora","severity":"critica"},
   {"signal":"amenaza_queja_formal","topic":"Escalamiento","quote":"voy a levantar una queja formal","severity":"alta"}]'::jsonb,
 '["Comparativo de tarifas prometidas vs contratadas"]'::jsonb,
 'CRITICO EJECUTIVO: notificar a Direccion General de inmediato. Contrato de $61,200 USD en riesgo alto.',
 'pendiente'),

-- 5. VERDE (alineado con Sanchez Ortiz) - Centro
('demo_005','DEMO-100005','Familia Montoya Zavala','Plata',11400,current_date - 2,
 'Sala 2','Centro','Paola Rentería','Ricardo Dueñas',
 now() - interval '5 hours', 342,'completada',
 E'Socia: Estamos muy emocionados, ya vamos a viajar en tres semanas.\nSocia: Preguntamos por el certificado de invitado solo por curiosidad.',
 'Llamada muy positiva. Socios entusiasmados, sin dudas ni objeciones. Viaje planeado en 3 semanas.',
 88,'verde',
 '[]'::jsonb, '[]'::jsonb,
 'Sin accion requerida. Buen candidato a testimonio / referido.',
 'resuelto'),

-- 6. AMARILLO (alineado con Torres) - Sur
('demo_006','DEMO-100006','Ivan Escamilla Prieto','Perla',6200,current_date - 3,
 'Sala 5','Sur','Diana Colunga','Mauricio Ferrer',
 now() - interval '6 hours', 227,'completada',
 E'Socio: Fue una decision un poco impulsiva, la verdad.\nSofia: Le comparto como se ve su primer viaje...',
 'Decision percibida como impulsiva. Sin banderas de desconfianza; requiere refuerzo emocional del valor.',
 66,'amarillo',
 '[{"signal":"compra_impulsiva","topic":"Motivacion de compra","quote":"fue una decision un poco impulsiva, la verdad","severity":"media"}]'::jsonb,
 '[]'::jsonb,
 'Seguimiento en 48 h para reforzar la motivacion original de compra.',
 'en_proceso'),

-- 7. ROJO extra - Sur
('demo_007','DEMO-100007','Renata Cisneros Pelayo','Zafiro',23750,current_date - 5,
 'Sala 4','Sur','Omar Tejeda','Mauricio Ferrer',
 now() - interval '7 hours', 410,'completada',
 E'Socia: Me dijeron que podia cambiar mis fechas cuando quisiera y ahora resulta que no.\nSocia: Siento que me presionaron para firmar ese mismo dia.',
 'Expectativa incorrecta sobre flexibilidad de fechas y sensacion de presion en la venta. Tono molesto pero abierto a dialogo.',
 44,'rojo',
 '[{"signal":"promesa_incumplida","topic":"Flexibilidad de fechas","quote":"me dijeron que podia cambiar mis fechas cuando quisiera y ahora resulta que no","severity":"alta"},
   {"signal":"presion_de_venta","topic":"Cierre el mismo dia","quote":"siento que me presionaron para firmar ese mismo dia","severity":"alta"}]'::jsonb,
 '["Politica real de cambio de fechas"]'::jsonb,
 'Llamada del gerente de sala en menos de 24 h; explicar reglas de reservacion.',
 'pendiente'),

-- 8. VERDE extra - Norte
('demo_008','DEMO-100008','Beatriz Ocampo Lira','Esmeralda',14300,current_date - 1,
 'Sala 3','Norte','Hector Landeros','Alejandra Sosa',
 now() - interval '30 minutes', 295,'completada',
 E'Socia: Todo muy claro, gracias por la llamada.\nSocia: Ya reserve mi primera semana en el portal.',
 'Socia satisfecha, ya uso el portal de reservaciones. Sin objeciones.',
 82,'verde',
 '[]'::jsonb, '[]'::jsonb,
 'Sin accion requerida.',
 'resuelto')
on conflict (call_id) do nothing;
