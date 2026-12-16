# Welcome AI Today — Estado actual (actualizado 2026-12-15)

## Qué es
Welcome AI Today: plataforma de IA para venta de tiempos compartidos (vacation ownership) en el Caribe/México, "de la A a la Z". Fundador: José Luis Rivas González (38 años en tiempo compartido). CTO: Quetzal Rivas (creó Context Control). Idioma de trabajo: español.

## Mapa A→Z
- Parte A (foco actual): generar parejas. OPCs con app y QR → restaurante → hostess → gerente de marketing del hotel → panel de Mónica Ramos (directora de marketing Caribe y México, ve TODOS los hoteles y salas de ventas).
- Parte trasera (después): Sofía, agente de voz de llamadas de bienvenida (ver perfil Sofia_bienvenida_real).

## Estructura real (confirmada por José Luis)
Zonas (confirmado por José Luis 2026-12-15): VENTAS usa 3 zonas: Norte = Cancún; Centro = parte norte de la Riviera Maya; Sur = sur de la Riviera Maya hasta Tulum, más Cozumel. OPERACIONES solo usa 2: Norte y Sur. Los datos actuales tienen 13 hoteles en Norte, 10 en Sur y 1 en Centro: falta reasignar a Centro los hoteles de la Riviera Maya norte (decidir cuáles con José Luis). 11 salas de ventas:
- Norte (7): Secrets Mirabel, Hyatt Ziva, Secrets Playa Blanca, Dreams Playa Mujeres, Dreams Natura, Secrets Impression Isla Mujeres, Secrets Maroma.
- Sur (4): Secrets Moxché, Secrets Akumal, Dreams Tulum, Secrets Aura Cozumel (única sala de Cozumel).
Hoteles que solo mandan parejas (sin sala): Hyatt Vivid, Now Jade, Dreams Sapphire, Hyatt Zilara, Dreams Puerto Aventuras, Secrets Tulum, Dreams Cozumel, Secrets Cozumel, Dreams Sands, Breathless Riviera Cancún. Rutas: a Moxché mandan Vivid, Jade, Sapphire, Ziva y Zilara; a Akumal y Dreams Tulum mandan Puerto Aventuras y Secrets Tulum; a Aura Cozumel mandan los de Cozumel. Pendiente: nombres de otros dos hoteles de Cozumel; rutas de Dreams Sands y Breathless son supuestas.
Cada hotel opera 8–12 OPCs (219 en datos de ejemplo).

## Qué está construido (todo en vivo, probado con login real el 2026-12-14)
- Supabase (proyecto welcome-ai-today, ref xobzwamvhgxtwbhyxsvi): tablas mkt_hotels, mkt_hotel_routes, mkt_opcs, mkt_couples, mkt_sales, mkt_profiles, mkt_premanifest_sends; vistas de métricas (OPC, hotel, sala, zona; hoy/mes/año), mkt_premanifest y mkt_premanifest_status; RLS por rol; Realtime activo. Funciones: crear pareja con QR, registrar llegada por QR (restaurante/sala), enviar premanifiesto. Hoteles y salas = REALES (21: 11 con sala, 10 solo parejas). OPCs, parejas y ventas = de ejemplo (219 OPCs, 22,000 parejas, 2,487 ventas).
- Roles: direccion_marketing (Mónica/José Luis, ven todo), gerente_marketing_hotel, hostess (sin ventas, teléfono solo últimos 4 dígitos), opc (solo sus parejas), admin.
- Páginas (GitHub Pages, repo público jrzonahotelera-wq/welcome-ai-today, base https://jrzonahotelera-wq.github.io/welcome-ai-today/): app/panel-marketing.html (panel de Mónica: Resumen, OPCs, Ventas, Hoteles, Manifiesto), app/opc.html (OPC: nueva pareja con QR, mis parejas, mi mes), app/operacion.html (hostess/gerente: escanear QR por etapa, premanifiesto del día y su envío), app/dashboard.html (Sofía, fuera de alcance).
- Login por usuario "nombre apellido" → cuenta Supabase Auth; contraseñas provisionales de prueba (no están en archivos). El dato se protege con RLS.
- El "envío" del premanifiesto es solo un registro interno; no manda correo ni WhatsApp.
- Hay datos de prueba por borrar: pareja "Pareja de Prueba Demo" y un envío con nota "PRUEBA - borrar".

## Avances del 2026-12-15 (ya en GitHub, commits b5807d0, d8e0155, 745e163, 495b3d9)
- URLs reales llevan /app/: https://jrzonahotelera-wq.github.io/welcome-ai-today/app/opc.html (también pareja.html?o=<OPC>, operacion.html, panel-marketing.html). Sin /app/ da 404.
- opc.html rehecha: 5 pestañas (Inicio con embudo, Parejas, Actividades con video y precios agencia vs. con nosotros ES/EN, Mi QR personal con mensajes listos, Entrenar). activities.js tiene las 5 actividades y BRAND (250 USD ocio, edad mínima 28, 90 min).
- pareja.html (nueva, sin sesión, ES/EN): hasta 750 USD de ahorro, actividades con video y formulario "Reserva tu visita" que llama a mkt_guest_self_register y muestra el QR.
- operacion.html: pestaña Guion (guion ES/EN, checklist) y, tras registrar una llegada, botones de ORIGEN de la pareja (mkt_set_couple_origin).
- panel-marketing.html: tarjetas de zona tocables (Norte/Centro/Sur) → salas de ventas de la zona con ventas de hoy, entraron, cierre % y cancelación %, hoteles que les mandan parejas y resumen de parejas por zona del hotel que las manda. ZONE_ORDER ya incluye Centro. DEMO_DATA=true todavía.
- supabase/origen_pareja.sql (NO corrido aún): columna mkt_couples.origen (opc_persona, qr_opc, socio, agencia, inhouse, otro_hotel), mkt_guest_self_register (único permiso a anon, máx. 100 por OPC por día, rechaza OPC con nombre repetido), mkt_set_couple_origin, mkt_opc_my_couples con origen, vista mkt_app_generated (parejas por QR del OPC por mes, base del cobro extra).
- Por qué origen: saber qué parejas vienen de la app para medir el programa y cobrar extra por cada pareja generada por la app.

## SQL por correr en Supabase (lo hará Quetzal; el conector de Claude no tiene permiso sobre el proyecto)
En este orden: marketing_real_migration.sql, panel_fixes.sql, security_hardening.sql, origen_pareja.sql. Hasta entonces los hoteles reales y el origen no funcionan en vivo.

## Papel de Context Control hoy
Los paneles son programáticos (HTML + Supabase + SQL), sin IA; Context Control no corre en ellos. Su lugar: perfiles de contexto como este, Sofía (voz de llamadas), archivos/capturas en Files y el MCP. Idea aprobada en conversación (no construida): botón de voz en el panel de Mónica ("¿cuál fue el mejor OPC?") con un agente que consulta Supabase (cifras por SQL, IA solo redacta) y responde hablando; claves siempre en un servicio intermedio, nunca en la página.

## Definiciones de métricas
Penetración = entraron a sala / invitadas. Cierre % = ventas / entraron. VPG = volumen / entraron. Ventas se atribuyen al hotel de origen; la vista por sala las agrupa por sala destino. Hostess no ve ventas.

## Pendiente
0) Correr los 4 SQL (arriba). Mañana: marcar en rojo las salas con cancelación sobre el promedio (José Luis dice que el promedio real de las salas está en 15–22 %; definir límite), poner DEMO_DATA=false con datos reales, guardar la reservación de desayuno de la pareja y el desayuno con alergias de la hostess (faltan tablas), agregar tabla por OPC al gerente. Zonas: ver arriba; falta decidir qué hoteles van en Centro y si el panel de Mónica (ventas) usa 3 zonas mientras operacion.html usa 2.
1) Borrar datos de prueba. 2) Corregir: el premanifiesto enviado muestra el id del gerente en vez de su nombre. 3) Probar el escaneo con cámara en teléfono. 4) Datos reales solo con contraseñas fuertes (repo público, sin claves secretas). 5) Subir capturas a Context Control > Files (MCP conectado a la org equivocada "Mi secretaria"; reconectar a Welcomeaitoday.com). 6) Agente de voz para Mónica. 7) Confirmar hoteles de Cozumel y rutas de Dreams Sands. Breathless Riviera Cancún: José Luis cree (2026-12-15) que ya no está en el grupo; confirmar y, si es así, quitarlo de marketing_real_migration.sql y marketing_seed.sql (quedarían 20 hoteles). 8) Revisión legal del aviso de privacidad. Fuera de alcance: Sofía y su dashboard.

## Reglas que se respetan
- Nunca guardar números de tarjeta; Context Control no los detecta ni enmascara.
- Nombres, cuartos y folios sí pueden guardarse.
- No revelar públicamente la mecánica interna de Welcome AI.
- No prometer lo no probado.
- No enviar mensajes ni correos en nombre del usuario sin aprobación; no escribir contraseñas.
- Contenido de LinkedIn solo en inglés.
- Plataforma: Context Control (sin generador de QR ni paneles propios; QR, reservas y ventas viven en Supabase).

## 2026-12-16 (tarde)
- REGLA: no se cambia nada hasta platicarlo con Jose y que diga "haz los cambios" (salvo que ya haya dado el visto bueno explicito).
- Demo original completo = artifact "Welcome OPC" (slug ac076316-1656-4cce-9179-e24ebc87061d), caras: pareja, OPC, hostess, gerente, Mike y Monica. Jose pidio pasar a las apps reales TODO lo que falte.
- Hecho: pareja.html con reserva completa (olas 8/10/12, nombres, hotel, pais, cuarto, quiniela, QR, cambiar/cancelar, corte 8 pm, sin desayunar). operacion.html (premanifiesto por ola + quiniela + hotel/cuarto) y opc.html (ola, pareja, quiniela).
- SQL nuevo para Quetzal: supabase/reservas_pareja.sql (despues de origen_pareja.sql). Orden total: marketing_real_migration, panel_fixes, security_hardening, origen_pareja, reservas_pareja; luego re-correr el seed.
- Pendiente del demo: hostess (checklist por pareja, sugerencia Q/NQ/CT, pestana Restaurante con desayunos y alergias -> requiere tabla nueva), gerente (alertas posible split / sin tarjetas / repite, pestana Por OPC con costo por pareja y VPG), panel Mike y Monica (semaforo por sala, VPG por OPC, hoteles que solo generan parejas), OPC (boton Recordatorio por la app, banner de reservas nuevas).

## Ajustes anotados por Jose (2026-12-16), SIN hacer hasta que diga "haz los cambios"
- Pareja: la linea de abajo debe decir "Leisure cash $250" (no "Tu ahorro"); el ahorro de actividades va aparte hasta llegar a $750.
- Pareja: agregar boton/ventanita flotante fija "Reservar mi desayuno" que lleve al formulario (como en el demo).
- OPC > Mi QR: los mensajes (recordatorio, "viste las actividades", seguimiento) deben enviarse POR LA APP a la pareja, no solo "copiar". La pareja no da WhatsApp: la app es el canal (bandeja de mensajes en pareja.html + idealmente notificacion push). Mensaje tipo "van 5 min tarde, los esperamos"; la ola de 8 es de 8 a 9.
- OPC entrenamiento: "mayores de 28" se queda ahi (es guia para el OPC); NO va en la pagina de la pareja.
- Origen "se invitaron solas" ya funciona; sirve para cobrar extra por pareja generada por la app.
- Datos demo del OPC (ana.lopez): 2 de 7 llegan en 4 semanas, muy bajo; hacerlo mas creible.

## 2026-12-16 (noche)
- Modo demo SIN base de datos: panel-marketing.html?demo=1 (carga app/demo-panel.js: 21 hoteles reales, ~60 parejas/dia, OPCs y ventas de ejemplo, cierre 17-25%). operacion.html?demo=1 (hostess, 9 parejas de ejemplo con tokens demo-01..09).
- Panel: semaforo por sala (verde >=85% de esperadas llegan, amarillo 75-85, rojo <75; umbrales de muestra), alertas (quiniela, posible split), premanifiesto por ola, costo por pareja vs VPG en el detalle del OPC (ejemplo).
- Hecho: recepcion guarda Q/NQ/CT, alergias y tipo de tarjeta (RPC mkt_set_couple_recepcion en reservas_pareja.sql). Pendiente: notificacion push al telefono, Centro como zona, confirmar Breathless, socio sin tarjetas/repite (faltan datos).
