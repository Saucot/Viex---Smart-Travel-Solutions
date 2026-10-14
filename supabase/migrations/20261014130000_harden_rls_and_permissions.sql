-- VIEX: políticas RLS y privilegios mínimos para el acceso desde Mobile.
--
-- Modelo de acceso:
--   auth.users.id -> usuarios.auth_id -> usuarios.id -> itinerarios.usuario_id
--
-- El rol service_role mantiene el acceso del backend y bypass de RLS.
-- Los clientes no reciben permisos para TRUNCATE, TRIGGER ni REFERENCES.

begin;

alter table public.usuarios enable row level security;
alter table public.itinerarios enable row level security;
alter table public.comercios enable row level security;

-- Si el archivo se reaplica en un entorno de revisión, evita duplicar políticas.
drop policy if exists usuarios_select_own on public.usuarios;
drop policy if exists usuarios_insert_own on public.usuarios;
drop policy if exists usuarios_update_own on public.usuarios;

drop policy if exists itinerarios_select_own on public.itinerarios;
drop policy if exists itinerarios_insert_own on public.itinerarios;
drop policy if exists itinerarios_update_own on public.itinerarios;
drop policy if exists itinerarios_delete_own on public.itinerarios;

drop policy if exists comercios_select_authenticated on public.comercios;

create policy usuarios_select_own
  on public.usuarios
  for select
  to authenticated
  using (auth_id = (select auth.uid()));

create policy usuarios_insert_own
  on public.usuarios
  for insert
  to authenticated
  with check (auth_id = (select auth.uid()));

create policy usuarios_update_own
  on public.usuarios
  for update
  to authenticated
  using (auth_id = (select auth.uid()))
  with check (auth_id = (select auth.uid()));

create policy itinerarios_select_own
  on public.itinerarios
  for select
  to authenticated
  using (
    exists (
      select 1
      from public.usuarios
      where usuarios.id = itinerarios.usuario_id
        and usuarios.auth_id = (select auth.uid())
    )
  );

create policy itinerarios_insert_own
  on public.itinerarios
  for insert
  to authenticated
  with check (
    exists (
      select 1
      from public.usuarios
      where usuarios.id = itinerarios.usuario_id
        and usuarios.auth_id = (select auth.uid())
    )
  );

create policy itinerarios_update_own
  on public.itinerarios
  for update
  to authenticated
  using (
    exists (
      select 1
      from public.usuarios
      where usuarios.id = itinerarios.usuario_id
        and usuarios.auth_id = (select auth.uid())
    )
  )
  with check (
    exists (
      select 1
      from public.usuarios
      where usuarios.id = itinerarios.usuario_id
        and usuarios.auth_id = (select auth.uid())
    )
  );

create policy itinerarios_delete_own
  on public.itinerarios
  for delete
  to authenticated
  using (
    exists (
      select 1
      from public.usuarios
      where usuarios.id = itinerarios.usuario_id
        and usuarios.auth_id = (select auth.uid())
    )
  );

-- Los comercios se consultan desde Mobile, pero sus altas y cambios quedan en backend.
create policy comercios_select_authenticated
  on public.comercios
  for select
  to authenticated
  using (activo is true);

-- Privilegios mínimos para clientes. service_role no se modifica aquí.
revoke all privileges on table public.usuarios from anon, authenticated;
revoke all privileges on table public.itinerarios from anon, authenticated;
revoke all privileges on table public.comercios from anon, authenticated;

grant select, insert, update on table public.usuarios to authenticated;
grant select, insert, update, delete on table public.itinerarios to authenticated;
grant select on table public.comercios to authenticated;

commit;
