-- Welcome AI Today - esquema MVP (Supabase / Postgres)
-- Basado en _zip_files/puente-tecnico-llamada-dashboard.md
-- Idempotente: se puede ejecutar varias veces.

-- =====================================================================
-- 1. profiles (rol del usuario de Auth)
-- =====================================================================
create table if not exists public.profiles (
  id          uuid primary key references auth.users (id) on delete cascade,
  role        text not null
              check (role in ('gerente_sala','director_zona','direccion_general','admin')),
  sales_room  text,   -- obligatorio para gerente_sala
  zone        text check (zone in ('Norte','Centro','Sur')),  -- obligatorio para director_zona
  created_at  timestamptz not null default now(),
  constraint profiles_scope_ck check (
    (role <> 'gerente_sala'  or sales_room is not null) and
    (role <> 'director_zona' or zone is not null)
  )
);

-- =====================================================================
-- 2. welcome_calls (una fila = una llamada de bienvenida)
-- =====================================================================
create table if not exists public.welcome_calls (
  id                  uuid primary key default gen_random_uuid(),

  -- Identificacion del socio
  member_id           text not null,
  member_name         text not null,
  member_phone        text,
  membership_tier     text,
  contract_amount     numeric,
  contract_date       date,

  -- Origen de la venta
  sales_room          text,
  zone                text check (zone in ('Norte','Centro','Sur')),
  salesperson         text,
  sales_manager       text,

  -- Datos de la llamada
  call_id             text unique,
  call_datetime       timestamptz not null default now(),
  call_duration_sec   int,
  call_status         text check (call_status in ('completada','no_contesto','buzon','colgo','reagendada')),
  transcript          text,
  call_summary        text,

  -- Analisis de riesgo
  risk_score          int check (risk_score between 0 and 100),
  risk_level          text check (risk_level in ('verde','amarillo','naranja','rojo','critico_ejecutivo')),
  flags               jsonb not null default '[]'
                      check (jsonb_typeof(flags) = 'array'),
                      -- cada flag: {signal, topic, quote, severity: baja|media|alta|critica}
  pending_questions   jsonb not null default '[]'
                      check (jsonb_typeof(pending_questions) = 'array'),
  followup_recommendation text,

  -- Seguimiento (lo llena el dashboard)
  followup_status     text default 'pendiente'
                      check (followup_status in ('pendiente','en_proceso','resuelto')),
  followup_notes      text,
  followup_by         text,
  followup_at         timestamptz,

  created_at          timestamptz default now()
);

create index if not exists welcome_calls_risk_level_idx      on public.welcome_calls (risk_level);
create index if not exists welcome_calls_call_datetime_idx   on public.welcome_calls (call_datetime desc);
create index if not exists welcome_calls_followup_status_idx on public.welcome_calls (followup_status);
create index if not exists welcome_calls_zone_room_idx       on public.welcome_calls (zone, sales_room);

-- =====================================================================
-- 3. Funciones auxiliares de rol (security definer para evitar recursion de RLS)
-- =====================================================================
create or replace function public.can_see_call(p_room text, p_zone text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.profiles p
    where p.id = (select auth.uid())
      and (
        p.role in ('direccion_general','admin')
        or (p.role = 'director_zona' and p.zone = p_zone)
        or (p.role = 'gerente_sala'  and p.sales_room = p_room)
      )
  );
$$;

revoke all on function public.can_see_call(text, text) from public, anon;
grant execute on function public.can_see_call(text, text) to authenticated;

-- =====================================================================
-- 4. RLS
-- =====================================================================
alter table public.profiles      enable row level security;
alter table public.welcome_calls enable row level security;

-- profiles: cada usuario lee solo su fila (el admin se gestiona desde el panel de Supabase / service role)
drop policy if exists "profiles_select_own" on public.profiles;
create policy "profiles_select_own" on public.profiles
  for select to authenticated
  using (id = (select auth.uid()));

-- welcome_calls: lectura segun rol
drop policy if exists "welcome_calls_select_by_role" on public.welcome_calls;
create policy "welcome_calls_select_by_role" on public.welcome_calls
  for select to authenticated
  using (public.can_see_call(sales_room, zone));

-- welcome_calls: update solo sobre filas visibles (las columnas permitidas se limitan con GRANT abajo)
drop policy if exists "welcome_calls_update_followup" on public.welcome_calls;
create policy "welcome_calls_update_followup" on public.welcome_calls
  for update to authenticated
  using (public.can_see_call(sales_room, zone))
  with check (public.can_see_call(sales_room, zone));

-- Sin politicas para anon, ni insert/delete: la escritura de llamadas la hace
-- la Edge Function con service_role (que ignora RLS).

-- =====================================================================
-- 5. Privilegios (defensa en profundidad, incluye restriccion por columna)
-- =====================================================================
revoke all on public.welcome_calls from anon, authenticated;
revoke all on public.profiles      from anon, authenticated;

grant select on public.welcome_calls to authenticated;
grant update (followup_status, followup_notes, followup_by, followup_at)
  on public.welcome_calls to authenticated;
grant select on public.profiles to authenticated;

-- =====================================================================
-- 6. Vista de KPIs del dia (respeta RLS del usuario que consulta)
-- =====================================================================
-- "Hoy" = dia calendario en America/Cancun.
-- pendientes = casos con followup_status 'pendiente' (acumulado, no solo hoy).
create or replace view public.welcome_calls_kpis_hoy
with (security_invoker = true) as
select
  count(*) filter (
    where call_status = 'completada'
      and (call_datetime at time zone 'America/Cancun')::date
          = (now() at time zone 'America/Cancun')::date
  )                                                           as llamadas_hechas,
  count(*) filter (where followup_status = 'pendiente')       as pendientes,
  round(avg(risk_score) filter (
    where call_status = 'completada'
      and (call_datetime at time zone 'America/Cancun')::date
          = (now() at time zone 'America/Cancun')::date
  ), 1)                                                       as score_promedio,
  count(*) filter (
    where risk_level = 'critico_ejecutivo'
      and followup_status <> 'resuelto'
  )                                                           as casos_criticos
from public.welcome_calls;

revoke all on public.welcome_calls_kpis_hoy from anon, authenticated;
grant select on public.welcome_calls_kpis_hoy to authenticated;

-- =====================================================================
-- 7. Realtime (para que las llamadas aparezcan solas en el dashboard)
-- =====================================================================
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'welcome_calls'
  ) then
    alter publication supabase_realtime add table public.welcome_calls;
  end if;
end $$;
