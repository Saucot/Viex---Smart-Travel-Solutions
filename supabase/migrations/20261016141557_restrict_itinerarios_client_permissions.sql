-- VIEX P03: los clientes autenticados solo pueden crear borradores propios.
-- SELECT, las politicas RLS y los permisos de service_role no se modifican.

begin;

-- Retira la escritura general; las modificaciones posteriores son del backend.
revoke insert, update, delete on table public.itinerarios from authenticated;

-- INSERT normal: el cliente omite id, estado y demas columnas de servidor.
grant insert (
  usuario_id,
  nombre,
  destino,
  fecha_inicio,
  fecha_fin,
  presupuesto,
  preferencias
) on table public.itinerarios to authenticated;

commit;
