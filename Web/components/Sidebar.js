import Link from "next/link";
import LogoutButton from "./LogoutButton";

const links = [
  { href: "/dashboard", label: "Resumen" },
  { href: "/dashboard/cupones", label: "Cupones" },
  { href: "/dashboard/pagos", label: "Pagos (prueba)" },
  { href: "/dashboard/perfil", label: "Perfil del negocio" },
];

export default function Sidebar() {
  return (
    <aside className="w-56 bg-viex-dark text-white min-h-screen p-4">
      <h2 className="text-xl font-bold text-viex-cyan mb-6">VIEX B2B</h2>
      <nav className="space-y-2">
        {links.map((l) => (
          <Link key={l.href} href={l.href} className="block rounded px-3 py-2 hover:bg-viex-blue">
            {l.label}
          </Link>
        ))}
      </nav>
      <LogoutButton />
    </aside>
  );
}
