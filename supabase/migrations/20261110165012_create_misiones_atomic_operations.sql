begin;

-- Operación interna exclusiva del Backend.
-- La Edge Function debe validar el JWT y la proximidad GPS antes de llamarla.
-- p_auth_user_id debe proceder del usuario validado por Supabase Auth.
create or replace function public.desbloquear_mision_atomica(
  p_auth_user_id uuid,
  p_mision_id uuid
)
returns jsonb
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_usuario_id uuid;
  v_mision_id uuid;
  v_pregunta text;
  v_progreso public.progreso_misiones%rowtype;
begin
  select u.id
  into v_usuario_id
  from public.usuarios u
  where u.auth_id = p_auth_user_id;

  if v_usuario_id is null then
    return jsonb_build_object(
      'ok', false,
      'code', 'USER_PROFILE_NOT_FOUND',
      'message', 'No existe un perfil para el usuario autenticado'
    );
  end if;

  -- Mantiene estable la misión durante esta operación.
  select m.id
  into v_mision_id
  from public.misiones m
  where m.id = p_mision_id
    and m.activo is true
  for share;

  if v_mision_id is null then
    return jsonb_build_object(
      'ok', false,
      'code', 'MISSION_NOT_FOUND',
      'message', 'La misión no existe o no está disponible'
    );
  end if;

  select a.pregunta
  into v_pregunta
  from misiones_privado.acertijos a
  where a.mision_id = v_mision_id;

  if v_pregunta is null then
    return jsonb_build_object(
      'ok', false,
      'code', 'MISSION_CONFIGURATION_ERROR',
      'message', 'La misión no tiene un acertijo configurado'
    );
  end if;

  -- La restricción única evita registros duplicados.
  insert into public.progreso_misiones (
    mision_id,
    usuario_id
  )
  values (
    v_mision_id,
    v_usuario_id
  )
  on conflict (mision_id, usuario_id) do nothing;

  -- Serializa las operaciones concurrentes sobre este progreso.
  select p.*
  into v_progreso
  from public.progreso_misiones p
  where p.mision_id = v_mision_id
    and p.usuario_id = v_usuario_id
  for update;

  if not found then
    raise exception 'No se pudo obtener el progreso de la misión';
  end if;

  -- Solo cambia de bloqueada a desbloqueada.
  -- Si ya estaba desbloqueada o completada, conserva su estado.
  if v_progreso.estado = 'bloqueada' then
    update public.progreso_misiones
    set
      estado = 'desbloqueada',
      desbloqueada_at = now(),
      updated_at = now()
    where id = v_progreso.id
      and estado = 'bloqueada'
    returning * into v_progreso;

    if not found then
      raise exception 'No se pudo confirmar el desbloqueo';
    end if;
  end if;

  return jsonb_build_object(
    'ok', true,
    'code',
      case
        when v_progreso.estado = 'completada'
          then 'MISSION_ALREADY_COMPLETED'
        else 'MISSION_UNLOCKED'
      end,
    'mision_id', v_progreso.mision_id,
    'estado', v_progreso.estado,
    'intentos', v_progreso.intentos,
    'pregunta', v_pregunta,
    'desbloqueada_at', v_progreso.desbloqueada_at,
    'completada_at', v_progreso.completada_at
  );
end;
$$;

-- Ningún cliente puede invocar directamente esta operación.
revoke all privileges
  on function public.desbloquear_mision_atomica(uuid, uuid)
  from public, anon, authenticated;

grant execute
  on function public.desbloquear_mision_atomica(uuid, uuid)
  to service_role;

-- Valida la respuesta y actualiza el progreso en una sola transacción.
create or replace function public.completar_mision_atomica(
  p_auth_user_id uuid,
  p_mision_id uuid,
  p_respuesta text
)
returns jsonb
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_usuario_id uuid;
  v_max_intentos integer;
  v_respuesta_normalizada text;
  v_respuesta_hash text;
  v_correcta boolean;
  v_progreso public.progreso_misiones%rowtype;
begin
  select u.id
  into v_usuario_id
  from public.usuarios u
  where u.auth_id = p_auth_user_id;

  if v_usuario_id is null then
    return jsonb_build_object(
      'ok', false,
      'code', 'USER_PROFILE_NOT_FOUND',
      'message', 'No existe un perfil para el usuario autenticado'
    );
  end if;

  -- Normalización: quita espacios exteriores e ignora mayúsculas.
  -- Conserva acentos y espacios interiores.
  v_respuesta_normalizada = lower(btrim(p_respuesta));

  -- bcrypt admite hasta 72 bytes.
  if v_respuesta_normalizada is null
     or octet_length(v_respuesta_normalizada) = 0
     or octet_length(v_respuesta_normalizada) > 72 then
    return jsonb_build_object(
      'ok', false,
      'code', 'ANSWER_INVALID',
      'message', 'La respuesta debe contener entre 1 y 72 bytes'
    );
  end if;

  select m.max_intentos
  into v_max_intentos
  from public.misiones m
  where m.id = p_mision_id
    and m.activo is true
  for share;

  if not found then
    return jsonb_build_object(
      'ok', false,
      'code', 'MISSION_NOT_FOUND',
      'message', 'La misión no existe o no está disponible'
    );
  end if;

  -- Bloquea este progreso mientras se procesa la respuesta.
  select p.*
  into v_progreso
  from public.progreso_misiones p
  where p.mision_id = p_mision_id
    and p.usuario_id = v_usuario_id
  for update;

  if not found then
    return jsonb_build_object(
      'ok', false,
      'code', 'MISSION_LOCKED',
      'message', 'Debes desbloquear la misión antes de responder'
    );
  end if;

  if v_progreso.estado = 'completada' then
    return jsonb_build_object(
      'ok', true,
      'code', 'MISSION_ALREADY_COMPLETED',
      'mision_id', p_mision_id,
      'estado', v_progreso.estado,
      'intentos', v_progreso.intentos,
      'completada_at', v_progreso.completada_at
    );
  end if;

  if v_progreso.estado <> 'desbloqueada' then
    return jsonb_build_object(
      'ok', false,
      'code', 'MISSION_LOCKED',
      'message', 'Debes desbloquear la misión antes de responder'
    );
  end if;

  if v_progreso.intentos >= v_max_intentos then
    return jsonb_build_object(
      'ok', false,
      'code', 'ATTEMPT_LIMIT_REACHED',
      'mision_id', p_mision_id,
      'estado', v_progreso.estado,
      'intentos', v_progreso.intentos,
      'intentos_restantes', 0,
      'limite_alcanzado', true,
      'message', 'Se alcanzó el límite de intentos'
    );
  end if;

  select a.respuesta_hash
  into v_respuesta_hash
  from misiones_privado.acertijos a
  where a.mision_id = p_mision_id
  for share;

  -- Solo admite hashes bcrypt; nunca respuestas en texto plano.
  if v_respuesta_hash is null
     or v_respuesta_hash !~
       '^\$2[aby]\$[0-9]{2}\$[./A-Za-z0-9]{53}$' then
    return jsonb_build_object(
      'ok', false,
      'code', 'MISSION_CONFIGURATION_ERROR',
      'message', 'La respuesta del acertijo no está configurada correctamente'
    );
  end if;

  v_correcta = (
    extensions.crypt(v_respuesta_normalizada, v_respuesta_hash)
    = v_respuesta_hash
  );

  update public.progreso_misiones
  set
    intentos = intentos + 1,
    estado = case
      when v_correcta then 'completada'
      else 'desbloqueada'
    end,
    completada_at = case
      when v_correcta then now()
      else null
    end,
    updated_at = now()
  where id = v_progreso.id
    and estado = 'desbloqueada'
  returning * into v_progreso;

  if not found then
    raise exception 'No se pudo confirmar el registro de la respuesta';
  end if;

  return jsonb_build_object(
    'ok', v_correcta,
    'code', case
      when v_correcta then 'MISSION_COMPLETED'
      else 'ANSWER_INCORRECT'
    end,
    'mision_id', p_mision_id,
    'estado', v_progreso.estado,
    'intentos', v_progreso.intentos,
    'intentos_restantes',
      greatest(v_max_intentos - v_progreso.intentos, 0),
    'limite_alcanzado',
      v_progreso.intentos >= v_max_intentos,
    'completada_at', v_progreso.completada_at,
    'message', case
      when v_correcta then 'Misión completada correctamente'
      else 'La respuesta no es correcta'
    end
  );
end;
$$;

revoke all privileges
  on function public.completar_mision_atomica(uuid, uuid, text)
  from public, anon, authenticated;

grant execute
  on function public.completar_mision_atomica(uuid, uuid, text)
  to service_role;

commit;