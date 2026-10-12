CREATE TABLE "public"."comercios" (
  "id"          uuid                     NOT NULL DEFAULT gen_random_uuid(),
  "nombre"      character varying(150)   NOT NULL,
  "categoria"   character varying(100),
  "descripcion" text,
  "direccion"   text,
  "latitud"     numeric(10,8),
  "longitud"    numeric(11,8),
  "telefono"    character varying(20),
  "email"       character varying(150),
  "activo"      boolean                  DEFAULT true,
  "created_at"  timestamp with time zone DEFAULT now(),
  "auth_id"     uuid,
  CONSTRAINT "comercios_auth_id_key" UNIQUE (auth_id),
  CONSTRAINT "comercios_pkey" PRIMARY KEY (id)
);

ALTER TABLE "public"."comercios"
  ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."itinerarios" (
  "id"                  uuid                     NOT NULL DEFAULT gen_random_uuid(),
  "usuario_id"          uuid                     NOT NULL,
  "nombre"              character varying(150)   NOT NULL,
  "destino"             character varying(150)   NOT NULL,
  "fecha_inicio"        date,
  "fecha_fin"           date,
  "presupuesto"         numeric(10,2)            DEFAULT 0,
  "preferencias"        jsonb                    DEFAULT '{}'::jsonb,
  "estado"              character varying(30)    DEFAULT 'planeado'::character varying,
  "created_at"          timestamp with time zone DEFAULT now(),
  "itinerario_generado" jsonb,
  "modelo_ia"           character varying(80),
  "generado_at"         timestamp with time zone,
  CONSTRAINT "fechas_validas" CHECK (((fecha_fin IS NULL) OR (fecha_inicio IS NULL) OR (fecha_fin >= fecha_inicio))),
  CONSTRAINT "itinerarios_pkey" PRIMARY KEY (id),
  CONSTRAINT "itinerarios_presupuesto_check" CHECK ((presupuesto >= (0)::numeric))
);

ALTER TABLE "public"."itinerarios"
  ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."usuarios" (
  "id"               uuid                     NOT NULL DEFAULT gen_random_uuid(),
  "nombre"           character varying(100)   NOT NULL,
  "email"            character varying(150)   NOT NULL,
  "presupuesto_base" numeric(10,2)            DEFAULT 0,
  "created_at"       timestamp with time zone DEFAULT now(),
  "auth_id"          uuid,
  CONSTRAINT "usuarios_auth_id_key" UNIQUE (auth_id),
  CONSTRAINT "usuarios_email_key" UNIQUE (email),
  CONSTRAINT "usuarios_pkey" PRIMARY KEY (id),
  CONSTRAINT "usuarios_presupuesto_base_check" CHECK ((presupuesto_base >= (0)::numeric))
);

ALTER TABLE "public"."usuarios"
  ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."comercios"
  ADD CONSTRAINT "comercios_auth_id_fkey" FOREIGN KEY (auth_id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE "public"."usuarios"
  ADD CONSTRAINT "usuarios_auth_id_fkey" FOREIGN KEY (auth_id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE "public"."itinerarios"
  ADD CONSTRAINT "fk_usuario_itinerario" FOREIGN KEY (usuario_id) REFERENCES public.usuarios(id) ON DELETE CASCADE;

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."comercios" TO "anon", "authenticated";

REVOKE ALL ON TABLE "public"."comercios" FROM "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."comercios" TO "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."comercios" TO "service_role";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."itinerarios" TO "anon", "authenticated";

REVOKE ALL ON TABLE "public"."itinerarios" FROM "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."itinerarios" TO "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."itinerarios" TO "service_role";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."usuarios" TO "anon", "authenticated";

REVOKE ALL ON TABLE "public"."usuarios" FROM "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."usuarios" TO "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."usuarios" TO "service_role";

