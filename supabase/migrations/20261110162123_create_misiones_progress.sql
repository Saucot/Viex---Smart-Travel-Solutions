begin;

-- Información pública de las misiones.
-- Los parámetros se configuran por misión al cargar el catálogo aprobado.
create table public.misiones (
  id uuid primary key default gen_random_uuid(),
  nombre varchar(150) not null,
  descripcion text,
  activo boolean not null default true,

  latitud double precision not null,
  longitud double precision not null,
  radio_metros double precision not null,
  precision_maxima_metros double precision not null,
  antiguedad_maxima_segundos integer not null,
  requiere_ubicacion_precisa boolean not null,
  max_intentos integer not null,

  created_at timestamptz not null default now(),

  constraint misiones_nombre_check
    check (length(trim(nombre)) > 0),

  constraint misiones_latitud_check
    check (latitud between -90 and 90),

  constraint misiones_longitud_check
    check (longitud between -180 and 180),

  constraint misiones_radio_check
    check (
      radio_metros > 0
      and radio_metros < 'Infinity'::double precision
    ),

  constraint misiones_precision_check
    check (
      precision_maxima_metros > 0
      and precision_maxima_metros < 'Infinity'::double precision
    ),

  constraint misiones_antiguedad_check
    check (antiguedad_maxima_segundos > 0),

  constraint misiones_intentos_check
    check (max_intentos > 0)
);

-- Pregunta y respuesta protegidas del acceso directo desde Flutter.
create schema if not exists misiones_privado;

revoke all on schema misiones_privado
  from public, anon, authenticated;

grant usage on schema misiones_privado to service_role;

create table misiones_privado.acertijos (
  mision_id uuid primary key
    references public.misiones(id) on delete cascade,
  pregunta text not null,
  respuesta_hash text not null,

  constraint acertijos_pregunta_check
    check (length(trim(pregunta)) > 0),

  constraint acertijos_respuesta_hash_check
    check (length(trim(respuesta_hash)) > 0)
);

-- Un registro de progreso por misión y perfil de usuario.
create table public.progreso_misiones (
  id uuid primary key default gen_random_uuid(),

  mision_id uuid not null
    references public.misiones(id) on delete cascade,

  usuario_id uuid not null
    references public.usuarios(id) on delete cascade,

  estado text not null default 'bloqueada',
  intentos integer not null default 0,
  desbloqueada_at timestamptz,
  completada_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),

  constraint progreso_misiones_unico
    unique (mision_id, usuario_id),

  constraint progreso_misiones_estado_check
    check (estado in ('bloqueada', 'desbloqueada', 'completada')),

  constraint progreso_misiones_intentos_check
    check (intentos >= 0),

  constraint progreso_misiones_fechas_check
    check (
      (
        estado = 'bloqueada'
        and desbloqueada_at is null
        and completada_at is null
        and intentos = 0
      )
      or (
        estado = 'desbloqueada'
        and desbloqueada_at is not null
        and completada_at is null
      )
      or (
        estado = 'completada'
        and desbloqueada_at is not null
        and completada_at is not null
        and completada_at >= desbloqueada_at
      )
    )
);

create index progreso_misiones_usuario_idx
  on public.progreso_misiones(usuario_id);

alter table public.misiones enable row level security;
alter table public.progreso_misiones enable row level security;
alter table misiones_privado.acertijos enable row level security;

create policy misiones_select_activas
  on public.misiones
  for select
  to authenticated
  using (activo is true);

create policy progreso_misiones_select_propio
  on public.progreso_misiones
  for select
  to authenticated
  using (
    exists (
      select 1
      from public.usuarios
      where usuarios.id = progreso_misiones.usuario_id
        and usuarios.auth_id = (select auth.uid())
    )
  );

-- Flutter puede consultar, pero las escrituras pasan por Backend.
revoke all privileges
  on table public.misiones, public.progreso_misiones
  from public, anon, authenticated;

grant select
  on table public.misiones, public.progreso_misiones
  to authenticated;

revoke all privileges
  on table misiones_privado.acertijos
  from public, anon, authenticated;

grant select, insert, update, delete
  on table public.misiones,
           public.progreso_misiones,
           misiones_privado.acertijos
  to service_role;

commit;