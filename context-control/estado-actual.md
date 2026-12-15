# Welcome AI Today — Estado actual (actualizado 2026-12-14)

## Qué es
Welcome AI Today: plataforma de IA para venta de tiempos compartidos (vacation ownership) en el Caribe/México, "de la A a la Z". Fundador: José Luis Rivas González (38 años en tiempo compartido). CTO: Quetzal Rivas (creó Context Control). Idioma de trabajo: español.

## Mapa A→Z
- Parte A (foco actual): generar parejas. OPCs con app y QR → restaurante → hostess → gerente de marketing del hotel → panel de Mónica Ramos (directora de marketing Caribe y México, ve TODOS los hoteles y salas de ventas).
- Parte trasera (después): Sofía, agente de voz de llamadas de bienvenida (ver perfil Sofia_bienvenida_real).

## Estructura real (confirmada por José Luis)
Dos zonas, sin Centro. 11 salas de ventas:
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

## Papel de Context Control hoy
Los paneles son programáticos (HTML + Supabase + SQL), sin IA; Context Control no corre en ellos. Su lugar: perfiles de contexto como este, Sofía (voz de llamadas), archivos/capturas en Files y el MCP. Idea aprobada en conversación (no construida): botón de voz en el panel de Mónica ("¿cuál fue el mejor OPC?") con un agente que consulta Supabase (cifras por SQL, IA solo redacta) y responde hablando; claves siempre en un servicio intermedio, nunca en la página.

## Definiciones de métricas
Penetración = entraron a sala / invitadas. Cierre % = ventas / entraron. VPG = volumen / entraron. Ventas se atribuyen al hotel de origen; la vista por sala las agrupa por sala destino. Hostess no ve ventas.

## Pendiente
1) Borrar datos de prueba. 2) Corregir: el premanifiesto enviado muestra el id del gerente en vez de su nombre. 3) Probar el escaneo con cámara en teléfono. 4) Datos reales solo con contraseñas fuertes (repo público, sin claves secretas). 5) Subir capturas a Context Control > Files (MCP conectado a la org equivocada "Mi secretaria"; reconectar a Welcomeaitoday.com). 6) Agente de voz para Mónica. 7) Confirmar hoteles de Cozumel y rutas de Dreams Sands/Breathless. 8) Revisión legal del aviso de privacidad. Fuera de alcance: Sofía y su dashboard.

## Reglas que se respetan
- Nunca guardar números de tarjeta; Context Control no los detecta ni enmascara.
- Nombres, cuartos y folios sí pueden guardarse.
- No revelar públicamente la mecánica interna de Welcome AI.
- No prometer lo no probado.
- No enviar mensajes ni correos en nombre del usuario sin aprobación; no escribir contraseñas.
- Contenido de LinkedIn solo en inglés.
- Plataforma: Context Control (sin generador de QR ni paneles propios; QR, reservas y ventas viven en Supabase).
