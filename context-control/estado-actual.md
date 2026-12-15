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

## Qué está construido
- Supabase (proyecto welcome-ai-today, ref xobzwamvhgxtwbhyxsvi): tablas mkt_hotels, mkt_hotel_routes, mkt_opcs, mkt_couples, mkt_sales, mkt_profiles; vistas de métricas por OPC, hotel, sala y zona (hoy/mes/año); RLS por rol; Realtime activo en mkt_couples, mkt_sales y welcome_calls. Datos cargados = ficticios (21 hoteles, 219 OPCs, 22,000 parejas, 2,487 ventas).
- app/panel-marketing.html: panel de Mónica (penetración, % cierre, VPG, volumen, entradas y ventas por sala día/mes/año, tabla de OPCs ordenable, indicador En vivo).
- app/dashboard.html: panel de Sofía/welcome calls.
- Login demo (usuario "José Luis Rivas" → cuenta Supabase Auth); el dato real se protege con RLS, el muro es solo demo.
- Publicado en GitHub Pages (repo público jrzonahotelera-wq/welcome-ai-today): https://jrzonahotelera-wq.github.io/welcome-ai-today/ (2026-12-14). Usuario demo en Supabase Auth con rol direccion_marketing. Login real probado y funcionando (2026-12-14). La contraseña demo es provisional y se cambia antes de usar datos reales.

## Definiciones de métricas
Penetración = entraron a sala / invitadas. Cierre % = ventas / entraron. VPG = volumen / entraron. Ventas se atribuyen al hotel de origen; la vista por sala las agrupa por sala destino. Hostess no ve ventas.

## Pendiente
1) Probar tiempo real con cambios en las tablas. 2) Cambiar a datos reales solo con contraseña fuerte y sin publicar claves (el repo es público). 3) App de OPC con QR por pareja (hoy hay prototipo "Welcome OPC"). 4) Premanifiesto hacia hostess, gerente de marketing de cada hotel y gerentes de sala, y vista del manifiesto para Mónica. 5) Edge Function para escrituras de QR. 6) Revisión legal del aviso de privacidad. Fuera de alcance por ahora: Sofía y su dashboard (ya hechos aparte).

## Reglas que se respetan
- Nunca guardar números de tarjeta; Context Control no los detecta ni enmascara.
- Nombres, cuartos y folios sí pueden guardarse.
- No revelar públicamente la mecánica interna de Welcome AI.
- No prometer lo no probado.
- No enviar mensajes ni correos en nombre del usuario sin aprobación; no escribir contraseñas.
- Contenido de LinkedIn solo en inglés.
- Plataforma: Context Control (sin generador de QR ni paneles propios; QR, reservas y ventas viven en Supabase).
