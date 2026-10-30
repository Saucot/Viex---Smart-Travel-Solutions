begin;

create table public.cupones (
  id uuid primary key default gen_random_uuid(),
  comercio_id uuid not null
    references public.comercios(id)
    on delete cascade,
  titulo varchar(150) not null,
  descripcion text,
  codigo_qr text not null unique,
  fecha_inicio timestamptz not null default now(),
  fecha_expiracion timestamptz,
  activo boolean not null default true,
  created_at timestamptz not null default now(),
  constraint cupones_vigencia_check
    check (
      fecha_expiracion is null
      or fecha_expiracion >= fecha_inicio
    )
);

create table public.canjes_cupones (
  id uuid primary key default gen_random_uuid(),
  cupon_id uuid not null
    references public.cupones(id)
    on delete cascade,
  usuario_id uuid not null
    references public.usuarios(id)
    on delete cascade,
  canjeado_at timestamptz not null default now(),
  constraint canjes_cupones_unico
    unique (cupon_id, usuario_id)
);

create index cupones_comercio_id_idx
  on public.cupones(comercio_id);

create index canjes_cupones_usuario_id_idx
  on public.canjes_cupones(usuario_id);

alter table public.cupones enable row level security;
alter table public.canjes_cupones enable row level security;

create policy cupones_select_activos
  on public.cupones
  for select
  to authenticated
  using (
    activo is true
    and now() >= fecha_inicio
    and (
      fecha_expiracion is null
      or now() <= fecha_expiracion
    )
  );

create policy canjes_select_propios
  on public.canjes_cupones
  for select
  to authenticated
  using (
    exists (
      select 1
      from public.usuarios
      where usuarios.id = canjes_cupones.usuario_id
        and usuarios.auth_id = (select auth.uid())
    )
  );

revoke all privileges
  on table public.cupones, public.canjes_cupones
  from anon, authenticated;

grant select
  on table public.cupones
  to authenticated;

grant select
  on table public.canjes_cupones
  to authenticated;

grant all privileges
  on table public.cupones, public.canjes_cupones
  to service_role;

commit;