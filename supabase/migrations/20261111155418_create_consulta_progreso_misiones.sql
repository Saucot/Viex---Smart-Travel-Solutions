begin;

create function public.consultar_progreso_misiones(
  p_auth_user_id uuid,
  p_mision_id uuid default null
)
returns jsonb
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  v_usuario_id uuid;
  v_misiones jsonb;
begin
  select u.id into v_usuario_id
  from public.usuarios u
  where u.auth_id = p_auth_user_id;

  if v_usuario_id is null then
    return jsonb_build_object(
      'ok', false,
      'code', 'USER_PROFILE_NOT_FOUND',
      'message', 'No existe un perfil para el usuario autenticado'
    );
  end if;

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'mision_id', m.id,
        'nombre', m.nombre,
        'descripcion', m.descripcion,
        'estado', coalesce(p.estado, 'bloqueada'),
        'intentos', coalesce(p.intentos, 0),
        'intentos_restantes',
          greatest(m.max_intentos - coalesce(p.intentos, 0), 0),
        'desbloqueada_at', p.desbloqueada_at,
        'completada_at', p.completada_at,
        'pregunta', a.pregunta,
        'poi', jsonb_build_object(
          'latitud', m.latitud,
          'longitud', m.longitud,
          'radio_metros', m.radio_metros,
          'precision_maxima_metros', m.precision_maxima_metros,
          'antiguedad_maxima_segundos', m.antiguedad_maxima_segundos,
          'requiere_ubicacion_precisa', m.requiere_ubicacion_precisa
        )
      )
      order by m.nombre, m.id
    ),
    '[]'::jsonb
  )
  into v_misiones
  from public.misiones m
  left join public.progreso_misiones p
    on p.mision_id = m.id
    and p.usuario_id = v_usuario_id
  left join misiones_privado.acertijos a
    on a.mision_id = m.id
    and p.estado in ('desbloqueada', 'completada')
  where m.activo is true
    and (p_mision_id is null or m.id = p_mision_id);

  if p_mision_id is not null and v_misiones = '[]'::jsonb then
    return jsonb_build_object(
      'ok', false,
      'code', 'MISSION_NOT_FOUND',
      'message', 'La misión no existe o no está disponible'
    );
  end if;

  return jsonb_build_object('ok', true, 'misiones', v_misiones);
end;
$$;

revoke all privileges
  on function public.consultar_progreso_misiones(uuid, uuid)
  from public, anon, authenticated;

grant execute
  on function public.consultar_progreso_misiones(uuid, uuid)
  to service_role;

commit;