-- Realtime: agrega las tablas a la publicación supabase_realtime (idempotente).
do $$
declare t text;
begin
  foreach t in array array['mkt_couples','mkt_sales','welcome_calls'] loop
    if to_regclass('public.'||t) is not null
       and not exists (select 1 from pg_publication_tables
                       where pubname='supabase_realtime' and schemaname='public' and tablename=t) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;

select tablename from pg_publication_tables where pubname='supabase_realtime' order by 1;
