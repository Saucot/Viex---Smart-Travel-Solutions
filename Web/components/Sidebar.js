import Link from "next/link";
import LogoutButton from "./LogoutButton";
import logoViex from "./IMG/imagen3.png";

const links = [
  { href: "/dashboard", label: "Resumen" },
  { href: "/dashboard/experiencias", label: "Experiencias" },
  { href: "/dashboard/cupones", label: "Cupones" },
  { href: "/dashboard/pagos", label: "Pagos (prueba)" },
  { href: "/dashboard/perfil", label: "Perfil del negocio" },
];

export default function Sidebar() {
  return (
    <aside className="w-56 bg-viex-dark text-white min-h-screen p-4">
      <div className="mb-6 flex flex-col items-center">
        <img
          src={logoViex.src}
          alt="VIEX B2B"
          className="h-20 w-auto object-contain drop-shadow-[0_0_8px_rgba(34,211,238,0.45)]"
        />
        <span className="text-[11px] font-bold tracking-widest text-viex-cyan mt-1">
          B2B
        </span>
      </div>
      <nav className="space-y-2">
        {links.map((l) => (
          <Link
            key={l.href}
            href={l.href}
            className="block rounded px-3 py-2 hover:bg-viex-blue"
          >
            {l.label}
          </Link>
        ))}
      </nav>
      <LogoutButton />
    </aside>
  );
}