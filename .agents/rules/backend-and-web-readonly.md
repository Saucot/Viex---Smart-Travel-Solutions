---
trigger: always_on
description: "Salvaguarda permanente de solo lectura sobre Web/, Backend, Supabase, Oracle y GitHub Actions (.github/), complementaria a AGENTS.md."
---

# Salvaguarda de solo lectura para Web, Backend y CI/CD

Complementa las restricciones permanentes de `AGENTS.md` sobre componentes ajenos al frontend `Mobile/`.

- Tratar `Web/`, `.github/` (GitHub Actions), Backend, Supabase y Oracle estrictamente como **entornos y fuentes de consulta en solo lectura**; no modificar archivos de `Web/` o `.github/` ni ejecutar escrituras remotas, migraciones, cambios de RLS o despliegues en Supabase u Oracle sin autorización explícita del usuario.
- Al revisar contratos B2B (domicilios con Geoapify/Leaflet/SEPOMEX, comercios, cupones, acertijos, Stripe), contrastar si la rama local está desfasada respecto a `origin/main` mediante comandos Git de solo lectura (`git show`, `git log`) antes de emitir conclusiones.
- Separar siempre tres niveles: código en la rama local, código en `origin/main` y servicio realmente desplegado en Supabase, Oracle o Vercel.
- Documentar cualquier defecto, inconsistencia de identificador o permiso excesivo detectado en Web/Backend como hallazgo de coordinación para su responsable; nunca compensarlo con atajos inseguros en Flutter.
