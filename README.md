# Welcome AI Today (MVP demo)

HTML estático + Supabase. Páginas: `index.html` (menú), `app/panel-marketing.html`, `app/dashboard.html`.
Publicado con GitHub Pages: https://jrzonahotelera-wq.github.io/welcome-ai-today/

## Seguridad
- El muro de login es **solo para demo**: oculta la interfaz, pero el HTML es público.
- El dato real se protege con **RLS de Supabase**: las tablas solo responden a usuarios autenticados.
- En el navegador solo va la clave *publishable* (`app/config.js`). Nunca subir service-role/secret.
- Usuario "José Luis Rivas" → cuenta Supabase Auth `joseluis@welcomeai.demo` (créala en Authentication > Users). La contraseña se escribe al entrar; no está en el código.

## Tiempo real
Ejecuta `supabase/realtime.sql` en el SQL editor (agrega `mkt_couples`, `mkt_sales`, `welcome_calls` a `supabase_realtime`).
Las páginas se suscriben, refrescan con debounce de ~1 s y hacen polling de 60 s de respaldo. Indicador "En vivo / Reconectando".

## Activar Pages
Repo público > Settings > Pages > Deploy from branch > `main` / `/ (root)`.
