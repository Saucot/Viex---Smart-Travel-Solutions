-- Mejora las consultas y las comprobaciones RLS que filtran por usuario_id.
create index if not exists itinerarios_usuario_id_idx
  on public.itinerarios (usuario_id);
